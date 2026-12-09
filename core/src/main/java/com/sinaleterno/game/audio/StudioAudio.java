package com.sinaleterno.game.audio;

import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.audio.AudioDevice;
import com.badlogic.gdx.math.MathUtils;
import com.badlogic.gdx.utils.Disposable;

import java.util.ArrayDeque;
import java.util.Random;

/**
 * Áudio do estúdio: <b>sintetizado em tempo real</b>, sem um único arquivo.
 *
 * <p>Por que sintetizar em vez de usar assets:</p>
 * <ul>
 *   <li>o jogo não baixa nada (regra de ferro nº 3 do README) e este projeto
 *       não carrega samples de terceiros;</li>
 *   <li>o som do lore é <i>técnico</i>: zumbido de rede elétrica, fita
 *       passando, estática de rádio fora de estação. Tudo isso é ruído
 *       filtrado + senoides, não música;</li>
 *   <li>um drone contínuo pode reagir à Sintonia sem crossfade nenhum.</li>
 * </ul>
 *
 * <p>Espacialização: cada emissor tem posição no mundo; o ouvinte tem posição
 * e rumo (yaw). O ganho vem da distância, o pan vem do ângulo relativo. Sem
 * HRTF, sem reverb: uma sala de galpão é um filtro passa-baixa, e é o que
 * fazemos no "sussurro".</p>
 *
 * <p>A thread de áudio é <b>daemon</b> e independente do render: se o áudio
 * falhar (emulador sem saída, headless), o jogo continua e o campo
 * {@link #available()} diz ao resto do código para não tentar de novo.</p>
 */
public final class StudioAudio implements Disposable {

    public static final int SAMPLE_RATE = 22050;
    private static final int BLOCK = 512;

    /** Tipos de emissor fixo no cenário. */
    public static final int EMIT_HUM = 0;      // zumbido de quadro elétrico
    public static final int EMIT_STATIC = 1;   // estática de rádio fora de estação
    public static final int EMIT_WHISPER = 2;  // sussurro na parede

    /** Um som pontual (passo, batida, carimbo). */
    public static final int SHOT_STEP = 0;
    public static final int SHOT_STAMP = 1;
    public static final int SHOT_KNOCK = 2;

    private static final int MAX_EMITTERS = 12;

    // --- Estado do ouvinte (escrito pelo jogo, lido pela thread) ---
    private volatile float listenerX, listenerY, listenerZ, listenerYaw;
    private volatile float bedIntensity = 0.25f;
    private volatile float lampHeat = 1f;
    private volatile boolean running = true;

    /** Emissores: array imutável trocado por inteiro (copy-on-write). */
    private volatile Emitter[] emitters = new Emitter[0];

    /** Disparos pontuais aguardando a thread. */
    private final ArrayDeque<Shot> shots = new ArrayDeque<>();

    private AudioDevice device;
    private Thread thread;
    private boolean available;
    private final Random noise = new Random(1181);

    // --- Estado interno da síntese (só a thread toca) ---
    private float humPhase;
    private float subPhase;
    private float hissLp;
    private float staticLp;
    private float whisperLp;
    private double masterGain = 0.65;

    private static final class Emitter {
        final int id;
        final int type;
        final float x, y, z;
        final float gain;

        Emitter(int id, int type, float x, float y, float z, float gain) {
            this.id = id;
            this.type = type;
            this.x = x;
            this.y = y;
            this.z = z;
            this.gain = gain;
        }
    }

    private static final class Shot {
        final int type;
        final float pan;
        final float gain;

        Shot(int type, float pan, float gain) {
            this.type = type;
            this.pan = pan;
            this.gain = gain;
        }
    }

    public StudioAudio() {
        try {
            device = Gdx.audio.newAudioDevice(SAMPLE_RATE, false);
            available = true;
            device.setVolume(1f);
            thread = new Thread(this::loop, "sinal-audio");
            thread.setDaemon(true);
            thread.start();
            Gdx.app.log("StudioAudio", "saída aberta: " + SAMPLE_RATE + " Hz estéreo");
        } catch (Throwable t) {
            // Sem áudio não é motivo para não jogar. O silêncio também é lore.
            available = false;
            Gdx.app.error("StudioAudio", "sem saída de áudio: " + t.getMessage());
        }
    }

    public boolean available() {
        return available;
    }

