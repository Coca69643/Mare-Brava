package com.sinaleterno.game;

import com.badlogic.gdx.ApplicationAdapter;
import com.badlogic.gdx.Gdx;
import com.badlogic.gdx.utils.ScreenUtils;

/**
 * Ponto de entrada portável de SINAL ETERNO.
 *
 * <p>Etapa 1: esta classe apenas prova o encanamento (backend Android -> núcleo
 * libGDX -> orientação/tela cheia). O motor 3D de blocos, os controles e a
 * camada de horror psicológico entram na Etapa 2, sobre esta mesma base.</p>
 */
public class SinalEternoGame extends ApplicationAdapter {

    private boolean firstFrameLogged;

    @Override
    public void create() {
        // A tela cheia imersiva é pedida pelo backend no onCreate; aqui só confirmamos.
        Gdx.app.setLogLevel(com.badlogic.gdx.Application.LOG_INFO);
        Gdx.app.log("SinalEterno", "Receptor em linha. Protocolo " + GameConfig.PROTOCOL + ".");
        Gdx.input.setCatchKey(com.badlogic.gdx.Input.Keys.BACK, true);
    }

    @Override
    public void render() {
        ScreenUtils.clear(0.02f, 0.02f, 0.024f, 1f);
        if (!firstFrameLogged) {
            firstFrameLogged = true;
            Gdx.app.log("SinalEterno", "Primeiro frame: " + Gdx.graphics.getWidth() + "x"
                    + Gdx.graphics.getHeight() + " @ " + Gdx.graphics.getBackBufferScale());
        }
    }

    @Override
    public void resize(int width, int height) {
        // A camada de UI da Etapa 2 recalcula o viewport aqui.
    }

    @Override
    public void pause() {
        Gdx.app.log("SinalEterno", "Sinal perdido (pause).");
    }

    @Override
    public void resume() {
        Gdx.app.log("SinalEterno", "Sinal recapturado (resume).");
    }

    @Override
    public void dispose() {
        // Nenhum recurso persistente ainda.
    }
}
