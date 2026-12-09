# assets do núcleo

Tudo aqui é embalado no APK pelo backend Android
(`android/build.gradle` → `assets.srcDirs = ['assets', '../core/assets']`)
e lido em tempo de execução por `Gdx.files.internal(...)`.

Convenções previstas (Etapa 2 em diante):

```
core/assets/
├── lang/            # textos narrativos, PT-BR como canônico
│   └── pt-br.txt
├── audio/           # drones, fita, chuva, trenas, carimbos
├── fonts/           # fonte osso (bitmap ou .ttf para gdx-freetype)
├── textures/        # atlas de blocos (16x16 escalado, filtro NEAREST)
└── shaders/         # grão, aberração cromática, vinheta do "sinal"
```

Regras:

- **Nada de rede.** Nenhum asset é baixado em tempo de execução.
- **Nada de texto de UI dentro de código.** Vai tudo em `lang/`.
- **Nada de arte derivada de terceiros.** O lore exige originalidade total.
