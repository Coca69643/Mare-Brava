package com.sinaleterno.game.horror;

/**
 * Um pedaço da história, plantado no mundo como objeto — nunca como cutscene.
 *
 * <p>Regra do lore (Apêndice B): <b>substituir explicação por consequência</b>.
 * Um fragmento não explica o que houve; ele mostra o que sobrou. O jogador
 * que junta todos vai entender <i>uma parte</i> — e vai entender sozinho, que
 * é a única forma de um lore assustar.</p>
 *
 * <p>Cada fragmento tem uma âncora física (coordenadas + superfície) e um
 * texto curto. Textos longos são anti-horror: ninguém lê no escuro.</p>
 */
public final class LoreFragment {

    public enum Surface {
        /** No chão, como um papel que caiu. */
        FLOOR,
        /** Numa parede, à altura dos olhos, como um aviso. */
        WALL,
        /** No batente de uma porta: o único lugar em que a casa escreve. */
        LINTEL
    }

    private final String id;
    private final String body;
    private final Surface surface;
    private final int x;
    private final int y;
    private final int z;
    private final float yawHint;

    private boolean found;

    public LoreFragment(String id, String body, Surface surface,
                        int x, int y, int z, float yawHint) {
        this.id = id;
        this.body = body;
        this.surface = surface;
        this.x = x;
        this.y = y;
        this.z = z;
        this.yawHint = yawHint;
    }

    public String id() {
        return id;
    }

    public String body() {
        return body;
    }

    public Surface surface() {
        return surface;
    }

    public int x() {
        return x;
    }

    public int y() {
        return y;
    }

    public int z() {
        return z;
    }

    /** Direção (em graus) para o jogador encarar a superfície ao ler. */
    public float yawHint() {
        return yawHint;
    }

    public boolean found() {
        return found;
    }

    public void markFound() {
        found = true;
    }

    // ------------------------------------------------------------------
    // O cânone dos fragmentos
    // ------------------------------------------------------------------

    /**
     * Os treze fragmentos desta versão. Nenhum explica o 118:1.
     * Todos são frases que alguém deixaria para trás, não entradas de wiki.
     */
    public static LoreFragment[] canonical() {
        return new LoreFragment[] {
            new LoreFragment("F01",
                "AVISO INTERNO — Nº 4\nNão corrijam a inclinação do piso.\n"
                + "Já tentamos. Amanhã ele volta.",
                Surface.WALL, 0, 0, 0, 0f),

            new LoreFragment("F02",
                "Escala de gravação — 11 de novembro\n"
                + "03:14  início\n03:20  fim\n04:02  ainda gravando",
                Surface.FLOOR, 0, 0, 0, 0f),

            new LoreFragment("F03",
                "Se você está lendo isto, você já foi contado.\n"
                + "O número está no batente.",
                Surface.LINTEL, 0, 0, 0, 0f),

            new LoreFragment("F04",
                "A lâmpada de ensaio não esquenta porque é fria.\n"
                + "Ela não ilumina: ela confirma.",
                Surface.WALL, 0, 0, 0, 0f),

            new LoreFragment("F05",
                "Trena: 1,44 m\nTrena: 1,44 m\nTrena: 1,44 m\n"
                + "A quarta vez deu 1,45. Ninguém mediu uma quarta vez.",
                Surface.FLOOR, 0, 0, 0, 0f),

            new LoreFragment("F06",
                "A Plateia não tem olhos.\nTem lentes.\n"
                + "Não vire para conferir.",
                Surface.WALL, 0, 0, 0, 0f),

            new LoreFragment("F07",
                "Contrato de figuração — vaga 118\n"
                + "Função: permanecer em quadro.\n"
                + "Pagamento: não ir embora.",
                Surface.FLOOR, 0, 0, 0, 0f),

            new LoreFragment("F08",
                "PROTOCOLO 118:1\n1. Nada aqui é novo.\n"
                + "2. O que você constrói, eu repito.\n"
                + "3. O que você responde, eu sou.\n"
                + "4. O ensaio termina quando você fica.",
                Surface.LINTEL, 0, 0, 0, 0f),

            new LoreFragment("F09",
                "Eu contei os blocos da parede três vezes.\n"
                + "Na terceira, um deles estava quente.",
                Surface.WALL, 0, 0, 0, 0f),

            new LoreFragment("F10",
                "A criança do carimbo não é criança.\n"
                + "É o fiscal. Nunca disse o nome dela em voz alta.",
                Surface.FLOOR, 0, 0, 0, 0f),

            new LoreFragment("F11",
                "O produtor pediu silêncio absoluto.\n"
                + "Conseguimos. Durou onze anos.",
                Surface.WALL, 0, 0, 0, 0f),

            new LoreFragment("F12",
                "Não construa perto do batente.\n"
                + "Ele aprende mais rápido ali.",
                Surface.WALL, 0, 0, 0, 0f),

            new LoreFragment("F13",
                "Se a estrada aparecer de novo, não é a mesma estrada.\n"
                + "É a mesma noite.",
                Surface.FLOOR, 0, 0, 0, 0f)
        };
    }
}
