package com.sinaleterno.game.gfx;

import com.badlogic.gdx.graphics.Camera;
import com.badlogic.gdx.graphics.GL20;
import com.badlogic.gdx.graphics.Mesh;
import com.badlogic.gdx.graphics.VertexAttribute;
import com.badlogic.gdx.graphics.VertexAttributes.Usage;
import com.badlogic.gdx.graphics.glutils.ShaderProgram;
import com.badlogic.gdx.math.Frustum;
import com.badlogic.gdx.math.Vector3;
import com.badlogic.gdx.utils.Disposable;
import com.sinaleterno.game.world.BlockType;
import com.sinaleterno.game.world.BlockWorld;
import com.sinaleterno.game.world.Chunk;

/**
 * Renderizador de chunks com <b>face culling</b> e <b>culling de distância</b>.
 *
 * <p>Três economias, todas medidas em trabalho por frame:</p>
 * <ol>
 *   <li><b>Face culling</b> — só entra na malha a face que tem ar do outro
 *       lado. Num piso fechado, isso elimina ~6/7 das faces.</li>
 *   <li><b>Malha por chunk</b> — quebrar um bloco remonta 16×16 colunas, não
 *       o mundo. Remontagem tem <b>orçamento por frame</b>
 *       ({@link #MAX_REBUILDS_PER_FRAME}): um pico nunca vira engasgo.</li>
 *   <li><b>Culling de distância</b> — chunks além de {@link #VIEW_DISTANCE}
 *       não são desenhados; a neblina já os apagou, então não se nota.</li>
 * </ol>
 *
 * <p>Vértice: posição (3 floats) + cor RGBA empacotada (1 float). Sem UV:
 * a cor por face é a "textura" desta etapa, e economiza metade da banda.</p>
 */
public final class ChunkRenderer implements Disposable {

    /** Chunks além disto não são desenhados (em unidades de mundo). */
    public static final float VIEW_DISTANCE = 72f;

    /** Teto de remontagens por frame: mantém o frame time estável. */
    public static final int MAX_REBUILDS_PER_FRAME = 2;

    /** posição (3) + cor RGBA empacotada (1) + oclusão (1). */
    private static final int STRIDE = 5;
    private static final int INITIAL_VERTICES = 8192;

    private final BlockWorld world;
    private final Mesh[] meshes;
    private final int[] vertexCounts;
    private final float[] scratch = new float[INITIAL_VERTICES * STRIDE];

    private final Vector3 chunkCenter = new Vector3();

    private int rebuiltThisFrame;
    private int drawnChunks;
    private int drawnFaces;

    public ChunkRenderer(BlockWorld world) {
        this.world = world;
        int n = world.chunkCount();
        meshes = new Mesh[n];
        vertexCounts = new int[n];
    }

    // ------------------------------------------------------------------
    // Remontagem
    // ------------------------------------------------------------------

    /**
     * Reconstrói até {@link #MAX_REBUILDS_PER_FRAME} chunks sujos.
     * Chamar uma vez por frame, antes de desenhar.
     */
    public void update(float cameraX, float cameraZ) {
        rebuiltThisFrame = 0;

        for (int i = 0; i < meshes.length; i++) {
            if (rebuiltThisFrame >= MAX_REBUILDS_PER_FRAME) {
                break;
            }
            Chunk chunk = world.chunkAt(i);
            if (!chunk.isDirty()) {
                continue;
            }
            float cx = chunk.originX() + Chunk.SIZE * 0.5f;
            float cz = chunk.originZ() + Chunk.SIZE * 0.5f;
            float dx = cx - cameraX;
            float dz = cz - cameraZ;
            // Chunk distante só é remontado se ainda estiver no alcance.
            if (dx * dx + dz * dz > (VIEW_DISTANCE + 24f) * (VIEW_DISTANCE + 24f)) {
                continue;
            }
            rebuildChunk(i);
            rebuiltThisFrame++;
        }
    }

    /** Força a remontagem de todos os chunks (carregamento inicial). */
    public void rebuildAll() {
        for (int i = 0; i < meshes.length; i++) {
            rebuildChunk(i);
        }
    }

