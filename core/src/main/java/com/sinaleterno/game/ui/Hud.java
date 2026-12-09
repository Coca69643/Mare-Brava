package com.sinaleterno.game.ui;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.Color;
import com.badlogic.gdx.graphics.OrthographicCamera;
import com.badlogic.gdx.graphics.Pixmap;
import com.badlogic.gdx.graphics.Texture;
import com.badlogic.gdx.graphics.g2d.BitmapFont;
import com.badlogic.gdx.graphics.g2d.GlyphLayout;
import com.badlogic.gdx.graphics.g2d.SpriteBatch;
import com.badlogic.gdx.graphics.glutils.ShapeRenderer;
import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.utils.Disposable;
import com.sinaleterno.game.GameConfig;
import com.sinaleterno.game.camera.TensionState;
import com.sinaleterno.game.input.TouchControls;
import com.sinaleterno.game.player.Player;

/**
 * HUD narrativo de SINAL ETERNO.
 *
 * <p>Nada de barras verdes de vida. O jogador lê o próprio estado como leria
 * um painel de estúdio:</p>
 * <ul>
 *   <li><b>fôlego</b> — uma linha fina que encolhe, sem número;</li>
 *   <li><b>Sintonia</b> — três marcas no canto, não um medidor:</li>
 *   <li><b>lâmpada</b> — um traço que pulsa, com a carga em âmbar;</li>
 *   <li><b>mira</b> — um ponto mínimo com dois traços, que se abre sobre
 *       blocos que podem ser quebrados;</li>
 *   <li><b>legenda</b> — uma frase curta quando algo acontece.</li>
 * </ul>
 *
 * <p>Desenha em duas passadas: {@link ShapeRenderer} para geometria e
 * {@link SpriteBatch} para texto, ambas com a mesma câmera lógica.</p>
 */
public final class Hud implements Disposable {

    private final ShapeRenderer shapes;
    private final SpriteBatch batch;
    private final BitmapFont font;
    private final GlyphLayout layout = new GlyphLayout();
    private final Texture white;

    private final Color bone = new Color(0.85f, 0.83f, 0.78f, 1f);
    private final Color amber = new Color(0.79f, 0.60f, 0.29f, 1f);
    private final Color cold = new Color(0.50f, 0.66f, 0.62f, 1f);

    /** A frase que só aparece quando o mundo já sabe demais. */
    private static final String SINTONIZED_LINE = "o sinal está sintonizado em você";

    /** Legenda atual e o tempo que ainda fica na tela. */
    private String caption = "";
    private float captionTimer;

    /** 0..1: quanto o mundo "chama" o jogador (usado para escurecer o HUD). */
    private float hudFade = 1f;

    public Hud() {
        // Capacidade folgada: analógico, botões, glifos, mira e medidores.
        shapes = new ShapeRenderer(8000);
        batch = new SpriteBatch();
        font = new BitmapFont();
        font.getData().setScale(1.35f);
        font.setColor(bone);

        Pixmap pm = new Pixmap(1, 1, Pixmap.Format.RGBA8888);
        pm.setColor(Color.WHITE);
        pm.fill();
        white = new Texture(pm);
        pm.dispose();
    }

    /** Diz algo por alguns segundos. Uma frase por vez: o silêncio é maioria. */
    public void caption(String text, float seconds) {
        caption = text;
        captionTimer = seconds;
    }

    public void tick(float delta) {
        if (captionTimer > 0f) {
            captionTimer -= delta;
            if (captionTimer <= 0f) {
                caption = "";
            }
        }
    }

    public void setHudFade(float value) {
        hudFade = MathUtils.clamp(value, 0f, 1f);
    }

    public float hudFade() {
        return hudFade;
    }

    // ------------------------------------------------------------------
    // Desenho
    // ------------------------------------------------------------------

