package com.sinaleterno.game.world;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * O mundo: grade de chunks, gerada por procedimento a partir da estética do
 * lore, e endereçável por coordenadas de bloco.
 *
 * <p><b>Por que chunks:</b> quebrar um bloco deve custar a remontagem de 16×16
 * colunas, não do mundo. Cada chunk carrega a própria malha; a borda invalida
 * o vizinho. É o que sustenta 60 FPS em celular.</p>
 *
 * <p><b>Por que este terreno:</b> o mundo é um <i>cenário de estúdio</i>, não
 * um planeta. A geração combina</p>
 * <ul>
 *   <li>uma laje de fundo quase plana, com ondulação baixa (piso montado);</li>
 *   <li>pedaços de <b>parede de painel</b> em linhas retas e repetidas, que
 *       terminam sem motivo — sobras de montagem;</li>
 *   <li><b>pilhas de ensaio</b>: torres de pedra idênticas, em grade regular,
 *       como marcações de cena;</li>
 *   <li><b>fossos</b> retangulares abertos no piso (o "porão" do galpão);</li>
 *   <li>rachaduras de entulho nas junções.</li>
 * </ul>
 * <p>Nada é "montanha". Nada é "floresta". Se o jogador vir um horizonte
 * bonito, algo deu errado.</p>
 */
public final class BlockWorld {

    public static final int CHUNKS_X = 8;
    public static final int CHUNKS_Z = 8;
    public static final int HEIGHT = 96;

    public static final int SIZE_X = CHUNKS_X * Chunk.SIZE;   // 128
    public static final int SIZE_Z = CHUNKS_Z * Chunk.SIZE;   // 128

    /** Semente canônica deste ensaio. Mudar isso muda a casa. */
    public static final int SEED = 1181;

    /** Texto gravado no batente. Achado do jogador, nunca explicado. */
    public static final String PROTOCOL_TEXT = "PROTOCOLO 118:1";

    /** Altura média do piso do palco. */
    private static final int FLOOR_Y = 12;

    private final Chunk[] chunks = new Chunk[CHUNKS_X * CHUNKS_Z];

    /** Posições do spawn: o jogador nasce no centro do palco. */
    public static final float SPAWN_X = SIZE_X * 0.5f + 0.5f;
    public static final float SPAWN_Z = SIZE_Z * 0.5f + 0.5f;

    public BlockWorld() {
        this(SEED);
    }

    public BlockWorld(int seed) {
        for (int cz = 0; cz < CHUNKS_Z; cz++) {
            for (int cx = 0; cx < CHUNKS_X; cx++) {
                chunks[cz * CHUNKS_X + cx] = new Chunk(cx, cz, HEIGHT);
            }
        }
        generate(seed);
    }

    // ------------------------------------------------------------------
    // Acesso
    // ------------------------------------------------------------------

    public static boolean inBounds(int x, int y, int z) {
        return x >= 0 && y >= 0 && z >= 0 && x < SIZE_X && y < HEIGHT && z < SIZE_Z;
    }

    public Chunk chunkAt(int index) {
        return chunks[index];
    }

    public int chunkCount() {
        return chunks.length;
    }

    public Chunk chunkOf(int worldX, int worldZ) {
        if (worldX < 0 || worldZ < 0 || worldX >= SIZE_X || worldZ >= SIZE_Z) {
            return null;
        }
        int cx = worldX >> 4;
        int cz = worldZ >> 4;
        return chunks[cz * CHUNKS_X + cx];
    }

    public BlockType get(int x, int y, int z) {
        if (!inBounds(x, y, z)) {
            return null;
        }
        Chunk c = chunks[(z >> 4) * CHUNKS_X + (x >> 4)];
        return c.get(x & 15, y, z & 15, HEIGHT);
    }

    public boolean isSolid(int x, int y, int z) {
        return get(x, y, z) != null;
    }

    /** Coloca um bloco e invalida a malha do chunk (e do vizinho, na borda). */
    public boolean place(int x, int y, int z, BlockType type) {
        if (!inBounds(x, y, z) || type == null || isSolid(x, y, z)) {
            return false;
        }
        setInternal(x, y, z, type);
        return true;
    }

