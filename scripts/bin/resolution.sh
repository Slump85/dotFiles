#!/usr/bin/env bash

dunstify Information Changement de résolution

res_choisi=$(echo -e "HD\n4K" | rofi -dmenu -i -selected-row 1 -p "Résolution")

read -r res_id <<< "${res_choisi}"

if [ "${res_choisi}" = "HD" ]; then
  xrandr --output DVI-D-0 --off --output HDMI-0 --off --output DP-0 --mode 2560x1440 --pos 0x0 --rotate normal --output DP-1 --off
elif [ "${res_choisi}" = "4K" ]; then
  xrandr --output DVI-D-0 --off --output HDMI-0 --off --output DP-0 --mode 3840x2160 --pos 0x0 --rotate normal --output DP-1 --off
fi
