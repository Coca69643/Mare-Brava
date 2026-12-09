# Etapa 3 — Mundo voxel, atmosfera de terror e build

Documento técnico do que mudou, do que foi medido e — importante — do que
**não** pôde ser verificado neste ambiente.

---

## 1. Motor voxel otimizado

### Chunks
`world/Chunk.java`, `world/BlockWorld.java`

- Mundo: **128 × 96 × 128** blocos, em **64 chunks** de **16 × 16** colunas.
- Armazenamento: `byte[]` por chunk (24.576 bytes), índice
  `lx + 16 * (y + 96 * lz)`.
- Alterar um bloco invalida **apenas** o chunk dele e, se estiver na borda,
  o vizinho — porque a face entre chunks também precisa sumir.

### Face culling
`gfx/ChunkRenderer.java`

- Só entra na malha a face que tem **ar do outro lado** (`world.isSolid` na
  direção da face). Num piso fechado isso elimina ~6/7 das faces.
- Vértice = `posição(3) + cor RGBA empacotada(1) + oclusão(1)` — sem UV, sem
  normal: a "textura" desta etapa é cor por face, e a oclusão vem do número de
  vizinhos ocupados (`occlusion()`), não de um lightmap.

### Orçamento por frame
- No máximo **2 chunks remontados por frame** (`MAX_REBUILDS_PER_FRAME`).
  Quebrar um bloco na borda pode sujar 2 chunks; o frame seguinte fecha.
- Chunks além de **72 unidades** não são desenhados: a neblina já os apagou.
- Culling por frustum por AABB de chunk (`camera.frustum.boundsInFrustum`).

### Terreno procedural conectado ao lore
`world/Noise.java` + `BlockWorld.generate()`

O mundo **não** é um planeta: é um cenário montado. A geração tem cinco
camadas, todas determinísticas a partir de `BlockWorld.SEED = 1181`:

| Camada | O que produz | Por que (lore) |
|---|---|---|
| `fractal2(0.021)` | piso em degraus de 1 bloco (12–13) | piso de palco montado, não terreno |
| `fractal2(0.013)` + linha senoidal | paredes de painel retas que **terminam sem motivo** | sobras de montagem do galpão |
| grade `% 23` | pilhas de ensaio idênticas, em grade regular | marcações de cena |
| `fractal2(0.009)` | fossos retangulares de 4 de profundidade | o "porão" do galpão |
| hash 3D | rachaduras de entulho | junções gastas |

Validado numericamente (porte da geração para Python, mesma semente):
**~218.500 blocos sólidos**, piso entre y=11 e y=13, spawn em (64,5; 12; 64,5)
já limpo por `clearSpawnArea()`.

---

## 2. Terror psicológico sem jumpscare

Regra de ouro implementada em um método:
`ParanoiaDirector.isOutOfFrame()`. **Nada acontece na frente do jogador.**

- Um evento só dispara quando o alvo está **atrás** (produto escalar < −0,25)
  ou **fora do cone de 100°** *e* longe o bastante para o detalhe não ser lido.
- Não existe exceção "está na frente mas escondido". Se dá para ver, o mundo
  não mexe.

### Iluminação
`gfx/StudioEnvironment` (fragment shader)

Três termos somados:
1. **luz de estúdio** — halo frio, `0.85 → 0.40` conforme a Sintonia sobe (o
   palco escurece para te ver melhor);
2. **Lâmpada de Ensaio** — atenuação a partir dos olhos, alcance `6 → 18`,
   cor quente, única fonte que o jogador carrega;
3. **oclusão por vizinhos** — 8 vizinhos contados no mesher; canto cercado é
   mais escuro sem nenhum buffer extra.

### Neblina (fog)
Densa e **reagente**: `fogStart 12 → 6`, `fogEnd 66 → 40` conforme a Sintonia.
Ver longe é um privilégio que a casa cobra.

### Sanidade → Sintonia
`horror/Sanity.java`

| Entrada | Efeito |
|---|---|
| escuridão (lâmpada apagada) | `+0,020/s` |
| silêncio (parado) | até `+0,014/s` |
| fosso / porão (y < 10) | `+0,010/s` |
| correr | `+0,006/s` |
| lâmpada acesa | estabiliza em `−0,004/s` **só até 0,30** |
| quebrar bloco | `−0,006` (e menos quanto mais alta a Sintonia) |
| colocar bloco | `+0,022` |
| ler fragmento | `+0,012` |
| olhar fixo em algo | `+0,0015` |

Não existe cura. Existe administração.

### Paranoia
`horror/ParanoiaDirector.java`

