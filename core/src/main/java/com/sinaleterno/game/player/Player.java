package com.sinaleterno.game.player;

import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.math.Vector3;
import com.sinaleterno.game.camera.FirstPersonCamera;
import com.sinaleterno.game.camera.TensionState;
import com.sinaleterno.game.world.BlockType;
import com.sinaleterno.game.world.BlockWorld;

/**
 * O corpo do jogador: andar, correr, agachar, pular, colidir — e a Lâmpada.
 *
 * <p>Colisão por AABB contra voxels, resolvida eixo por eixo (x, depois z,
 * depois y). Simples de ler, impossível de atravessar parede, e barata o
 * bastante para rodar em celular.</p>
 *
 * <p>A <b>Lâmpada de Ensaio</b> é o "usar item" do HUD. Ela não é uma tocha
 * genérica: é o equipamento de iluminação do estúdio, que o jogador encontrou
 * e acendeu. Luz fria, alta, de cima — a mesma luz que já estava acesa antes
 * de ele chegar. Por isso ela não o protege de nada. Ela só deixa claro onde
 * ele está.</p>
 */
public final class Player {

    // --- Corpo ---
    private static final float RADIUS = 0.30f;
    private static final float HEIGHT_STAND = 1.80f;
    private static final float HEIGHT_CROUCH = 1.12f;

    private static final float WALK_SPEED = 3.4f;
    private static final float RUN_SPEED = 6.1f;
    private static final float CROUCH_SPEED = 1.7f;

    private static final float GRAVITY = -22f;
    private static final float JUMP_SPEED = 7.2f;
    private static final float TERMINAL_VELOCITY = -38f;

    // --- Fôlego ---
    private static final float STAMINA_MAX = 100f;
    private static final float STAMINA_DRAIN = 19f;   // por segundo correndo
    private static final float STAMINA_REGEN = 13f;   // por segundo parado
    private static final float STAMINA_RECOVER_GATE = 22f;

    private final Vector3 velocity = new Vector3();
    private final FirstPersonCamera rig;
    private final TensionState tension;

    private float stamina = STAMINA_MAX;
    private boolean crouching;
    private boolean grounded;
    private boolean exhausted;
    private float stepDistance;
    private float speed01;
    private BlockWorld world;

    // --- Lâmpada de Ensaio ---
    private boolean lampOn = true;
    private float lampHeat = 1f;           // quanto ela ilumina agora
    private float lampCharge = 100f;       // carga da bateria de estúdio
    private static final float LAMP_DRAIN = 2.6f;   // por segundo acesa
    private static final float LAMP_REGEN = 0.9f;   // recarrega devagar no escuro

    public Player(FirstPersonCamera rig, TensionState tension) {
        this.rig = rig;
        this.tension = tension;
    }

    // ------------------------------------------------------------------
    // Consultas
    // ------------------------------------------------------------------

    public boolean grounded() {
        return grounded;
    }

    public boolean crouching() {
        return crouching;
    }

    public boolean exhausted() {
        return exhausted;
    }

    public float staminaRatio() {
        return stamina / STAMINA_MAX;
    }

    /** 0 parado, ~0.5 andando, 1 correndo. Alimenta o head-bobbing. */
    public float speed01() {
        return speed01;
    }

    public boolean lampOn() {
        return lampOn;
    }

    public float lampHeat() {
        return lampHeat;
    }

    public float lampChargeRatio() {
        return lampCharge / 100f;
    }

    public float eyeY() {
        return rig.feet().y + (crouching ? FirstPersonCamera.EYE_HEIGHT_CROUCH
                : FirstPersonCamera.EYE_HEIGHT);
    }

    // ------------------------------------------------------------------
    // Ações do HUD
    // ------------------------------------------------------------------

    /** Botão de pulo. Agachado, primeiro levanta; no ar, não faz nada. */
    public void jump() {
        if (!grounded) {
            return;
        }
        if (crouching) {
            if (hasHeadroom()) {
                crouching = false;
            }
            return;
        }
        if (exhausted) {
            return;
        }
        velocity.y = JUMP_SPEED;
        grounded = false;
        tension.addSpike(0.10f);
    }

    /** Botão de item: acende ou apaga a Lâmpada de Ensaio. */
    public void toggleLamp() {
        lampOn = !lampOn;
        if (lampOn && lampCharge > 0.5f) {
            tension.addSpike(0.04f);
        }
    }

    /** Chamado pelo controle de agachar enquanto o botão está pressionado. */
    public void setCrouching(boolean value) {
        if (!value && crouching && !hasHeadroom()) {
            return;   // teto baixo: continua agachado até haver espaço
        }
        crouching = value;
    }

    public void kickFromImpact(float amount) {
        tension.addSpike(amount);
    }

    // ------------------------------------------------------------------
    // Simulação
    // ------------------------------------------------------------------

