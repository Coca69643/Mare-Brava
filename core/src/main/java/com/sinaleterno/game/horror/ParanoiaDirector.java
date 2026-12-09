package com.sinaleterno.game.horror;

import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.math.Vector3;
import com.sinaleterno.game.world.BlockType;
import com.sinaleterno.game.world.BlockWorld;

import java.util.ArrayList;
import java.util.Iterator;
import java.util.List;

/**
 * O diretor de paranoia: decide <b>quando</b> e <b>onde</b> o mundo se reescreve.
 *
 * <p>A regra que define o jogo inteiro está em um método só:
 * {@link #isOutOfFrame(Vector3, Vector3, int, int, int)}. Um evento só dispara
 * quando o alvo está <b>atrás</b> do jogador (fora do campo de visão de 100°) ou
 * <b>longe demais</b> para ser percebido. Nada acontece na frente de ninguém.</p>
 *
 * <p>Efeitos implementados nesta etapa, todos reversíveis e todos verificáveis
 * depois pelo jogador:</p>
 * <ul>
 *   <li>{@code STACK_MOVED} — a pilha que o jogador construiu muda de lugar;</li>
 *   <li>{@code FRAGMENT_BORN} — um fragmento de lore nasce numa superfície;</li>
 *   <li>{@code WALL_CLOSED} — um vão por onde o jogador passou se fecha;</li>
 *   <li>{@code ECHO_STRUCTURE} — a casa repete uma construção do jogador, torta;</li>
 *   <li>{@code LAMP_ANSWERED} — um poste de luz distante responde.</li>
 * </ul>
 */
public final class ParanoiaDirector {

    /** Intervalo mínimo/máximo entre eventos, em segundos. */
    private static final float MIN_INTERVAL = 26f;
    private static final float MAX_INTERVAL = 74f;

    /** Distância mínima para um evento poder ocorrer "fora de quadro". */
    private static final float FAR_ENOUGH = 14f;

    /** Cosseno de 50°: metade do campo de visão de 100° usado no teste. */
    private static final float VISION_COS = 0.643f;

    private final BlockWorld world;
    private final List<ParanoiaEvent> pending = new ArrayList<>();
    private final List<String> log = new ArrayList<>();

    private float cooldown = 40f;
    private int nextFragmentIndex;
    private int eventsFired;
    private final java.util.Random random;

    /** Callback para o áudio e para o HUD reagirem sem acoplamento. */
    public interface Observer {
        void onParanoiaFired(ParanoiaEvent event);

        void onFragmentRevealed(LoreFragment fragment);
    }

    private Observer observer;

    public ParanoiaDirector(BlockWorld world, long seed) {
        this.world = world;
        this.random = new java.util.Random(seed);
    }

    public void setObserver(Observer observer) {
        this.observer = observer;
    }

    public int eventsFired() {
        return eventsFired;
    }

    public int pendingCount() {
        return pending.size();
    }

    public List<String> log() {
        return log;
    }

    /** Nomes dos efeitos de evento recentes (o HUD mostra, apaga devagar). */
    public String lastEventLabel() {
        return log.isEmpty() ? "" : log.get(log.size() - 1);
    }

    // ------------------------------------------------------------------
    // Ciclo
    // ------------------------------------------------------------------

