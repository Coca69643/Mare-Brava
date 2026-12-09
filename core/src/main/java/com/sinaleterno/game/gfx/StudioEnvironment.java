package com.sinaleterno.game.gfx;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.graphics.glutils.ShaderProgram;
import com.badlogic.gdx.utils.Disposable;

/**
 * Shaders do estúdio.
 *
 * <p>Dois programas, ambos minúsculos e sem dependência de extensão:</p>
 * <ul>
 *   <li>{@link #blockShader()} — desenha blocos com neblina de distância
 *       (o ar do estúdio é poeira) e um leve abaixamento de cor no horizonte;</li>
 *   <li>{@link #signalShader()} — a "camada de sinal" aplicada depois da cena:
 *       grão, vinheta, dessaturação e um tremor de linha horizontal que cresce
 *       com a Sintonia (o "sinal cai" quando a tensão sobe).</li>
 * </ul>
 *
 * <p>Nada de aberração cromática gritante: o horror aqui é higiene técnica,
 * não filtro de Instagram.</p>
 */
public final class StudioEnvironment implements Disposable {

    /** Cor da neblina do estúdio, reutilizada por frames (nada de alocar). */
    private final float[] fogColor = new float[3];

    private final ShaderProgram blockShader;
    private final ShaderProgram signalShader;

    // ------------------------------------------------------------------
    // Blocos
    // ------------------------------------------------------------------

    private static final String BLOCK_VERT = String.join("\n",
            "attribute vec3 a_position;",
            "attribute vec4 a_color;",
            "uniform mat4 u_projTrans;",
            "uniform vec3 u_camPos;",
            "varying vec4 v_color;",
            "varying float v_dist;",
            "void main() {",
            "    v_color = a_color;",
            "    v_dist = distance(a_position, u_camPos);",
            "    gl_Position = u_projTrans * vec4(a_position, 1.0);",
            "}");

    private static final String BLOCK_FRAG = String.join("\n",
            "#ifdef GL_ES",
            "precision mediump float;",
            "#endif",
            "varying vec4 v_color;",
            "varying float v_dist;",
            "uniform vec3 u_fogColor;",
            "uniform float u_fogStart;",
            "uniform float u_fogEnd;",
            "uniform float u_lightWarmth;",  // 0..1: tocha acesa aquece o breu
            "void main() {",
            "    vec3 base = v_color.rgb;",
            // A luz do estúdio é fria; o que o jogador segura é quente.
            "    base.b *= mix(1.06, 0.86, u_lightWarmth);",
            "    base.r *= mix(0.94, 1.16, u_lightWarmth);",
            "    float fog = clamp((v_dist - u_fogStart) / max(u_fogEnd - u_fogStart, 0.001), 0.0, 1.0);",
            "    fog = fog * fog;",  // neblina densa perto do fim, fina perto do jogador
            "    vec3 col = mix(base, u_fogColor, fog);",
            "    gl_FragColor = vec4(col, 1.0);",
            "}");

    // ------------------------------------------------------------------
    // Camada de sinal (pós-processo de tela cheia)
    // ------------------------------------------------------------------

    private static final String SIGNAL_VERT = String.join("\n",
            "attribute vec4 a_position;",
            "attribute vec4 a_color;",
            "attribute vec2 a_texCoord0;",
            "uniform mat4 u_projTrans;",
            "varying vec2 v_uv;",
            "varying vec4 v_color;",
            "void main() {",
            "    v_uv = a_texCoord0;",
            "    v_color = a_color;",
            "    gl_Position = u_projTrans * a_position;",
            "}");

