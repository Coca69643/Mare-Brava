package com.sinaleterno.game.screens;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.Input;
import com.badlogic.gdx.InputAdapter;
import com.badlogic.gdx.InputMultiplexer;
import com.badlogic.gdx.ScreenAdapter;
import com.badlogic.gdx.graphics.GL20;
import com.badlogic.gdx.graphics.OrthographicCamera;
import com.badlogic.gdx.graphics.Pixmap;
import com.badlogic.gdx.graphics.g2d.SpriteBatch;
import com.badlogic.gdx.graphics.g2d.TextureRegion;
import com.badlogic.gdx.graphics.glutils.FrameBuffer;
import com.badlogic.gdx.graphics.glutils.ShaderProgram;
import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.math.Matrix4;
import com.badlogic.gdx.utils.ScreenUtils;
import com.sinaleterno.game.GameConfig;
import com.sinaleterno.game.camera.FirstPersonCamera;
import com.sinaleterno.game.camera.TensionState;
import com.sinaleterno.game.gfx.ChunkMesher;
import com.sinaleterno.game.gfx.StudioEnvironment;
import com.sinaleterno.game.input.TouchControls;
import com.sinaleterno.game.player.Player;
import com.sinaleterno.game.ui.Hud;
import com.sinaleterno.game.world.BlockType;
import com.sinaleterno.game.world.BlockWorld;

/**
 * A tela principal de jogo — Etapa 2.
 *
 * <p>Pipeline de um frame:</p>
 * <ol>
 *   <li>entrada (toque + teclado de depuração);</li>
 *   <li>corpo do jogador ({@link Player}) e câmera ({@link FirstPersonCamera});</li>
 *   <li>cena 3D desenhada numa FBO, com neblina de estúdio;</li>
 *   <li>camada de sinal (grão, vinheta, rasgo) aplicada da FBO para a tela;</li>
 *   <li>HUD em unidades lógicas, sempre nítido.</li>
 * </ol>
 *
 * <p>Tudo que é regra vive aqui e nas classes de {@code core}. Nada conhece
 * Android.</p>
 */
public final class GameScreen extends ScreenAdapter implements TouchControls.Listener {

    private static final int REACH_BLOCKS = GameConfig.REACH_BLOCKS;
    private static final int BUILD_LIMIT_Y = BlockWorld.SIZE_Y - 1;

    private final StudioEnvironment environment;
    private final BlockWorld world;
    private final ChunkMesher mesher;
    private final TensionState tension;
    private final FirstPersonCamera rig;
    private final Player player;
    private final TouchControls controls;
    private final Hud hud;

    /** Câmera da UI: altura fixa de 720 unidades, largura conforme a tela. */
    private final OrthographicCamera uiCamera = new OrthographicCamera();

    // --- Pós-processo ---
    private FrameBuffer sceneBuffer;
    private SpriteBatch screenBatch;
    private TextureRegion sceneRegion;
    private final Matrix4 screenMatrix = new Matrix4();

    // --- Estado ---
    private float clock;
    private boolean paused;
    private int[] target = new int[3];
    private boolean hasTarget;
    private BlockType targetType;

    // --- Entrada de teclado (depuração em desktop; no celular é inerte) ---
    private float keyboardX;
    private float keyboardZ;

    private final InputAdapter keyboard = new InputAdapter() {
        @Override
        public boolean keyDown(int keycode) {
            switch (keycode) {
                case Input.Keys.SPACE:
                    player.jump();
                    return true;
                case Input.Keys.E:
                    onBreakOrInteract();
                    return true;
                case Input.Keys.Q:
                    onPlaceBlock();
                    return true;
                case Input.Keys.F:
                    onToggleLamp();
                    return true;
                case Input.Keys.ESCAPE:
                case Input.Keys.BACK:
                    togglePause();
                    return true;
                default:
                    return false;
            }
        }
    };

    public GameScreen() {
        environment = new StudioEnvironment();
        world = new BlockWorld();
        mesher = new ChunkMesher(world);
        tension = new TensionState();
        rig = new FirstPersonCamera();
        player = new Player(rig, tension);
        controls = new TouchControls(this);
        hud = new Hud();

        // Spawn: no meio do palco, de frente para a pilha de ensaio.
        rig.setPosition(24.5f, 1f, 30.5f);

        InputMultiplexer multiplexer = new InputMultiplexer();
        multiplexer.addProcessor(controls);
        multiplexer.addProcessor(keyboard);
        Gdx.input.setInputProcessor(multiplexer);

        // Segurar BACK não fecha o jogo por acidente: pausa primeiro.
        Gdx.input.setCatchKey(Input.Keys.BACK, true);

        hud.caption("Protocolo " + GameConfig.PROTOCOL + " · ensaio em curso", 6f);
    }

