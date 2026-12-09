package com.sinaleterno.game.world;

/**
 * Ruído determinístico do estúdio.
 *
 * <p>Sem dependência externa e sem estado global mutável: tudo nasce de uma
 * semente e de coordenadas. É o que permite que o mesmo mundo seja gerado de
 * novo, byte a byte, em qualquer aparelho — e que a "memória" da casa seja
 * verificável.</p>
 */
public final class Noise {

    private Noise() {}

    /** Hash inteiro 32 bits (estilo PCG), estável entre plataformas. */
    public static int hash(int x, int y, int z, int seed) {
        int h = seed;
        h = 31 * h + x;
        h = h * 0x27d4eb2d;
        h ^= h >>> 15;
        h = 31 * h + y;
        h = h * 0x27d4eb2d;
        h ^= h >>> 15;
        h = 31 * h + z;
        h = h * 0x27d4eb2d;
        h ^= h >>> 15;
        h ^= h >>> 13;
        return h;
    }

    /** Ruído 2D em [0,1). */
    public static float value2(int x, int z, int seed) {
        return (hash(x, 0, z, seed) & 0x7fffffff) / (float) 0x7fffffff;
    }

    private static float fade(float t) {
        return t * t * t * (t * (t * 6f - 15f) + 10f);
    }

    /**
     * Ruído de valor suavizado 2D. Não é Perlin nem simplex: é o suficiente
     * para terreno de estúdio, que deve parecer <b>montado</b>, não orgânico.
     */
    public static float smooth2(float x, float z, int seed) {
        int xi = (int) Math.floor(x);
        int zi = (int) Math.floor(z);
        float xf = x - xi;
        float zf = z - zi;

        float v00 = value2(xi, zi, seed);
        float v10 = value2(xi + 1, zi, seed);
        float v01 = value2(xi, zi + 1, seed);
        float v11 = value2(xi + 1, zi + 1, seed);

        float u = fade(xf);
        float v = fade(zf);

        float a = v00 + (v10 - v00) * u;
        float b = v01 + (v11 - v01) * u;
        return a + (b - a) * v;
    }

    /** Fractal de 3 oitavas em [0,1). */
    public static float fractal2(float x, float z, int seed, int octaves) {
        float total = 0f;
        float amplitude = 1f;
        float frequency = 1f;
        float norm = 0f;
        for (int i = 0; i < octaves; i++) {
            total += smooth2(x * frequency, z * frequency, seed + i * 1013) * amplitude;
            norm += amplitude;
            amplitude *= 0.5f;
            frequency *= 2.07f;   // 2.07 evita padrões de grade visíveis
        }
        return total / norm;
    }

    /** Ruído 1D (usado para variações de altura e tempos de evento). */
    public static float value1(int x, int seed) {
        return (hash(x, 17, 0, seed) & 0x7fffffff) / (float) 0x7fffffff;
    }

    /** Ruído 3D barato, para bolsões e cavernas. */
    public static float value3(int x, int y, int z, int seed) {
        return (hash(x, y, z, seed) & 0x7fffffff) / (float) 0x7fffffff;
    }
}
