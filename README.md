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
| **Versão** | `0.1.0-etapa3` |

A história completa, os habitantes do mundo, o Protocolo 118:1 e os três finais
estão em **[LORE.md](LORE.md)**. Leia antes de propor qualquer sistema novo: o
Apêndice B é um checklist obrigatório.

---

## Etapa 1 — fundação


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

## Etapa 2 — controles e câmera em primeira pessoa

Detalhes completos em **[docs/CONTROLES.md](docs/CONTROLES.md)**.

- **Câmera com corpo**: olhar suavizado + respiração + head-bobbing, todos
  escalando com a **Sintonia** (o "sanidade" do lore). Micro-tremor entra
  acima de `0.55`; agachar abaixa os olhos de 1,68 m para 1,02 m.
- **Analógico flutuante** no canto inferior esquerdo, com deadzone, ponteiro
  dedicado (multi-touch real) e **correr alternável com fôlego** (exaustão
  custa velocidade e soma tensão) e **agachar** que respeita teto baixo.
- **Metade direita inteira** gira a câmera por arrasto; toque curto é "escutar".
- **Quatro botões mínimos** à direita: pular, quebrar/interagir, colocar e a
  **Lâmpada de Ensaio** (fonte de luz do estúdio: ilumina, não protege, e a
  carga acaba sem aviso).
- **Cena necessária**: mundo 48×16×48 determinístico, mesclagem por face
  exposta, neblina de estúdio, camada de sinal (grão/vinheta/rasgo) e HUD
  narrativo sem barras de vida.

```
core/src/main/java/com/sinaleterno/game/
├── camera/   FirstPersonCamera, TensionState
├── world/    BlockWorld, Chunk, BlockType, Noise (geração de estúdio)
├── gfx/      ChunkRenderer (face culling+orçamento), StudioEnvironment (2 shaders)
├── horror/   Sanity, ParanoiaDirector, ParanoiaEvent, LoreFragment
├── audio/    StudioAudio (síntese em tempo real, espacializado)
├── input/    TouchControls (analógico, botões, arrasto, inspeção)
├── player/   Player (AABB, gravidade, fôlego, lâmpada, raycast DDA)
├── ui/       Hud (geometria + legenda + cartão de fragmento)
└── screens/  GameScreen (cena → FBO → sinal → HUD)
```

---

## Etapa 3 — mundo voxel, atmosfera e build

Detalhes em **[docs/ETAPA3.md](docs/ETAPA3.md)**.

- **Chunks 16×16×96** (mundo 128×96×128), **face culling**, remontagem com
  orçamento de 2 chunks/frame, culling por distância e por frustum.
- **Terreno de estúdio** determinístico (semente `1181`): piso em degraus,
  paredes de painel que terminam sem motivo, pilhas de ensaio em grade, fossos
  e rachaduras. Nada de montanha ou floresta — o mundo é montado.
- **Iluminação por voxel**: luz fria do galpão + Lâmpada de Ensaio com
  atenuação + oclusão por vizinhos. **Neblina densa e reagente** à Sintonia.
- **Sintonia** (`horror/Sanity`) com entradas explícitas — escuridão, silêncio,
  profundidade, construção — e nenhuma "cura".
- **Paranoia sem jumpscare**: eventos só disparam quando o alvo está atrás ou
  fora do cone de 100°. Pilhas mudam de lugar, vãos se fecham, a casa repete
  suas construções tortas.
- **13 fragmentos de lore** plantados no mundo, nunca em cutscene.
- **Áudio 100% sintetizado** em tempo real (22 kHz estéreo): zumbido de 50 Hz,
  estática de rádio, sussurro, passos — espacializados por pan/atenuação.
- **Build**: `signingConfigs.debug` explícito, ABIs por `-Pabis=`, versão única
  em `gradle.properties`, `gdx-freetype` removido. Script de verificação:
  `tools/verify_build.sh`.

---

## Compilar

Pré-requisitos: **JDK 17** e **Android SDK 35** (ver
[ANDROID_SDK_NOTE.md](ANDROID_SDK_NOTE.md)).

```bash
export ANDROID_HOME="$HOME/Android/Sdk"     # ou local.properties com sdk.dir
echo "sdk.dir=$ANDROID_HOME" > local.properties

./tools/verify_build.sh                     # verifica JDK/SDK e compila o APK
#  saída: android/build/outputs/apk/debug/android-debug.apk
adb install -r android/build/outputs/apk/debug/android-debug.apk

# atalhos
./gradlew :core:compileJava                 # só o núcleo (não precisa de SDK)
./gradlew :android:assembleDebug -Pabis=x86_64   # APK só para emulador
```

> **Status do build nesta etapa:** o APK **não** foi compilado no ambiente de
> desenvolvimento do agente (sem JVM, sem Android SDK, sem acesso ao Maven
> Central). O passo a passo da auditoria feita no lugar, e o que ela NÃO cobre,
> está em [docs/ETAPA3.md](docs/ETAPA3.md) §3.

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
7. **Nenhum asset de terceiros.** Nem textura, nem sample de áudio: o áudio é
   sintetizado em código (`audio/StudioAudio`).

---

## Próximo passo (Etapa 4 — sugerido)

Atlas de textura de palco pintado, remontagem de chunk em thread separada, e a
primeira criatura: o **Homem de Costas**, que só se move quando o jogador
pisca — com o Teste de Quadro (`ParanoiaDirector.isOutOfFrame`) já pronto para
decidir quando ele pode andar.

---

## Licença

Código e conteúdo originais deste repositório: todos os direitos reservados ao
autor do projeto. Bibliotecas de terceiros mantêm suas licenças
(libGDX: Apache-2.0).