    // ------------------------------------------------------------------
    // Ciclo de vida
    // ------------------------------------------------------------------

    @Override
    public void show() {
        // Ao voltar de pause, os controles não podem continuar "presos".
        controls.releaseAll();
        Gdx.input.setInputProcessor(new InputMultiplexer(controls, keyboard));
    }

    @Override
    public void resize(int width, int height) {
        uiCamera.viewportWidth = TouchControls.UI_HEIGHT * ((float) width
                / (float) Math.max(1, height));
        uiCamera.viewportHeight = TouchControls.UI_HEIGHT;
        uiCamera.position.set(uiCamera.viewportWidth * 0.5f, uiCamera.viewportHeight * 0.5f, 0f);
        uiCamera.update();

        controls.layout(width, height);
        rig.resize(width, height);
        rebuildSceneBuffer(width, height);
    }

    private void rebuildSceneBuffer(int width, int height) {
        if (sceneBuffer != null) {
            sceneBuffer.dispose();
        }
        // Metade da resolução nativa: o grão esconde a perda e o aparelho
        // agradece. É também uma escolha estética (o mundo não é HD).
        int w = Math.max(2, width / 2);
        int h = Math.max(2, height / 2);
        sceneBuffer = new FrameBuffer(Pixmap.Format.RGBA8888, w, h, true);

        // FBO é invertida no eixo Y (origem embaixo). Trocar a textura não
        // preserva o flip, então a região é reconstruída a cada resize —
        // é barato e evita "céu embaixo" depois de girar o aparelho.
        sceneRegion = new TextureRegion(sceneBuffer.getColorBufferTexture());
        sceneRegion.flip(false, true);

        if (screenBatch == null) {
            screenBatch = new SpriteBatch();
            screenMatrix.setToOrtho2D(0f, 0f, 1f, 1f);
        }
    }

    @Override
    public void render(float delta) {
        // Limite de delta: um frame perdido não atravessa parede.
        float dt = Math.min(delta, 1f / 20f);
        clock += dt;

        updateInput(dt);
        if (!paused) {
            updateWorld(dt);
        }
        hud.tick(dt);

        drawScene();
        drawSignalLayer();
        drawHud();
    }

    private void updateInput(float dt) {
        controls.update(dt);

        keyboardX = 0f;
        keyboardZ = 0f;
        if (Gdx.input.isKeyPressed(Input.Keys.A) || Gdx.input.isKeyPressed(Input.Keys.LEFT)) {
            keyboardX -= 1f;
        }
        if (Gdx.input.isKeyPressed(Input.Keys.D) || Gdx.input.isKeyPressed(Input.Keys.RIGHT)) {
            keyboardX += 1f;
        }
        if (Gdx.input.isKeyPressed(Input.Keys.W) || Gdx.input.isKeyPressed(Input.Keys.UP)) {
            keyboardZ += 1f;
        }
        if (Gdx.input.isKeyPressed(Input.Keys.S) || Gdx.input.isKeyPressed(Input.Keys.DOWN)) {
            keyboardZ -= 1f;
        }
        if (Gdx.input.isKeyJustPressed(Input.Keys.SHIFT_LEFT)
                || Gdx.input.isKeyJustPressed(Input.Keys.SHIFT_RIGHT)) {
            controls.setRunLatch(!controls.runLatched());
        }
        if (Gdx.input.isKeyJustPressed(Input.Keys.C)
                || Gdx.input.isKeyJustPressed(Input.Keys.CONTROL_LEFT)) {
            player.setCrouching(!player.crouching());
            hud.caption(player.crouching() ? "corpo baixo" : "corpo de pé", 1.2f);
        }
        // Olhar com as setas, para testar sem toque (desktop).
        float lookSpeed = 90f * dt;
        if (Gdx.input.isKeyPressed(Input.Keys.COMMA)) {
            rig.turn(lookSpeed, 0f);
        }
        if (Gdx.input.isKeyPressed(Input.Keys.PERIOD)) {
            rig.turn(-lookSpeed, 0f);
        }
    }

