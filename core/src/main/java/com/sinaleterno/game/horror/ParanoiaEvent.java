package com.sinaleterno.game.horror;

/**
 * Um evento sutil de paranoia.
 *
 * <p>Definição de "sutil" neste jogo, e ela é uma regra rígida:</p>
 * <ul>
 *   <li>o evento <b>nunca</b> acontece na frente do jogador;</li>
 *   <li>o evento <b>sempre</b> deixa uma prova verificável no mundo;</li>
 *   <li>o jogador <b>sempre</b> pode ter perdido o evento por distração —
 *       e é por isso que ele assusta;</li>
 *   <li>o evento <b>nunca</b> prejudica mecanicamente (não rouba item, não
 *       empurra o jogador, não fecha porta). Ele só reescreve o cenário.</li>
 * </ul>
 *
 * <p>Um evento é descartável: ele vive até ser resolvido, e a ideia de
 * "resolvido" aqui é "o mundo foi alterado em silêncio".</p>
 */
public final class ParanoiaEvent {

    public enum Kind {
        /** A pilha de blocos do jogador é removida e remontada dois passos ao lado. */
        STACK_MOVED,
        /** Um fragmento de lore aparece numa parede/piso que o jogador já viu. */
        FRAGMENT_BORN,
        /** Uma laje de painel nova se fecha num vão por onde o jogador passou. */
        WALL_CLOSED,
        /** Um rascunho de estrutura do jogador é repetido longe dali, torto. */
        ECHO_STRUCTURE,
        /** A lâmpada de um poste distante acende sozinha e apaga. */
        LAMP_ANSWERED
    }

    private final Kind kind;
    private final int x;
    private final int y;
    private final int z;
    private final float delay;

    /** Tempo decorrido desde que o evento foi criado. */
    private float age;

    /** Falso até a condição de disparo (fora de quadro) ser satisfeita. */
    private boolean fired;

    /** Verdadeiro depois que o mundo foi efetivamente alterado. */
    private boolean resolved;

    public ParanoiaEvent(Kind kind, int x, int y, int z, float delay) {
        this.kind = kind;
        this.x = x;
        this.y = y;
        this.z = z;
        this.delay = delay;
    }

    public Kind kind() {
        return kind;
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

    public float delay() {
        return delay;
    }

    public float age() {
        return age;
    }

    public void tick(float delta) {
        age += delta;
    }

    public boolean readyToFire() {
        return !fired && age >= delay;
    }

    public void markFired() {
        fired = true;
    }

    public boolean fired() {
        return fired;
    }

    public boolean resolved() {
        return resolved;
    }

    public void markResolved() {
        resolved = true;
    }

    /** Depois disto, o evento é descartado sem alterar nada (o mundo seguiu). */
    public boolean expired() {
        return age > 90f && !fired;
    }
}
