package com.sinaleterno.game.horror;

/**
 * A <b>Sintonia</b> sistematizada: quanto o mundo já sabe do jogador.
 *
 * <p>Regras de projeto (todas do lore, nenhuma genérica):</p>
 * <ul>
 *   <li>Sobe com <b>escuridão</b>, com <b>construção</b> (a casa aprende) e com
 *       <b>silêncio prolongado</b> (o mundo aproveita quando você não faz nada).</li>
 *   <li>Desce com <b>luz</b>? Não. Desce ao <b>quebrar matéria lembrada</b> e ao
 *       <b>dormir</b> (que ainda não existe). Luz só <i>estabiliza</i>: a Lâmpada
 *       de Ensaio impede que a Sintonia suba, não a reduz.</li>
 *   <li>Não existe "cura". Existe administração.</li>
 *   <li>Nunca mostra número. O HUD mostra marcas.</li>
 * </ul>
 *
 * <p>O valor é 0..1. Faixas canônicas:</p>
 * <pre>
 *   0.00 – 0.30  sintonizado — o mundo parece um lugar
 *   0.30 – 0.55  incomodado  — sons mudam de lugar, névoa ganha corpo
 *   0.55 – 0.75  vigiado     — objetos mudam quando você não vê
 *   0.75 – 0.92  chamado     — a casa fala; o HUD se apaga
 *   0.92 – 1.00  ensaiado    — o mundo começa a te imitar
 * </pre>
 */
public final class Sanity {

    public static final float TUNED = 0.30f;
    public static final float UNEASY = 0.55f;
    public static final float WATCHED = 0.75f;
    public static final float CALLED = 0.92f;

    private float value;

    /** Tempo acumulado sem que o jogador quebre um bloco (silêncio). */
    private float quietTime;

    /** Tempo acumulado no escuro. */
    private float darkTime;

    /** Deriva do valor por segundo, calculada por frame (para HUD e áudio). */
    private float drift;

    public Sanity(float initial) {
        this.value = clamp01(initial);
    }

    public float value() {
        return value;
    }

    public float drift() {
        return drift;
    }

    public void set(float v) {
        value = clamp01(v);
    }

    public void add(float delta) {
        value = clamp01(value + delta);
    }

    /** Faixa atual, útil para escalar eventos e mixes de áudio. */
    public float stage() {
        if (value < TUNED) {
            return 0f;
        }
        if (value < UNEASY) {
            return 0.25f;
        }
        if (value < WATCHED) {
            return 0.5f;
        }
        if (value < CALLED) {
            return 0.75f;
        }
        return 1f;
    }

    /**
     * Atualiza a Sintonia.
     *
     * @param delta       tempo do frame
     * @param lampHeat    0..1 — quanto a Lâmpada de Ensaio está iluminando
     * @param speed01     0..1 — velocidade do jogador (parado = silêncio)
     * @param running     se está correndo (o corpo acelera tudo)
     * @param deep        se está dentro de um fosso/porão (o mundo fecha)
     */
    public void update(float delta, float lampHeat, float speed01, boolean running,
                       boolean deep) {
        // --- Escuridão: o principal motor. Luz só impede que suba. ---
        float light = Math.max(lampHeat, 0.05f);
        float darkPush = (1f - light) * 0.020f;

        // --- Silêncio: parado e sem quebrar nada, o mundo avança. ---
        if (speed01 < 0.04f) {
            quietTime += delta;
        } else {
            quietTime = 0f;
        }
        float quietPush = Math.min(0.014f, quietTime * 0.0018f);

        // --- Profundidade: fossos e porões aplicam pressão constante. ---
        float deepPush = deep ? 0.010f : 0f;

        // --- Corrida: desespero é informação. Sobe, mas pouco. ---
        float runPush = running ? 0.006f : 0f;

        // --- Luz plena estabiliza (não cura): empurra para baixo só até 0.3. ---
        float stabilize = 0f;
        if (lampHeat > 0.85f && value > TUNED) {
            stabilize = -0.004f;
        }

        drift = darkPush + quietPush + deepPush + runPush + stabilize;
        value = clamp01(value + drift * delta);

        if (light < 0.2f) {
            darkTime += delta;
        } else {
            darkTime = Math.max(0f, darkTime - delta * 2f);
        }
    }

    public float darkTime() {
        return darkTime;
    }

    /**
     * Quebrar matéria lembrada é a única ação que alivia de verdade.
     * Quanto mais alta a Sintonia, menos alivia — o mundo já te conhece.
     */
    public float onMaterialBroken() {
        float relief = 0.006f * (1f - value * 0.7f);
        value = clamp01(value - relief);
        quietTime = 0f;
        return relief;
    }

    /** Construir aumenta: a casa copia tudo. */
    public float onMaterialPlaced() {
        float gain = 0.022f + value * 0.010f;
        value = clamp01(value + gain);
        quietTime = 0f;
        return gain;
    }

    private static float clamp01(float v) {
        return v < 0f ? 0f : (v > 1f ? 1f : v);
    }
}
