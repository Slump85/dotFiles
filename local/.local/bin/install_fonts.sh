#!/bin/env bash

# Script d'installation de fonts NERD : JetBrainsMono

tmpDir=$HOME/tmp
cd $HOME
mkdir tmpDir && cd tmpDir
wget https://github.com/ryanoasis/nerd-fonts/releases/download/v3.0.2/JetBrainsMono.zip
unzip JetBrainsMono.zip -d /usr/share/fonts/JetBrainsMono
fc-cache -fv
cd $HOME
rm -rf tmpDir
