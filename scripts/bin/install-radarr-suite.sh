#!/usr/bin/env bash

yay -S radarr-bin sonarr-bin lidarr-bin prowlarr-bin --needed

sudo systemctl daemon-reload
sudo systemctl enable --now radarr
sudo systemctl enable --now sonarr
sudo systemctl enable --now lidarr
sudo systemctl enable --now prowlarr
