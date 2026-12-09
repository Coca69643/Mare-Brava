package com.sinaleterno.game.world;

/**
 * Um pedaço quadrado do mundo: 16×16 colunas, altura total do mundo.
 *
 * <p>O chunk é a unidade de <b>renderização e de reconstrução</b>: quebrar um
 * bloco invalida apenas o chunk dele e, se o bloco estava na borda, o vizinho.
 * Sem isso, cada bloco quebrado remontaria o mundo inteiro.</p>
 *
 * <p>A escolha de 16 vem de custo de memória e de granularidade de remontagem:
 * 16×16×96 = 24.576 bytes por chunk, ~176 KB por coluna de 6 chunks.</p>
 */
public final class Chunk {

    public static final int SIZE = 16;

    private final int chunkX;
    private final int chunkZ;
    private final byte[] cells;

    /** Falso enquanto a malha nunca foi construída (ou foi invalidada). */
    private boolean meshDirty = true;

    /** Contagem de faces visíveis da última remontagem (telemetria). */
    private int visibleFaces;

    public Chunk(int chunkX, int chunkZ, int height) {
        this.chunkX = chunkX;
        this.chunkZ = chunkZ;
        this.cells = new byte[SIZE * height * SIZE];
    }

    public int chunkX() {
        return chunkX;
    }

    public int chunkZ() {
        return chunkZ;
    }

    public int originX() {
        return chunkX * SIZE;
    }

    public int originZ() {
        return chunkZ * SIZE;
    }

    public static int index(int lx, int y, int lz, int height) {
        return lx + SIZE * (y + height * lz);
    }

    /** Tipo local (coordenadas locais 0..15). */
    public BlockType get(int lx, int y, int lz, int height) {
        return BlockType.byId(cells[index(lx, y, lz, height)]);
    }

    public void set(int lx, int y, int lz, int height, BlockType type) {
        cells[index(lx, y, lz, height)] = type == null ? 0 : type.id();
    }

    public boolean isSolid(int lx, int y, int lz, int height) {
        return cells[index(lx, y, lz, height)] != 0;
    }

    public void markDirty() {
        meshDirty = true;
    }

    public void markClean() {
        meshDirty = false;
    }

    public boolean isDirty() {
        return meshDirty;
    }

    public void setVisibleFaces(int faces) {
        visibleFaces = faces;
    }

    public int visibleFaces() {
        return visibleFaces;
    }
}
