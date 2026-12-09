package com.sinaleterno.game;

/**
 * Constantes de identidade e de motor de SINAL ETERNO.
 *
 * <p>Nada aqui depende de plataforma. Este é o único lugar onde o nome do jogo,
 * a resolução lógica e a orientação são definidos — qualquer backend herda
 * estes valores, o que impede que Android e desktop divirjam.</p>
 */
public final class GameConfig {

    private GameConfig() {}

    // --- Identidade ---
    public static final String GAME_TITLE = "SINAL ETERNO";
    public static final String GAME_SUBTITLE = "uma transmissão de sobrevivência interrompida";
    public static final String STUDIO = "Estúdio Sem Sinal";
    public static final String VERSION = "0.1.0-etapa1";

    /**
     * Protocolo fictício do mundo: "Protocolo 118:1".
     * O número nunca é explicado por completo no jogo. Nunca deve ser.
     */
    public static final String PROTOCOL = "118:1";

    // --- Motor ---
    /** Resolução lógica usada pelas câmeras e pela UI (proporção 16:9 fixa). */
    public static final float WORLD_WIDTH = 1280f;
    public static final float WORLD_HEIGHT = 720f;

    /** O jogo é paisagem; em telas mais largas que 16:9 a câmera faz "pillarbox". */
    public static final boolean LANDSCAPE_ONLY = true;

    public static final int TARGET_FPS = 60;
    public static final boolean USE_VSYNC = true;

    /** Nome do arquivo de save. O ponto não é o ponto. */
    public static final String SAVE_FILE = "transmissao.sav";

    // --- Mundo (Etapa 2) ---
    /** Alcance da mão do jogador, em blocos. Curto de propósito: é um corpo. */
    public static final int REACH_BLOCKS = 5;

    /** Altura lógica do HUD de toque; a largura segue a proporção da tela. */
    public static final float UI_HEIGHT = 720f;

    /** Texto de abertura exibido no boot (Etapa 2). Deve caber numa noite. */
    public static final String SIGN_ON_LINE =
            "Boa noite. Estamos prontos para começar de novo.";
}
