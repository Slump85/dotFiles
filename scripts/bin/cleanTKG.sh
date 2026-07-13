#!/usr/bin/env bash
# =============================================================================
# clean-tkg.sh — Nettoyage des kernels tkg et modules DKMS orphelins
# Usage : ./clean-tkg.sh [-n] [-h]
#   -n  Dry-run : affiche ce qui serait supprimé sans rien faire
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
NC='\033[0m'

# ─── Options ──────────────────────────────────────────────────────────────────
DRY_RUN=false

usage() {
  echo -e "${BOLD}Usage:${NC} $0 [-n] [-h]"
  echo "  -n  Dry-run — affiche ce qui serait supprimé sans rien modifier"
  echo "  -h  Afficher cette aide"
  exit 0
}

while getopts "nh" opt; do
  case $opt in
    n) DRY_RUN=true ;;
    h) usage ;;
    *) usage ;;
  esac
done

# ─── Fonctions ────────────────────────────────────────────────────────────────
log_step()  { echo -e "\n${BLUE}${BOLD}==> ${NC}${BOLD}$*${NC}"; }
log_ok()    { echo -e "  ${GREEN}✔${NC} $*"; }
log_warn()  { echo -e "  ${YELLOW}⚠${NC} $*"; }
log_error() { echo -e "  ${RED}✖${NC} $*" >&2; }
log_info()  { echo -e "  ${CYAN}ℹ${NC} $*"; }
log_dry()   { echo -e "  ${MAGENTA}[DRY-RUN]${NC} $*"; }

hr() { echo -e "${BLUE}──────────────────────────────────────────────────${NC}"; }

# Exécute une commande ou l'affiche seulement en dry-run
run() {
  if $DRY_RUN; then
    log_dry "$*"
  else
    eval "$*"
  fi
}

check_command() { command -v "$1" &>/dev/null; }

# ─── Garde-fous ───────────────────────────────────────────────────────────────
hr
echo -e "${BOLD}  🧹 Nettoyage kernels tkg + DKMS orphelins${NC}"
$DRY_RUN && echo -e "  ${MAGENTA}${BOLD}Mode DRY-RUN activé — aucune modification ne sera effectuée${NC}"
hr

if [[ $EUID -eq 0 ]]; then
  log_error "Ne pas lancer en root direct. Le script utilise sudo au besoin."
  exit 1
fi

check_command pacman  || { log_error "pacman introuvable."; exit 1; }
check_command dkms    || { log_warn "dkms non installé — étape DKMS ignorée."; }
check_command depmod  || { log_warn "depmod non trouvé."; }

# ─── Étape 1 : Diagnostic ─────────────────────────────────────────────────────
log_step "Diagnostic — état actuel du système"

# Kernels installés via pacman
echo -e "\n  ${CYAN}Kernels installés (pacman) :${NC}"
pacman -Qs linux | grep -E "^local/linux" | while read -r line; do
  echo -e "    ${CYAN}•${NC} $line"
done

# Paquets tkg encore enregistrés dans pacman
TKG_PKGS=()
mapfile -t TKG_PKGS < <(pacman -Qq | grep -i tkg 2>/dev/null || true)

