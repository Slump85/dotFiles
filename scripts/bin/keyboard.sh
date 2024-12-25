#!/usr/bin/env bash

LAYOUT=($(setxkbmap -query | grep layout))

getKeyboardLayout()
{
  LAYOUT=($(setxkbmap -query | grep layout))
  VARIANT=($(setxkbmap -query | grep variant))
  KEYBOARD="${LAYOUT[1]}-${VARIANT[1]}";
  echo $(date) $KEYBOARD >> /var/log/keyboard.log
}

if [[ ${LAYOUT[1]} == 'us' ]]; then
  setxkbmap -layout fr -variant bepo;
elif [[ ${LAYOUT[1]} == 'fr' ]]; then
  setxkbmap -layout us -variant intl;
fi

getKeyboardLayout
