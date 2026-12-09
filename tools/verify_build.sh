#!/usr/bin/env bash
# SINAL ETERNO — verificação de build.
#
# Roda na SUA máquina (aqui no sandbox não há JDK nem Android SDK).
# Faz, em ordem, tudo o que pode dar errado antes de "assembleDebug":
#
#   1. confere JAVA_HOME / java 17+
#   2. confere ANDROID_HOME e os pacotes de SDK necessários
#   3. compila só o núcleo (não precisa de Android SDK)
#   4. gera o APK de debug, com assinatura de debug do AGP
#   5. imprime o caminho e o tamanho do APK, e valida o conteúdo
#
# Uso:
#   ./tools/verify_build.sh                 # ABIs de celular (arm64 + armv7)
#   ./tools/verify_build.sh --emulator      # só x86_64 (APK menor, mais rápido)
#   ./tools/verify_build.sh --clean         # limpa antes de compilar

set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

EMULATOR=0
CLEAN=0
for arg in "$@"; do
    case "$arg" in
        --emulator) EMULATOR=1 ;;
        --clean) CLEAN=1 ;;
        *) echo "argumento desconhecido: $arg"; exit 2 ;;
    esac
done

fail() { echo "  ✗ $1"; FAILED=1; }
ok()   { echo "  ✓ $1"; }
FAILED=0

echo "== 1. Java =="
if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/java" ]; then
    JAVA_BIN="$JAVA_HOME/bin/java"
elif command -v java >/dev/null 2>&1; then
    JAVA_BIN="$(command -v java)"
else
    echo "  ✗ java não encontrado. Instale um JDK 17 (ou 21) e exporte JAVA_HOME."
    exit 1
fi
JAVA_VERSION="$("$JAVA_BIN" -version 2>&1 | head -1)"
echo "  $JAVA_BIN"
echo "  $JAVA_VERSION"
if "$JAVA_BIN" -version 2>&1 | grep -qE '"(1\.)?(1[7-9]|[2-9][0-9])'; then
    ok "versão >= 17"
else
    fail "é preciso JDK 17 ou superior (o AGP 8.9 não aceita JDK 11)"
fi

echo "== 2. Android SDK =="
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
if [ -z "$SDK" ] && [ -f local.properties ]; then
    SDK="$(grep -E '^sdk\.dir=' local.properties | cut -d= -f2-)"
fi
if [ -n "$SDK" ] && [ -d "$SDK" ]; then
    ok "SDK em $SDK"
    for pkg in "platforms/android-35" "build-tools/35.0.0" "platform-tools"; do
        if [ -d "$SDK/$pkg" ]; then ok "$pkg"; else fail "falta $pkg (sdkmanager \"$pkg\")"; fi
    done
    if [ -d "$SDK/ndk" ]; then ok "NDK presente (não é necessário: as .so vêm do libGDX)"; fi
else
    fail "ANDROID_HOME/ANDROID_SDK_ROOT não definido e local.properties ausente"
    echo "    echo \"sdk.dir=\$HOME/Android/Sdk\" > local.properties"
fi

echo "== 3. Núcleo (sem Android SDK) =="
./gradlew --console=plain :core:compileJava -q || fail ":core:compileJava falhou"

echo "== 4. APK de debug =="
if [ "$CLEAN" -eq 1 ]; then
    ./gradlew --console=plain clean -q
fi
if [ "$EMULATOR" -eq 1 ]; then
    ./gradlew --console=plain :android:assembleDebug -Pabis=x86_64
else
    ./gradlew --console=plain :android:assembleDebug
fi || fail ":android:assembleDebug falhou (veja o log acima)"

APK="$ROOT/android/build/outputs/apk/debug/android-debug.apk"
echo "== 5. Resultado =="
if [ -f "$APK" ]; then
    SIZE="$(du -h "$APK" | cut -f1)"
    ok "APK: $APK ($SIZE)"
    if command -v unzip >/dev/null 2>&1; then
        echo "  ABIs dentro do APK:"
        unzip -l "$APK" | grep -oE 'lib/[a-z0-9_-]+/' | sort -u | sed 's/^/    /'
        if unzip -l "$APK" | grep -q 'classes.dex'; then ok "classes.dex presente"; else fail "sem classes.dex"; fi
        if unzip -l "$APK" | grep -q 'libgdx.so'; then ok "libgdx.so presente"; else fail "sem libgdx.so"; fi
    fi
    echo
    echo "  Instalar:"
    echo "    adb install -r \"$APK\""
    echo "  (o applicationId de debug é com.sinaleterno.game.dev — convive com a versão final)"
else
    fail "APK não encontrado em $APK"
fi

echo
if [ "$FAILED" -eq 0 ]; then
    echo "TUDO OK."
    exit 0
else
    echo "HÁ FALHAS ACIMA — corrija e rode de novo."
    exit 1
fi
