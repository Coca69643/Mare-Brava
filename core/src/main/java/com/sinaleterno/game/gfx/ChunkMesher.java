package com.sinaleterno.game.gfx;

import com.badlogic.gdx.graphics.Mesh;
import com.badlogic.gdx.graphics.VertexAttribute;
import com.badlogic.gdx.graphics.VertexAttributes.Usage;
import com.badlogic.gdx.utils.Disposable;
import com.sinaleterno.game.world.BlockType;
import com.sinaleterno.game.world.BlockWorld;

/**
 * Constrói a malha visível do mundo e a redesenha quando algo muda.
 *
 * <p>Estratégia da Etapa 2 (e deliberadamente simples): mescla por
 * <b>face exposta</b>. Faces entre dois blocos sólidos não entram na malha.
 * Para 48×16×48 isso é barato e já ensina o caminho para o chunking da
 * Etapa 3 — o mesmo laço, fatiado por região.</p>
 *
 * <p>Formato do vértice: posição (3 floats) + cor (RGBA empacotado).
 * Ordem dos atributos casa exatamente com o shader de
 * {@link com.sinaleterno.game.gfx.StudioEnvironment#blockShader()}.</p>
 */
public final class ChunkMesher implements Disposable {

    /** Capacidade inicial, em vértices, antes de crescer a malha. */
    private static final int INITIAL_VERTICES = 24_000;

    /** Tamanho do vértice em floats: posição (3) + cor empacotada (1). */
    private static final int STRIDE = 4;

    private final BlockWorld world;

    private Mesh mesh;
    private int vertexCount;
    private boolean dirty = true;

    /** Buffer de trabalho: STRIDE floats por vértice. */
    private float[] vertices = new float[INITIAL_VERTICES * STRIDE];

    public ChunkMesher(BlockWorld world) {
        this.world = world;
    }

    /** Marca o mundo como alterado; a remontagem acontece no próximo frame. */
    public void invalidate() {
        dirty = true;
    }

    public boolean isDirty() {
        return dirty;
    }

    /** Recalcula a malha se necessário. Chamar antes de desenhar. */
    public void ensureBuilt() {
        if (!dirty && mesh != null) {
            return;
        }
        rebuild();
        dirty = false;
    }

    public Mesh mesh() {
        return mesh;
    }

    public int vertexCount() {
        return vertexCount;
    }

    private void rebuild() {
        vertexCount = 0;
        emitWorld();

        if (vertexCount == 0) {
            return;
        }

        int floats = vertexCount * STRIDE;
        if (mesh == null || mesh.getMaxVertices() < vertexCount) {
            if (mesh != null) {
                mesh.dispose();
            }
            int capacity = Math.max(INITIAL_VERTICES, vertexCount + vertexCount / 2);
            // Atributo próprio (e não COLOR_ATTRIBUTE): se um dia a cor de
            // vértice global do SpriteBatch for ativada, este shader não muda.
            mesh = new Mesh(true, capacity, 0,
                    new VertexAttribute(Usage.Position, 3, ShaderProgram.POSITION_ATTRIBUTE),
                    new VertexAttribute(Usage.ColorPacked, 4, "a_color"));
        }

        mesh.setVertices(vertices, 0, floats);
    }

    private void emitWorld() {
        for (int z = 0; z < BlockWorld.SIZE_Z; z++) {
            for (int y = 0; y < BlockWorld.SIZE_Y; y++) {
                for (int x = 0; x < BlockWorld.SIZE_X; x++) {
                    BlockType type = world.get(x, y, z);
                    if (type == null) {
                        continue;
                    }
                    emitBlockFaces(x, y, z, type);
                }
            }
        }
    }

