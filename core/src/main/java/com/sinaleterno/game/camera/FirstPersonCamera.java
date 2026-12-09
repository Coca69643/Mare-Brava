package com.sinaleterno.game.camera;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.PerspectiveCamera;
import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.math.Vector3;

/**
 * Câmera em primeira pessoa com corpo.
 *
 * <p>Três camadas empilhadas, todas somadas antes de um único
 * {@code camera.update()}:</p>
 * <ol>
 *   <li><b>Olhar</b> — yaw/pitch suavizados (o dedo nunca move a cabeça à força);</li>
 *   <li><b>Respiração</b> — senoide lenta de subida do peito, sempre presente,
 *       nunca sincronizada com o passo (o corpo não é um metrônomo);</li>
 *   <li><b>Passo</b> — head-bobbing em oito, com um "peso" no pé de apoio.</li>
 * </ol>
 *
 * <p>A intensidade das três cresce com {@link TensionState#bobIntensity()}.
 * Em Sintonia alta, entra ainda um tremor de micro-ansiedade que nenhum
 * jogador consegue atribuir a nada — de propósito.</p>
 */
public final class FirstPersonCamera {

    // --- Corpo: position é o PÉS, nunca os olhos ---
    private final Vector3 position = new Vector3();
    private float yaw = 0f;
    private float pitch = 0f;

    // --- Alvo suavizado ---
    private float targetYaw = 0f;
    private float targetPitch = 0f;

    // --- Ciclos ---
    private float bobPhase = 0f;
    private float breathPhase = 0f;
    private float tremorSeed = 1.7f;

    // --- Resultado ---
    private final Vector3 look = new Vector3();
    private final Vector3 right = new Vector3();
    private float rollDegrees = 0f;

    private final PerspectiveCamera camera;

    /** Altura dos olhos: 1.68 m. Agachado desce para 1.02 m. */
    public static final float EYE_HEIGHT = 1.68f;
    public static final float EYE_HEIGHT_CROUCH = 1.02f;

    private static final float MOUSE_SENSITIVITY = 0.16f;
    private static final float MAX_PITCH = 88f;

    /** Eixo "para cima" do mundo, como constantes: crs() não aloca vetor. */
    private static final float M_UP_X = 0f, M_UP_Y = 1f, M_UP_Z = 0f;
    /** Suavização do olhar: o dedo comanda, o pescoço obedece. */
    private static final float LOOK_SMOOTHING = 16f;

    public FirstPersonCamera() {
        camera = new PerspectiveCamera(72f,
                Gdx.graphics.getWidth(), Gdx.graphics.getHeight());
        camera.near = 0.05f;
        camera.far = 220f;
        camera.fieldOfView = 72f;
        // Pés apoiados no topo da laje (o bloco y=0 ocupa 0..1), no CENTRO
        // do bloco — nunca numa quina: o raio do olhar não pode correr na
        // fronteira exata entre duas colunas do mundo.
        position.set(24.5f, 1f, 30.5f);
        yaw = 180f;   // olhando para -z, na direção da parede de painéis
        targetYaw = yaw;
    }

    public PerspectiveCamera camera() {
        return camera;
    }

    public Vector3 position() {
        return position;
    }

    /** Pés do jogador (não os olhos). Usado por colisão e por quebrar blocos. */
    public Vector3 feet() {
        return position;
    }

    public float yaw() {
        return yaw;
    }

    public float pitch() {
        return pitch;
    }

    /** Direção do olhar, já com pitch aplicado. Reutiliza o vetor interno. */
    public Vector3 lookDirection() {
        return look;
    }

    /**
     * Giro por arrasto de dedo. O delta vem em pixels da tela, não em metros:
     * a escala é por densidade, então o mesmo gesto gira igual em qualquer tela.
     */
    public void drag(float screenDeltaX, float screenDeltaY) {
        float scale = MOUSE_SENSITIVITY * (Gdx.graphics.getWidth() / 1280f);
        targetYaw -= screenDeltaX * scale;
        targetPitch -= screenDeltaY * scale;
        targetPitch = MathUtils.clamp(targetPitch, -MAX_PITCH, MAX_PITCH);
    }

    /** Olhar absoluto (usado por botões de teclado no desktop e por depuração). */
    public void turn(float deltaYaw, float deltaPitch) {
        targetYaw += deltaYaw;
        targetPitch = MathUtils.clamp(targetPitch + deltaPitch, -MAX_PITCH, MAX_PITCH);
    }

    /** Teleporta o corpo sem mexer no olhar (spawn, reposicionamento). */
    public void setPosition(float x, float y, float z) {
        position.set(x, y, z);
    }