    /**
     * @param centerAligned true se há um bloco sob a mira (abre o retículo)
     */
    public void draw(OrthographicCamera uiCamera, TouchControls controls, Player player,
                     TensionState tension, boolean hasTarget, String targetName,
                     float uiWidth, float uiHeight) {
        draw(uiCamera, controls, player, tension, hasTarget, targetName, uiWidth, uiHeight,
                null, 0, 0, 0);
    }

    /**
     * Desenho completo, com o estado de terror da Etapa 3.
     *
     * @param debug          linha de depuração (null = escondida)
     * @param fragmentsFound fragmentos de lore já encontrados
     * @param fragmentsTotal fragmentos plantados no mundo
     * @param eventsFired    eventos de paranoia já disparados
     */
    public void draw(OrthographicCamera uiCamera, TouchControls controls, Player player,
                     TensionState tension, boolean hasTarget, String targetName,
                     float uiWidth, float uiHeight, String debug,
                     int fragmentsFound, int fragmentsTotal, int eventsFired) {

        controls.draw(shapes, uiCamera, hudFade, tension.sintonia());

        // ---------- Geometria ----------
        shapes.setProjectionMatrix(uiCamera.combined);

        float pad = 28f;
        float leftX = pad + 6f;
        float topY = uiHeight - pad;

        // Fôlego: linha fina sob o canto superior esquerdo.
        shapes.begin(ShapeRenderer.ShapeType.Line);
        float stamW = 132f;
        shapes.setColor(cold.r, cold.g, cold.b, 0.30f * hudFade);
        shapes.rectLine(leftX, topY - 84f, leftX + stamW, topY - 84f, 1.2f);
        float ratio = player.staminaRatio();
        shapes.setColor(cold.r, cold.g, cold.b, 0.85f * hudFade);
        shapes.rectLine(leftX, topY - 84f, leftX + stamW * ratio, topY - 84f,
                player.exhausted() ? 2.6f : 1.8f);

        // Sintonia: oito marcas no canto superior direito. A mais alta pisca —
        // o mundo está perto de te chamar por nome.
        float markX = uiWidth - pad - 6f;
        float sanity = tension.sintonia();
        for (int i = 0; i < 8; i++) {
            boolean lit = sanity > (i + 1) / 8f;
            float alpha = lit ? 0.62f : 0.14f;
            if (lit && i == (int) (sanity * 8f) - 1) {
                alpha *= 0.6f + 0.4f * MathUtils.sin(Gdx.graphics.getFrameId() * 0.09f);
            }
            shapes.setColor(amber.r, amber.g, amber.b, alpha * hudFade);
            shapes.rectLine(markX, topY - 58f - i * 8f, markX - 20f, topY - 58f - i * 8f, 1.6f);
        }

        // Lâmpada: um traço vertical que pulsa quando está acesa.
        // Fica ACIMA do texto do rodapé — nada se sobrepõe no HUD.
        float lampX = pad + 6f;
        float lampY = pad + 112f;
        float pulse = 0.55f + 0.45f * player.lampHeat();
        shapes.setColor(amber.r, amber.g, amber.b, pulse * hudFade);
        shapes.rectLine(lampX, lampY - 14f, lampX, lampY + 14f, player.lampOn() ? 3f : 1.2f);
        // carga: um traço horizontal que encolhe
        shapes.setColor(amber.r, amber.g, amber.b, 0.45f * hudFade);
        shapes.rectLine(lampX + 10f, lampY - 10f, lampX + 10f + 46f * player.lampChargeRatio(),
                lampY - 10f, 1.2f);

        // Mira: ponto no centro, abre quando há bloco sob o olhar.
        float cx = uiWidth * 0.5f;
        float cy = uiHeight * 0.5f;
        float gap = hasTarget ? 12f : 6f;
        shapes.setColor(bone.r, bone.g, bone.b, (hasTarget ? 0.75f : 0.38f) * hudFade);
        shapes.rectLine(cx - gap, cy, cx - gap * 0.45f, cy, 1.4f);
        shapes.rectLine(cx + gap * 0.45f, cy, cx + gap, cy, 1.4f);
        shapes.rectLine(cx, cy - gap, cx, cy - gap * 0.45f, 1.4f);
        shapes.rectLine(cx, cy + gap * 0.45f, cx, cy + gap, 1.4f);

        // Vinheta de "sinal fraco": duas linhas de varredura no topo e na base.
        shapes.setColor(0f, 0f, 0f, 0.35f * hudFade);
        shapes.rectLine(0f, uiHeight - 2f, uiWidth, uiHeight - 2f, 4f);
        shapes.rectLine(0f, 2f, uiWidth, 2f, 4f);
        shapes.end();

        // ---------- Texto ----------
        batch.setProjectionMatrix(uiCamera.combined);
        batch.begin();

        // Nome do estúdio, discreto, no rodapé esquerdo.
        font.setColor(cold.r, cold.g, cold.b, 0.42f * hudFade);
        font.draw(batch, "ESTÚDIO SEM SINAL · " + GameConfig.PROTOCOL, pad, pad + 16f);

        // Nome do material sob a mira: informação é a única moeda do jogo.
        if (hasTarget && targetName != null) {
            font.setColor(bone.r, bone.g, bone.b, 0.72f * hudFade);
            font.draw(batch, "matéria: " + targetName, cx + 26f, cy + 6f);
        }

        // Contadores discretos: fragmentos e eventos. Sem números grandes.
        if (fragmentsTotal > 0 || eventsFired > 0) {
            font.setColor(cold.r, cold.g, cold.b, 0.34f * hudFade);
            font.draw(batch, "fragmentos " + fragmentsFound + "/" + fragmentsTotal
                    + "   ·   o mundo mexeu " + eventsFired + "x",
                    pad, uiHeight - 132f);
        }

        // Sintonia alta vira texto: o mundo começa a falar com você.
        if (tension.sintonia() > 0.75f) {
            font.setColor(amber.r, amber.g, amber.b,
                    (0.20f + 0.20f * MathUtils.sin(Gdx.graphics.getFrameId() * 0.05f))
                            * hudFade);
            layout.setText(font, SINTONIZED_LINE);
            font.draw(batch, layout, cx - layout.width * 0.5f, uiHeight * 0.22f);
        }

        // Depuração (F3 no teclado / sempre no desktop): fraco, no rodapé.
        if (debug != null) {
            layout.setText(font, debug);
            font.setColor(cold.r, cold.g, cold.b, 0.42f * hudFade);
            font.draw(batch, layout, uiWidth - pad - layout.width, pad + 16f);
        }

        // Legenda: uma frase por vez.
        if (!caption.isEmpty()) {
            layout.setText(font, caption);
            float cxText = uiWidth * 0.5f - layout.width * 0.5f;
            float a = Math.min(1f, captionTimer * 1.6f);
            // Sombra mínima para o texto sobreviver a qualquer cenário.
            font.setColor(0f, 0f, 0f, 0.55f * a * hudFade);
            font.draw(batch, caption, cxText + 1.5f, uiHeight * 0.30f - 1.5f);
            font.setColor(bone.r, bone.g, bone.b, 0.88f * a * hudFade);
            font.draw(batch, caption, cxText, uiHeight * 0.30f);
        }

        batch.end();
    }

    /** Textura 1x1 branca, para retângulos texturizados futuros (legendas). */
    public Texture whitePixel() {
        return white;
    }

    /**
     * Acesso ao lote de texto para camadas que precisam escrever por cima do
     * HUD (o cartão de fragmento). Mantido restrito de propósito: só a tela
     * de jogo usa, e sempre entre begin()/end() próprios.
     */
    public SpriteBatch batch() {
        return batch;
    }

    public BitmapFont font() {
        return font;
    }

    /** Renderer de formas, para o fundo do cartão de fragmento. */
    public ShapeRenderer shapes() {
        return shapes;
    }

    @Override
    public void dispose() {
        shapes.dispose();
        batch.dispose();
        font.dispose();
        white.dispose();
    }
}