echo -e "\n  ${CYAN}Paquets tkg dans pacman :${NC}"
if [[ ${#TKG_PKGS[@]} -eq 0 ]]; then
  log_ok "Aucun paquet tkg trouvé dans pacman."
else
  for p in "${TKG_PKGS[@]}"; do
    echo -e "    ${YELLOW}•${NC} $p"
  done
fi

# Répertoires de modules installés
echo -e "\n  ${CYAN}Répertoires dans /usr/lib/modules :${NC}"
for dir in /usr/lib/modules/*/; do
  kernel=$(basename "$dir")
  if pacman -Qo "$dir" &>/dev/null; then
    echo -e "    ${GREEN}✔${NC} $kernel  ${GREEN}(géré par pacman)${NC}"
  else
    echo -e "    ${YELLOW}⚠${NC} $kernel  ${YELLOW}(orphelin — non géré par pacman)${NC}"
  fi
done

# Entrées DKMS
echo -e "\n  ${CYAN}Modules DKMS enregistrés :${NC}"
if check_command dkms; then
  dkms status 2>/dev/null | while read -r line; do
    echo -e "    ${CYAN}•${NC} $line"
  done || log_info "Aucune entrée DKMS."
fi

echo ""
if $DRY_RUN; then
  log_info "Dry-run : les étapes suivantes montrent ce qui serait exécuté."
else
  read -rp "  Continuer le nettoyage ? [O/n] " REPLY
  if [[ "$REPLY" =~ ^[nN]$ ]]; then
    log_info "Annulé."
    exit 0
  fi
fi

# ─── Étape 2 : Désinstallation des paquets tkg ────────────────────────────────
log_step "Désinstallation des paquets tkg"

if [[ ${#TKG_PKGS[@]} -eq 0 ]]; then
  log_ok "Aucun paquet tkg à désinstaller."
else
  log_info "${#TKG_PKGS[@]} paquet(s) tkg à supprimer :"
  for p in "${TKG_PKGS[@]}"; do
    echo -e "    ${YELLOW}•${NC} $p"
  done
  echo ""
  # -Rns : supprime + dépendances non utilisées + fichiers de config
  run "sudo pacman -Rns ${TKG_PKGS[*]} --noconfirm"
  log_ok "Paquets tkg désinstallés."
fi

# ─── Étape 3 : Nettoyage des entrées DKMS orphelines ─────────────────────────
log_step "Nettoyage des entrées DKMS orphelines"

if ! check_command dkms; then
  log_warn "dkms non disponible — étape ignorée."
else
  # Kernels encore gérés par pacman (les "valides")
  VALID_KERNELS=()
  mapfile -t VALID_KERNELS < <(ls /usr/lib/modules/ 2>/dev/null | while read -r k; do
    if pacman -Qo "/usr/lib/modules/$k/" &>/dev/null; then echo "$k"; fi
  done)

  # Parcourir toutes les entrées dkms : "module, version: kernel, arch: ..."
  DKMS_ORPHANS=()
  while IFS= read -r line; do
    # Extraire module/version et kernel depuis la ligne dkms status
    # Format typique: "vboxhost/7.2.8_OSE, 6.17.7-273-tkg-eevdf, x86_64: installed"
    module_ver=$(echo "$line" | awk -F', ' '{print $1}' | tr -d ' ')
    kernel_field=$(echo "$line" | awk -F', ' '{print $2}' | tr -d ' ')

    if [[ -z "$module_ver" || -z "$kernel_field" ]]; then
      continue
    fi

    # Vérifier si ce kernel est encore valide
    is_valid=false
    for vk in "${VALID_KERNELS[@]}"; do
      if [[ "$kernel_field" == "$vk" ]]; then
        is_valid=true
        break
      fi
    done

    if ! $is_valid; then
      DKMS_ORPHANS+=("${module_ver}|${kernel_field}")
    fi
  done < <(dkms status 2>/dev/null || true)

  if [[ ${#DKMS_ORPHANS[@]} -eq 0 ]]; then
    log_ok "Aucune entrée DKMS orpheline."
  else
    log_info "${#DKMS_ORPHANS[@]} entrée(s) DKMS orpheline(s) :"
    for entry in "${DKMS_ORPHANS[@]}"; do
      module_ver="${entry%|*}"
      kernel="${entry#*|}"
      echo -e "    ${YELLOW}•${NC} ${module_ver} → kernel ${kernel}"
      run "sudo dkms remove ${module_ver} -k ${kernel} --no-depmod"
    done
    log_ok "Entrées DKMS orphelines supprimées."
  fi
fi

# ─── Étape 4 : Suppression des répertoires /usr/lib/modules orphelins ─────────
log_step "Suppression des répertoires /usr/lib/modules orphelins"

ORPHAN_DIRS=()
for dir in /usr/lib/modules/*/; do
  kernel=$(basename "$dir")
  if ! pacman -Qo "$dir" &>/dev/null; then
    ORPHAN_DIRS+=("$kernel")
  fi
done

if [[ ${#ORPHAN_DIRS[@]} -eq 0 ]]; then
  log_ok "Aucun répertoire orphelin dans /usr/lib/modules."
else
  log_info "${#ORPHAN_DIRS[@]} répertoire(s) orphelin(s) à supprimer :"
  for k in "${ORPHAN_DIRS[@]}"; do
    echo -e "    ${YELLOW}•${NC} /usr/lib/modules/$k"
    run "sudo rm -rf /usr/lib/modules/${k}"
  done
  log_ok "Répertoires orphelins supprimés."
fi

# ─── Étape 5 : Regeneration depmod + initramfs ────────────────────────────────
log_step "Regénération des modules et initramfs"

if $DRY_RUN; then
  log_dry "sudo depmod -a  (pour chaque kernel valide)"
  log_dry "sudo mkinitcpio -P"
else
  # depmod pour chaque kernel encore présent
  for dir in /usr/lib/modules/*/; do
    kernel=$(basename "$dir")
    if pacman -Qo "$dir" &>/dev/null; then
      log_info "depmod pour $kernel..."
      sudo depmod "$kernel"
    fi
  done
  log_ok "depmod terminé."

  log_info "Regénération de tous les initramfs (mkinitcpio -P)..."
  sudo mkinitcpio -P
  log_ok "Initramfs régénérés."
fi

# ─── Étape 6 : Mise à jour du bootloader GRUB ─────────────────────────────────
log_step "Mise à jour du bootloader"

if check_command grub-mkconfig; then
  run "sudo grub-mkconfig -o /boot/grub/grub.cfg"
  if ! $DRY_RUN; then
    log_ok "GRUB mis à jour."
    echo -e "\n  ${CYAN}Entrées de boot restantes :${NC}"
    grep "menuentry " /boot/grub/grub.cfg | grep -v "^#" | while read -r line; do
      echo -e "    ${GREEN}•${NC} $line"
    done
  fi
elif check_command bootctl; then
  # systemd-boot
  log_info "systemd-boot détecté."
  run "sudo bootctl update"
  if ! $DRY_RUN; then
    log_ok "systemd-boot mis à jour."
    echo -e "\n  ${CYAN}Entrées boot disponibles :${NC}"
    bootctl list 2>/dev/null | grep "title" | while read -r line; do
      echo -e "    ${GREEN}•${NC} $line"
    done
  fi
else
  log_warn "Ni grub-mkconfig ni bootctl trouvés — mise à jour du bootloader à faire manuellement."
fi

# ─── Bilan ────────────────────────────────────────────────────────────────────
hr
if $DRY_RUN; then
  echo -e "${MAGENTA}${BOLD}  [DRY-RUN] Aucune modification effectuée.${NC}"
  echo -e "  Relance sans -n pour appliquer le nettoyage."
else
  echo -e "${GREEN}${BOLD}  ✅ Nettoyage terminé${NC}"
  echo -e "\n  ${CYAN}Kernels restants :${NC}"
  for dir in /usr/lib/modules/*/; do
    kernel=$(basename "$dir")
    echo -e "    ${GREEN}•${NC} $kernel"
  done
  echo ""
  log_warn "Un redémarrage est recommandé pour valider le nettoyage."
fi
hr