    /**
     * Avança o corpo um frame.
     *
     * @param delta      tempo
     * @param inputX     -1..1 eixo lateral (analógico)
     * @param inputZ     -1..1 eixo frente/trás (analógico)
     * @param runHeld    botão de correr pressionado
     * @param world      mundo para colisão
     * @param now        relógio do jogo (para o tremular da lâmpada)
     */
    public void update(float delta, float inputX, float inputZ, boolean runHeld,
                       BlockWorld world, float now) {

        this.world = world;
        Vector3 feet = rig.feet();

        // --- Direção no plano, relativa ao olhar ---
        float yawRad = rig.yaw() * MathUtils.degreesToRadians;
        // Frente da câmera no plano — TEM que ser idêntica à direção usada em
        // FirstPersonCamera.update(): (-sin yaw, cos yaw).
        float fx = -MathUtils.sin(yawRad);
        float fz = MathUtils.cos(yawRad);
        // Direita = frente x mundo-up, projetada no plano.
        float rx = -fz;
        float rz = fx;

        float moveX = fx * inputZ + rx * inputX;
        float moveZ = fz * inputZ + rz * inputX;
        float moveLen = (float) Math.sqrt(moveX * moveX + moveZ * moveZ);
        if (moveLen > 1f) {
            moveX /= moveLen;
            moveZ /= moveLen;
            moveLen = 1f;
        }

        // --- Corrida e fôlego ---
        boolean wantsRun = runHeld && moveLen > 0.15f && !crouching && !exhausted;
        if (exhausted && stamina >= STAMINA_RECOVER_GATE) {
            exhausted = false;
        }
        if (wantsRun) {
            stamina -= STAMINA_DRAIN * delta;
            if (stamina <= 0f) {
                stamina = 0f;
                exhausted = true;
                tension.addSpike(0.22f);
            }
        } else {
            float regen = moveLen > 0.1f ? STAMINA_REGEN * 0.55f : STAMINA_REGEN;
            stamina = Math.min(STAMINA_MAX, stamina + regen * delta);
        }

        float speed;
        if (crouching) {
            speed = CROUCH_SPEED;
        } else if (wantsRun) {
            speed = RUN_SPEED;
        } else {
            speed = WALK_SPEED;
        }
        // Corredor sem fôlego não corre, mas não para: arrasta.
        if (exhausted && !crouching) {
            speed = WALK_SPEED * 0.72f;
        }

        float vx = moveX * speed;
        float vz = moveZ * speed;
        speed01 = Math.min(1f, speed / RUN_SPEED) * moveLen;

        // --- Colisão horizontal, eixo por eixo ---
        float halfHeight = crouching ? HEIGHT_CROUCH : HEIGHT_STAND;

        float newX = feet.x + vx * delta;
        if (!collides(newX, feet.y, feet.z, halfHeight, world)) {
            feet.x = newX;
        } else {
            vx = 0f;
        }

        float newZ = feet.z + vz * delta;
        if (!collides(feet.x, feet.y, newZ, halfHeight, world)) {
            feet.z = newZ;
        } else {
            vz = 0f;
        }

        // --- Gravidade ---
        velocity.y = Math.max(TERMINAL_VELOCITY, velocity.y + GRAVITY * delta);
        float newY = feet.y + velocity.y * delta;
        if (collides(feet.x, newY, feet.z, halfHeight, world)) {
            if (velocity.y < 0f) {
                // pousou: encaixa no topo do bloco
                feet.y = (float) Math.floor(feet.y);
                grounded = true;
                if (velocity.y < -9f) {
                    tension.addSpike(Math.min(0.3f, -velocity.y * 0.02f));
                }
            }
            velocity.y = 0f;
        } else {
            feet.y = newY;
            grounded = false;
        }

        // Estar no chão: teste de apoio (evita "flutuar" ao descer degrau).
        if (grounded && !collides(feet.x, feet.y - 0.02f, feet.z, halfHeight, world)) {
            grounded = false;
        }

        // --- Distância percorrida (para som de passo, na Etapa 3) ---
        stepDistance += Math.abs(vx * delta) + Math.abs(vz * delta);

        // --- Lâmpada de Ensaio ---
        updateLamp(delta, now);

        // --- Câmera ---
        rig.update(delta, speed01, grounded, crouching, tension);
        tension.tick(delta, staminaRatio(), wantsRun, crouching);
    }

    private void updateLamp(float delta, float now) {
        if (lampOn && lampCharge > 0f) {
            lampCharge = Math.max(0f, lampCharge - LAMP_DRAIN * delta);
            if (lampCharge <= 0f) {
                lampOn = false;   // a bateria de estúdio não avisa, apenas acaba
                tension.addSpike(0.35f);
            }
        } else if (!lampOn) {
            lampCharge = Math.min(100f, lampCharge + LAMP_REGEN * delta);
        }
        // Inércia da lâmpada: a luz não liga instantaneamente (filamento).
        float target = lampOn ? 1f : 0.06f;
        if (lampOn) {
            // Carga baixa faz a luz piscar: o horror é técnico.
            float flicker = 1f;
            if (lampCharge < 25f) {
                flicker = 0.82f + 0.18f * MathUtils.sin(now * 31f) * MathUtils.sin(now * 7.3f);
            }
            target *= flicker;
        }
        lampHeat += (target - lampHeat) * Math.min(1f, delta * 9f);
        lampHeat = MathUtils.clamp(lampHeat, 0f, 1f);
    }