| Evento | Efeito no mundo | Quando |
|---|---|---|
| `STACK_MOVED` | pilha de 2–4 blocos removida e remontada 2 passos ao lado | Sintonia baixa |
| `FRAGMENT_BORN` | fragmento de lore nasce numa superfície (até 13) | Sintonia média+ |
| `WALL_CLOSED` | vão de 1 bloco se fecha com painel (só se houver batente) | média+ |
| `ECHO_STRUCTURE` | torre de 3 + topo torto, cópia malfeita do jogador | alta |
| `LAMP_ANSWERED` | luz distante responde (som + tensão) | qualquer |

Intervalo: **26–74 s**, encurtado pela Sintonia em até 35%. Cada evento espera
2,5–8,5 s antes de disparar (para o jogador ter tempo de virar).

### Fragmentos de lore
`horror/LoreFragment.java` — 13 textos originais (`F01`…`F13`), nenhum
explicando o `118:1`. São plantados no mundo pelos eventos, não por cutscene.
Ao chegar a 2,4 unidades, o fragmento abre um cartão em tela cheia; **ler custa
Sintonia**, porque entender é ficar mais perto da casa.

### Áudio espacial
`audio/StudioAudio.java` — **sintetizado em tempo real**, zero arquivos.

- Thread daemon, `AudioDevice` estéreo a **22.050 Hz**, blocos de 512 amostras.
- Leito: zumbido de rede a 50 Hz + harmônicos, subgrave de 33 Hz (aparece com
  Sintonia²), hiss de fita (ruído branco filtrado por um pólo).
- Emissores posicionais no galpão: **hum** (quadro elétrico), **estática**
  (rádio fora de estação, com "respiração" lenta), **sussurro** (perto do
  batente do Protocolo).
- Pan = projeção da direção do emissor no eixo direito da câmera; ganho por
  `1 / (1 + d² · 0,006)`. Sem HRTF, sem reverb.
- Disparos: passo (grave, decai em ~150 ms), batida distante (pan do evento),
  carimbo.
- Saturação `tanh` aproximada: nunca estala, mesmo com 12 emissores.
- **Se a saída de áudio falhar, o jogo continua** — `available()` protege tudo.

---

## 3. Build

### O que foi auditado no `build.gradle`, sem poder executá-lo

| Item | Situação |
|---|---|
| `Gradle 8.13` (wrapper oficial, jar verificado) | ok |
| AGP `8.9.1` declarado em `pluginManagement` | ok — exige Gradle ≥ 8.11 e JDK 17, ambos atendidos |
| `compileSdk 35` / `minSdk 24` / `targetSdk 35` | ok |
| `sourceCompatibility 17` + `coreLibraryDesugaring` | ok |
| `signingConfig signingConfigs.debug` explícito no buildType `debug` | **adicionado nesta etapa** |
| `versionCode`/`versionName` vindos de `gradle.properties` | **corrigido** (antes `versionCode 3` e `gameVersionCode` divergiam) |
| Versão única de projeto via `gradle.ext.gameVersion` | **adicionado** (antes só `:android` recebia versão) |
| ABIs por `-Pabis=` com `abiFilters` + `natives` condicional | **adicionado** (APK de 4 ABIs ficaria ~2x maior) |
| `gdx-freetype` removido do `:core` | **corrigido** — não há fonte TTF e a dependência nativa extra não era usada |
| `Mesh`/`ShaderProgram`/`VertexAttribute`/`FrameBuffer`/`ShapeRenderer` | **auditados linha a linha** contra o fonte 1.14.2 |
| Bug real encontrado na auditoria | `new VertexAttribute(Usage.Generic, 1, false, "a_light")` — esse construtor **não existe**; corrigido |

### O que **não** foi possível fazer

Este ambiente **não tem JVM, não tem Android SDK e não alcança o Maven
Central** (`repo1.maven.org` e `services.gradle.org` bloqueados; só
`github.com`, `api.github.com`, `registry.npmjs.org`, `pypi.org` e
`files.pythonhosted.org`). Tentei, em ordem:

1. `pip jdk4py` → trouxe um **JRE 25** (sem `javac`; `jdk.compiler` não está na
   imagem de módulos, só `java.compiler`).
2. `ToolProvider.getSystemJavaCompiler()` → falha: *"Module jdk.compiler not in
   boot Layer"*.
3. `--add-modules jdk.compiler` → `FindException: Module jdk.compiler not found`.
4. `pip pyjdk` → o wheel baixa o JDK de `cfdownload.adobe.com`, bloqueado.
5. Release oficial do GraalVM (300 MB) → o redirect para
   `release-assets.githubusercontent.com` está bloqueado.

Portanto: **o APK não foi compilado aqui.** O que foi feito no lugar:

- **sintaxe** de todos os 17 arquivos Java validada com parser Java (`javalang`);
- **156 chamadas** de API cruzadas contra as assinaturas extraídas do fonte
  oficial do libGDX 1.14.2 (script em `/tmp/check_api.py`, metodologia descrita
  abaixo);