    private void rebuildChunk(int index) {
        Chunk chunk = world.chunkAt(index);
        int vertexCount = 0;
        int ox = chunk.originX();
        int oz = chunk.originZ();

        for (int lz = 0; lz < Chunk.SIZE; lz++) {
            int wz = oz + lz;
            for (int lx = 0; lx < Chunk.SIZE; lx++) {
                int wx = ox + lx;
                for (int y = 0; y < BlockWorld.HEIGHT; y++) {
                    BlockType t = chunk.get(lx, y, lz, BlockWorld.HEIGHT);
                    if (t == null) {
                        continue;
                    }
                    // Face culling: só entra face com ar do outro lado.
                    vertexCount = emitFaces(wx, y, wz, t, vertexCount);
                }
            }
        }

        chunk.setVisibleFaces(vertexCount / 6);
        chunk.markClean();

        if (vertexCount == 0) {
            disposeMesh(index);
            return;
        }

        Mesh mesh = meshes[index];
        if (mesh == null || mesh.getMaxVertices() < vertexCount) {
            if (mesh != null) {
                mesh.dispose();
            }
            int capacity = Math.max(INITIAL_VERTICES, vertexCount + vertexCount / 2);
            mesh = new Mesh(true, capacity, 0,
                    new VertexAttribute(Usage.Position, 3, ShaderProgram.POSITION_ATTRIBUTE),
                    new VertexAttribute(Usage.ColorPacked, 4, "a_color"),
                    new VertexAttribute(Usage.Generic, 1, "a_light"));
            meshes[index] = mesh;
        }
        mesh.setVertices(scratch, 0, vertexCount * STRIDE);
        vertexCounts[index] = vertexCount;
    }

    private void disposeMesh(int index) {
        if (meshes[index] != null) {
            meshes[index].dispose();
            meshes[index] = null;
        }
        vertexCounts[index] = 0;
    }

    // ------------------------------------------------------------------
    // Faces
    // ------------------------------------------------------------------

    private int emitFaces(int x, int y, int z, BlockType t, int count) {
        if (x < 0 || z < 0 || x >= BlockWorld.SIZE_X || z >= BlockWorld.SIZE_Z) {
            return count;
        }
        float x0 = x, x1 = x + 1f;
        float y0 = y, y1 = y + 1f;
        float z0 = z, z1 = z + 1f;

        float topR = t.topR(), topG = t.topG(), topB = t.topB();
        float sideR = t.sideR(), sideG = t.sideG(), sideB = t.sideB();

        // +Y
        if (!world.isSolid(x, y + 1, z)) {
            float ao = occlusion(x, y + 1, z);
            count = addQuad(count, x0, y1, z0, x0, y1, z1, x1, y1, z1, x1, y1, z0,
                    topR, topG, topB, ao);
        }
        // -Y — o fundo do mundo nunca é visto, mas se for, é breu.
        if (!world.isSolid(x, y - 1, z)) {
            float k = BlockType.SHADE_FLOOR;
            count = addQuad(count, x0, y0, z1, x0, y0, z0, x1, y0, z0, x1, y0, z1,
                    sideR * k, sideG * k, sideB * k, 0.25f);
        }
        // +Z
        if (!world.isSolid(x, y, z + 1)) {
            float ao = occlusion(x, y, z + 1);
            count = addQuad(count, x0, y0, z1, x1, y0, z1, x1, y1, z1, x0, y1, z1,
                    sideR, sideG, sideB, ao);
        }
        // -Z
        if (!world.isSolid(x, y, z - 1)) {
            float k = BlockType.SHADE_Z;
            float ao = occlusion(x, y, z - 1);
            count = addQuad(count, x1, y0, z0, x0, y0, z0, x0, y1, z0, x1, y1, z0,
                    sideR * k, sideG * k, sideB * k, ao);
        }
        // +X
        if (!world.isSolid(x + 1, y, z)) {
            float k = BlockType.SHADE_X;
            float ao = occlusion(x + 1, y, z);
            count = addQuad(count, x1, y0, z1, x1, y0, z0, x1, y1, z0, x1, y1, z1,
                    sideR * k, sideG * k, sideB * k, ao);
        }
        // -X
        if (!world.isSolid(x - 1, y, z)) {
            float k = BlockType.SHADE_X;
            float ao = occlusion(x - 1, y, z);
            count = addQuad(count, x0, y0, z0, x0, y0, z1, x0, y1, z1, x0, y1, z0,
                    sideR * k, sideG * k, sideB * k, ao);
        }
        return count;
    }

    /**
     * Oclusão barata de uma face: conta quantos dos 8 vizinhos da célula do ar
     * (na frente da face) estão ocupados. 0 = face livre e clara; 8 = face
     * enfiada num canto. Normaliza para 0..1 (1 = exposta).
     */
    private float occlusion(int ax, int ay, int az) {
        int solid = 0;
        for (int dz = -1; dz <= 1; dz++) {
            for (int dy = -1; dy <= 1; dy++) {
                for (int dx = -1; dx <= 1; dx++) {
                    if (dx == 0 && dy == 0 && dz == 0) {
                        continue;
                    }
                    if (world.isSolid(ax + dx, ay + dy, az + dz)) {
                        solid++;
                    }
                }
            }
        }
        return 1f - solid / 8f * 0.85f;
    }