    public void setListener(float x, float y, float z, float yawDegrees) {
        listenerX = x;
        listenerY = y;
        listenerZ = z;
        listenerYaw = yawDegrees;
    }

    /** 0..1 — o zumbido e o subgrave crescem com a Sintonia. */
    public void setTension(float sanity, boolean lampOn) {
        bedIntensity = MathUtils.clamp(sanity, 0f, 1f);
        lampHeat = lampOn ? 1f : 0f;
    }

    /**
     * Define o conjunto de emissores do cenário. Chamado raramente (ao
     * carregar o mundo, ao acender luzes). Troca o array inteiro.
     */
    public void setEmitters(int count, int[] ids, int[] types,
                            float[] xs, float[] ys, float[] zs, float[] gains) {
        int n = Math.min(Math.min(count, MAX_EMITTERS), ids.length);
        Emitter[] next = new Emitter[n];
        for (int i = 0; i < n; i++) {
            next[i] = new Emitter(ids[i], types[i], xs[i], ys[i], zs[i], gains[i]);
        }
        emitters = next;
    }

    /** Passo do jogador: pan vem do pé de apoio, não da câmera. */
    public void footstep(boolean rightFoot, float intensity) {
        enqueue(SHOT_STEP, rightFoot ? 0.35f : -0.35f, 0.20f * intensity + 0.05f);
    }

    /** Evento fora de quadro: um som na direção em que ele aconteceu. */
    public void distantEvent(float pan, float gain) {
        enqueue(SHOT_KNOCK, pan, gain);
    }

    public void stamp() {
        enqueue(SHOT_STAMP, 0f, 0.5f);
    }

    private void enqueue(int type, float pan, float gain) {
        if (!available) {
            return;
        }
        synchronized (shots) {
            if (shots.size() > 8) {
                shots.pollFirst();   // eventos antigos se perdem: é o desejado
            }
            shots.addLast(new Shot(type, MathUtils.clamp(pan, -1f, 1f),
                    MathUtils.clamp(gain, 0f, 1f)));
        }
    }

    // ------------------------------------------------------------------
    // Thread de síntese
    // ------------------------------------------------------------------

