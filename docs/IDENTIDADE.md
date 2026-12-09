# Identidade visual — SINAL ETERNO

## Nome

**SINAL ETERNO** — nasce do Protocolo 118:1 e do único castigo da casa: a fita
nunca para de rodar. Não usa *Craft*, *Block*, *Voxel*, *Mine*, *Scary* nem
*Dark*; a palavra é sobre **transmissão**, não sobre matéria.

- Nome completo: `SINAL ETERNO`
- Subtítulo: `uma transmissão de sobrevivência interrompida`
- Estúdio fictício: `Estúdio Sem Sinal`
- Package: `com.sinaleterno.game`
- Application ID de debug: `com.sinaleterno.game.dev`

## Paleta

| Papel | Hex | Uso |
|---|---|---|
| Breu | `#050506` | fundo absoluto, nada é mais escuro que isso |
| Azul-tubo | `#0B1B2A` | monitor ligado, céu noturno, halo |
| Âmbar-fita | `#C99A4B` | o receptor, tochas, única cor "quente" |
| Verde-fósforo | `#7FA89A` | sinal fraco, textos de terminal |
| Osso | `#D9D3C6` | texto antigo, a fenda do ícone |
| Sem-sinal | `#7A1C1C` | vermelho seco — nunca vivo, nunca sangue fresco |
| Chumbo | `#2A2C2E` | bordas, trilhos, ferrugem de estúdio |

## O ícone — "A LENTE PARTIDA"

![Ícone adaptativo — prévia com máscara de launcher](icone-adaptativo-previa.png)

![Ícone legado — sem máscara](icone-sinal-eterno.png)

Leitura do símbolo, de fora para dentro:

1. **Arcos frios** — transmissões anteriores, se apagando.
2. **Aro âmbar com falha** — o receptor sintonizado; o sinal nunca fecha o
   círculo.
3. **Três talhos** — as três emissões do Protocolo 118:1.
4. **O bloco** — o mundo, feito da matéria de outra pessoa, sem chão.
5. **A fenda pálida** — a pupila. O bloco também olha.
6. **Grão** — estática que nunca será limpa.

### Arquivos

| Arquivo | Papel |
|---|---|
| `res/mipmap-anydpi-v26/ic_launcher.xml` | ícone adaptativo (fundo + frente + monocromático) |
| `res/mipmap-anydpi-v26/ic_launcher_round.xml` | variante redonda |
| `res/drawable/ic_launcher_background.xml` | breu, halo de tubo, varredura, vinheta |
| `res/drawable/ic_launcher_foreground.xml` | aro, talhos, bloco, fenda |
| `res/drawable/ic_launcher_monochrome.xml` | versão temática Android 13+ |
| `res/mipmap-*/ic_launcher*.png` | legado API 24–25 (5 densidades) |
| `tools/generate_icons.py` | rasterizador — **mesma geometria** do vetor |

### Zona segura

Todo o desenho cabe num círculo de raio **24 unidades** em torno do centro
`(54, 54)` da viewport de 108dp. Isso garante que a máscara do launcher —
círculo, *squircle*, gota ou qualquer forma de OEM — nunca corte o símbolo.

### Regenerar os PNGs

```bash
pip install pillow
python3 tools/generate_icons.py
```

O gerador usa semente fixa: o grão do ícone é idêntico em toda execução. O
ícone não deve "mudar de humor" entre builds.