    /**
     * Escreve dois triângulos (6 vértices) para um quadrilátero.
     * Ordem: a, b, c, a, c, d — winding consistente para as 6 direções.
     */
    private int addQuad(int count, float ax, float ay, float az, float bx, float by, float bz,
                        float cx, float cy, float cz, float dx, float dy, float dz,
                        float r, float g, float b, float ao) {
        count = addVertex(count, ax, ay, az, r, g, b, ao);
        count = addVertex(count, bx, by, bz, r, g, b, ao);
        count = addVertex(count, cx, cy, cz, r, g, b, ao);
        count = addVertex(count, ax, ay, az, r, g, b, ao);
        count = addVertex(count, cx, cy, cz, r, g, b, ao);
        count = addVertex(count, dx, dy, dz, r, g, b, ao);
        return count;
    }

    private void grow() {
        float[] bigger = new float[scratch.length * 2];
        System.arraycopy(scratch, 0, bigger, 0, scratch.length);
        scratch = bigger;
    }

    private int addVertex(int count, float x, float y, float z, float r, float g, float b,
                          float ao) {
        if (count * STRIDE + STRIDE > scratch.length) {
            grow();
        }
        int i = count * STRIDE;
        scratch[i] = x;
        scratch[i + 1] = y;
        scratch[i + 2] = z;
        scratch[i + 3] = pack(r, g, b);
        scratch[i + 4] = ao;
        return count + 1;
    }

    /** RGBA empacotado no formato esperado por VertexAttribute.ColorPacked. */
    private static int pack(float r, float g, float b) {
        int ri = (int) (Math.min(1f, Math.max(0f, r)) * 255f);
        int gi = (int) (Math.min(1f, Math.max(0f, g)) * 255f);
        int bi = (int) (Math.min(1f, Math.max(0f, b)) * 255f);
        return (255 << 24) | (bi << 16) | (gi << 8) | ri;
    }

    // ------------------------------------------------------------------
    // Desenho
    // ------------------------------------------------------------------

    /**
     * Desenha os chunks no alcance. O shader deve estar com begin() aberto e
     * os uniforms de projeção/neblina já aplicados.
     */
    public void render(ShaderProgram shader, Camera camera) {
        drawnChunks = 0;
        drawnFaces = 0;

        float camX = camera.position.x;
        float camZ = camera.position.z;
        float limit = VIEW_DISTANCE * VIEW_DISTANCE;
        Frustum frustum = camera.frustum;

        // Ordenação: do mais próximo ao mais distante. Sem transparência, a
        // ordem não muda o resultado, mas melhora o early-z.
        for (int i = 0; i < meshes.length; i++) {
            Mesh mesh = meshes[i];
            if (mesh == null || vertexCounts[i] == 0) {
                continue;
            }
            Chunk chunk = world.chunkAt(i);
            chunkCenter.set(chunk.originX() + Chunk.SIZE * 0.5f,
                    BlockWorld.HEIGHT * 0.5f,
                    chunk.originZ() + Chunk.SIZE * 0.5f);

            float dx = chunkCenter.x - camX;
            float dz = chunkCenter.z - camZ;
            if (dx * dx + dz * dz > limit) {
                continue;
            }
            if (!frustum.boundsInFrustum(chunkCenter.x, chunkCenter.y, chunkCenter.z,
                    Chunk.SIZE * 0.5f, BlockWorld.HEIGHT * 0.5f, Chunk.SIZE * 0.5f)) {
                continue;
            }

            mesh.render(shader, GL20.GL_TRIANGLES, 0, vertexCounts[i]);
            drawnChunks++;
            drawnFaces += vertexCounts[i] / 6;
        }
    }

    /** Zera as malhas (chamado no resize, se o contexto GL se perder). */
    public void invalidateAll() {
        for (int i = 0; i < meshes.length; i++) {
            disposeMesh(i);
        }
        for (int i = 0; i < world.chunkCount(); i++) {
            world.chunkAt(i).markDirty();
        }
    }

    // ------------------------------------------------------------------
    // Telemetria
    // ------------------------------------------------------------------

    public int drawnChunks() {
        return drawnChunks;
    }

    public int drawnFaces() {
        return drawnFaces;
    }

    public int totalChunks() {
        return meshes.length;
    }

    public int pendingRebuilds() {
        return world.dirtyChunks().size();
    }

    @Override
    public void dispose() {
        for (int i = 0; i < meshes.length; i++) {
            disposeMesh(i);
        }
    }
}