    /**
     * @param delta    tempo do frame
     * @param eyePos   posição dos olhos do jogador
     * @param forward  direção do olhar (normalizada)
     * @param sanity   Sintonia atual
     * @param fragments lista de fragmentos já plantada (para evitar repetição)
     */
    public void update(float delta, Vector3 eyePos, Vector3 forward, Sanity sanity,
                       List<LoreFragment> fragments) {

        cooldown -= delta;

        // A Sintonia encurta a espera: quanto mais alta, mais rápido a casa age.
        float pressure = MathUtils.clamp(sanity.value(), 0f, 1f);
        float effective = cooldown * (1f - pressure * 0.55f);

        if (effective <= 0f) {
            spawnEvent(eyePos, forward, sanity, fragments);
            // Reagenda: mais Sintonia = a casa age mais rápido.
            cooldown = (MIN_INTERVAL + random.nextFloat() * (MAX_INTERVAL - MIN_INTERVAL))
                    * (1f - pressure * 0.35f);
        }

        // Eventos agendados só disparam quando o alvo sai de quadro.
        Iterator<ParanoiaEvent> it = pending.iterator();
        while (it.hasNext()) {
            ParanoiaEvent ev = it.next();
            ev.tick(delta);
            if (ev.expired()) {
                it.remove();
                continue;
            }
            if (!ev.readyToFire()) {
                continue;
            }
            if (isOutOfFrame(eyePos, forward, ev.x(), ev.y(), ev.z())) {
                apply(ev, fragments);
                ev.markResolved();
                it.remove();
            }
        }
    }

    /**
     * O coração do sistema. Um ponto está "fora de quadro" quando:
     * <ul>
     *   <li>está atrás do plano de visão (produto escalar negativo), ou</li>
     *   <li>está longe o bastante para o jogador não distinguir um detalhe.</li>
     * </ul>
     * Nunca há exceção para "na frente mas invisível": se o jogador pode ver,
     * o mundo não mexe.
     */
    public static boolean isOutOfFrame(Vector3 eyePos, Vector3 forward,
                                       int x, int y, int z) {
        float dx = (x + 0.5f) - eyePos.x;
        float dy = (y + 0.5f) - eyePos.y;
        float dz = (z + 0.5f) - eyePos.z;

        float distSq = dx * dx + dy * dy + dz * dz;
        if (distSq < FAR_ENOUGH * FAR_ENOUGH) {
            // Perto: só pode mexer se estiver claramente atrás.
            float dot = dx * forward.x + dy * forward.y + dz * forward.z;
            float len = (float) Math.sqrt(distSq) + 0.0001f;
            return dot / len < -0.25f;
        }

        float len = (float) Math.sqrt(distSq) + 0.0001f;
        float cos = (dx * forward.x + dy * forward.y + dz * forward.z) / len;
        return cos < VISION_COS;
    }

    // ------------------------------------------------------------------
    // Escolha do evento
    // ------------------------------------------------------------------

    private void spawnEvent(Vector3 eyePos, Vector3 forward, Sanity sanity,
                            List<LoreFragment> fragments) {
        float stage = sanity.value();

        // Escolha ponderada: em Sintonia baixa, a casa só move coisas.
        int roll = random.nextInt(100);
        ParanoiaEvent.Kind kind;
        if (stage < Sanity.UNEASY) {
            kind = roll < 70 ? ParanoiaEvent.Kind.STACK_MOVED
                    : ParanoiaEvent.Kind.LAMP_ANSWERED;
        } else if (stage < Sanity.WATCHED) {
            kind = roll < 40 ? ParanoiaEvent.Kind.STACK_MOVED
                    : roll < 72 ? ParanoiaEvent.Kind.FRAGMENT_BORN
                    : ParanoiaEvent.Kind.WALL_CLOSED;
        } else {
            kind = roll < 25 ? ParanoiaEvent.Kind.ECHO_STRUCTURE
                    : roll < 60 ? ParanoiaEvent.Kind.FRAGMENT_BORN
                    : roll < 82 ? ParanoiaEvent.Kind.WALL_CLOSED
                    : ParanoiaEvent.Kind.LAMP_ANSWERED;
        }

        int[] spot = kind == ParanoiaEvent.Kind.FRAGMENT_BORN
                ? findFragmentSpot(eyePos, forward, fragments)
                : findOpenSpot(eyePos, forward);
        if (spot == null) {
            return;
        }

        float delay = 2.5f + random.nextFloat() * 6f;
        ParanoiaEvent event = new ParanoiaEvent(kind, spot[0], spot[1], spot[2], delay);
        pending.add(event);
        eventsFired++;
    }

