package com.sinaleterno.game.camera;

/**
 * Estado psicológico do jogador, em termos de lore.
 *
 * <p>Não é "sanidade": é <b>Sintonia</b> — o quanto a casa já sabe de você.
 * Quanto maior a Sintonia, mais o corpo do jogador trai (respiração curta,
 * passo desengonçado) e mais o sinal da câmera cai.</p>
 *
 * <p>Etapa 2: a Sintonia fica parada onde o jogador a colocar, mas todos os
 * sistemas já leem daqui. Na Etapa 3 ela passa a subir com respostas,
 * construções e tempo olhando para o que não deveria.</p>
 */
public final class TensionState {

    /** 0 = calmo (Sintonia nula), 1 = sinal rompido (o mundo sabe tudo). */
    private float sintonia = 0.28f;

    /** Tensão momentânea: sobe em corrida, escuridão, queda e impacto. */
    private float spike;

    /** Deriva por segundo da Sintonia (o áudio e o HUD escutam isso). */
    private float sintoniaDrift;

    /** Respiração afetiva: 0 = calma, 1 = ofegante. Segue fôlego e Sintonia. */
    private float breath;

    public float sintonia() {
        return sintonia;
    }

    public float sintoniaDrift() {
        return sintoniaDrift;
    }

    public void setSintoniaDrift(float drift) {
        sintoniaDrift = drift;
    }

    public void setSintonia(float value) {
        sintonia = clamp01(value);
    }

    public float spike() {
        return clamp01(spike);
    }

    /** Empurra a tensão para cima por um instante (impacto, susto planejado). */
    public void addSpike(float amount) {
        spike = clamp01(spike + amount);
    }

    public void tick(float delta, float staminaRatio, boolean running, boolean crouching) {
        // A tensão momentânea decai devagar: o corpo não esquece rápido.
        spike = clamp01(spike - delta * 0.42f);

        // Corrida e escuridão mantêm o pulso alto; agachar acalma.
        float target = spike;
        if (running) {
            target = Math.max(target, 0.55f);
        }
        if (crouching) {
            target *= 0.55f;
        }
        breath += (target - breath) * Math.min(1f, delta * 2.4f);

        // Sintonia muito alta nunca deixa o jogador respirar fundo de novo.
        float floor = sintonia * 0.35f;
        if (breath < floor) {
            breath += (floor - breath) * Math.min(1f, delta * 1.2f);
        }

        // Fôlego baixo aumenta a respiração visível, mesmo parado.
        float fatigue = 1f - clamp01(staminaRatio);
        breath = clamp01(breath + fatigue * 0.18f - 0.09f * delta);
    }

    /** Intensidade final do head-bobbing (0.6 parado .. ~2.4 ofegante). */
    public float bobIntensity() {
        return 0.6f + breath * 1.1f + sintonia * 0.7f;
    }

    public float breathAmount() {
        return breath;
    }

    private static float clamp01(float v) {
        return v < 0f ? 0f : (v > 1f ? 1f : v);
    }
}
