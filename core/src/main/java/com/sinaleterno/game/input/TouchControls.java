package com.sinaleterno.game.input;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.InputAdapter;
import com.badlogic.gdx.graphics.OrthographicCamera;
import com.badlogic.gdx.graphics.glutils.ShapeRenderer;
import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.math.Rectangle;
import com.badlogic.gdx.math.Vector3;

/**
 * Controles de toque, 100% paisagem.
 *
 * <p>Layout (em unidades de resolução lógica, com a altura sempre em 720):</p>
 * <pre>
 *  ┌──────────────────────────────────────────────────────────────┐
 *  │  HUD narrativo (canto sup. esq.)                             │
 *  │                                                              │
 *  │   zona de arrasto da câmera                                  │
 *  │   (metade direita da tela,     PASSO   ↑                     │
 *  │    sem botões por baixo)      [correr] [pular]               │
 *  │  ◯ analógico               bater  [colocar]  [lâmpada]       │
 *  └──────────────────────────────────────────────────────────────┘
 * </pre>
 *
 * <p>Decisões de design que não são estéticas:</p>
 * <ul>
 *   <li>O analógico é <b>flutuante</b> dentro de sua zona: o polegar define
 *       onde ele nasce, e ele nunca "escapa" do dedo.</li>
 *   <li>Correr é um botão separado, como no lore: a corrida é um ato de
 *       desespero, não um segundo estágio do analógico.</li>
 *   <li>A metade direita inteira gira a câmera. Nenhum botão captura o gesto
 *       de arrasto.</li>
 *   <li>Os botões são círculos vazados: presença mínima, borda fina, nenhum
 *       ícone genérico de controle.</li>
 *   <li>Multi-touch obrigatório: andar e olhar ao mesmo tempo é o padrão, não
 *       um extra. Cada ponteiro pertence a um controle e nunca é roubado.</li>
 * </ul>
 */
public final class TouchControls extends InputAdapter {

    // ------------------------------------------------------------------
    // Callbacks para a tela
    // ------------------------------------------------------------------

    /** O que o HUD pede ao jogo. Implementado por {@code GameScreen}. */
    public interface Listener {
        void onBreakOrInteract();

        void onPlaceBlock();

        void onJump();

        void onToggleLamp();

        void onLook(float screenDeltaX, float screenDeltaY);

        void onTapCenter();

        /**
         * Toque curto na área central-lateral (o "mundo", fora dos botões):
         * examinar/olhar de perto. Deliberadamente inofensivo.
         */
        void onInspect();
    }

    /** Região invisível de "olhar de perto", entre os botões e o centro. */
    private final Rectangle inspectZone = new Rectangle();

    // ------------------------------------------------------------------
    // Geometria (unidades lógicas)
    // ------------------------------------------------------------------

    /** Altura lógica fixa; a largura acompanha a proporção da tela. */
    public static final float UI_HEIGHT = com.sinaleterno.game.GameConfig.UI_HEIGHT;

    private static final float STICK_RADIUS = 118f;
    private static final float STICK_KNOB = 46f;
    private static final float STICK_DEADZONE = 0.16f;

    private static final float BUTTON_RADIUS = 54f;

    private final Rectangle stickZone = new Rectangle();     // área onde o analógico pode nascer
    private final Rectangle cameraZone = new Rectangle();    // metade direita livre

    private final Vector3 btnJump = new Vector3();
    private final Vector3 btnBreak = new Vector3();
    private final Vector3 btnPlace = new Vector3();
    private final Vector3 btnLamp = new Vector3();
    private final Vector3 btnRun = new Vector3();
    private final Vector3 btnCrouch = new Vector3();

    private float uiWidth = 1280f;
    private float uiHeight = UI_HEIGHT;

    // ------------------------------------------------------------------
    // Estado do analógico
    // ------------------------------------------------------------------

    private boolean stickActive;
    private int stickPointer = -1;
    private float stickOriginX, stickOriginY;
    private float stickX, stickY;
    private float inputX, inputZ;

    /** Correr é alternável: toque liga, toque desliga (e o fôlego cobra). */
    private boolean runLatch;

    /**
     * Agachar também é alternável. Segurar exigiria um dedo a mais, e o dedo
     * que sobra é o que gira a câmera — que é justamente o que se quer livre
     * quando se está agachado no escuro.
     */
    private boolean crouchLatch;

