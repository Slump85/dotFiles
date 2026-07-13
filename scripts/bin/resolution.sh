#!/usr/bin/env bash

dunstify Information Changement de résolution

res_choisi=$(echo -e "2K\n4K" | rofi -dmenu -i -selected-row 1 -p "Résolution" -config ~/.config/rofi/config-format-screen.rasi)

read -r res_id <<< "${res_choisi}"

if [ "${res_choisi}" = "2K" ]; then
  xrandr --output DP-2 --mode 2560x1440 --pos 0x0 --rotate normal
elif [ "${res_choisi}" = "4K" ]; then
  xrandr --output DP-2 --mode 3840x2160 --pos 0x0 --rotate normal
fi
