#!/usr/bin/env bash
# Script para iniciar o servidor gráfico X11 (Termux:X11) e o i3wm no tablet (Termux)
# Baseado no script funcional start-i3.sh de i3_install_tablet

echo "Stopping any existing Termux-X11 or i3 sessions..."
pkill -9 -x termux-x11 || true
pkill -9 -x i3 || true
TMP_DIR_PATH="${TMPDIR:-/tmp}"
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1 "${TMP_DIR_PATH}/.X1-lock" "${TMP_DIR_PATH}/.X11-unix/X1" 2>/dev/null || true
sleep 1

echo "Configuring display environment..."
export DISPLAY=:1
export XDG_CURRENT_DESKTOP=i3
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

# Start dbus session and i3 Window Manager (redirect output to keep Termux console clean)
echo "Starting i3wm..."
dbus-launch --exit-with-session i3 > /dev/null 2>&1

# Wait for background processes
wait