    // ------------------------------------------------------------------
    // Estado do arrasto de câmera
    // ------------------------------------------------------------------

    private int lookPointer = -1;
    private float lastLookX, lastLookY;

    // ------------------------------------------------------------------
    // Detecção de toque curto vs. arrasto
    // ------------------------------------------------------------------

    private float lookDownX, lookDownY;
    private float lookTravel;
    private float lookDownTime;

    private static final float TAP_TRAVEL = 26f;
    private static final float TAP_TIME = 0.32f;

    private final Listener listener;

    public TouchControls(Listener listener) {
        this.listener = listener;
    }

    // ------------------------------------------------------------------
    // Layout
    // ------------------------------------------------------------------

    /** Recalcula as zonas e a posição dos botões. Chamar em create e em resize. */
    public void layout(int screenWidth, int screenHeight) {
        float aspect = (float) screenWidth / (float) Math.max(1, screenHeight);
        uiHeight = UI_HEIGHT;
        // Piso: telas muito estreitas/itens de sistema não podem empurrar os
        // botões para fora da tela.
        uiWidth = Math.max(uiHeight * aspect, uiHeight * 1.2f);

        float margin = 26f;

        // Analógico: um quarto inferior esquerdo, generoso.
        stickZone.set(margin + 40f, margin + 40f,
                uiWidth * 0.34f, uiHeight * 0.52f);

        // Câmera: todo o resto à direita da metade, acima dos botões.
        cameraZone.set(uiWidth * 0.42f, uiHeight * 0.30f,
                uiWidth * 0.58f, uiHeight * 0.70f);

        // Botões da direita: duas colunas escalonadas, na diagonal, para o
        // polegar direito alcançar sem soltar o aparelho. A folga é calculada
        // para que nenhum aro encoste em outro (>= 2.7 raios entre centros).
        float colNear = uiWidth - margin - BUTTON_RADIUS - 12f;
        float colFar = colNear - BUTTON_RADIUS * 2.65f;
        btnJump.set(colNear, uiHeight * 0.66f, 0f);
        btnBreak.set(colNear, uiHeight * 0.38f, 0f);
        btnLamp.set(colFar, uiHeight * 0.80f, 0f);
        btnPlace.set(colFar, uiHeight * 0.30f, 0f);

        // Correr e agachar: coluna logo à direita do analógico, na altura em
        // que o polegar esquerdo já está. O dedo não precisa "procurar".
        float midX = stickZone.x + STICK_RADIUS * 2.55f;
        btnRun.set(midX, stickZone.y + STICK_RADIUS * 0.85f, 0f);
        btnCrouch.set(midX, stickZone.y + STICK_RADIUS * 1.95f, 0f);

        // Olhar de perto: faixa logo à esquerda dos botões, na altura do peito
        // da tela. Não é um botão desenhado — é um gesto.
        inspectZone.set(uiWidth * 0.55f, uiHeight * 0.62f,
                uiWidth * 0.18f, uiHeight * 0.22f);
    }

    public float uiWidth() {
        return uiWidth;
    }

    public float uiHeight() {
        return uiHeight;
    }

    public float inputX() {
        return inputX;
    }

    public float inputZ() {
        return inputZ;
    }

    /**
     * Corrida pedida: o botão (alternável) ou um empurrão forte do analógico.
     * O empurrão forte dá corrida momentânea; o botão dá corrida contínua.
     */
    public boolean runHeld() {
        float magnitude = (float) Math.sqrt(inputX * inputX + inputZ * inputZ);
        return runLatch || magnitude > 0.92f;
    }

    // ------------------------------------------------------------------
    // Conversão de coordenadas
    // ------------------------------------------------------------------

    /** Pixels de tela -> unidades lógicas da UI. */
    public float uiCoordinateX(float screenX) {
        return screenX / (float) Math.max(1, Gdx.graphics.getWidth()) * uiWidth;
    }

    public float uiCoordinateY(float screenY) {
        // A tela tem y para baixo; a UI tem y para cima.
        return (1f - screenY / (float) Math.max(1, Gdx.graphics.getHeight())) * uiHeight;
    }

    private static float distance(float ax, float ay, float bx, float by) {
        float dx = ax - bx;
        float dy = ay - by;
        return (float) Math.sqrt(dx * dx + dy * dy);
    }

    // ------------------------------------------------------------------
    // Entrada
    // ------------------------------------------------------------------