    /** Acha um ponto de chão longe e fora de quadro. */
    private int[] findOpenSpot(Vector3 eyePos, Vector3 forward) {
        for (int attempt = 0; attempt < 24; attempt++) {
            int x = (int) eyePos.x + random.nextInt(70) - 35;
            int z = (int) eyePos.z + random.nextInt(70) - 35;
            if (x < 2 || z < 2 || x >= BlockWorld.SIZE_X - 2 || z >= BlockWorld.SIZE_Z - 2) {
                continue;
            }
            if (!isOutOfFrame(eyePos, forward, x, 14, z)) {
                continue;
            }
            int y = world.surfaceY(x, z);
            if (y > 1 && y < BlockWorld.HEIGHT - 2) {
                return new int[] {x, y, z};
            }
        }
        return null;
    }

    /** Acha uma superfície de parede/piso para um fragmento. */
    private int[] findFragmentSpot(Vector3 eyePos, Vector3 forward,
                                   List<LoreFragment> fragments) {
        for (int attempt = 0; attempt < 32; attempt++) {
            int x = (int) eyePos.x + random.nextInt(60) - 30;
            int z = (int) eyePos.z + random.nextInt(60) - 30;
            if (x < 3 || z < 3 || x >= BlockWorld.SIZE_X - 3 || z >= BlockWorld.SIZE_Z - 3) {
                continue;
            }
            int y = world.surfaceY(x, z);
            if (y < 2 || y >= BlockWorld.HEIGHT - 2) {
                continue;
            }
            if (!isOutOfFrame(eyePos, forward, x, y, z)) {
                continue;
            }
            // Precisa haver parede atrás para o fragmento "estar pregado".
            boolean wall = world.isSolid(x, y, z - 1) || world.isSolid(x - 1, y, z);
            if (!wall && random.nextBoolean()) {
                continue;
            }
            if (spotTaken(fragments, x, y, z)) {
                continue;
            }
            return new int[] {x, y, z};
        }
        return null;
    }

    private static boolean spotTaken(List<LoreFragment> fragments, int x, int y, int z) {
        for (LoreFragment f : fragments) {
            if (Math.abs(f.x() - x) < 4 && Math.abs(f.z() - z) < 4) {
                return true;
            }
        }
        return false;
    }

    // ------------------------------------------------------------------
    // Efeitos
    // ------------------------------------------------------------------

    private void apply(ParanoiaEvent ev, List<LoreFragment> fragments) {
        switch (ev.kind()) {
            case STACK_MOVED:
                moveStackNear(ev);
                log.add("algo mudou de lugar");
                break;
            case WALL_CLOSED:
                closeOpeningNear(ev);
                log.add("um vão se fechou");
                break;
            case FRAGMENT_BORN:
                plantFragment(ev, fragments);
                break;
            case ECHO_STRUCTURE:
                echoStructureNear(ev);
                log.add("a casa repetiu você");
                break;
            case LAMP_ANSWERED:
                log.add("uma luz respondeu");
                break;
            default:
                break;
        }
        if (observer != null) {
            observer.onParanoiaFired(ev);
        }
    }

    /** Remove uma pilha de 2–4 blocos no chão e a remonta dois passos adiante. */
    private void moveStackNear(ParanoiaEvent ev) {
        int x = ev.x();
        int y = ev.y();
        int z = ev.z();

        int height = 0;
        while (height < 4 && world.isSolid(x, y + height, z)) {
            height++;
        }
        if (height == 0) {
            block(x, y, z, BlockType.RUBBLE);
            return;
        }
        BlockType top = world.get(x, y + height - 1, z);
        for (int i = 0; i < height; i++) {
            world.setInternal(x, y + i, z, null);
        }

        int nx = x + (random.nextBoolean() ? 2 : -2);
        int nz = z + (random.nextBoolean() ? 2 : -2);
        int ny = world.surfaceY(nx, nz);
        for (int i = 0; i < height; i++) {
            world.setInternal(nx, ny + i, nz, i == height - 1 ? top : BlockType.STONE);
        }
    }

