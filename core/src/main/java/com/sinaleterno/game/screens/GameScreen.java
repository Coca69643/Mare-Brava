package com.sinaleterno.game.screens;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.Input;
import com.badlogic.gdx.InputAdapter;
import com.badlogic.gdx.InputMultiplexer;
import com.badlogic.gdx.ScreenAdapter;
import com.badlogic.gdx.graphics.GL20;
import com.badlogic.gdx.graphics.OrthographicCamera;
import com.badlogic.gdx.graphics.Pixmap;
import com.badlogic.gdx.graphics.g2d.BitmapFont;
import com.badlogic.gdx.graphics.g2d.SpriteBatch;
import com.badlogic.gdx.graphics.g2d.TextureRegion;
import com.badlogic.gdx.graphics.glutils.FrameBuffer;
import com.badlogic.gdx.graphics.glutils.ShaderProgram;
import com.badlogic.gdx.graphics.glutils.ShapeRenderer;
import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.math.Matrix4;
import com.badlogic.gdx.math.Vector3;
import com.badlogic.gdx.utils.Align;
import com.badlogic.gdx.utils.ScreenUtils;
import com.sinaleterno.game.GameConfig;
import com.sinaleterno.game.audio.StudioAudio;
import com.sinaleterno.game.camera.FirstPersonCamera;
import com.sinaleterno.game.camera.TensionState;
import com.sinaleterno.game.gfx.ChunkRenderer;
import com.sinaleterno.game.gfx.StudioEnvironment;
import com.sinaleterno.game.horror.LoreFragment;
import com.sinaleterno.game.horror.ParanoiaDirector;
import com.sinaleterno.game.horror.ParanoiaEvent;
import com.sinaleterno.game.horror.Sanity;
import com.sinaleterno.game.input.TouchControls;
import com.sinaleterno.game.player.Player;
import com.sinaleterno.game.ui.Hud;
import com.sinaleterno.game.world.BlockType;
import com.sinaleterno.game.world.BlockWorld;

import java.util.ArrayList;
import java.util.List;

/**
 * A tela principal de jogo — Etapa 3.
 *
 * <p>Pipeline de um frame:</p>
 * <ol>
 *   <li>entrada (toque + teclado de depuração);</li>
 *   <li>corpo do jogador e câmera com respiração/head-bobbing;</li>
 *   <li>Sintonia, diretor de paranoia e áudio espacial;</li>
 *   <li>remontagem de chunks (com orçamento por frame) e desenho com neblina;</li>
 *   <li>camada de sinal (grão, rasgo, vinheta) da FBO para a tela;</li>
 *   <li>HUD em unidades lógicas.</li>
 * </ol>
 */