    @Override
    public boolean touchDown(int screenX, int screenY, int pointer, int button) {
        float ux = uiCoordinateX(screenX);
        float uy = uiCoordinateY(screenY);

        // 1. Botões primeiro: eles ficam dentro da zona de câmera e precisam
        //    ganhar a disputa do toque.
        if (distance(ux, uy, btnJump.x, btnJump.y) <= BUTTON_RADIUS * 1.18f) {
            listener.onJump();
            return true;
        }
        if (distance(ux, uy, btnBreak.x, btnBreak.y) <= BUTTON_RADIUS * 1.18f) {
            listener.onBreakOrInteract();
            return true;
        }
        if (distance(ux, uy, btnPlace.x, btnPlace.y) <= BUTTON_RADIUS * 1.18f) {
            listener.onPlaceBlock();
            return true;
        }
        if (distance(ux, uy, btnLamp.x, btnLamp.y) <= BUTTON_RADIUS * 1.18f) {
            listener.onToggleLamp();
            return true;
        }
        if (distance(ux, uy, btnRun.x, btnRun.y) <= BUTTON_RADIUS * 1.05f) {
            runLatch = !runLatch;
            return true;
        }
        if (distance(ux, uy, btnCrouch.x, btnCrouch.y) <= BUTTON_RADIUS * 0.95f) {
            crouchLatch = !crouchLatch;
            return true;
        }

        // 2. Analógico: nasce onde o dedo tocou, dentro da zona da esquerda.
        if (stickZone.contains(ux, uy)) {
            if (stickActive) {
                return true;   // um segundo dedo aqui é ignorado, não rouba o stick
            }
            stickActive = true;
            stickPointer = pointer;
            stickOriginX = ux;
            stickOriginY = uy;
            stickX = ux;
            stickY = uy;
            updateStickAxes();
            return true;
        }

        // 3. Metade direita: câmera.
        if (cameraZone.contains(ux, uy)) {
            lookPointer = pointer;
            lastLookX = screenX;
            lastLookY = screenY;
            lookDownX = ux;
            lookDownY = uy;
            lookTravel = 0f;
            lookDownTime = 0f;
            return true;
        }

        return false;
    }

    @Override
    public boolean touchDragged(int screenX, int screenY, int pointer) {
        if (pointer == stickPointer && stickActive) {
            float ux = uiCoordinateX(screenX);
            float uy = uiCoordinateY(screenY);

            float dx = ux - stickOriginX;
            float dy = uy - stickOriginY;
            float len = (float) Math.sqrt(dx * dx + dy * dy);

            // O centro do analógico acompanha o dedo se ele esticar demais:
            // o polegar nunca é "esticado" e o stick nunca escapa.
            if (len > STICK_RADIUS) {
                stickOriginX += dx * (1f - STICK_RADIUS / len);
                stickOriginY += dy * (1f - STICK_RADIUS / len);
                dx = ux - stickOriginX;
                dy = uy - stickOriginY;
            }
            stickX = ux;
            stickY = uy;
            updateStickAxes();
            return true;
        }

        if (pointer == lookPointer) {
            float ddx = screenX - lastLookX;
            float ddy = screenY - lastLookY;
            lastLookX = screenX;
            lastLookY = screenY;
            lookTravel += Math.abs(ddx) + Math.abs(ddy);
            if (lookTravel > TAP_TRAVEL) {
                listener.onLook(ddx, ddy);
            }
            return true;
        }

        return false;
    }

    @Override
    public boolean touchUp(int screenX, int screenY, int pointer, int button) {
        if (pointer == stickPointer) {
            stickActive = false;
            stickPointer = -1;
            inputX = 0f;
            inputZ = 0f;
            return true;
        }
        if (pointer == lookPointer) {
            if (lookTravel <= TAP_TRAVEL && lookDownTime <= TAP_TIME) {
                float ux = uiCoordinateX(screenX);
                float uy = uiCoordinateY(screenY);
                if (inspectZone.contains(ux, uy)) {
                    listener.onInspect();
                } else {
                    listener.onTapCenter();
                }
            }
            lookPointer = -1;
            return true;
        }
        return false;
    }

    @Override
    public boolean touchCancelled(int screenX, int screenY, int pointer, int button) {
        return touchUp(screenX, screenY, pointer, button);
    }