    /** Fecha um vão de 1 bloco de largura que o jogador já atravessou. */
    private void closeOpeningNear(ParanoiaEvent ev) {
        int x = ev.x();
        int y = ev.y();
        int z = ev.z();
        if (world.isSolid(x, y, z) || world.isSolid(x, y + 1, z)) {
            return;
        }
        // Só fecha se houver "batente" dos dois lados: é uma porta, não um campo.
        boolean leftFrame = world.isSolid(x - 1, y, z) || world.isSolid(x - 1, y + 1, z);
        boolean rightFrame = world.isSolid(x + 1, y, z) || world.isSolid(x + 1, y + 1, z);
        if (leftFrame || rightFrame) {
            world.setInternal(x, y, z, BlockType.PANEL);
            world.setInternal(x, y + 1, z, BlockType.PANEL);
        } else {
            // Sem batente: planta entulho baixo, como se algo tivesse caído.
            world.setInternal(x, y, z, BlockType.RUBBLE);
        }
    }

    private void plantFragment(ParanoiaEvent ev, List<LoreFragment> fragments) {
        LoreFragment[] canon = LoreFragment.canonical();
        if (nextFragmentIndex >= canon.length) {
            return;
        }
        LoreFragment base = canon[nextFragmentIndex++];
        LoreFragment planted = new LoreFragment(base.id(), base.body(), base.surface(),
                ev.x(), ev.y(), ev.z(), random.nextFloat() * 360f);
        fragments.add(planted);
        log.add("um papel apareceu");
        if (observer != null) {
            observer.onFragmentRevealed(planted);
        }
    }

    /** Repete a última construção do jogador, deslocada e torta. */
    private void echoStructureNear(ParanoiaEvent ev) {
        int x = ev.x();
        int z = ev.z();
        int y = world.surfaceY(x, z);
        // Um "eco" é sempre uma torre de 3, com o topo deslocado: cópia malfeita.
        world.setInternal(x, y, z, BlockType.EMBER);
        world.setInternal(x, y + 1, z, BlockType.EMBER);
        world.setInternal(x, y + 2, z, BlockType.EMBER);
        world.setInternal(x + 1, y + 3, z, BlockType.EMBER);
    }

    private void block(int x, int y, int z, BlockType type) {
        if (world.inBounds(x, y, z)) {
            world.setInternal(x, y, z, type);
        }
    }

    // ------------------------------------------------------------------
    // Ajuda para o HUD/áudio
    // ------------------------------------------------------------------

    /** Distância do evento mais próximo ainda pendente (−1 se não houver). */
    public float nearestPendingDistance(Vector3 eyePos) {
        float best = -1f;
        for (ParanoiaEvent ev : pending) {
            float dx = ev.x() - eyePos.x;
            float dy = ev.y() - eyePos.y;
            float dz = ev.z() - eyePos.z;
            float d = (float) Math.sqrt(dx * dx + dy * dy + dz * dz);
            if (best < 0f || d < best) {
                best = d;
            }
        }
        return best;
    }

    /** Direção (unitaria) do evento pendente mais próximo, ou null. */
    public Vector3 nearestPendingDirection(Vector3 eyePos, Vector3 out) {
        float best = Float.MAX_VALUE;
        ParanoiaEvent pick = null;
        for (ParanoiaEvent ev : pending) {
            float dx = ev.x() - eyePos.x;
            float dy = ev.y() - eyePos.y;
            float dz = ev.z() - eyePos.z;
            float d = dx * dx + dy * dy + dz * dz;
            if (d < best) {
                best = d;
                pick = ev;
            }
        }
        if (pick == null) {
            return null;
        }
        return out.set(pick.x() - eyePos.x, pick.y() - eyePos.y, pick.z() - eyePos.z).nor();
    }

    public void clearLog() {
        log.clear();
    }
}
