# Etapa 2 — Controles e câmera em primeira pessoa

Documento de referência do que foi implementado, por que cada escolha existe,
e o que **não** foi feito (para não haver surpresa na Etapa 3).

![Layout do HUD em paisagem](hud-etapa2.png)

> A imagem acima é gerada por `tools/preview_layout.py`, que usa as **mesmas
> constantes** de `TouchControls.layout()`. Se um número divergir, a prévia é
> que está errada — e o script deve ser corrigido.

---

## 1. Câmera em primeira pessoa

`core/src/main/java/com/sinaleterno/game/camera/`

### `FirstPersonCamera`
Três camadas somadas antes de um único `camera.update()`:

| Camada | O que faz | Fórmula |
|---|---|---|
| **Olhar** | yaw/pitch suavizados (`LOOK_SMOOTHING = 16`) | interpolação por frame |
| **Respiração** | sobe o peito e inclina o tronco, ciclo próprio | seno de `1.05–2.5 Hz` |
| **Passo** | "oito" lateral + peso vertical no pé de apoio | seno/cosseno em `bobPhase × 2` |

- A fase do passo avança **com a velocidade**, não com o tempo: parado, o ciclo
  cai para `1.1 rad/s`; andando, `5.4`; correndo, `10.6`.
- A respiração **nunca** é sincronizada com o passo. Corpo não é metrônomo.
- O `roll` (giro no eixo do olhar) é limitado a ±3,5°: é o detalhe que faz a
  imagem parecer *um corpo* em vez de *uma câmera presa a um trilho*.
- Acima de `Sintonia > 0.55` entra um **micro-tremor** de ansiedade
  (`0.0035` unidades laterais) que nenhum jogador consegue atribuir a nada.
- Agachado, a altura dos olhos cai de `1.68 m` para `1.02 m`.

### `TensionState`
Substitui "sanidade" pela **Sintonia** (ver `LORE.md` §3.2). Expõe
`bobIntensity() = 0.6 + breath·1.1 + sintonia·0.7` (0,6 parado → ~2,4 ofegante),
usado por todos os sistemas de corpo. Correr mantém a respiração alta;
agachar a reduz em 45%; fôlego zerado nunca deixa o corpo "respirar fundo"
de novo enquanto a Sintonia estiver alta.

---

## 2. HUD de toque (100% paisagem)

`core/src/main/java/com/sinaleterno/game/input/TouchControls.java`

Unidades lógicas: **altura fixa de 720**, largura pela proporção da tela
(`GameConfig.UI_HEIGHT`). Em telas muito estreitas a largura tem piso de
`864` para os botões não saírem da tela.

### Analógico (canto inferior esquerdo)
- **Flutuante**: nasce onde o polegar toca, dentro de uma zona de
  `0.34 × 0.52` da tela. Nunca "escapa" do dedo — se o dedo estica além do
  raio (118), o centro acompanha.
- Deadzone de `0.16`, remapeada para que o alcance continue 0→1.
- Ponteiro dedicado: um segundo dedo na zona **não** rouba o stick.

### Correr (com fôlego)
- Botão **alternável** ao lado do analógico. Alternável e não "segurar" porque
  o dedo que segura é o que precisaria estar girando a câmera.
- Empurrar o analógico além de `0.92` também corre (impulso momentâneo).
- Fôlego: `100`, dreno de `19/s` correndo, regen de `13/s` parado (`7.15/s`
  andando). Zerado, entra em **exaustão**: não corre e arrasta a `2.45 m/s`
  até recuperar `22`. Exaustão soma `+0.22` de tensão — o corpo cobra.

### Agachar
- Botão alternável pequeno, na coluna do correr.
- O corpo manda: `Player.setCrouching()` recusa levantar com teto baixo
  (`hasHeadroom()`), então o jogador nunca "entra" num bloco.
- Agachar reduz velocidade (`1.7 m/s`), altura (`1.12 m`) e a respiração.

### Metade direita = câmera
- Todo o quadrante direito gira a câmera por arrasto (`onLook`).
- **Nenhum botão captura o gesto de arrasto**: os botões só reagem a toque
  *inicial* dentro do próprio aro; o arrasto passa direto.
