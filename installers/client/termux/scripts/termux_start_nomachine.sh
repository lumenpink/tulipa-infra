#!/usr/bin/env bash
# Script para iniciar o servidor gráfico X11 (Termux:X11) rodando APENAS o NoMachine (sem i3wm local)
# Isso previne que teclas de atalho ($mod / Super) sejam interceptadas pelo i3 local em vez de repassadas ao i3 remoto.

echo "Stopping any existing Termux-X11, i3 or NoMachine sessions..."
pkill -9 -x termux-x11 || true
pkill -9 -x i3 || true
pkill -9 -x nxplayer || true
pkill -9 -x nxplayer.bin || true
TMP_DIR_PATH="${TMPDIR:-/tmp}"
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1 "${TMP_DIR_PATH}/.X1-lock" "${TMP_DIR_PATH}/.X11-unix/X1" 2>/dev/null || true
sleep 1

echo "Configuring display environment..."
export DISPLAY=:1
export PULSE_SERVER=127.0.0.1

# Start the Termux-X11 server in the background
echo "Starting Termux-X11 server..."
termux-x11 :1 -ac -listen tcp &

# Wait for the X11 server to initialize
echo "Waiting for X11 server..."
sleep 1.5
xhost + >/dev/null 2>&1 || true

# Load Xresources (DPI, anti-aliasing, etc.)
if [ -f ~/.Xresources ]; then
    echo "Loading X11 resources..."
    xrdb -merge ~/.Xresources
fi

# Launch the Termux:X11 Android Application automatically
echo "Launching Termux:X11 Android App..."
am start --user 0 -n com.termux.x11/com.termux.x11.MainActivity 2>/dev/null || true

# Start lightweight Matchbox Window Manager in background
# Matchbox handles X11 WM hints, maximizes windows automatically and DOES NOT intercept $mod key
echo "Starting Matchbox Window Manager..."
proot-distro login --shared-tmp debian -- env DISPLAY=:1 matchbox-window-manager -use_titlebar no >/dev/null 2>&1 &
sleep 1

# Start NoMachine Client (nxplayer)
echo "Starting NoMachine Client (nxplayer)..."
if command -v nxplayer >/dev/null 2>&1; then
    nxplayer > /dev/null 2>&1
else
    echo "Erro: nxplayer não encontrado no PATH!" >&2
    exit 1
fi

echo "NoMachine fechado. Encerrando servidor X11..."
pkill -9 -x termux-x11 || true
