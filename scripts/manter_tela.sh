#!/bin/bash
# Desativa o protetor de tela do X11
xset s off
# Desativa o gerenciamento de energia da tela (DPMS)
xset -dpms
# Impede que a tela fique preta
xset s noblank
# Garante que o gerenciador de energia do XFCE não suspenda por inatividade
xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/blank-on-ac -n -t int -s 0
xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/dpms-on-ac -n -t int -s 0
xfconf-query -c xfce4-power-manager -p /xfce4-power-manager/lid-action-on-ac -n -t int -s 0

echo `date` >> ~/.lastrun-manter_tela