- Sensibilidade escala com a densidade da tela, para o mesmo gesto girar
  igual em qualquer aparelho.
- Toque curto (`< 26 px` e `< 0.32 s`) é "escutar" — na Etapa 2 só soma um fio
  de Sintonia; na Etapa 3 vira "olhar de perto".
- Multi-touch real: andar e olhar ao mesmo tempo é o padrão, não um extra.

### Botões da direita
Dispostos em duas colunas escalonadas para o polegar alcançar sem soltar o
aparelho, com folga mínima de `2.65 raios` entre centros.

| Botão | Ação | Lore |
|---|---|---|
| **pular** | pulo; agachado, levanta | — |
| **quebrar/interagir** | rompe o bloco sob a mira | cada bloco é matéria lembrada; quebrar reduz a Sintonia |
| **colocar** | põe bloco na face voltada ao jogador | só **matéria do jogador** (`BlockType.EMBER`); construir **aumenta** a Sintonia |
| **lâmpada** | liga/desliga a **Lâmpada de Ensaio** | é o equipamento de luz do estúdio; ilumina, não protege; a carga acaba sem aviso |

Verbos deliberados: nada de "atacar". O jogador não tem arma.

---

## 3. Cena 3D mínima (necessária para os controles existirem)

| Classe | Papel |
|---|---|
| `world/BlockWorld` | cenário 48×16×48 determinístico: laje, painéis de fundo, pilha de ensaio na frente do spawn |
| `world/BlockType` | 5 matérias com cor por face (topo claro, laterais frias, base no breu) |
| `gfx/ChunkMesher` | mescla por face exposta; vértice = `pos3 + cor empacotada` |
| `gfx/StudioEnvironment` | shader de blocos (neblina de estúdio) + shader da **camada de sinal** |
| `player/Player` | AABB contra voxels, eixo por eixo; gravidade; fôlego; Lâmpada; raycast DDA |
| `screens/GameScreen` | pipeline: cena → FBO (½ resolução) → camada de sinal → HUD |

### Camada de sinal (pós-processo)
Grão de fita, dessaturação parcial, aberração nas bordas, vinheta elíptica e
**rasgo de linha** — todos crescendo com `u_tension`. A tensão sentida é
`sintonia·0.8 + spike·0.5 + (1 − lampHeat)·0.25`. Não há jump scare aqui:
o filtro nunca "dá susto", só piora devagar.

---

## 4. Teclado (depuração em desktop)

| Tecla | Ação |
|---|---|
| `WASD` / setas | mover |
| `,` / `.` | girar |
| `Shift` | alternar corrida |
| `C` / `Ctrl` | alternar agachar |
| `Espaço` | pular |
| `E` | quebrar/interagir |
| `Q` | colocar |
| `F` | lâmpada |
| `Esc` / `Back` | pausa do jogo (não sai do app) |

---

## 5. Limites conhecidos desta etapa (honestidade técnica)

1. **Não há atlas de textura.** Blocos são coloridos por face. O lore pede
   textura de palco pintado; fica para a Etapa 3.
2. **A malha é remontada inteira** a cada bloco alterado. Em `48×16×48` isso é
   imperceptível; a partir de mundos maiores, o caminho é chunking por região
   (o laço de `ChunkMesher.emitBlockFaces` já é o mesmo).
3. **Sem áudio.** Os pontos de integração existem (`stepDistance` acumulado,
   `tension.spike()`), mas nenhum som é tocado.
4. **Sem sombra nem oclusão.** A neblina e a cor por face fazem o trabalho de
   profundidade.
5. **Sem persistência.** Sair do jogo descarta o mundo — coerente com o lore,
   mas provavelmente não com o jogador.
6. **A prévia em `docs/hud-etapa2.png` é uma reconstrução**, não uma captura de
   GPU. Este ambiente não tem JVM nem Android SDK; o código foi validado por
   parser Java + auditoria linha a linha contra o fonte do libGDX 1.14.2, mas o
   primeiro build/execução acontece na sua máquina.
