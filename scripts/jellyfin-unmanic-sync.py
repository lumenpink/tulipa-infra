#!/usr/bin/env python3
"""
jellyfin-unmanic-sync: Monitora sessões ativas no Jellyfin e pausa/retoma o Unmanic
para evitar concorrência de I/O em discos mecânicos durante a reprodução.
"""

import json
import logging
import os
import signal
import sys
import time
import urllib.error
import urllib.request

JELLYFIN_URL = os.environ.get("JELLYFIN_URL", "http://127.0.0.1:8096").rstrip("/")
JELLYFIN_TOKEN = os.environ.get("JELLYFIN_TOKEN", "b01a35070abe471d8fa7f4e1e97cdd5b")
UNMANIC_URL = os.environ.get("UNMANIC_URL", "http://127.0.0.1:8888").rstrip("/")
POLL_INTERVAL = int(os.environ.get("POLL_INTERVAL", "5"))

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s [%(levelname)s] %(message)s",
    datefmt="%Y-%m-%d %H:%M:%S",
)
logger = logging.getLogger("jellyfin-unmanic-sync")

running = True


def handle_signal(sig, frame):
    global running
    logger.info(f"Recebido sinal {sig}, encerrando gracefully...")
    running = False


signal.signal(signal.SIGTERM, handle_signal)
signal.signal(signal.SIGINT, handle_signal)


def get_active_playbacks():
    url = f"{JELLYFIN_URL}/Sessions"
    req = urllib.request.Request(url)
    req.add_header("Authorization", f'MediaBrowser Token="{JELLYFIN_TOKEN}"')
    try:
        with urllib.request.urlopen(req, timeout=4) as response:
            if response.status != 200:
                logger.warning(f"Jellyfin retornou HTTP {response.status}")
                return None
            sessions = json.loads(response.read().decode("utf-8"))
            active = []
            for s in sessions:
                now_playing = s.get("NowPlayingItem")
                play_state = s.get("PlayState", {})
                is_paused = play_state.get("IsPaused", False)
                if now_playing and not is_paused:
                    name = now_playing.get("Name", "Desconhecido")
                    client = s.get("Client", "Desconhecido")
                    device = s.get("DeviceName", "Desconhecido")
                    active.append({"title": name, "client": client, "device": device})
            return active
    except (urllib.error.URLError, TimeoutError, ConnectionResetError) as e:
        logger.debug(f"Erro ao consultar Jellyfin: {e}")
        return None
    except Exception as e:
        logger.warning(f"Exceção inesperada ao consultar Jellyfin: {e}")
        return None


def get_unmanic_status():
    url = f"{UNMANIC_URL}/unmanic/api/v2/workers/status"
    req = urllib.request.Request(url)
    try:
        with urllib.request.urlopen(req, timeout=4) as response:
            if response.status != 200:
                logger.warning(f"Unmanic retornou HTTP {response.status}")
                return None
            data = json.loads(response.read().decode("utf-8"))
            workers = data.get("workers_status", [])
            if not workers:
                return {"count": 0, "all_paused": True, "any_busy": False}
            all_paused = all(w.get("paused", False) for w in workers)
            any_busy = any(not w.get("idle", True) for w in workers)
            return {"count": len(workers), "all_paused": all_paused, "any_busy": any_busy}
    except (urllib.error.URLError, TimeoutError, ConnectionResetError) as e:
        logger.debug(f"Erro ao consultar Unmanic: {e}")
        return None
    except Exception as e:
        logger.warning(f"Exceção inesperada ao consultar Unmanic: {e}")
        return None


def set_unmanic_pause(pause=True):
    endpoint = "pause/all" if pause else "resume/all"
    url = f"{UNMANIC_URL}/unmanic/api/v2/workers/worker/{endpoint}"
    req = urllib.request.Request(url, data=b"", method="POST")
    try:
        with urllib.request.urlopen(req, timeout=4) as response:
            return response.status == 200
    except Exception as e:
        logger.error(f"Falha ao enviar {endpoint} para Unmanic: {e}")
        return False


def main():
    logger.info("Iniciando monitor de sincronização Jellyfin <-> Unmanic...")
    auto_paused = False

    while running:
        playbacks = get_active_playbacks()
        unmanic_status = get_unmanic_status()

        if playbacks is not None and unmanic_status is not None:
            if playbacks:
                # Há reprodução ativa no Jellyfin
                desc = ", ".join([f"'{p['title']}' em {p['client']} ({p['device']})" for p in playbacks])
                if not unmanic_status["all_paused"]:
                    logger.info(f"Reprodução iniciada: {desc}. Pausando Unmanic...")
                    if set_unmanic_pause(True):
                        auto_paused = True
                        logger.info("Unmanic pausado com sucesso.")
                elif not auto_paused:
                    # O Unmanic já estava pausado antes ou foi pausado pelo usuário
                    pass
            else:
                # Não há reproduções ativas
                if auto_paused:
                    if unmanic_status["all_paused"]:
                        logger.info("Nenhuma reprodução ativa detectada. Retomando Unmanic...")
                        if set_unmanic_pause(False):
                            auto_paused = False
                            logger.info("Unmanic retomado com sucesso.")
                    else:
                        # Já foi despausado por fora
                        auto_paused = False

        time.sleep(POLL_INTERVAL)

    logger.info("Monitor finalizado.")


if __name__ == "__main__":
    main()
