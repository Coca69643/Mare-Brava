# Nota de ambiente — SDK Android

Este repositório **não** versiona o Android SDK nem o `local.properties`.
Em qualquer máquina de desenvolvimento:

```bash
# Opção A: via variável de ambiente
export ANDROID_HOME="$HOME/Android/Sdk"
export ANDROID_SDK_ROOT="$ANDROID_HOME"

# Opção B: arquivo local (ignorado pelo git)
echo "sdk.dir=$HOME/Android/Sdk" > local.properties
```

Componentes necessários (SDK Manager):

- `platforms;android-35`
- `build-tools;35.0.0`
- `platform-tools`
- `cmdline-tools;latest`
- JDK 17 (`JAVA_HOME` apontando para o JDK 17)

Depois disso:

```bash
./gradlew :android:assembleDebug
adb install -r android/build/outputs/apk/debug/android-debug.apk
```
