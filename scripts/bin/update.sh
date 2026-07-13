#!/usr/bin/env bash
# =============================================================================
# update-arch.sh — Mise à jour complète d'Arch Linux (pacman + yay)
# Usage : ./update-arch.sh [-v] [-c] [-h]
#   -v  Mode verbose
#   -c  Vérification seule (check), sans mise à jour
#   -h  Afficher l'aide
# =============================================================================

set -euo pipefail

# ─── Couleurs ─────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# ─── Options ──────────────────────────────────────────────────────────────────
VERBOSE=false
CHECK_ONLY=false

usage() {
  echo -e "${BOLD}Usage:${NC} $0 [-v] [-c] [-h]"
  echo "  -v  Mode verbose (affiche les détails pacman/yay)"
  echo "  -c  Vérification seule — affiche les mises à jour disponibles sans les installer"
  echo "  -h  Afficher cette aide"
  exit 0
}

while getopts "vch" opt; do
  case $opt in
    v) VERBOSE=true ;;
    c) CHECK_ONLY=true ;;
    h) usage ;;
    *) usage ;;
  esac
done

# ─── Paquets considérés comme "système" ───────────────────────────────────────
# Kernel, headers, firmware, microcode, outils de base système
SYSTEM_PATTERNS=(
  "^linux$"
  "^linux-[a-z]"       # linux-lts, linux-zen, linux-hardened…
  "^linux-headers"
  "^linux-firmware"
  "^mkinitcpio"
  "^grub$"
  "^systemd$"
  "^systemd-"
  "^glibc$"
  "^gcc-libs$"
  "^amd-ucode$"
  "^intel-ucode$"
  "^base$"
  "^filesystem$"
  "^pacman$"
  "^util-linux$"
  "^coreutils$"
  "^bash$"
  "^shadow$"
  "^pam$"
  "^openssl$"
  "^ca-certificates"
  "^dbus$"
  "^udev$"
  "^kmod$"
)

# ─── Fonctions utilitaires ────────────────────────────────────────────────────
log_step()    { echo -e "\n${BLUE}${BOLD}==> ${NC}${BOLD}$*${NC}"; }
log_ok()      { echo -e "  ${GREEN}✔${NC} $*"; }
log_warn()    { echo -e "  ${YELLOW}⚠${NC} $*"; }
log_error()   { echo -e "  ${RED}✖${NC} $*" >&2; }
log_info()    { echo -e "  ${CYAN}ℹ${NC} $*"; }
log_sys()     { echo -e "  ${MAGENTA}${BOLD}⚡${NC} $*"; }

hr() { echo -e "${BLUE}──────────────────────────────────────────────────${NC}"; }

check_command() {
  command -v "$1" &>/dev/null
}

bytes_to_human() {
  local bytes=$1
  if   (( bytes >= 1073741824 )); then printf "%.2f Go" "$(echo "scale=2; $bytes/1073741824" | bc)"
  elif (( bytes >= 1048576 ));    then printf "%.2f Mo" "$(echo "scale=2; $bytes/1048576" | bc)"
  elif (( bytes >= 1024 ));       then printf "%.2f Ko" "$(echo "scale=2; $bytes/1024" | bc)"
  else printf "%d o" "$bytes"
  fi
}

dir_size_bytes() {
  local result
  result=$(du -sb "$1" 2>/dev/null | awk '{print $1}')
  # Retourner un entier pur (pas de saut de ligne, pas vide)
  if [[ "$result" =~ ^[0-9]+$ ]]; then
    echo "$result"
  else
    echo 0
  fi
}

# Retourne 0 (vrai) si le nom de paquet correspond à un paquet système
is_system_package() {
  local pkg="$1"
  for pattern in "${SYSTEM_PATTERNS[@]}"; do
    if [[ "$pkg" =~ $pattern ]]; then
      return 0
    fi
  done
  return 1
}

# ─── Vérifications préalables ─────────────────────────────────────────────────
hr
echo -e "${BOLD}  🚀 Mise à jour Arch Linux${NC}"
hr

if [[ $EUID -eq 0 ]]; then
  log_error "Ne pas exécuter ce script en root (utilise sudo uniquement si demandé)."
  exit 1