- **geração do mundo** portada e executada (contagem de blocos, alturas, spawn);
- **lógica de raycast** portada e executada (o alvo do olhar no primeiro frame);
- `tools/verify_build.sh` — script que faz a verificação completa na sua
  máquina e imprime o caminho do APK.

### Como gerar o APK

```bash
export ANDROID_HOME="$HOME/Android/Sdk"
export JAVA_HOME=/caminho/para/jdk-17
echo "sdk.dir=$ANDROID_HOME" > local.properties

./tools/verify_build.sh              # verifica tudo e compila (arm64 + armv7)
./tools/verify_build.sh --emulator   # APK só x86_64, menor e mais rápido

# ou direto:
./gradlew :android:assembleDebug
# saída: android/build/outputs/apk/debug/android-debug.apk
```

Requisitos: **JDK 17+**, **Android SDK 35** (`platforms;android-35`,
`build-tools;35.0.0`, `platform-tools`). O `applicationId` de debug é
`com.sinaleterno.game.dev` — convive com a versão final no mesmo aparelho.

---

## 4. Como a metodologia de verificação funciona

Não tendo compilador, a checagem foi feita em três camadas independentes:

1. **Sintaxe** — `javalang.parse` em todos os `.java`. Pega chave, `;`,
   assinatura malformada, `switch` incompleto.
2. **Assinaturas** — para cada classe do libGDX usada, as assinaturas de
   métodos públicos foram extraídas do **fonte 1.14.2** (tag oficial), e cada
   chamada `var.metodo(...)` no código do jogo foi comparada por nome e
   aridade, com inferência do tipo da variável por declaração e por parâmetro.
   É o que apontou o bug do `VertexAttribute`.
3. **Comportamento** — os algoritmos puros (geração de terreno, raycast DDA)
   foram portados para Python e executados com a mesma semente, comparando
   resultados esperados.

O que **nenhuma** dessas camadas cobre: erros de tipo em expressões, ordem de
inicialização, comportamento em runtime de GL/áudio, e comportamento do AGP.
Esses só o build real resolve — daí o script.

---

## 5. Limites conhecidos desta versão

1. **Sem textura.** Blocos são coloridos por face. O atlas de palco pintado
   (tábuas, gesso, painel com parafusos) é o próximo passo natural.
2. **Remontagem síncrona.** 2 chunks por frame, no thread de render. Em
   aparelhos fracos, o pico de 2 chunks pode causar um frame longo. O caminho
   é mover a remontagem para uma fila em thread separada.
3. **Sem sombra projetada.** Oclusão por vizinhos dá o volume, mas não há
   sombra da lâmpada.
4. **Sem colisão de entidade.** Só o jogador colide; não há criaturas ainda.
5. **Sem persistência.** Sair descarta o mundo. Coerente com o lore,
   provavelmente não com o jogador.
6. **Áudio mono-fonte.** 12 emissores máximos, sem oclusão por parede (o som
   atravessa blocos). Um teste de linha de visão no áudio é o próximo passo.
7. **Sem tela de menu/pausa real.** `ESC`/`Back` alterna um estado de pausa que
   só trava a simulação — não há UI de pausa.
8. **A prévia `docs/hud-etapa3.png` é reconstrução**, não captura de GPU.

---

## 6. Estrutura final do núcleo

```
core/src/main/java/com/sinaleterno/game/
├── GameConfig.java          constantes de identidade e motor
├── SinalEternoGame.java     Game (single screen)
├── camera/
│   ├── FirstPersonCamera.java   olhar + respiração + head-bobbing + roll
│   └── TensionState.java        Sintonia como estado corporal
├── world/
│   ├── BlockType.java           5 matérias com cor por face
│   ├── Noise.java               hash + value noise + fractal (sem dependência)
│   ├── Chunk.java               16×16×96, dirty flag
│   └── BlockWorld.java          128×96×128, geração de estúdio, API de bloco
├── gfx/
│   ├── ChunkRenderer.java       face culling, orçamento, frustum, oclusão
│   └── StudioEnvironment.java   2 shaders (blocos com luz/fog + camada de sinal)
├── horror/
│   ├── Sanity.java              Sintonia: entradas, faixas, deriva
│   ├── ParanoiaEvent.java       evento descartável com condição de disparo
│   ├── ParanoiaDirector.java    decide quando/onde fora de quadro
│   └── LoreFragment.java        13 fragmentos canônicos
├── audio/
│   └── StudioAudio.java         síntese em tempo real + espacialização
├── player/
│   └── Player.java              AABB, gravidade, fôlego, lâmpada, DDA
├── input/
│   └── TouchControls.java       analógico, botões, arrasto, inspeção
├── ui/
│   └── Hud.java                 geometria + texto + cartão de fragmento
└── screens/
    └── GameScreen.java          pipeline completo
```
