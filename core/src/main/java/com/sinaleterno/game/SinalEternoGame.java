package com.sinaleterno.game;

import com.badlogic.gdx.Application;
import com.badlogic.gdx.Game;
import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.Input;
import com.sinaleterno.game.screens.GameScreen;

/**
 * Ponto de entrada portável de SINAL ETERNO.
 *
 * <p>Um {@link Game} mínimo: a Etapa 2 tem uma única tela jogável
 * ({@link GameScreen}). O menu, a pausa narrativa e as telas de
 * fita entram depois, sobre esta mesma estrutura.</p>
 */
public class SinalEternoGame extends Game {

    private GameScreen gameScreen;

    @Override
    public void create() {
        Gdx.app.setLogLevel(Application.LOG_INFO);
        Gdx.app.log("SinalEterno", "Receptor em linha. Protocolo "
                + GameConfig.PROTOCOL + ".");

        // BACK é do jogo, não do sistema: o Android só "volta" se o jogo deixar.
        Gdx.input.setCatchKey(Input.Keys.BACK, true);

        gameScreen = new GameScreen();
        setScreen(gameScreen);
    }

    @Override
    public void pause() {
        super.pause();
        Gdx.app.log("SinalEterno", "Sinal perdido (pause).");
    }

    @Override
    public void resume() {
        super.resume();
        Gdx.app.log("SinalEterno", "Sinal recapturado (resume).");
    }

    @Override
    public void dispose() {
        if (gameScreen != null) {
            gameScreen.dispose();
        }
        super.dispose();
    }
}