fi

check_command pacman || { log_error "pacman introuvable."; exit 1; }

HAS_YAY=false
if check_command yay; then
  HAS_YAY=true
else
  log_warn "yay non trouvé — seuls les paquets officiels seront vérifiés/mis à jour."
fi

if ! ping -c1 -W3 archlinux.org &>/dev/null; then
  log_warn "Pas de réponse ping vers archlinux.org — connexion réseau peut-être limitée."
fi

# ─── Synchronisation silencieuse des dépôts ───────────────────────────────────
log_step "Synchronisation des dépôts"
sudo pacman -Sy --noconfirm &>/dev/null
log_ok "Dépôts synchronisés"

# ─── Analyse des mises à jour disponibles ────────────────────────────────────
log_step "Analyse des mises à jour disponibles"

# Paquets officiels à mettre à jour (format: nom version_actuelle -> version_dispo)
mapfile -t OFFICIAL_UPGRADES < <(pacman -Qu 2>/dev/null || true)
OFFICIAL_COUNT=${#OFFICIAL_UPGRADES[@]}

# Paquets AUR à mettre à jour
AUR_UPGRADES=()
AUR_COUNT=0
if $HAS_YAY; then
  mapfile -t AUR_UPGRADES < <(yay -Qua 2>/dev/null || true)
  AUR_COUNT=${#AUR_UPGRADES[@]}
fi

TOTAL_COUNT=$(( OFFICIAL_COUNT + AUR_COUNT ))

# ─── Affichage du résumé ──────────────────────────────────────────────────────
echo ""
if [[ $TOTAL_COUNT -eq 0 ]]; then
  log_ok "Système à jour — aucune mise à jour disponible."
  hr
  exit 0
fi

# Séparation paquets système / autres parmi les paquets officiels
SYS_PKGS=()
OTHER_PKGS=()

for line in "${OFFICIAL_UPGRADES[@]}"; do
  pkg_name=$(echo "$line" | awk '{print $1}')
  if is_system_package "$pkg_name"; then
    SYS_PKGS+=("$line")
  else
    OTHER_PKGS+=("$line")
  fi
done

SYS_COUNT=${#SYS_PKGS[@]}

# Résumé global
echo -e "  Mises à jour disponibles : ${BOLD}${TOTAL_COUNT}${NC} au total"
echo -e "    ${CYAN}•${NC} Paquets officiels : ${BOLD}${OFFICIAL_COUNT}${NC}"
$HAS_YAY && echo -e "    ${CYAN}•${NC} Paquets AUR       : ${BOLD}${AUR_COUNT}${NC}"

# Paquets système — mis en avant
if [[ $SYS_COUNT -gt 0 ]]; then
  echo ""
  echo -e "  ${MAGENTA}${BOLD}⚡ ${SYS_COUNT} paquet(s) SYSTÈME à mettre à jour :${NC}"
  for line in "${SYS_PKGS[@]}"; do
    pkg_name=$(echo "$line"  | awk '{print $1}')
    ver_old=$(echo "$line"   | awk '{print $2}')
    ver_new=$(echo "$line"   | awk '{print $4}')
    log_sys "${BOLD}${pkg_name}${NC}  ${RED}${ver_old}${NC} → ${GREEN}${ver_new}${NC}"
  done
fi

# Autres paquets officiels
if [[ ${#OTHER_PKGS[@]} -gt 0 ]]; then
  echo ""
  echo -e "  ${CYAN}Autres paquets officiels (${#OTHER_PKGS[@]}) :${NC}"
  for line in "${OTHER_PKGS[@]}"; do
    pkg_name=$(echo "$line"  | awk '{print $1}')
    ver_old=$(echo "$line"   | awk '{print $2}')
    ver_new=$(echo "$line"   | awk '{print $4}')
    log_info "${pkg_name}  ${RED}${ver_old}${NC} → ${GREEN}${ver_new}${NC}"
  done
fi

# Paquets AUR
if [[ $AUR_COUNT -gt 0 ]]; then
  echo ""
  echo -e "  ${CYAN}Paquets AUR (${AUR_COUNT}) :${NC}"
  for line in "${AUR_UPGRADES[@]}"; do
    pkg_name=$(echo "$line"  | awk '{print $1}')
    ver_old=$(echo "$line"   | awk '{print $2}')
    ver_new=$(echo "$line"   | awk '{print $4}')
    log_info "${pkg_name}  ${RED}${ver_old}${NC} → ${GREEN}${ver_new}${NC}"
  done
fi

echo ""

# Mode -c : on s'arrête ici
if $CHECK_ONLY; then
  hr
  echo -e "  ${CYAN}Mode vérification uniquement (-c) — aucune modification effectuée.${NC}"
  hr
  exit 0
fi

# ─── Confirmation avant de continuer ──────────────────────────────────────────
if [[ $SYS_COUNT -gt 0 ]]; then
  echo -e "  ${MAGENTA}${BOLD}⚡ Attention : des paquets système seront mis à jour (kernel, base…)${NC}"
  echo -e "     Un redémarrage pourra être nécessaire après la mise à jour."
  echo ""
fi

read -rp "  Lancer la mise à jour ? [O/n] " REPLY
if [[ "$REPLY" =~ ^[nN]$ ]]; then
  log_info "Mise à jour annulée."
  exit 0
fi

# ─── Snapshot taille avant nettoyage ─────────────────────────────────────────
PACMAN_CACHE_DIR="/var/cache/pacman/pkg"
YAY_CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/yay"

SIZE_PACMAN_BEFORE=$(dir_size_bytes "$PACMAN_CACHE_DIR")
SIZE_YAY_BEFORE=$(dir_size_bytes "$YAY_CACHE_DIR")

# ─── 1. Mise à jour des paquets officiels ────────────────────────────────────
log_step "Mise à jour des paquets officiels (pacman -Su)"
PACMAN_OPTS="--noconfirm"
$VERBOSE && PACMAN_OPTS=""

if [[ $OFFICIAL_COUNT -gt 0 ]]; then
  # shellcheck disable=SC2086
  sudo pacman -Su $PACMAN_OPTS
  log_ok "$OFFICIAL_COUNT paquet(s) officiel(s) mis à jour"
else
  log_info "Aucun paquet officiel à mettre à jour."
fi

# ─── 2. Mise à jour des paquets AUR (yay) ─────────────────────────────────────
if $HAS_YAY && [[ $AUR_COUNT -gt 0 ]]; then
  log_step "Mise à jour des paquets AUR (yay -Sua)"
  YAY_OPTS="--noconfirm"
  $VERBOSE && YAY_OPTS=""
  # shellcheck disable=SC2086
  yay -Sua $YAY_OPTS
  log_ok "$AUR_COUNT paquet(s) AUR mis à jour"
fi

# ─── 3. Nettoyage du cache pacman ─────────────────────────────────────────────
log_step "Nettoyage du cache pacman"
# Garde 2 versions précédentes de chaque paquet (recommandé)
# Utilise paccache du paquet pacman-contrib
if check_command paccache; then
  log_info "Suppression des versions > 2 avec paccache..."
  sudo paccache -rk2
  log_ok "Cache pacman nettoyé (2 versions conservées)"
else
  log_warn "paccache non trouvé (paquet: pacman-contrib). Nettoyage alternatif avec pacman -Sc..."
  echo "" | sudo pacman -Sc --noconfirm
  log_ok "Cache pacman nettoyé (pacman -Sc)"
fi

# Supprime aussi les paquets désinstallés du cache
log_info "Suppression des paquets désinstallés du cache..."
sudo pacman -Sc --noconfirm &>/dev/null
log_ok "Paquets désinstallés supprimés du cache"

# ─── 4. Nettoyage du cache yay / AUR ─────────────────────────────────────────
if $HAS_YAY; then
  log_step "Nettoyage du cache AUR (yay)"
  # Supprime les builds non installés
  yay -Sc --noconfirm &>/dev/null || true
  log_ok "Cache AUR nettoyé"
fi

# ─── 5. Suppression des orphelins ─────────────────────────────────────────────
log_step "Vérification des paquets orphelins"
ORPHANS=$(pacman -Qdtq 2>/dev/null || true)

if [[ -z "$ORPHANS" ]]; then
  log_ok "Aucun paquet orphelin trouvé."
else
  ORPHAN_COUNT=$(echo "$ORPHANS" | wc -l)
  log_warn "$ORPHAN_COUNT paquet(s) orphelin(s) détecté(s) :"
  echo "$ORPHANS" | while read -r pkg; do
    echo -e "    ${YELLOW}•${NC} $pkg"
  done
  echo
  read -rp "  Supprimer ces orphelins ? [o/N] " REPLY
  if [[ "$REPLY" =~ ^[oOyY]$ ]]; then
    # shellcheck disable=SC2086
    sudo pacman -Rns $ORPHANS --noconfirm
    log_ok "Orphelins supprimés."
  else
    log_info "Orphelins conservés."
  fi
fi

# ─── 6. Vérification des fichiers .pacnew / .pacsave ─────────────────────────
log_step "Vérification des fichiers .pacnew / .pacsave"
PACNEW=$(find /etc -name "*.pacnew" -o -name "*.pacsave" 2>/dev/null | head -20 || true)
if [[ -z "$PACNEW" ]]; then
  log_ok "Aucun fichier .pacnew / .pacsave trouvé."
else
  log_warn "Fichiers de configuration à fusionner manuellement :"
  echo "$PACNEW" | while read -r f; do
    echo -e "    ${YELLOW}•${NC} $f"
  done
  log_info "Utilise 'pacdiff' (paquet: pacman-contrib) pour les gérer."
fi

# ─── Bilan ────────────────────────────────────────────────────────────────────
SIZE_PACMAN_AFTER=$(dir_size_bytes "$PACMAN_CACHE_DIR")
SIZE_YAY_AFTER=$(dir_size_bytes "$YAY_CACHE_DIR")

# Forcer des entiers pour éviter toute erreur arithmétique
SIZE_PACMAN_BEFORE=$(( SIZE_PACMAN_BEFORE + 0 ))
SIZE_PACMAN_AFTER=$(( SIZE_PACMAN_AFTER   + 0 ))
SIZE_YAY_BEFORE=$(( SIZE_YAY_BEFORE       + 0 ))
SIZE_YAY_AFTER=$(( SIZE_YAY_AFTER         + 0 ))

# Protéger contre un résultat négatif (cache plus grand après = 0 libéré)
SAVED_PACMAN=$(( SIZE_PACMAN_BEFORE > SIZE_PACMAN_AFTER ? SIZE_PACMAN_BEFORE - SIZE_PACMAN_AFTER : 0 ))
SAVED_YAY=$(( SIZE_YAY_BEFORE > SIZE_YAY_AFTER         ? SIZE_YAY_BEFORE - SIZE_YAY_AFTER       : 0 ))
SAVED_TOTAL=$(( SAVED_PACMAN + SAVED_YAY ))

hr
echo -e "${GREEN}${BOLD}  ✅ Mise à jour terminée${NC}"
hr
echo -e "  Paquets officiels mis à jour : ${CYAN}${OFFICIAL_COUNT}${NC}"
$HAS_YAY && echo -e "  Paquets AUR mis à jour       : ${CYAN}${AUR_COUNT}${NC}"
echo -e "  Cache pacman libéré          : ${CYAN}$(bytes_to_human "$SAVED_PACMAN")${NC}"
$HAS_YAY && echo -e "  Cache AUR libéré             : ${CYAN}$(bytes_to_human "$SAVED_YAY")${NC}"
echo -e "  Total libéré                 : ${GREEN}${BOLD}$(bytes_to_human "$SAVED_TOTAL")${NC}"

# Avertissement redémarrage si kernel ou systemd mis à jour
REBOOT_NEEDED=false
for line in "${SYS_PKGS[@]}"; do
  pkg_name=$(echo "$line" | awk '{print $1}')
  if [[ "$pkg_name" =~ ^linux($|-) || "$pkg_name" == "systemd" || "$pkg_name" == "glibc" ]]; then
    REBOOT_NEEDED=true
    break
  fi
done

if $REBOOT_NEEDED; then
  echo ""
  echo -e "  ${MAGENTA}${BOLD}⚡ Un redémarrage est recommandé${NC} (kernel / systemd / glibc mis à jour)."
fi
hr