    /**
     * Atualiza a câmera.
     *
     * @param delta         tempo do frame
     * @param speed01       velocidade horizontal normalizada (0 parado, 1 correndo)
     * @param grounded      se há chão sob os pés (no ar não há passo)
     * @param crouching     agachado
     * @param tension       estado psicológico corrente
     */
    public void update(float delta, float speed01, boolean grounded, boolean crouching,
                       TensionState tension) {

        // 1. Olhar suavizado — nunca teleporta o ângulo.
        float smooth = Math.min(1f, delta * LOOK_SMOOTHING);
        yaw += (targetYaw - yaw) * smooth;
        pitch += (targetPitch - pitch) * smooth;

        float bobIntensity = tension.bobIntensity();
        float breath = tension.breathAmount();

        // 2. Passo: fase avança com a velocidade, não com o tempo.
        if (grounded && speed01 > 0.02f) {
            bobPhase += delta * (5.4f + 5.2f * speed01);
        } else {
            // Corpo parado: o ciclo desacelera até um repouso, não congela.
            bobPhase += delta * 1.1f;
        }
        float stepAlpha = grounded ? Math.min(1f, speed01 * 1.6f) : 0f;

        // 3. Respiração: mais rápida e mais curta com tensão alta.
        float breathRate = 1.05f + breath * 1.15f + tension.sintonia() * 0.35f;
        breathPhase += delta * breathRate;
        if (breathPhase > MathUtils.PI2) {
            breathPhase -= MathUtils.PI2;
        }

        // 4. Somas.
        float bobY = MathUtils.sin(bobPhase * 2f) * 0.028f * bobIntensity * stepAlpha;
        float bobX = MathUtils.cos(bobPhase) * 0.021f * bobIntensity * stepAlpha;
        float bobRoll = MathUtils.cos(bobPhase) * 0.75f * bobIntensity * stepAlpha;

        float breathY = MathUtils.sin(breathPhase) * (0.010f + 0.026f * breath);
        float breathTilt = MathUtils.sin(breathPhase * 0.5f + 0.6f) * (0.12f + 0.34f * breath);

        // Micro-tremor: só aparece quando a Sintonia passa de ~0.55.
        float tremorAmount = Math.max(0f, tension.sintonia() - 0.55f) * 0.55f;
        float tremorX = MathUtils.sin(bobPhase * 7.3f + tremorSeed) * 0.0035f * tremorAmount;
        float tremorPitch = MathUtils.cos(bobPhase * 6.1f + tremorSeed * 2f) * 0.22f * tremorAmount;

        float eyeHeight = crouching ? EYE_HEIGHT_CROUCH : EYE_HEIGHT;

        // 5. Orientação: yaw, pitch e roll (o roll é o que vende o "corpo").
        float finalPitch = pitch + tremorPitch;
        camera.direction.set(
                MathUtils.cosDeg(finalPitch) * MathUtils.sinDeg(-yaw),
                MathUtils.sinDeg(finalPitch),
                MathUtils.cosDeg(finalPitch) * MathUtils.cosDeg(-yaw));
        camera.direction.nor();

        // right = forward x mundo-up; up = right x forward, depois rotacionado
        // em torno da direção pelo roll. Sem gimbal, sem matriz.
        right.set(camera.direction).crs(M_UP_X, M_UP_Y, M_UP_Z).nor();
        camera.up.set(right).crs(camera.direction).nor();
        rollDegrees = MathUtils.clamp(bobRoll * 0.55f + breathTilt, -3.5f, 3.5f);
        camera.up.rotate(camera.direction, rollDegrees);

        // 6. Posição: pés + altura dos olhos + passo + respiração.
        //    O deslocamento lateral é no eixo direito da câmera, não no mundo.
        camera.position.set(
                position.x + right.x * bobX * 0.45f + tremorX,
                position.y + eyeHeight + bobY + breathY,
                position.z + right.z * bobX * 0.45f);

        camera.update();

        look.set(camera.direction);
    }

    /** Sacode a câmera (impacto, queda, carimbo). Decai sozinho. */
    public void kick(float strength) {
        targetPitch = MathUtils.clamp(targetPitch - strength * 1.6f, -MAX_PITCH, MAX_PITCH);
        tremorSeed += strength * 3.7f;
    }

    /** Ajusta o aspecto ao girar o aparelho (só paisagem, mas com barras). */
    public void resize(int width, int height) {
        camera.viewportWidth = width;
        camera.viewportHeight = height;
        camera.update();
    }
}
