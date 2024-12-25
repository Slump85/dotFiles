#!/usr/bin/env bash

echo ':: Mise à jour des mirroirs ...'
sudo reflector --country France --age 6 --protocol https --sort rate --save /etc/pacman.d/mirrorlist --verbose

echo ':: Mise à jour du système ...'
sudo pacman -Syyu && yay