    private void updateStickAxes() {
        float dx = stickX - stickOriginX;
        float dy = stickY - stickOriginY;
        float len = (float) Math.sqrt(dx * dx + dy * dy);
        if (len < 0.001f) {
            inputX = 0f;
            inputZ = 0f;
            return;
        }
        float clamped = Math.min(len, STICK_RADIUS);
        float nx = dx / len * (clamped / STICK_RADIUS);
        float ny = dy / len * (clamped / STICK_RADIUS);

        float magnitude = (float) Math.sqrt(nx * nx + ny * ny);
        if (magnitude < STICK_DEADZONE) {
            inputX = 0f;
            inputZ = 0f;
            return;
        }
        // Remapeia a deadzone para o alcance continuar 0..1.
        float scaled = (magnitude - STICK_DEADZONE) / (1f - STICK_DEADZONE);
        float k = scaled / magnitude;
        inputX = nx * k;
        inputZ = ny * k;   // para cima = frente (o sinal inverte no Player)
    }

    /**
     * Avança o relógio do toque atual. O tap curto na metade direita é a
     * tecla de contexto: na Etapa 2 ele só avisa o HUD (na Etapa 3 vira
     * "olhar de perto").
     */
    public void update(float delta) {
        if (lookPointer >= 0) {
            lookDownTime += delta;
            if (lookTravel <= TAP_TRAVEL && lookDownTime > TAP_TIME) {
                // Virou "segurar": não é mais tap, mas também não é arrasto.
                lookTravel = TAP_TRAVEL + 1f;
            }
        }
    }

    /** Libera qualquer controle (perda de foco, pausa). */
    public void releaseAll() {
        stickActive = false;
        stickPointer = -1;
        lookPointer = -1;
        inputX = 0f;
        inputZ = 0f;
        runLatch = false;
        crouchLatch = false;
    }

    /** Agachar pedido pelo jogador. O corpo decide se cabe. */
    public boolean crouching() {
        return crouchLatch;
    }

    // ------------------------------------------------------------------
    // Desenho
    // ------------------------------------------------------------------