    private void updateWorld(float dt) {
        float inX = MathUtils.clamp(controls.inputX() + keyboardX, -1f, 1f);
        float inZ = MathUtils.clamp(controls.inputZ() + keyboardZ, -1f, 1f);
        boolean run = controls.runHeld();

        player.update(dt, inX, inZ, run, world, clock);

        // Agachar: o botão pede, o corpo decide (teto baixo manda mais).
        player.setCrouching(controls.crouching());

        // Alvo do olhar: alimenta a mira e o nome da matéria.
        hasTarget = player.pickTarget(REACH_BLOCKS, target);
        if (hasTarget) {
            targetType = world.get(target[0], target[1], target[2]);
        } else {
            targetType = null;
        }

        // A Sintonia sobe de leve quando o jogador fica parado no escuro:
        // o mundo aproveita o silêncio. (Gancho para a Etapa 3.)
        if (!player.lampOn() && player.speed01() < 0.05f) {
            tension.setSintonia(tension.sintonia() + dt * 0.004f);
        }

        // HUD esmaece quando a Sintonia passa de 0.8: o mundo toma a tela.
        float targetFade = tension.sintonia() > 0.8f ? 0.55f : 1f;
        hud.setHudFade(hud.hudFade() + (targetFade - hud.hudFade()) * Math.min(1f, dt * 1.5f));
    }

    // ------------------------------------------------------------------
    // Desenho
    // ------------------------------------------------------------------

    private void drawScene() {
        ShaderProgram blockShader = environment.blockShader();
        mesher.ensureBuilt();

        sceneBuffer.begin();
        Gdx.gl.glEnable(GL20.GL_DEPTH_TEST);
        Gdx.gl.glDepthFunc(GL20.GL_LEQUAL);
        Gdx.gl.glClearColor(BlockWorld.VOID_R, BlockWorld.VOID_G, BlockWorld.VOID_B, 1f);
        Gdx.gl.glClear(GL20.GL_COLOR_BUFFER_BIT | GL20.GL_DEPTH_BUFFER_BIT);

        if (mesher.mesh() != null) {
            blockShader.begin();
            blockShader.setUniformMatrix(StudioEnvironment.U_PROJ_TRANS,
                    rig.camera().combined);
            blockShader.setUniformf(StudioEnvironment.U_CAM_POS,
                    rig.camera().position.x, rig.camera().position.y, rig.camera().position.z);
            float[] fog = environment.setFogColor(
                    BlockWorld.VOID_R + 0.02f, BlockWorld.VOID_G + 0.025f,
                    BlockWorld.VOID_B + 0.03f);
            blockShader.setUniformf(StudioEnvironment.U_FOG_COLOR, fog[0], fog[1], fog[2]);
            blockShader.setUniformf(StudioEnvironment.U_FOG_START, 9f);
            blockShader.setUniformf(StudioEnvironment.U_FOG_END, 52f);
            blockShader.setUniformf(StudioEnvironment.U_LIGHT_WARMTH, player.lampHeat());
            mesher.mesh().render(blockShader, GL20.GL_TRIANGLES, 0, mesher.vertexCount());
            blockShader.end();
        }

        sceneBuffer.end();
        Gdx.gl.glDisable(GL20.GL_DEPTH_TEST);
    }

    private void drawSignalLayer() {
        Gdx.gl.glViewport(0, 0, Gdx.graphics.getWidth(), Gdx.graphics.getHeight());
        ScreenUtils.clear(0f, 0f, 0f, 1f);

        ShaderProgram signal = environment.signalShader();
        screenBatch.setShader(signal);
        screenBatch.setProjectionMatrix(screenMatrix);

        screenBatch.begin();
        signal.setUniformi("u_scene", 0);
        signal.setUniformf("u_time", clock);
        // Tensão sentida = Sintonia + pulsos momentâneos.
        float perceived = MathUtils.clamp(
                tension.sintonia() * 0.8f + tension.spike() * 0.5f
                        + (1f - player.lampHeat()) * 0.25f, 0f, 1f);
        signal.setUniformf("u_tension", perceived);
        signal.setUniformf("u_flash", tension.spike() * 0.35f);
        signal.setUniformf("u_vignette", 0.55f + perceived * 0.30f);
        screenBatch.draw(sceneRegion, 0f, 0f, 1f, 1f);
        screenBatch.end();

        screenBatch.setShader(null);
    }

    private void drawHud() {
        String name = hasTarget && targetType != null ? targetType.displayName() : null;
        hud.draw(uiCamera, controls, player, tension, hasTarget, name,
                uiCamera.viewportWidth, uiCamera.viewportHeight);
    }

    // ------------------------------------------------------------------
    // TouchControls.Listener
    // ------------------------------------------------------------------