public final class GameScreen extends ScreenAdapter
        implements TouchControls.Listener, ParanoiaDirector.Observer {

    private static final int REACH = GameConfig.REACH_BLOCKS;
    private static final int BUILD_LIMIT_Y = BlockWorld.HEIGHT - 2;

    private final StudioEnvironment environment;
    private final BlockWorld world;
    private final ChunkRenderer chunks;
    private final TensionState tension;
    private final Sanity sanity;
    private final FirstPersonCamera rig;
    private final Player player;
    private final TouchControls controls;
    private final Hud hud;
    private final StudioAudio audio;
    private final ParanoiaDirector director;

    private final List<LoreFragment> fragments = new ArrayList<>();

    /** Câmera da UI: altura lógica fixa, largura conforme a tela. */
    private final OrthographicCamera uiCamera = new OrthographicCamera();

    // --- Pós-processo ---
    private FrameBuffer sceneBuffer;
    private SpriteBatch screenBatch;
    private TextureRegion sceneRegion;
    private final Matrix4 screenMatrix = new Matrix4();

    // --- Estado ---
    private float clock;
    private boolean paused;
    private boolean showDebug = true;
    private boolean showFragment;
    private LoreFragment openFragment;
    private final int[] target = new int[3];
    private boolean hasTarget;
    private BlockType targetType;

    private float keyboardX;
    private float keyboardZ;
    private float footstepDistance;
    private boolean nextFootRight;
    private float fpsSmoothed = 60f;

    private final Vector3 eye = new Vector3();
    private final Vector3 forward = new Vector3();
    private final Vector3 pendingDir = new Vector3();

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
                case Input.Keys.F3:
                    showDebug = !showDebug;
                    return true;
                case Input.Keys.ESCAPE:
                case Input.Keys.BACK:
                    if (showFragment) {
                        closeFragment();
                    } else {
                        togglePause();
                    }
                    return true;
                default:
                    return false;
            }
        }
    };

    public GameScreen() {
        environment = new StudioEnvironment();
        world = new BlockWorld(BlockWorld.SEED);
        chunks = new ChunkRenderer(world);
        tension = new TensionState();
        sanity = new Sanity(0.12f);
        rig = new FirstPersonCamera();
        player = new Player(rig, tension);
        controls = new TouchControls(this);
        hud = new Hud();
        audio = new StudioAudio();
        director = new ParanoiaDirector(world, BlockWorld.SEED * 31L + 7);
        director.setObserver(this);

        rig.setPosition(BlockWorld.SPAWN_X, world.spawnY(), BlockWorld.SPAWN_Z);
        rig.turn(-18f, -2f);

        configureEmitters();
        refreshPanicBed();

        Gdx.input.setInputProcessor(new InputMultiplexer(controls, keyboard));
        Gdx.input.setCatchKey(Input.Keys.BACK, true);

        hud.caption("Protocolo " + GameConfig.PROTOCOL + " · ensaio em curso", 6f);
        Gdx.app.log("GameScreen", "mundo gerado: " + world.chunkCount() + " chunks, "
                + "áudio " + (audio.available() ? "ativo" : "indisponível"));
    }

    /**
     * Emissores fixos do cenário. O zumbido de quadro elétrico e a estática
     * ficam nos cantos do galpão; o sussurro fica perto do batente do Protocolo.
     */
    private void configureEmitters() {
        int n = 4;
        int[] ids = {0, 1, 2, 3};
        int[] types = {StudioAudio.EMIT_HUM, StudioAudio.EMIT_STATIC,
                StudioAudio.EMIT_STATIC, StudioAudio.EMIT_WHISPER};
        float[] xs = {6f, BlockWorld.SIZE_X - 8f, 6f, BlockWorld.SPAWN_X};
        float[] ys = {16f, 16f, 16f, 17f};
        float[] zs = {6f, BlockWorld.SIZE_Z - 8f, BlockWorld.SIZE_Z - 8f,
                BlockWorld.SPAWN_Z - 6f};
        float[] gains = {0.9f, 0.55f, 0.65f, 1.0f};
        audio.setEmitters(n, ids, types, xs, ys, zs, gains);
    }

    // ------------------------------------------------------------------
    // Ciclo de vida
    // ------------------------------------------------------------------

    @Override
    public void show() {
        controls.releaseAll();
        Gdx.input.setInputProcessor(new InputMultiplexer(controls, keyboard));
    }

    @Override
    public void resize(int width, int height) {
        uiCamera.viewportWidth = TouchControls.UI_HEIGHT
                * ((float) width / (float) Math.max(1, height));
        uiCamera.viewportHeight = TouchControls.UI_HEIGHT;
        uiCamera.position.set(uiCamera.viewportWidth * 0.5f,
                uiCamera.viewportHeight * 0.5f, 0f);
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
        // agradece. É também escolha estética: o mundo não é HD.
        int w = Math.max(2, width / 2);
        int h = Math.max(2, height / 2);
        sceneBuffer = new FrameBuffer(Pixmap.Format.RGBA8888, w, h, true);

        // FBO é invertida em Y; trocar a textura não preserva o flip, então a
        // região é reconstruída a cada resize.
        sceneRegion = new TextureRegion(sceneBuffer.getColorBufferTexture());
        sceneRegion.flip(false, true);

        if (screenBatch == null) {
            screenBatch = new SpriteBatch();
            screenMatrix.setToOrtho2D(0f, 0f, 1f, 1f);
        }
    }

    @Override
    public void render(float delta) {
        float dt = Math.min(delta, 1f / 20f);
        clock += dt;
        fpsSmoothed += (1f / Math.max(delta, 0.0001f) - fpsSmoothed) * 0.05f;

        updateInput(dt);
        if (!paused) {
            updateWorld(dt);
        }
        hud.tick(dt);

        drawScene();
        drawSignalLayer();
        drawHud();
        drawFragmentOverlay();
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
        if (Gdx.input.isKeyJustPressed(Input.Keys.C)) {
            player.setCrouching(!player.crouching());
        }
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

        player.setCrouching(controls.crouching());
        player.update(dt, inX, inZ, run, world, clock);

        eye.set(rig.feet().x, player.eyeY(), rig.feet().z);
        forward.set(rig.lookDirection());

        // --- Alvo do olhar ---
        hasTarget = player.pickTarget(REACH, target);
        targetType = hasTarget ? world.get(target[0], target[1], target[2]) : null;

        // --- Sintonia ---
        int feetY = MathUtils.floor(rig.feet().y);
        boolean deep = feetY < 10;
        sanity.update(dt, player.lampHeat(), player.speed01(), run, deep);
        tension.setSintonia(sanity.value());
        tension.setSintoniaDrift(sanity.drift());

        // --- Paranoia (só mexe no que o jogador não vê) ---
        director.update(dt, eye, forward, sanity, fragments);

        // --- Áudio ---
        audio.setListener(eye.x, eye.y, eye.z, rig.yaw());
        audio.setTension(sanity.value(), player.lampOn());
        updateFootsteps();
        updatePendingAudio();

        // --- HUD ---
        float targetFade = sanity.value() > Sanity.WATCHED ? 0.6f : 1f;
        hud.setHudFade(hud.hudFade() + (targetFade - hud.hudFade())
                * Math.min(1f, dt * 1.5f));

        // --- Leitura de fragmento ao chegar perto ---
        if (!showFragment) {
            checkFragmentProximity();
        }
    }

    private void updateFootsteps() {
        if (!player.grounded()) {
            return;
        }
        footstepDistance += player.speed01() * 3.4f * (1f / 60f);
        if (footstepDistance > 1.55f) {
            footstepDistance = 0f;
            nextFootRight = !nextFootRight;
            audio.footstep(nextFootRight, 0.6f + player.speed01() * 0.4f);
        }
    }

    /** Apito/batida vindo da direção de um evento pendente, bem baixinho. */
    private void updatePendingAudio() {
        Vector3 dir = director.nearestPendingDirection(eye, pendingDir);
        if (dir == null) {
            return;
        }
        float rx = MathUtils.cosDeg(rig.yaw());
        float rz = MathUtils.sinDeg(rig.yaw());
        float pan = dir.x * rx + dir.z * rz;
        // Só toca de vez em quando: o silêncio é a maior parte da trilha.
        if (MathUtils.random() < 0.004f) {
            audio.distantEvent(MathUtils.clamp(pan, -1f, 1f),
                    0.10f + sanity.value() * 0.18f);
        }
    }

    private void checkFragmentProximity() {
        for (LoreFragment f : fragments) {
            if (f.found()) {
                continue;
            }
            float dx = f.x() + 0.5f - eye.x;
            float dy = f.y() + 0.5f - eye.y;
            float dz = f.z() + 0.5f - eye.z;
            if (dx * dx + dy * dy + dz * dz < 2.4f * 2.4f) {
                f.markFound();
                openFragment = f;
                showFragment = true;
                hud.caption("fragmento encontrado", 2.4f);
                return;
            }
        }
    }

    private void closeFragment() {
        showFragment = false;
        openFragment = null;
        // Ler custa Sintonia: entender é ficar mais perto da casa.
        sanity.add(0.012f);
    }

    // ------------------------------------------------------------------
    // Desenho
    // ------------------------------------------------------------------

    private void drawScene() {
        ShaderProgram blockShader = environment.blockShader();

        // Remontagem com orçamento: 2 chunks por frame no máximo.
        chunks.update(rig.camera().position.x, rig.camera().position.z);

        sceneBuffer.begin();
        Gdx.gl.glEnable(GL20.GL_DEPTH_TEST);
        Gdx.gl.glDepthFunc(GL20.GL_LEQUAL);
        Gdx.gl.glClearColor(BlockWorld.VOID_R, BlockWorld.VOID_G, BlockWorld.VOID_B, 1f);
        Gdx.gl.glClear(GL20.GL_COLOR_BUFFER_BIT | GL20.GL_DEPTH_BUFFER_BIT);

        blockShader.begin();
        blockShader.setUniformMatrix(StudioEnvironment.U_PROJ_TRANS, rig.camera().combined);
        blockShader.setUniformf(StudioEnvironment.U_CAM_POS,
                rig.camera().position.x, rig.camera().position.y, rig.camera().position.z);
        blockShader.setUniformf(StudioEnvironment.U_EYE_POS,
                rig.camera().position.x, rig.camera().position.y, rig.camera().position.z);

        float[] fog = environment.setFogColor(
                BlockWorld.VOID_R + 0.015f, BlockWorld.VOID_G + 0.020f,
                BlockWorld.VOID_B + 0.028f);
        blockShader.setUniformf(StudioEnvironment.U_FOG_COLOR, fog[0], fog[1], fog[2]);

        // Neblina densa e reagente à Sintonia: ver longe é privilégio.
        float s = sanity.value();
        blockShader.setUniformf(StudioEnvironment.U_FOG_START, 12f - s * 6f);
        blockShader.setUniformf(StudioEnvironment.U_FOG_END, 66f - s * 26f);
        blockShader.setUniformf(StudioEnvironment.U_LIGHT_WARMTH, player.lampHeat());
        blockShader.setUniformf(StudioEnvironment.U_LAMP_RANGE,
                6f + player.lampHeat() * 12f);
        // A luz do galpão cai com a Sintonia: o palco escurece para te ver melhor.
        blockShader.setUniformf(StudioEnvironment.U_STUDIO_LIGHT, 0.85f - s * 0.45f);

        chunks.render(blockShader, rig.camera());
        blockShader.end();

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
        float perceived = MathUtils.clamp(
                sanity.value() * 0.85f + tension.spike() * 0.4f
                        + (1f - player.lampHeat()) * 0.22f, 0f, 1f);
        signal.setUniformf("u_tension", perceived);
        signal.setUniformf("u_flash", tension.spike() * 0.30f);
        signal.setUniformf("u_vignette", 0.62f + perceived * 0.28f);
        screenBatch.draw(sceneRegion, 0f, 0f, 1f, 1f);
        screenBatch.end();

        screenBatch.setShader(null);
    }

    private void drawHud() {
        String name = hasTarget && targetType != null ? targetType.displayName() : null;
        String debug = null;
        if (showDebug) {
            debug = String.format("%.0f fps · chunks %d/%d · faces %dk · sintonia %.2f",
                    fpsSmoothed, chunks.drawnChunks(), chunks.totalChunks(),
                    chunks.drawnFaces() / 1000, sanity.value());
        }
        int found = 0;
        for (LoreFragment f : fragments) {
            if (f.found()) {
                found++;
            }
        }
        hud.draw(uiCamera, controls, player, tension, hasTarget, name,
                uiCamera.viewportWidth, uiCamera.viewportHeight,
                debug, found, fragments.size(), director.eventsFired());
    }

    /**
     * O fragmento lido: um cartão de papel no centro da tela, sem moldura
     * moderna. Ele ocupa a tela inteira por cima do HUD, porque ler é o
     * momento mais perigoso do jogo.
     */
    private void drawFragmentOverlay() {
        if (!showFragment || openFragment == null) {
            return;
        }
        Gdx.gl.glEnable(GL20.GL_BLEND);
        float w = uiCamera.viewportWidth;
        float h = uiCamera.viewportHeight;

        ShapeRenderer shapes = hud.shapes();
        shapes.setProjectionMatrix(uiCamera.combined);
        shapes.begin(ShapeRenderer.ShapeType.Filled);
        shapes.setColor(0.03f, 0.03f, 0.032f, 0.86f);
        shapes.rect(0f, 0f, w, h);
        shapes.end();

        SpriteBatch batch = hud.batch();
        BitmapFont font = hud.font();
        batch.setProjectionMatrix(uiCamera.combined);
        batch.begin();
        font.setColor(0.88f, 0.85f, 0.78f, 0.95f);
        font.draw(batch, openFragment.body(), w * 0.16f, h * 0.72f,
                w * 0.68f, Align.left, true);
        font.setColor(0.50f, 0.66f, 0.62f, 0.75f);
        font.draw(batch, "toque para fechar · " + openFragment.id(), w * 0.16f, h * 0.20f);
        batch.end();
        Gdx.gl.glDisable(GL20.GL_BLEND);
    }

    // ------------------------------------------------------------------
    // TouchControls.Listener
    // ------------------------------------------------------------------

    @Override
    public void onBreakOrInteract() {
        if (paused) {
            return;
        }
        if (showFragment) {
            closeFragment();
            return;
        }
        if (!player.pickTarget(REACH, target)) {
            hud.caption("nada ao alcance", 1.6f);
            return;
        }
        BlockType broken = world.breakBlock(target[0], target[1], target[2]);
        if (broken == null) {
            hud.caption("o palco não se desmonta", 2.2f);
            return;
        }
        rig.kick(0.10f);
        tension.addSpike(0.05f);
        // Quebrar matéria lembrada é a única coisa que alivia a Sintonia.
        sanity.onMaterialBroken();
        stampFragment(target[0], target[1], target[2]);
        hud.caption("lembrança recolhida: " + broken.displayName(), 2.0f);
    }

    @Override
    public void onPlaceBlock() {
        if (paused || showFragment) {
            return;
        }
        if (!player.pickTarget(REACH, target)) {
            hud.caption("sem superfície para apoiar", 1.8f);
            return;
        }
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

        boolean occupiesPlayer = (px == MathUtils.floor(rig.feet().x)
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
            sanity.onMaterialPlaced();
            hud.caption("a casa aprendeu isso", 2.4f);
        } else {
            hud.caption("já existe algo ali", 1.4f);
        }
    }

    /**
     * A prova física de que algo foi quebrado: um bloco de cor quebrada fica
     * marcado onde o bloco estava. Não é partícula; é arquivo. A casa guarda
     * o lugar do que você consumiu.
     */
    private void stampFragment(int x, int y, int z) {
        // Marca apenas na superfície do que restou: o bloco imediatamente
        // abaixo recebe a cor da sobra (se for substituível e não for o piso).
        if (y - 1 > 0) {
            BlockType below = world.get(x, y - 1, z);
            if (below != null && below != BlockType.RUBBLE) {
                world.setInternal(x, y - 1, z, BlockType.RUBBLE);
            }
        }
    }

    @Override
    public void onJump() {
        if (!paused && !showFragment) {
            player.jump();
        }
    }

    @Override
    public void onToggleLamp() {
        if (paused || showFragment) {
            return;
        }
        player.toggleLamp();
        hud.caption(player.lampOn() ? "lâmpada de ensaio: acesa"
                : "lâmpada de ensaio: apagada", 1.8f);
    }

    @Override
    public void onLook(float screenDeltaX, float screenDeltaY) {
        if (!paused && !showFragment) {
            rig.drag(screenDeltaX, screenDeltaY);
        }
    }

    @Override
    public void onTapCenter() {
        if (showFragment) {
            closeFragment();
        }
    }

    /**
     * Olhar de perto: só olha. Não coleta, não usa, não entra em menu. O gesto
     * existe para o jogador poder parar e encarar algo — e é justamente aí que
     * o mundo aproveita para mexer em outra coisa.
     */
    @Override
    public void onInspect() {
        if (paused || showFragment) {
            return;
        }
        if (hasTarget && targetType != null) {
            hud.caption(targetType.displayName(), 1.8f);
            // Olhar fixo por atenção conta como resposta: a Sintonia sobe.
            sanity.add(0.0015f);
        }
    }

    private void togglePause() {
        paused = !paused;
        controls.releaseAll();
        hud.caption(paused ? "sinal em espera" : "sinal retomado", 2.4f);
    }

    // ------------------------------------------------------------------
    // ParanoiaDirector.Observer
    // ------------------------------------------------------------------

    @Override
    public void onParanoiaFired(ParanoiaEvent event) {
        // O som vem da direção do evento, nunca do centro da tela.
        float dx = event.x() + 0.5f - eye.x;
        float dz = event.z() + 0.5f - eye.z;
        float len = (float) Math.sqrt(dx * dx + dz * dz) + 0.0001f;
        float rx = MathUtils.cosDeg(rig.yaw());
        float rz = MathUtils.sinDeg(rig.yaw());
        float pan = MathUtils.clamp((dx * rx + dz * rz) / len, -1f, 1f);
        audio.distantEvent(pan, 0.15f + sanity.value() * 0.15f);

        if (event.kind() == ParanoiaEvent.Kind.LAMP_ANSWERED) {
            tension.addSpike(0.12f);
        }
    }

    @Override
    public void onFragmentRevealed(LoreFragment fragment) {
        hud.caption("um papel apareceu em algum lugar", 3.2f);
    }

    // ------------------------------------------------------------------
    // Pausa / ciclo de vida
    // ------------------------------------------------------------------

    @Override
    public void pause() {
        paused = true;
        controls.releaseAll();
    }

    @Override
    public void resume() {
        controls.releaseAll();
        // Contexto GL pode ter sido perdido ao ir para segundo plano.
        chunks.invalidateAll();
    }

    @Override
    public void dispose() {
        chunks.dispose();
        environment.dispose();
        hud.dispose();
        audio.dispose();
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
    // Acessores (depuração)
    // ------------------------------------------------------------------

    public Player player() {
        return player;
    }

    public FirstPersonCamera rig() {
        return rig;
    }

    public Sanity sanity() {
        return sanity;
    }

    public BlockWorld world() {
        return world;
    }

    public ChunkRenderer chunks() {
        return chunks;
    }

    public ParanoiaDirector director() {
        return director;
    }

    public Hud hud() {
        return hud;
    }
}