    private void loop() {
        float[] buffer = new float[BLOCK * 2];
        // Estados dos disparos pontuais em curso.
        float[] shotEnv = new float[4];
        float[] shotPan = new float[4];
        float[] shotGain = new float[4];
        int[] shotType = new int[4];
        float shotLp = 0f;

        while (running) {
            java.util.Arrays.fill(buffer, 0f);

            float bed = bedIntensity;
            float lx = listenerX, ly = listenerY, lz = listenerZ;
            float yawRad = listenerYaw * MathUtils.degreesToRadians;
            float fx = -MathUtils.sin(yawRad);
            float fz = MathUtils.cos(yawRad);

            // Consome disparos pendentes (até 4 simultâneos).
            synchronized (shots) {
                int slot = 0;
                while (!shots.isEmpty() && slot < 4) {
                    Shot s = shots.pollFirst();
                    shotType[slot] = s.type;
                    shotPan[slot] = s.pan;
                    shotGain[slot] = s.gain;
                    shotEnv[slot] = 1f;
                    slot++;
                }
            }

            Emitter[] snapshot = emitters;

            for (int i = 0; i < BLOCK; i++) {
                // ---------- Leito: zumbido de rede + fita ----------
                humPhase += 2f * MathUtils.PI * 50f / SAMPLE_RATE;
                if (humPhase > MathUtils.PI2) {
                    humPhase -= MathUtils.PI2;
                }
                float hum = MathUtils.sin(humPhase) * 0.045f
                        + MathUtils.sin(humPhase * 2f) * 0.018f
                        + MathUtils.sin(humPhase * 3f) * 0.008f;
                hum *= 0.55f + bed * 0.75f;

                // Subgrave de tensão: aparece em Sintonia alta, quase inaudível.
                subPhase += 2f * MathUtils.PI * 33f / SAMPLE_RATE;
                if (subPhase > MathUtils.PI2) {
                    subPhase -= MathUtils.PI2;
                }
                float sub = MathUtils.sin(subPhase) * 0.030f * bed * bed;

                // Hiss de fita: ruído branco passado por um pólo.
                float white = noise.nextFloat() * 2f - 1f;
                hissLp += (white - hissLp) * 0.18f;
                float hiss = hissLp * (0.020f + bed * 0.035f);

                // A lâmpada acesa "estabiliza": menos ruído, mais zumbido limpo.
                float lampFactor = 0.7f + lampHeat * 0.3f;

                float left = (hum + sub + hiss * lampFactor);
                float right = left * 0.985f;

                // ---------- Emissores posicionais ----------
                for (int e = 0; e < snapshot.length; e++) {
                    Emitter em = snapshot[e];
                    float dx = em.x - lx;
                    float dy = em.y - ly;
                    float dz = em.z - lz;
                    float dist = (float) Math.sqrt(dx * dx + dy * dy + dz * dz) + 0.001f;
                    float atten = 1f / (1f + dist * dist * 0.006f);
                    if (atten < 0.005f) {
                        continue;
                    }
                    // Pan: projeção no eixo direito da câmera.
                    float rx = fz;
                    float rz = -fx;
                    float pan = (dx * rx + dz * rz) / dist;
                    pan = MathUtils.clamp(pan, -1f, 1f);

                    float sample;
                    if (em.type == EMIT_STATIC) {
                        staticLp += ((noise.nextFloat() * 2f - 1f) - staticLp) * 0.35f;
                        // Estática "respira" devagar: rádio procurando estação.
                        float breathe = 0.6f + 0.4f * MathUtils.sin(
                                (i + humPhase * 40f) * 0.0023f);
                        sample = staticLp * 0.055f * breathe;
                    } else if (em.type == EMIT_WHISPER) {
                        whisperLp += ((noise.nextFloat() * 2f - 1f) - whisperLp) * 0.06f;
                        float syllable = MathUtils.sin((i + 37f) * 0.0131f);
                        syllable = Math.max(0f, syllable);
                        sample = whisperLp * 0.09f * syllable * bed;
                    } else {
                        sample = MathUtils.sin(humPhase) * 0.030f;
                    }

                    float g = sample * atten * em.gain;
                    float gl = g * MathUtils.cos((pan + 1f) * MathUtils.PI * 0.25f);
                    float gr = g * MathUtils.sin((pan + 1f) * MathUtils.PI * 0.25f);
                    left += gl;
                    right += gr;
                }

                // ---------- Disparos pontuais ----------
                for (int s = 0; s < 4; s++) {
                    if (shotEnv[s] <= 0f) {
                        continue;
                    }
                    float env = shotEnv[s];
                    float sig;
                    if (shotType[s] == SHOT_STEP) {
                        // Passo: estalo grave, decaimento rápido.
                        shotLp += ((noise.nextFloat() * 2f - 1f) - shotLp) * 0.10f;
                        sig = shotLp * env * env * 1.6f;
                        shotEnv[s] -= 0.0065f;
                    } else if (shotType[s] == SHOT_STAMP) {
                        // Carimbo: clique seco com cauda metálica.
                        sig = ((noise.nextFloat() * 2f - 1f) * 0.5f
                                + MathUtils.sin(humPhase * 9f) * 0.5f) * env * env;
                        shotEnv[s] -= 0.010f;
                    } else {
                        // Batida distante: duas pancadas graves.
                        float t = 1f - env;
                        sig = MathUtils.sin(t * 40f) * env * env * 0.8f;
                        shotEnv[s] -= 0.0022f;
                    }
                    float g = sig * shotGain[s];
                    left += g * MathUtils.cos((shotPan[s] + 1f) * MathUtils.PI * 0.25f);
                    right += g * MathUtils.sin((shotPan[s] + 1f) * MathUtils.PI * 0.25f);
                }

                // ---------- Saturação suave + master ----------
                buffer[i * 2] = softClip(left * (float) masterGain);
                buffer[i * 2 + 1] = softClip(right * (float) masterGain);
            }

            try {
                device.writeSamples(buffer, 0, buffer.length);
            } catch (Throwable t) {
                running = false;
            }
        }
    }

    /** Tanh aproximada: o áudio nunca estala, mesmo com muitos emissores. */
    private static float softClip(float x) {
        if (x > 3f) {
            return 1f;
        }
        if (x < -3f) {
            return -1f;
        }
        float x2 = x * x;
        return x * (27f + x2) / (27f + 9f * x2);
    }

    @Override
    public void dispose() {
        running = false;
        if (thread != null) {
            try {
                thread.join(400);
            } catch (InterruptedException ignored) {
                Thread.currentThread().interrupt();
            }
            thread = null;
        }
        if (device != null) {
            device.dispose();
            device = null;
        }
        available = false;
    }
}