    @Override
    public void onBreakOrInteract() {
        if (paused) {
            return;
        }
        if (!player.pickTarget(REACH_BLOCKS, target)) {
            hud.caption("nada ao alcance", 1.6f);
            return;
        }
        BlockType broken = world.breakBlock(target[0], target[1], target[2]);
        if (broken == null) {
            hud.caption("o palco não se desmonta", 2.2f);
            return;
        }
        mesher.invalidate();
        player.kickFromImpact(0.05f);
        rig.kick(0.12f);
        // Quebrar é consumir memória: a Sintonia cai um fio.
        tension.setSintonia(tension.sintonia() - 0.004f);
        hud.caption("lembrança recolhida: " + broken.displayName(), 2.0f);
    }

    @Override
    public void onPlaceBlock() {
        if (paused) {
            return;
        }
        if (!player.pickTarget(REACH_BLOCKS, target)) {
            hud.caption("sem superfície para apoiar", 1.8f);
            return;
        }
        // Coloca na face voltada para o jogador: um passo atrás do alvo.
        int px = target[0];
        int py = target[1];
        int pz = target[2];
        float ex = rig.feet().x, ey = player.eyeY(), ez = rig.feet().z;
        float cx = px + 0.5f - ex;
        float cy = py + 0.5f - ey;
        float cz = pz + 0.5f - ez;
        if (Math.abs(cx) > Math.abs(cy) && Math.abs(cx) > Math.abs(cz)) {
            px += cx > 0 ? -1 : 1;
        } else if (Math.abs(cz) > Math.abs(cy)) {
            pz += cz > 0 ? -1 : 1;
        } else {
            py += cy > 0 ? -1 : 1;
        }

        boolean occupiesPlayer = !BlockWorld.inBounds(px, py, pz)
                || (px == MathUtils.floor(rig.feet().x)
                && pz == MathUtils.floor(rig.feet().z)
                && (py == MathUtils.floor(rig.feet().y)
                || py == MathUtils.floor(player.eyeY())));
        if (occupiesPlayer) {
            hud.caption("não cabe aí", 1.4f);
            return;
        }
        if (py < 1 || py > BUILD_LIMIT_Y) {
            hud.caption("o cenário termina aqui", 1.8f);
            return;
        }

        if (world.place(px, py, pz, Player.PLACED_MATERIAL)) {
            mesher.invalidate();
            // Construir aumenta a Sintonia: a casa está aprendendo.
            tension.setSintonia(tension.sintonia() + 0.02f);
            hud.caption("a casa aprendeu isso", 2.4f);
        } else {
            hud.caption("já existe algo ali", 1.4f);
        }
    }

    @Override
    public void onJump() {
        if (paused) {
            return;
        }
        player.jump();
    }

    @Override
    public void onToggleLamp() {
        if (paused) {
            return;
        }
        player.toggleLamp();
        hud.caption(player.lampOn() ? "lâmpada de ensaio: acesa"
                : "lâmpada de ensaio: apagada", 1.8f);
    }

    @Override
    public void onLook(float screenDeltaX, float screenDeltaY) {
        if (paused) {
            return;
        }
        rig.drag(screenDeltaX, screenDeltaY);
    }

    @Override
    public void onTapCenter() {
        if (paused) {
            return;
        }
        // Toque curto = "escuto". Na Etapa 2 só rende um fio de Sintonia.
        tension.addSpike(0.02f);
    }

    private void togglePause() {
        paused = !paused;
        controls.releaseAll();
        hud.caption(paused ? "sinal em espera" : "sinal retomado", 2.4f);
    }

    // ------------------------------------------------------------------
    // Pausa do Android
    // ------------------------------------------------------------------

    @Override
    public void pause() {
        paused = true;
        controls.releaseAll();
    }

    @Override
    public void resume() {
        // Recursos de GPU podem ter sido perdidos; nada a recriar na Etapa 2.
        controls.releaseAll();
    }

    @Override
    public void dispose() {
        mesher.dispose();
        environment.dispose();
        hud.dispose();
        if (sceneBuffer != null) {
            sceneBuffer.dispose();
        }
        if (screenBatch != null) {
            screenBatch.dispose();
        }
        if (Gdx.input.getInputProcessor() != null) {
            Gdx.input.setInputProcessor(null);
        }
    }

    // ------------------------------------------------------------------
    // Acessores (depuração / testes)
    // ------------------------------------------------------------------

    public Player player() {
        return player;
    }

    public FirstPersonCamera rig() {
        return rig;
    }

    public TensionState tension() {
        return tension;
    }

    public BlockWorld world() {
        return world;
    }

    public Hud hud() {
        return hud;
    }

}
