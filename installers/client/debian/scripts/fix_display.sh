#!/usr/bin/env bash

# Script para forçar a re-inicialização física do painel LCD/backlight da GPU Intel (eDP-1)
export DISPLAY="${DISPLAY:-:0}"

xset dpms force off 2>/dev/null || true
sleep 0.5
xset dpms force on 2>/dev/null || true
xset -dpms 2>/dev/null || true
xset s off 2>/dev/null || true
xrandr --output eDP-1 --auto 2>/dev/null || true
