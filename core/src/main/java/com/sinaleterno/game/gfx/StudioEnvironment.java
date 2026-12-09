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
            "attribute float a_light;",
            "uniform mat4 u_projTrans;",
            "uniform vec3 u_camPos;",
            "varying vec4 v_color;",
            "varying vec3 v_world;",
            "varying float v_dist;",
            "varying float v_light;",
            "void main() {",
            "    v_color = a_color;",
            "    v_world = a_position;",
            "    v_light = a_light;",
            "    v_dist = distance(a_position, u_camPos);",
            "    gl_Position = u_projTrans * vec4(a_position, 1.0);",
            "}");

    /**
     * Iluminação por voxel, sem lightmap e sem sombra projetada.
     *
     * <p>Três termos, cada um resolvendo um problema diferente:</p>
     * <ol>
     *   <li><b>Luz de estúdio</b> — halo frio fraco. O galpão nunca chega a
     *       preto absoluto; ele é breu com pó.</li>
     *   <li><b>Lâmpada de Ensaio</b> — atenuação quadrática a partir dos olhos
     *       do jogador, alcance curto, cor quente. É a única luz que o jogador
     *       carrega, e ela não o protege de nada.</li>
     *   <li><b>Oclusão por vizinhos</b> — o atributo {@code a_light} que o
     *       renderizador calcula (0 = bloco cercado, 1 = bloco exposto).
     *       É o que cria "canto escuro" sem buffer extra.</li>
     * </ol>
     *
     * <p>A neblina vem depois da luz e tem começo curto: ver longe é um
     * privilégio que a Sintonia cobra.</p>
     */
    private static final String BLOCK_FRAG = String.join("\n",
            "#ifdef GL_ES",
            "precision mediump float;",
            "#endif",
            "varying vec4 v_color;",
            "varying vec3 v_world;",
            "varying float v_dist;",
            "varying float v_light;",
            "uniform vec3 u_fogColor;",
            "uniform float u_fogStart;",
            "uniform float u_fogEnd;",
            "uniform float u_lightWarmth;",
            "uniform vec3 u_eyePos;",
            "uniform float u_lampRange;",
            "uniform float u_studioLight;",
            "void main() {",
            "    vec3 base = v_color.rgb;",
            // 1. lâmpada: atenuação quadrática a partir dos olhos
            "    float lampDist = distance(v_world, u_eyePos);",
            "    float lamp = clamp(1.0 - lampDist / max(u_lampRange, 0.001), 0.0, 1.0);",
            "    lamp = lamp * lamp * u_lightWarmth;",
            // 2. oclusão por vizinhos
            "    float ao = 0.50 + 0.50 * clamp(v_light, 0.0, 1.0);",
            // 3. luz ambiente do estúdio (fria) + lâmpada (quente)
            "    vec3 studio = vec3(0.17, 0.21, 0.25) * (u_studioLight * ao);",
            "    vec3 warm = vec3(0.95, 0.72, 0.42) * (lamp * 1.45);",
            "    vec3 lit = base * (studio + warm) * (0.70 + 0.40 * ao);",
            // 4. neblina densa com curva suave
            "    float fog = clamp((v_dist - u_fogStart) / max(u_fogEnd - u_fogStart, 0.001), 0.0, 1.0);",
            "    fog = fog * fog * (3.0 - 2.0 * fog);",
            "    vec3 col = mix(lit, u_fogColor, fog);",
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

    /** Uniforms do shader de blocos, usados por {@link ChunkRenderer}. */
    public static final String U_PROJ_TRANS = "u_projTrans";
    public static final String U_CAM_POS = "u_camPos";
    public static final String U_FOG_COLOR = "u_fogColor";
    public static final String U_FOG_START = "u_fogStart";
    public static final String U_FOG_END = "u_fogEnd";
    public static final String U_LIGHT_WARMTH = "u_lightWarmth";
    public static final String U_EYE_POS = "u_eyePos";
    public static final String U_LAMP_RANGE = "u_lampRange";
    public static final String U_STUDIO_LIGHT = "u_studioLight";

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
