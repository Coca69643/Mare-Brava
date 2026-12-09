package com.sinaleterno.game.android;

import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.view.WindowManager;

import com.badlogic.gdx.backends.android.AndroidApplication;
import com.badlogic.gdx.backends.android.AndroidApplicationConfiguration;
import com.sinaleterno.game.GameConfig;
import com.sinaleterno.game.SinalEternoGame;

/**
 * Backend Android de SINAL ETERNO.
 *
 * <p>Responsabilidades desta classe (e só estas):</p>
 * <ul>
 *   <li>travar o app em paisagem (reforçando o que o manifesto já declara);</li>
 *   <li>entrar em tela cheia imersiva, desenhando atrás dos recortes de tela;</li>
 *   <li>manter a tela acesa enquanto o sinal estiver ativo;</li>
 *   <li>entregar o controle ao núcleo portável {@link SinalEternoGame}.</li>
 * </ul>
 */
public class AndroidLauncher extends AndroidApplication {

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        lockLandscape();
        applyImmersiveFullscreen();
        keepScreenAwake();

        AndroidApplicationConfiguration config = new AndroidApplicationConfiguration();
        // Tela cheia: nunca desenhar barras, nunca escondê-las "preguiçosamente".
        config.useImmersiveMode = true;
        config.hideStatusBar = true;
        config.useAccelerometer = false;   // os controles da Etapa 2 serão gestuais/analógicos
        config.useCompass = false;
        config.useGyroscope = false;
        // Sem WAKE_LOCK: a tela fica acesa por FLAG_KEEP_SCREEN_ON, que não
        // exige permissão nenhuma. O manifesto continua zerado.
        config.useWakelock = false;
        config.numSamples = 0;             // sem MSAA: o grão é intencional, a borda serrilhada também
        config.maxSimultaneousSounds = 24; // camadas de drone + passes + sussurros

        initialize(new SinalEternoGame(), config);
    }

    private void lockLandscape() {
        setRequestedOrientation(android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE);
        getWindow().setFlags(
                WindowManager.LayoutParams.FLAG_FULLSCREEN,
                WindowManager.LayoutParams.FLAG_FULLSCREEN);
    }

    private void keepScreenAwake() {
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }

    private void applyImmersiveFullscreen() {
        View decor = getWindow().getDecorView();

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // Desenhar sob o recorte da câmera frontal: paisagem de borda a borda.
            WindowManager.LayoutParams lp = getWindow().getAttributes();
            lp.layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_ALWAYS;
            getWindow().setAttributes(lp);
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            getWindow().setDecorFitsSystemWindows(false);
            WindowInsetsController controller = decor.getWindowInsetsController();
            if (controller != null) {
                controller.hide(WindowInsets.Type.systemBars());
                controller.setSystemBarsBehavior(
                        WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE);
            }
        } else {
            // API 24..29
            decor.setSystemUiVisibility(
                    View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                            | View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                            | View.SYSTEM_UI_FLAG_FULLSCREEN
                            | View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY);
        }
    }

    @Override
    public void onWindowFocusChanged(boolean hasFocus) {
        super.onWindowFocusChanged(hasFocus);
        // Qualquer roubo de foco do sistema (notificação, gesto) devolve o jogo
        // ao estado imersivo assim que o foco retorna.
        if (hasFocus) {
            applyImmersiveFullscreen();
        }
    }

    @Override
    public void onBackPressed() {
        // O botão "voltar" não pausa o jogo: pausa é um ato do jogador, não do sistema.
        // Na Etapa 2 isso passa a abrir o menu de pausa do próprio jogo.
    }
}
