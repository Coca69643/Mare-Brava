# SINAL ETERNO

**Sobrevivência em blocos, em primeira pessoa, dentro de um estúdio de TV que
fechou em 1994 — e que nunca parou de gravar.**

> *"Não é necessário responder. Sua presença já é uma resposta."*
> — O Locutor

| | |
|---|---|
| **Título** | SINAL ETERNO |
| **Subtítulo** | uma transmissão de sobrevivência interrompida |
| **Estúdio** | Estúdio Sem Sinal |
| **Plataforma** | Android (paisagem, tela cheia imersiva) |
| **Motor** | libGDX (Java) — núcleo portável + backend Android |
| **Gênero** | Sandbox de blocos em 1ª pessoa × terror psicológico |
| **Versão** | `0.1.0-etapa1` |

A história completa, os habitantes do mundo, o Protocolo 118:1 e os três finais
estão em **[LORE.md](LORE.md)**. Leia antes de propor qualquer sistema novo: o
Apêndice B é um checklist obrigatório.

---

## Etapa 1 — o que existe neste repositório

Esta é a fundação. **Não há motor 3D nem controles ainda** — de propósito.

1. **Limpeza** — o protótipo web anterior (`index.html`, `script.js`,
   `style.css`, `manifest.json`) foi removido. Começo do zero.
2. **Lore** — `LORE.md`, documento canônico original.
3. **Identidade** — nome, paleta, `strings.xml` e ícone adaptativo vetorial
   completo (`mipmap-anydpi-v26` + `drawable/ic_launcher_{background,foreground,monochrome}.xml`)
   e PNGs legados para API 24–25.
4. **Base Android + libGDX** — Gradle com `:core` (Java puro) e `:android`
   (AGP), manifesto travado em paisagem, tela cheia imersiva, launcher que
   sobrevive a roubo de foco.

### Estrutura

```
.
├── LORE.md                     # documento canônico
├── build.gradle                # raiz
├── settings.gradle             # :core + :android
├── gradle.properties           # versões centralizadas
├── gradle/wrapper/             # Gradle 8.13 (wrapper oficial)
├── core/                       # 100% Java portável, zero API Android
│   ├── build.gradle            # libGDX 1.14.2
│   └── src/main/java/com/sinaleterno/game/
│       ├── SinalEternoGame.java    # ApplicationAdapter (esqueleto da Etapa 2)
│       └── GameConfig.java         # título, resolução lógica, protocolo
├── android/                    # backend
│   ├── build.gradle            # compileSdk 35 / minSdk 24 / targetSdk 35
│   ├── proguard-rules.pro
│   └── src/main/
│       ├── AndroidManifest.xml # paisagem, sem permissões, sem rede
│       ├── java/com/sinaleterno/game/android/AndroidLauncher.java
│       └── res/
│           ├── values/{strings,colors,styles}.xml
│           ├── values-en/strings.xml
│           ├── drawable/{splash_breu,ic_launcher_*}.xml
│           ├── mipmap-anydpi-v26/{ic_launcher,ic_launcher_round}.xml
│           ├── mipmap-{m,h,xh,xxh,xxxh}dpi/*.png
│           └── xml/data_extraction_rules.xml
├── tools/generate_icons.py     # rasteriza a MESMA geometria do vetor
└── docs/                       # prévias do ícone (não vão para o APK)
```

---

## Compilar

Pré-requisitos: **JDK 17** e **Android SDK 35** (ver
[ANDROID_SDK_NOTE.md](ANDROID_SDK_NOTE.md)).

```bash
export ANDROID_HOME="$HOME/Android/Sdk"     # ou local.properties com sdk.dir
echo "sdk.dir=$ANDROID_HOME" > local.properties

./gradlew :core:compileJava                 # só o núcleo (não precisa de SDK)
./gradlew :android:assembleDebug            # APK de depuração
adb install -r android/build/outputs/apk/debug/android-debug.apk
```

Versões: Gradle 8.13 · AGP 8.9.1 · libGDX 1.14.2 · Java 17.

---

## Regras de ferro (não negociáveis)

1. **Paisagem e tela cheia sempre.** `screenOrientation="sensorLandscape"` no
   manifesto + `SCREEN_ORIENTATION_SENSOR_LANDSCAPE` + imersão reaplicada em
   `onWindowFocusChanged`. Nenhuma tela do jogo pode ser retrato.
2. **Zero permissões.** Sem rede, sem armazenamento, sem sensores, sem
   `WAKE_LOCK`. Se um recurso futuro precisar de permissão, ele precisa de
   discussão antes.
3. **Zero `localhost`/dependência de servidor.** O jogo é offline por
   definição — e por lore.
4. **O núcleo não conhece o Android.** Toda regra de jogo vive em `:core`.
5. **O 118:1 nunca é explicado.**
6. **Nada de jump scare.** O horror vem de consequência, não de susto.

---

## Próximo passo (Etapa 2)

Motor 3D de blocos (chunked meshing, culling, iluminação quente de estúdio) e
controles de toque em paisagem — com dois botões na borda inferior, analógico
virtual à esquerda e arrasto de câmera à direita, respeitando o "sem HUD
genérico" do lore.

---

## Licença

Código e conteúdo originais deste repositório: todos os direitos reservados ao
autor do projeto. Bibliotecas de terceiros mantêm suas licenças
(libGDX: Apache-2.0).