    private static final String SIGNAL_FRAG = String.join("\n",
            "#ifdef GL_ES",
            "precision mediump float;",
            "#endif",
            "varying vec2 v_uv;",
            "uniform sampler2D u_scene;",
            "uniform float u_time;",
            "uniform float u_tension;",     // 0 = calmo, 1 = sinal rompido
            "uniform float u_flash;",       // clarão pontual (passo, impacto)
            "uniform float u_vignette;",
            // Hash barato: grão determinístico por pixel e por tempo.
            "float hash(vec2 p) {",
            "    return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);",
            "}",
            "void main() {",
            "    vec2 uv = v_uv;",
            // Rasgo de linha: só aparece quando o sinal está ruim.
            "    float lineNoise = hash(vec2(floor(uv.y * 180.0), floor(u_time * 18.0)));",
            "    float tear = step(0.997 - u_tension * 0.02, lineNoise) * u_tension;",
            "    uv.x += (hash(vec2(u_time, floor(uv.y * 180.0))) - 0.5) * 0.02 * tear;",
            // Três amostras da cena com desvio mínimo nas bordas (erro de lente).
            "    vec2 edge = (v_uv - 0.5) * 2.0;",
            "    float radial = dot(edge, edge);",
            "    float shift = (0.0007 + 0.0022 * u_tension) * radial;",
            "    vec3 col;",
            "    col.r = texture2D(u_scene, uv + vec2(shift, 0.0)).r;",
            "    col.g = texture2D(u_scene, uv).g;",
            "    col.b = texture2D(u_scene, uv - vec2(shift, 0.0)).b;",
            // Dessaturação parcial: o mundo perde cor antes de perder forma.
            "    float lum = dot(col, vec3(0.299, 0.587, 0.114));",
            "    col = mix(col, vec3(lum) * vec3(0.86, 0.94, 0.98), 0.18 + 0.22 * u_tension);",
            // Grão de fita, mais forte no escuro.
            "    float grain = hash(v_uv * vec2(1024.0, 768.0) + u_time * 37.0);",
            "    col += (grain - 0.5) * (0.035 + 0.075 * u_tension) * (1.0 - lum * 0.55);",
            // Vinheta elíptica, nunca circular perfeita.
            "    float vig = smoothstep(1.25, 0.28, length(edge * vec2(0.94, 1.06)));",
            "    col *= mix(1.0, vig, u_vignette);",
            "    col += u_flash * vec3(0.16, 0.13, 0.10);",
            "    gl_FragColor = vec4(col, 1.0);",
            "}");

    public StudioEnvironment() {
        blockShader = new ShaderProgram(BLOCK_VERT, BLOCK_FRAG);
        if (!blockShader.isCompiled()) {
            throw new IllegalStateException("shader de blocos não compilou: "
                    + blockShader.getLog());
        }

        signalShader = new ShaderProgram(SIGNAL_VERT, SIGNAL_FRAG);
        if (!signalShader.isCompiled()) {
            throw new IllegalStateException("shader de sinal não compilou: "
                    + signalShader.getLog());
        }
        Gdx.app.log("StudioEnvironment", "shaders carregados");
    }

    /** Nome dos uniforms usados por {@link com.sinaleterno.game.world.ChunkMesher}. */
    public static final String U_PROJ_TRANS = "u_projTrans";
    public static final String U_CAM_POS = "u_camPos";
    public static final String U_FOG_COLOR = "u_fogColor";
    public static final String U_FOG_START = "u_fogStart";
    public static final String U_FOG_END = "u_fogEnd";
    public static final String U_LIGHT_WARMTH = "u_lightWarmth";

    /**
     * Define a cor da neblina. A neblina nunca é preta: é o ar do galpão,
     * levemente azulado pela lâmpada quente ao longe.
     */
    public float[] setFogColor(float r, float g, float b) {
        fogColor[0] = r;
        fogColor[1] = g;
        fogColor[2] = b;
        return fogColor;
    }

    public ShaderProgram blockShader() {
        return blockShader;
    }

    public ShaderProgram signalShader() {
        return signalShader;
    }

    @Override
    public void dispose() {
        if (blockShader != null) {
            blockShader.dispose();
        }
        if (signalShader != null) {
            signalShader.dispose();
        }
    }
}
