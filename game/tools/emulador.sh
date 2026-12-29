#!/bin/bash
# Instala o APK no emulador, abre, toca em "Subir o farol" e imprime as telas no log (base64).
adb install out/teste.apk || exit 1
adb logcat -c
adb shell monkey -p io.github.coca69643.marebrava -c android.intent.category.LAUNCHER 1
sleep 45
adb exec-out screencap -p > abertura.png
size=$(identify -format '%w %h' abertura.png); echo "tela: $size"
read -r w h <<< "$size"
adb shell input tap $((w * 344 / 1280)) $((h * 307 / 576))
sleep 30
adb exec-out screencap -p > jogo.png
for f in abertura jogo; do
  convert $f.png -resize 800x -quality 62 $f.jpg
  echo "INICIO-$f"; base64 -w 4000 $f.jpg; echo "FIM-$f"
done
adb logcat -d | grep -iE 'godot|FATAL|AndroidRuntime' | grep -viE 'Choreographer' | tail -40
adb shell pidof io.github.coca69643.marebrava && echo "JOGO-ABERTO" || echo "JOGO-FECHOU"
