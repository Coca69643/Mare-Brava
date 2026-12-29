#!/bin/bash
# Instala o APK no emulador, abre, toca em "Subir o farol" e imprime as telas no log (base64).
pkg=io.github.coca69643.marebrava
adb install out/teste.apk || exit 1
diagnostico() {
  echo "DIAG-INICIO $1"
  adb logcat -d -b crash | tail -60
  adb logcat -d | grep -iE 'marebrava|godot|fatal signal|F DEBUG|F libc|am_crash|am_proc_died|Force finishing|lowmemorykiller|EGL_|ANGLE|OpenGL' | tail -90
  echo "DIAG-FIM"
}
adb shell settings put secure immersive_mode_confirmations confirmed
# repete a primeira abertura (dados apagados) várias vezes
for i in $(seq 1 10); do
  adb shell am force-stop $pkg
  adb shell pm clear $pkg >/dev/null
  adb logcat -c
  adb shell monkey -p $pkg -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1
  sleep 25
  if adb shell pidof $pkg >/dev/null; then echo "ABERTURA-$i ok"; else echo "ABERTURA-$i FALHOU"; diagnostico "abertura $i"; fi
done
exit 0