    /**
     * Desenha o HUD de controles.
     *
     * @param shapes ShapeRenderer já configurado com a projeção da UI
     * @param alpha  1 = normal, &lt; 1 = esmaecendo (pausa, corte de tela)
     */
    public void draw(ShapeRenderer shapes, OrthographicCamera uiCamera, float alpha,
                     float tension) {
        shapes.setProjectionMatrix(uiCamera.combined);

        // Discreto não pode virar invisível: um controle que o jogador não
        // encontra é pior que um controle feio.
        float stickAlpha = alpha * 0.42f;
        float buttonAlpha = alpha * 0.40f;

        // --- Analógico ---
        shapes.begin(ShapeRenderer.ShapeType.Line);
        // Em repouso o analógico aparece deslocado para a esquerda, longe dos
        // botões de correr/agachar: nada se sobrepõe no canto do polegar.
        float ox = stickActive ? stickOriginX : stickZone.x + STICK_RADIUS * 0.62f;
        float oy = stickActive ? stickOriginY : stickZone.y + STICK_RADIUS * 0.95f;

        shapes.setColor(0.85f, 0.81f, 0.72f, stickAlpha);
        shapes.circle(ox, oy, STICK_RADIUS, 48);
        shapes.setColor(0.85f, 0.81f, 0.72f, stickAlpha * 0.45f);
        shapes.circle(ox, oy, STICK_RADIUS * 0.55f, 36);

        // Retículo morto: um traço mínimo no centro.
        shapes.setColor(0.85f, 0.81f, 0.72f, stickAlpha * 0.7f);
        shapes.rectLine(ox - 6f, oy, ox + 6f, oy, 1.2f);
        shapes.rectLine(ox, oy - 6f, ox, oy + 6f, 1.2f);

        // --- Botões ---
        drawButton(shapes, btnJump, buttonAlpha, tension);
        drawButton(shapes, btnBreak, buttonAlpha, tension);
        drawButton(shapes, btnPlace, buttonAlpha, tension);
        drawButton(shapes, btnLamp, buttonAlpha, tension);

        // Correr: ligado tem aro âmbar, desligado é um traço duplo.
        shapes.setColor(runLatch ? 0.79f : 0.85f, runLatch ? 0.60f : 0.81f, 0.72f,
                runLatch ? alpha * 0.62f : buttonAlpha);
        shapes.circle(btnRun.x, btnRun.y, BUTTON_RADIUS * 0.72f, 40);
        shapes.rectLine(btnRun.x - 10f, btnRun.y - 14f, btnRun.x - 10f, btnRun.y + 14f, 3f);
        shapes.rectLine(btnRun.x + 2f, btnRun.y - 14f, btnRun.x + 2f, btnRun.y + 14f, 3f);
        shapes.rectLine(btnRun.x + 14f, btnRun.y - 14f, btnRun.x + 14f, btnRun.y + 14f, 3f);

        // Agachar: aro menor; ligado fica âmbar e cheio.
        float crouchR = BUTTON_RADIUS * 0.78f;
        shapes.setColor(crouchLatch ? 0.79f : 0.85f, crouchLatch ? 0.60f : 0.81f, 0.72f,
                crouchLatch ? alpha * 0.60f : alpha * 0.26f);
        shapes.circle(btnCrouch.x, btnCrouch.y, crouchR, 36);
        // glifo: duas setas para baixo (corpo baixo)
        shapes.setColor(0.85f, 0.81f, 0.72f, alpha * 0.50f);
        shapes.rectLine(btnCrouch.x - 9f, btnCrouch.y + 5f, btnCrouch.x, btnCrouch.y - 5f, 2f);
        shapes.rectLine(btnCrouch.x + 9f, btnCrouch.y + 5f, btnCrouch.x, btnCrouch.y - 5f, 2f);
        shapes.rectLine(btnCrouch.x - 9f, btnCrouch.y + 15f, btnCrouch.x, btnCrouch.y + 5f, 2f);
        shapes.rectLine(btnCrouch.x + 9f, btnCrouch.y + 15f, btnCrouch.x, btnCrouch.y + 5f, 2f);

        // --- Glifos simples (geometria, não fonte) ---
        shapes.setColor(0.85f, 0.81f, 0.72f, alpha * 0.55f);
        // pular: seta para cima
        shapes.rectLine(btnJump.x - 13f, btnJump.y - 9f, btnJump.x, btnJump.y + 12f, 2.2f);
        shapes.rectLine(btnJump.x + 13f, btnJump.y - 9f, btnJump.x, btnJump.y + 12f, 2.2f);
        // quebrar: dois traços em X
        shapes.rectLine(btnBreak.x - 12f, btnBreak.y - 12f, btnBreak.x + 12f,
                btnBreak.y + 12f, 2.4f);
        shapes.rectLine(btnBreak.x - 12f, btnBreak.y + 12f, btnBreak.x + 12f,
                btnBreak.y - 12f, 2.4f);
        // colocar: quadrado vazado
        shapes.rect(btnPlace.x - 12f, btnPlace.y - 12f, 24f, 24f);
        // lâmpada: bulbo + base
        shapes.circle(btnLamp.x, btnLamp.y + 4f, 9f, 24);
        shapes.rectLine(btnLamp.x - 7f, btnLamp.y - 9f, btnLamp.x + 7f, btnLamp.y - 9f, 2.2f);

        // --- Ponteiro do analógico (preenchido, para saber onde o dedo está) ---
        if (stickActive) {
            shapes.setColor(0.85f, 0.81f, 0.72f, alpha * 0.20f);
            shapes.circle(stickX, stickY, STICK_KNOB, 28);
        }

        shapes.end();
    }

    private void drawButton(ShapeRenderer shapes, Vector3 center, float alpha,
                            float tension) {
        // A tensão faz o aro dos botões "respirar" — sem animação chamativa.
        float wobble = 1f + 0.03f * MathUtils.sin(tension * 6f);
        shapes.setColor(0.85f, 0.81f, 0.72f, alpha);
        shapes.circle(center.x, center.y, BUTTON_RADIUS * wobble, 40);
        shapes.setColor(0.85f, 0.81f, 0.72f, alpha * 0.35f);
        shapes.circle(center.x, center.y, BUTTON_RADIUS * 0.84f * wobble, 32);
    }

    // ------------------------------------------------------------------
    // Consultas para o HUD narrativo
    // ------------------------------------------------------------------

    public Vector3 jumpButton() {
        return btnJump;
    }

    public Vector3 lampButton() {
        return btnLamp;
    }

    public Vector3 crouchButton() {
        return btnCrouch;
    }

    public boolean runLatched() {
        return runLatch;
    }

    public boolean crouchLatched() {
        return crouchLatch;
    }

    /** Liga/desliga a corrida contínua (usado por teclado no desktop). */
    public void setRunLatch(boolean value) {
        runLatch = value;
    }
}
