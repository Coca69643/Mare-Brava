package com.sinaleterno.game.world;

/**
 * Tipos de bloco e suas cores de face.
 *
 * <p>Sem textura na Etapa 2: a cor de cada face carrega a leitura do bloco.
 * Topo sempre mais claro que as laterais, base sempre mais escura — é o que
 * faz o mundo "ler" como blocos mesmo sem atlas.</p>
 *
 * <p>O lore aparece já aqui: cada tipo é uma <b>matéria lembrada</b>. O nome
 * exibido no HUD não é "pedra", é de onde a lembrança veio.</p>
 */
public enum BlockType {

    /** Terra batida do cenário. A matéria mais barata: o palco é feito disso. */
    EARTH(1, "terra do palco", color(0.36f, 0.30f, 0.23f)),

    /** Pedra de estúdio — gesso pintado por dentro, frio por fora. */
    STONE(2, "pedra de gesso", color(0.42f, 0.42f, 0.40f)),

    /** Painel de fundo, o mesmo repetido em todas as paredes do mundo. */
    PANEL(3, "painel de fundo", color(0.28f, 0.33f, 0.34f)),

    /** Bloco quebrado: sobra de cena, aresta viva, quina faltando. */
    RUBBLE(4, "sobra de cena", color(0.30f, 0.28f, 0.26f)),

    /** Matéria do jogador: o único tipo que ele coloca. Quente de propósito. */
    EMBER(5, "matéria do jogador", color(0.62f, 0.48f, 0.28f));

    private final byte id;
    private final String displayName;
    private final float topR, topG, topB;
    private final float sideR, sideG, sideB;

    BlockType(int id, String displayName, float[] side) {
        this.id = (byte) id;
        this.displayName = displayName;
        this.sideR = side[0];
        this.sideG = side[1];
        this.sideB = side[2];
    }

    private static float[] color(float r, float g, float b) {
        return new float[] {r, g, b};
    }

    public byte id() {
        return id;
    }

    public String displayName() {
        return displayName;
    }

    /** Topo iluminado: 1.45x a cor lateral, com o azul do estúdio entrando. */
    public float topR() {
        return Math.min(1f, sideR * 1.45f + 0.06f);
    }

    public float topG() {
        return Math.min(1f, sideG * 1.45f + 0.07f);
    }

    public float topB() {
        return Math.min(1f, sideB * 1.45f + 0.09f);
    }

    public float sideR() {
        return sideR;
    }

    public float sideG() {
        return sideG;
    }

    public float sideB() {
        return sideB;
    }

    /** Fator de escurecimento das faces sombreadas (z+, x-). */
    public static final float SHADE_X = 0.72f;
    public static final float SHADE_Z = 0.86f;
    public static final float SHADE_FLOOR = 0.58f;

    private static final BlockType[] BY_ID = new BlockType[16];

    static {
        for (BlockType t : values()) {
            BY_ID[t.id] = t;
        }
    }

    public static BlockType byId(byte id) {
        if (id <= 0 || id >= BY_ID.length) {
            return null;
        }
        return BY_ID[id];
    }
}
