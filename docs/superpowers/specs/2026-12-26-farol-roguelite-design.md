# Maré Brava 1.0.3: rogue-lite em 1ª pessoa no farol

## Intenção
Trocar a sobrevivência por um rogue-lite em 1ª pessoa, realista, só em paisagem, feito para celular.
Inspirado (sem copiar) no Project R.I.S.E: subida de andares, três ações de combate, melhorias ganhas
durante a subida, chefe no fim.

## Jogo
Farol antigo numa noite de tempestade, com a maré subindo dentro dele.
5 andares circulares; o 5º é o chefe (o Faroleiro Afogado).
Remo (toque = golpe rápido, segurar = pesado), esquiva, arpão que puxa.
Criaturas: caranguejo gigante, moreia, afogado de escafandro.
Andar limpo: escolher 1 de 3 páginas do diário do faroleiro (melhorias).
Morte volta ao térreo; conchas compram vantagens permanentes.

## Abordagens consideradas
- Motor: Godot 4.7.2 (pedido do usuário). O jogo antigo era WebGL próprio dentro de WebView.
- Renderizador: Compatibility (OpenGL ES 3). Mobile/Forward+ ficam de fora por não rodarem em aparelhos de entrada.
- Realismo: texturas PBR geradas por script + luz de lampião + oclusão nas cores dos vértices.
  Fotogrametria CC0 ficaria melhor, mas não há fonte acessível daqui.
- Criaturas rígidas e segmentadas, animadas por código: convencem sem modelos prontos.

## Desempenho
Cenário unido por material (poucas chamadas de desenho), colisão própria em 2D, níveis de qualidade
automáticos (escala de renderização, sombras, brilho, chuva).

## Fora da 1.0.3
Subida longa (15 andares), cooperativo online, versão web.