    private void emitBlockFaces(int x, int y, int z, BlockType t) {
        float x0 = x, x1 = x + 1f;
        float y0 = y, y1 = y + 1f;
        float z0 = z, z1 = z + 1f;

        float topR = t.topR(), topG = t.topG(), topB = t.topB();
        float sideR = t.sideR(), sideG = t.sideG(), sideB = t.sideB();

        // +Y (topo): a única face que recebe a lâmpada do estúdio
        if (!world.isSolid(x, y + 1, z)) {
            // dois triângulos: (x0,z0) (x0,z1) (x1,z1) e (x0,z0) (x1,z1) (x1,z0)
            addVertex(x0, y1, z0, topR, topG, topB);
            addVertex(x0, y1, z1, topR, topG, topB);
            addVertex(x1, y1, z1, topR, topG, topB);

            addVertex(x0, y1, z0, topR, topG, topB);
            addVertex(x1, y1, z1, topR, topG, topB);
            addVertex(x1, y1, z0, topR, topG, topB);
        }

        // -Y (base): quase breu
        if (!world.isSolid(x, y - 1, z)) {
            float r = sideR * BlockType.SHADE_FLOOR;
            float g = sideG * BlockType.SHADE_FLOOR;
            float b = sideB * BlockType.SHADE_FLOOR;
            addVertex(x0, y0, z1, r, g, b);
            addVertex(x0, y0, z0, r, g, b);
            addVertex(x1, y0, z0, r, g, b);

            addVertex(x0, y0, z1, r, g, b);
            addVertex(x1, y0, z0, r, g, b);
            addVertex(x1, y0, z1, r, g, b);
        }

        // +Z face frontal (não sombreada)
        if (!world.isSolid(x, y, z + 1)) {
            addVertex(x0, y0, z1, sideR, sideG, sideB);
            addVertex(x1, y0, z1, sideR, sideG, sideB);
            addVertex(x1, y1, z1, sideR, sideG, sideB);

            addVertex(x0, y0, z1, sideR, sideG, sideB);
            addVertex(x1, y1, z1, sideR, sideG, sideB);
            addVertex(x0, y1, z1, sideR, sideG, sideB);
        }

        // -Z face traseira
        if (!world.isSolid(x, y, z - 1)) {
            float r = sideR * BlockType.SHADE_Z;
            float g = sideG * BlockType.SHADE_Z;
            float b = sideB * BlockType.SHADE_Z;
            addVertex(x1, y0, z0, r, g, b);
            addVertex(x0, y0, z0, r, g, b);
            addVertex(x0, y1, z0, r, g, b);

            addVertex(x1, y0, z0, r, g, b);
            addVertex(x0, y1, z0, r, g, b);
            addVertex(x1, y1, z0, r, g, b);
        }

        // +X face direita
        if (!world.isSolid(x + 1, y, z)) {
            float r = sideR * BlockType.SHADE_X;
            float g = sideG * BlockType.SHADE_X;
            float b = sideB * BlockType.SHADE_X;
            addVertex(x1, y0, z1, r, g, b);
            addVertex(x1, y0, z0, r, g, b);
            addVertex(x1, y1, z0, r, g, b);

            addVertex(x1, y0, z1, r, g, b);
            addVertex(x1, y1, z0, r, g, b);
            addVertex(x1, y1, z1, r, g, b);
        }

        // -X face esquerda
        if (!world.isSolid(x - 1, y, z)) {
            float r = sideR * BlockType.SHADE_X;
            float g = sideG * BlockType.SHADE_X;
            float b = sideB * BlockType.SHADE_X;
            addVertex(x0, y0, z0, r, g, b);
            addVertex(x0, y0, z1, r, g, b);
            addVertex(x0, y1, z1, r, g, b);

            addVertex(x0, y0, z0, r, g, b);
            addVertex(x0, y1, z1, r, g, b);
            addVertex(x0, y1, z0, r, g, b);
        }
    }

    /** Cor RGBA empacotada igual ao ShaderProgram.COLOR_ATTRIBUTE (ABGR8888). */
    private static int pack(float r, float g, float b) {
        int ri = (int) (Math.min(1f, Math.max(0f, r)) * 255f);
        int gi = (int) (Math.min(1f, Math.max(0f, g)) * 255f);
        int bi = (int) (Math.min(1f, Math.max(0f, b)) * 255f);
        return (255 << 24) | (bi << 16) | (gi << 8) | ri;
    }

    private void addVertex(float x, float y, float z, float r, float g, float b) {
        if (vertexCount * STRIDE + STRIDE > vertices.length) {
            grow();
        }
        int i = vertexCount * STRIDE;
        vertices[i] = x;
        vertices[i + 1] = y;
        vertices[i + 2] = z;
        vertices[i + 3] = pack(r, g, b);
        vertexCount++;
    }

    private void grow() {
        float[] bigger = new float[vertices.length * 2];
        System.arraycopy(vertices, 0, bigger, 0, vertices.length);
        vertices = bigger;
    }

    @Override
    public void dispose() {
        if (mesh != null) {
            mesh.dispose();
            mesh = null;
        }
    }

    /** Quantas faces visíveis a malha atual tem (útil no HUD de depuração). */
    public int faceCount() {
        return vertexCount / 6;
    }
}
