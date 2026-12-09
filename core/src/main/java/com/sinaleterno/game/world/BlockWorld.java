package com.sinaleterno.game.world;

/**
 * Mundo mínimo de blocos da Etapa 2.
 *
 * <p>Um cenário de estúdio: laje plana, alguns painéis de fundo, pedras soltas
 * e uma parede com a inscrição do Protocolo 118:1 (ver {@link #PROTOCOL_TEXT}).
 * Nada de geração procedural ainda — o objetivo desta etapa é dar chão e
 * obstáculos reais para a câmera, o analógico e os botões provarem que
 * funcionam.</p>
 *
 * <p>O armazenamento é denso ({@code byte[]}), com o índice calculado assim:</p>
 * <pre>x + sizeX * (y + sizeY * z)</pre>
 * <p>Suficiente para a Etapa 2 e trivial de trocar por chunks na Etapa 3.</p>
 */
public final class BlockWorld {

    public static final int SIZE_X = 48;
    public static final int SIZE_Y = 16;
    public static final int SIZE_Z = 48;

    /** Texto gravado no batente. Achado do jogador, nunca explicado. */
    public static final String PROTOCOL_TEXT = "PROTOCOLO 118:1";

    private final byte[] cells = new byte[SIZE_X * SIZE_Y * SIZE_Z];

    public BlockWorld() {
        generateStudio();
    }

    public static boolean inBounds(int x, int y, int z) {
        return x >= 0 && y >= 0 && z >= 0 && x < SIZE_X && y < SIZE_Y && z < SIZE_Z;
    }

    private static int index(int x, int y, int z) {
        return x + SIZE_X * (y + SIZE_Y * z);
    }

    public BlockType get(int x, int y, int z) {
        if (!inBounds(x, y, z)) {
            return null;
        }
        return BlockType.byId(cells[index(x, y, z)]);
    }

    public boolean isSolid(int x, int y, int z) {
        return get(x, y, z) != null;
    }

    public void set(int x, int y, int z, BlockType type) {
        if (!inBounds(x, y, z)) {
            return;
        }
        cells[index(x, y, z)] = type == null ? 0 : type.id();
    }

    /** Coloca o bloco apenas se o alvo estiver vazio. Devolve true se colocou. */
    public boolean place(int x, int y, int z, BlockType type) {
        if (!inBounds(x, y, z) || type == null) {
            return false;
        }
        if (cells[index(x, y, z)] != 0) {
            return false;
        }
        cells[index(x, y, z)] = type.id();
        return true;
    }

    /**
     * Quebra o bloco. Não permite abrir buraco na laje (y == 0): o chão é o
     * palco, e o palco não se desmonta por vontade do jogador.
     */
    public BlockType breakBlock(int x, int y, int z) {
        if (!inBounds(x, y, z) || y == 0) {
            return null;
        }
        BlockType existing = get(x, y, z);
        if (existing == null) {
            return null;
        }
        cells[index(x, y, z)] = 0;
        return existing;
    }

    /** Altura livre (primeiro y vazio) numa coluna; usa o topo da pilha. */
    public int surfaceY(int x, int z) {
        for (int y = SIZE_Y - 1; y >= 0; y--) {
            if (isSolid(x, y, z)) {
                return y + 1;
            }
        }
        return 1;
    }

    // ------------------------------------------------------------------
    // Cenário
    // ------------------------------------------------------------------

    /**
     * O cenário do estúdio. Determinístico e escrito à mão: o mundo não sorteia
     * contra o jogador (pilar 3 do lore), nem no conteúdo nem na forma.
     */
    private void generateStudio() {
        // Laje: uma camada de terra, com pedra nas bordas.
        for (int x = 0; x < SIZE_X; x++) {
            for (int z = 0; z < SIZE_Z; z++) {
                boolean border = x < 2 || z < 2 || x >= SIZE_X - 2 || z >= SIZE_Z - 2;
                set(x, 0, z, border ? BlockType.STONE : BlockType.EARTH);
            }
        }

        // Parede de fundo: o "painel" que fecha o cenário no eixo -z.
        for (int x = 4; x < SIZE_X - 4; x++) {
            for (int y = 1; y <= 5; y++) {
                if ((x + y) % 7 == 0) {
                    continue; // falhas de painel: buracos por onde a luz vaza
                }
                set(x, y, 3, BlockType.PANEL);
            }
        }

        // Pilares de pedra soltos pelo palco: obstáculos para a colisão.
        set(12, 1, 20, BlockType.STONE);
        set(12, 2, 20, BlockType.STONE);
        set(13, 1, 20, BlockType.STONE);
        set(30, 1, 26, BlockType.RUBBLE);
        set(31, 1, 26, BlockType.RUBBLE);
        set(30, 1, 27, BlockType.RUBBLE);
        set(30, 2, 26, BlockType.RUBBLE);

        // A pilha de ensaio: três blocos empilhados a três passos do spawn.
        // É o primeiro alvo do jogador — e a primeira coisa que a casa aprende.
        set(24, 1, 27, BlockType.STONE);
        set(24, 2, 27, BlockType.STONE);
        set(24, 3, 27, BlockType.RUBBLE);
        set(23, 1, 27, BlockType.PANEL);

        // Uma bancada de ensaio: laje elevada onde o jogador pode subir.
        for (int x = 20; x <= 24; x++) {
            for (int z = 34; z <= 37; z++) {
                set(x, 1, z, BlockType.STONE);
            }
        }

        // O batente com o Protocolo: dois postes e um lintel.
        teleportGate(36, 1, 14);
    }

    private void teleportGate(int x, int y, int z) {
        for (int dy = 1; dy <= 3; dy++) {
            set(x, dy, z, BlockType.PANEL);
            set(x + 3, dy, z, BlockType.PANEL);
        }
        for (int dx = 0; dx <= 3; dx++) {
            set(x + dx, 4, z, BlockType.PANEL);
        }
    }

    /** Cor do céu/vazio: o breu do estúdio, nunca preto puro. */
    public static final float VOID_R = 0.02f;
    public static final float VOID_G = 0.022f;
    public static final float VOID_B = 0.026f;
}
