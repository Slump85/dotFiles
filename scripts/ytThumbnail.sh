#!/usr/bin/env bash
# -------------------------------------------------------------
#
# ytThumbnail.sh — Récupère la miniature (thumbnail) d'une vidéo
# YouTube au format JPG via yt-dlp, sans télécharger la vidéo.
#
# Usage : ytThumbnail.sh <url_video_youtube> <dossier_sortie>
#
# -------------------------------------------------------------
set -euo pipefail

# --- Arguments ---
if [ "$#" -ne 2 ]; then
  echo "Usage: $0 <url_video_youtube> <dossier_sortie>" >&2
  exit 1
fi

url="$1"
outdir="$2"

# --- Vérifications ---
for cmd in yt-dlp ffmpeg; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Erreur : '$cmd' n'est pas installé." >&2
    exit 1
  fi
done

# Crée le dossier de réception si nécessaire
mkdir -p "$outdir"

# --- Extraction ---
# --skip-download        : ne télécharge pas la vidéo
# --write-thumbnail      : récupère la miniature
# --convert-thumbnails   : convertit la miniature en JPG (via ffmpeg)
yt-dlp \
  --skip-download \
  --write-thumbnail \
  --convert-thumbnails jpg \
  -o "$outdir/%(title)s.%(ext)s" \
  "$url"
