#!/bin/env bash
##################################
# Script to move downloaded file 
# into his owned folder
#
# created 2024/11/10
##################################

DOWNLOAD_FOLDER=$HOME/Téléchargements
MOVIE_FOLDER=/media/Stockage/films/Films
EPUB_FOLDER=/media/Stockage/livres
LOG_FILE=/media/Stockage/move.log

# Move epub book
for epub in $DOWNLOAD_FOLDER/*.epub;
do
  echo date $epub >> $LOG_FILE
  mv -v $DOWNLOAD_FOLDER/$epub $EPUB_FOLDER/
done

# Move movies
for movie in $DOWNLOAD_FOLDER/*.mkv;
do
  echo date $movie >> $LOG_FILE
  mv -v $DOWNLOAD_FOLDER/$movie $MOVIE_FOLDER/
done