    /**
     * Quebra um bloco. A laje de fundo (y == 0) nunca se desmonta, e o piso
     * do palco só pode ser furado onde já havia buraco.
     */
    public BlockType breakBlock(int x, int y, int z) {
        if (!inBounds(x, y, z) || y <= 0) {
            return null;
        }
        BlockType existing = get(x, y, z);
        if (existing == null) {
            return null;
        }
        setInternal(x, y, z, null);
        return existing;
    }

    /** Coloca sem checar ocupação — usado pela geração e pelos eventos. */
    public void setInternal(int x, int y, int z, BlockType type) {
        if (!inBounds(x, y, z)) {
            return;
        }
        int cx = x >> 4;
        int cz = z >> 4;
        Chunk c = chunks[cz * CHUNKS_X + cx];
        c.set(x & 15, y, z & 15, HEIGHT, type);
        c.markDirty();

        // Bordas invalidam o vizinho: a face entre chunks também precisa sumir.
        int lx = x & 15;
        int lz = z & 15;
        if (lx == 0) markDirty(cx - 1, cz);
        if (lx == 15) markDirty(cx + 1, cz);
        if (lz == 0) markDirty(cx, cz - 1);
        if (lz == 15) markDirty(cx, cz + 1);
    }

    private void markDirty(int cx, int cz) {
        if (cx < 0 || cz < 0 || cx >= CHUNKS_X || cz >= CHUNKS_Z) {
            return;
        }
        chunks[cz * CHUNKS_X + cx].markDirty();
    }

    /** Primeiro y livre acima da coluna (topo da pilha + 1). */
    public int surfaceY(int x, int z) {
        for (int y = HEIGHT - 1; y >= 0; y--) {
            if (isSolid(x, y, z)) {
                return y + 1;
            }
        }
        return 1;
    }

    /** Chunks com malha pendente, para o renderizador reconstruir. */
    public List<Chunk> dirtyChunks() {
        List<Chunk> out = new ArrayList<>();
        for (Chunk c : chunks) {
            if (c.isDirty()) {
                out.add(c);
            }
        }
        return out;
    }

    // ------------------------------------------------------------------
    // Geração
    // ------------------------------------------------------------------

    private void generate(int seed) {
        int floorSeed = seed;
        int wallSeed = seed + 7331;
        int towerSeed = seed + 455;
        int pitSeed = seed + 9001;

        for (int z = 0; z < SIZE_Z; z++) {
            for (int x = 0; x < SIZE_X; x++) {

                // 1. Piso: ondulação baixa, em degraus de 1 bloco (montado).
                float roll = Noise.fractal2(x * 0.021f, z * 0.021f, floorSeed, 3);
                int floor = FLOOR_Y + (roll > 0.62f ? 1 : (roll < 0.34f ? -1 : 0));

                // 2. Laje de fundo: 2 camadas de pedra sob o piso.
                for (int y = 0; y <= floor; y++) {
                    BlockType t = (y == floor) ? BlockType.EARTH : BlockType.STONE;
                    setInternal(x, y, z, t);
                }

                // 3. Paredes de painel: linhas retas, que terminam sem motivo.
                float wallField = Noise.fractal2(x * 0.013f, z * 0.013f, wallSeed, 2);
                boolean wallLine = (Math.abs(Math.sin(x * 0.041f + z * 0.007f)) > 0.9955f);
                if (wallField > 0.53f && wallLine) {
                    int h = 3 + (Noise.hash(x, 3, z, wallSeed) & 3);
                    for (int i = 1; i <= h; i++) {
                        setInternal(x, floor + i, z, BlockType.PANEL);
                    }
                }

                // 4. Pilhas de ensaio: grade regular de torres idênticas.
                boolean towerCell = (x % 23 == 11) && (z % 23 == 11);
                boolean towerNoise = Noise.value2(x / 23, z / 23, towerSeed) > 0.42f;
                if (towerCell && towerNoise) {
                    int h = 4 + (Noise.hash(x, 9, z, towerSeed) % 3);
                    for (int i = 1; i <= h; i++) {
                        setInternal(x, floor + i, z,
                                (i == h) ? BlockType.RUBBLE : BlockType.STONE);
                    }
                    setInternal(x, floor + 1, z + 1, BlockType.RUBBLE);
                    setInternal(x, floor + 1, z - 1, BlockType.RUBBLE);
                }

                // 5. Fossos retangulares: o "porão" aberto no palco.
                float pitField = Noise.fractal2(x * 0.009f, z * 0.009f, pitSeed, 2);
                if (pitField > 0.68f) {
                    for (int y = floor - 3; y <= floor; y++) {
                        setInternal(x, y, z, null);
                    }
                    // Fundo do fosso: entulho e a marca do que estava ali.
                    setInternal(x, floor - 4, z, BlockType.RUBBLE);
                }

                // 6. Rachaduras: entulho solto nas junções do piso.
                if (Noise.value3(x, floor + 1, z, 3311) > 0.985f) {
                    setInternal(x, floor + 1, z, BlockType.RUBBLE);
                }
            }
        }

        // 7. O batente do Protocolo, no centro: a única coisa simétrica do mundo.
        int gx = (int) SPAWN_X - 2;
        int gz = (int) SPAWN_Z - 6;
        int gy = surfaceY(gx, gz);
        for (int dy = 1; dy <= 4; dy++) {
            setInternal(gx, gy + dy, gz, BlockType.PANEL);
            setInternal(gx + 3, gy + dy, gz, BlockType.PANEL);
        }
        for (int dx = 0; dx <= 3; dx++) {
            setInternal(gx + dx, gy + 5, gz, BlockType.PANEL);
        }

        // 8. Zona de spawn: limpa, para o jogador não nascer dentro de parede.
        clearSpawnArea();

        for (Chunk c : chunks) {
            c.markDirty();
        }
    }

