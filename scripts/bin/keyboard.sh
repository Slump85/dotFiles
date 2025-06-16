#!/usr/bin/env bash

LAYOUT=($(setxkbmap -query | grep layout))
FR_AZERTY="FR (AZERTY)"
FR_BEPO="FR (BEPO)"
US_QWERTY="US (QWERTY)"
LOG_FILE=/var/log/keyboard.log

getKeyboardLayout()
{
  LAYOUT=($(setxkbmap -query | grep layout))
  VARIANT=($(setxkbmap -query | grep variant))
  KEYBOARD="${LAYOUT[1]}-${VARIANT[1]}";
  echo $(date) $KEYBOARD >> $LOG_FILE
}

res_choisi=$(echo -e "$US_QWERTY\n$FR_AZERTY\n$FR_BEPO" | rofi -dmenu -i -selected-row 1 -p "Langue" -config ~/.config/rofi/config-langue-clavier.rasi)

echo $res_choisi >> $LOG_FILE

if [[ $res_choisi == $US_QWERTY ]]; then
  setxkbmap -layout us -variant intl;
elif [[ $res_choisi == $FR_AZERTY ]]; then
  setxkbmap -layout fr;
elif [[ $res_choisi == $FR_BEPO ]]; then
  setxkbmap -layout fr -variant bepo;
fi

getKeyboardLayout