    // ------------------------------------------------------------------
    // Colisão
    // ------------------------------------------------------------------

    /**
     * Testa o AABB do jogador (pés em feetY, altura halfHeight) contra o mundo.
     * Usa uma margem de 0.001 para não "colar" nas faces.
     */
    private boolean collides(float px, float py, float pz, float height, BlockWorld world) {
        final float eps = 0.001f;
        int minX = MathUtils.floor(px - RADIUS + eps);
        int maxX = MathUtils.floor(px + RADIUS - eps);
        int minY = MathUtils.floor(py + eps);
        int maxY = MathUtils.floor(py + height - eps);
        int minZ = MathUtils.floor(pz - RADIUS + eps);
        int maxZ = MathUtils.floor(pz + RADIUS - eps);

        for (int y = minY; y <= maxY; y++) {
            for (int z = minZ; z <= maxZ; z++) {
                for (int x = minX; x <= maxX; x++) {
                    if (world.isSolid(x, y, z)) {
                        return true;
                    }
                }
            }
        }
        return false;
    }

    private boolean hasHeadroom() {
        if (world == null) {
            return true;
        }
        // Reutiliza o teste com a altura de pé: se colidir, não pode levantar.
        return !collides(rig.feet().x, rig.feet().y, rig.feet().z, HEIGHT_STAND, world);
    }

    // ------------------------------------------------------------------
    // Interação com blocos (alvos do HUD)
    // ------------------------------------------------------------------

    /**
     * Bloco alvo do olhar, por marcha de voxels (DDA).
     * @return coordenadas em {@code out}; devolve false se nada no alcance.
     */
    public boolean pickTarget(int reach, int[] out) {
        Vector3 feet = rig.feet();
        rayOrigin.set(feet.x, eyeY(), feet.z);
        return raycast(world, rayOrigin, rig.lookDirection(), reach, out);
    }

    /** Origem do raio, reutilizada (nada de alocar por frame). */
    private final Vector3 rayOrigin = new Vector3();

    /**
     * Marcha de voxels (Amanatides & Woo). Escreve x,y,z em {@code out}.
     * Público e estático para poder ser testado sem instanciar jogador.
     */
    public static boolean raycast(BlockWorld world, Vector3 origin, Vector3 dir,
                                  int reach, int[] out) {
        int x = MathUtils.floor(origin.x);
        int y = MathUtils.floor(origin.y);
        int z = MathUtils.floor(origin.z);

        int stepX = dir.x > 0 ? 1 : -1;
        int stepY = dir.y > 0 ? 1 : -1;
        int stepZ = dir.z > 0 ? 1 : -1;

        float tDeltaX = dir.x == 0f ? Float.MAX_VALUE : Math.abs(1f / dir.x);
        float tDeltaY = dir.y == 0f ? Float.MAX_VALUE : Math.abs(1f / dir.y);
        float tDeltaZ = dir.z == 0f ? Float.MAX_VALUE : Math.abs(1f / dir.z);

        float tMaxX = dir.x == 0f ? Float.MAX_VALUE
                : ((dir.x > 0 ? x + 1 - origin.x : origin.x - x) * tDeltaX);
        float tMaxY = dir.y == 0f ? Float.MAX_VALUE
                : ((dir.y > 0 ? y + 1 - origin.y : origin.y - y) * tDeltaY);
        float tMaxZ = dir.z == 0f ? Float.MAX_VALUE
                : ((dir.z > 0 ? z + 1 - origin.z : origin.z - z) * tDeltaZ);

        for (int i = 0; i < reach * 3; i++) {
            if (world.isSolid(x, y, z)) {
                out[0] = x;
                out[1] = y;
                out[2] = z;
                return true;
            }
            if (tMaxX < tMaxY && tMaxX < tMaxZ) {
                if (tMaxX > reach) {
                    break;
                }
                x += stepX;
                tMaxX += tDeltaX;
            } else if (tMaxY < tMaxZ) {
                if (tMaxY > reach) {
                    break;
                }
                y += stepY;
                tMaxY += tDeltaY;
            } else {
                if (tMaxZ > reach) {
                    break;
                }
                z += stepZ;
                tMaxZ += tDeltaZ;
            }
        }
        return false;
    }

    /** Bloco que o jogador coloca: sempre matéria dele, nunca do cenário. */
    public static final BlockType PLACED_MATERIAL = BlockType.EMBER;
}
