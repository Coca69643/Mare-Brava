#!/bin/bash
# Instala o APK no emulador, abre, toca em "Subir o farol" e imprime as telas no log (base64).
pkg=io.github.coca69643.marebrava
adb install out/teste.apk || exit 1
adb logcat -c
adb shell settings put secure immersive_mode_confirmations confirmed
adb shell monkey -p $pkg -c android.intent.category.LAUNCHER 1
sleep 45
diagnostico() {   # se o jogo não estiver rodando, guarda o motivo no registro
  echo "DIAG-INICIO $1"
  adb logcat -d -b crash | tail -60
  adb logcat -d | grep -iE 'marebrava|godot|fatal signal|F DEBUG|F libc|am_crash|am_proc_died|Force finishing|lowmemorykiller|EGL_|ANGLE|OpenGL' | tail -90
  echo "DIAG-FIM"
}
adb shell pidof $pkg >/dev/null || diagnostico "depois de abrir"
adb exec-out screencap -p > abertura.png
read -r w h <<< "$(python3 -c 'import struct;d=open("abertura.png","rb").read(24);print(*struct.unpack(">II",d[16:24]))')"
echo "tela: $w x $h"
adb shell input tap $((w * 260 / 1280)) $((h * 317 / 576))
sleep 40
adb exec-out screencap -p > jogo.png
# controles de toque (coordenadas da tela base 1280x576)
px() { echo $(($1 * h / 576)); }
adb shell input swipe $(px 800) $(px 260) $(px 1010) $(px 270) 500
adb shell input swipe $(px 170) $(px 440) $(px 170) $(px 340) 2500
sleep 8   # emulador lento: espera o toque ser solto; o analógico deve voltar ao centro
adb exec-out screencap -p > toque.png
# segura o ataque: o anel de carga deve aparecer no botão
adb shell input swipe $(px 1148) $(px 448) $(px 1148) $(px 448) 9000 &
sleep 7
adb exec-out screencap -p > ataque.png
wait
# chute e pulo
adb shell input tap $(px 992) $(px 499)
sleep 3
adb shell input tap $(px 1190) $(px 290)
sleep 5
adb shell input keyevent 4
sleep 4
adb exec-out screencap -p > pausa.png
for f in abertura jogo toque ataque pausa; do
  python3 -c "from PIL import Image; im=Image.open('$f.png').convert('RGB'); im.resize((800, im.height*800//im.width)).save('$f.jpg', quality=62)"
  echo "INICIO-$f"; base64 -w 3000 $f.jpg; echo "FIM-$f"
done
adb logcat -d | grep -E 'godot|FATAL|AndroidRuntime' | grep -E 'ERROR|FATAL|E godot|E AndroidRuntime|OpenGL' | head -30
echo "erros-de-shader: $(adb logcat -d | grep -cE 'Program linking failed|SHADER ERROR')"
if adb shell pidof $pkg; then echo "JOGO-ABERTO"; else diagnostico "no fim"; echo "JOGO-FECHOU"; exit 1; fi
