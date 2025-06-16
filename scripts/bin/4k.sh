#!/bin/sh
xrandr --output DP-2 --mode 3840x2160 --pos 0x0 --rotate normal

RESOLUTION=${xdpyinfo | awk '/dimension / {print $2}'}

notify-send 'Résolution choisie : $RESOLUTION'