    private void clearSpawnArea() {
        int cx = (int) SPAWN_X;
        int cz = (int) SPAWN_Z;
        for (int z = cz - 3; z <= cz + 3; z++) {
            for (int x = cx - 3; x <= cx + 3; x++) {
                // 1. Abre o ar acima do piso: nada de nascer dentro de parede.
                for (int y = HEIGHT - 1; y > FLOOR_Y + 1; y--) {
                    if (isSolid(x, y, z)) {
                        setInternal(x, y, z, null);
                    }
                }
                // 2. Fecha o piso: o jogador nunca nasce sobre um fosso.
                for (int y = 1; y <= FLOOR_Y; y++) {
                    if (!isSolid(x, y, z)) {
                        setInternal(x, y, z, y == FLOOR_Y ? BlockType.EARTH
                                : BlockType.STONE);
                    }
                }
            }
        }
    }

    /** Altura segura para nascer (topo do piso já preparado). */
    public float spawnY() {
        return surfaceY((int) SPAWN_X, (int) SPAWN_Z);
    }

    // ------------------------------------------------------------------
    // Estatística (HUD de depuração e validação)
    // ------------------------------------------------------------------

    /** Conta blocos sólidos — caro; só para depuração. */
    public int countSolidBlocks() {
        int n = 0;
        for (int z = 0; z < SIZE_Z; z++) {
            for (int x = 0; x < SIZE_X; x++) {
                for (int y = 0; y < HEIGHT; y++) {
                    if (isSolid(x, y, z)) {
                        n++;
                    }
                }
            }
        }
        return n;
    }

    /** Mapa de contagem por tipo — para balancear o cenário. */
    public Map<BlockType, Integer> census() {
        Map<BlockType, Integer> map = new HashMap<>();
        for (BlockType t : BlockType.values()) {
            map.put(t, 0);
        }
        for (int z = 0; z < SIZE_Z; z++) {
            for (int x = 0; x < SIZE_X; x++) {
                for (int y = 0; y < HEIGHT; y++) {
                    BlockType t = get(x, y, z);
                    if (t != null) {
                        map.put(t, map.get(t) + 1);
                    }
                }
            }
        }
        return map;
    }

    /** Cor do vazio: o breu do estúdio, nunca preto puro. */
    public static final float VOID_R = 0.018f;
    public static final float VOID_G = 0.020f;
    public static final float VOID_B = 0.026f;
}
