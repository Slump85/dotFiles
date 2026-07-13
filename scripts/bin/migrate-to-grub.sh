#!/usr/bin/env bash
# =============================================================================
# migrate-to-grub.sh — Migration systemd-boot → GRUB (UEFI/GPT, sans LUKS)
# Usage : ./migrate-to-grub.sh [-n] [-h]
#   -n  Dry-run : affiche ce qui serait fait sans rien modifier
#   -h  Afficher l'aide
#
# Prérequis :
#   - Système UEFI/GPT
#   - Partition EFI montée sur /boot/efi ou /efi
#   - Pas de chiffrement LUKS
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
  echo "  -n  Dry-run — affiche les actions sans rien modifier"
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

hr()  { echo -e "${BLUE}──────────────────────────────────────────────────${NC}"; }
hr2() { echo -e "${YELLOW}══════════════════════════════════════════════════${NC}"; }

run() {
  if $DRY_RUN; then
    log_dry "$*"
  else
    eval "$*"
  fi
}

check_command() { command -v "$1" &>/dev/null; }

confirm() {
  local msg="${1:-Continuer ?}"
  if $DRY_RUN; then return 0; fi
  echo ""
  read -rp "  ${YELLOW}${msg} [o/N]${NC} " REPLY
  [[ "$REPLY" =~ ^[oOyY]$ ]] || { log_info "Annulé."; exit 0; }
}

# ─── En-tête ──────────────────────────────────────────────────────────────────
hr2
echo -e "${BOLD}  🔄 Migration systemd-boot → GRUB (UEFI/GPT)${NC}"
$DRY_RUN && echo -e "  ${MAGENTA}${BOLD}Mode DRY-RUN — aucune modification ne sera effectuée${NC}"
hr2

# ─── Garde-fous ───────────────────────────────────────────────────────────────
log_step "Vérifications préalables"

if [[ $EUID -eq 0 ]]; then
  log_error "Ne pas lancer en root direct — le script utilise sudo."
  exit 1
fi

# Vérification UEFI
if [[ ! -d /sys/firmware/efi ]]; then
  log_error "Système non UEFI détecté (/sys/firmware/efi absent)."
  log_error "Ce script est uniquement pour les systèmes UEFI/GPT."
  exit 1
fi
log_ok "Mode UEFI confirmé"

# Détection de la partition EFI montée
ESP_MOUNT=""
for candidate in /boot/efi /efi /boot; do
  if mountpoint -q "$candidate" 2>/dev/null; then
    # Vérifier que c'est bien une partition EFI (FAT32)
    if findmnt -n -o FSTYPE "$candidate" 2>/dev/null | grep -qi "vfat\|fat"; then
      ESP_MOUNT="$candidate"
      break
    fi
  fi
done

if [[ -z "$ESP_MOUNT" ]]; then
  log_error "Aucune partition EFI (FAT32) montée trouvée."
  log_error "Monte ta partition EFI sur /boot/efi ou /efi avant de continuer."
  log_error "Exemple : mount /dev/sdXY /boot/efi"
  exit 1
fi

ESP_DEVICE=$(findmnt -n -o SOURCE "$ESP_MOUNT")
log_ok "Partition EFI : ${ESP_DEVICE} montée sur ${ESP_MOUNT}"

# Vérifier que systemd-boot est bien actif
if ! bootctl is-installed &>/dev/null && ! [[ -f "${ESP_MOUNT}/EFI/systemd/systemd-bootx64.efi" ]]; then
  log_warn "systemd-boot ne semble pas installé sur cette partition EFI."
  log_warn "Le script continuera quand même l'installation de GRUB."
else
  log_ok "systemd-boot détecté — sera retiré après installation de GRUB"
fi

# Entrée LUKS (sécurité)
if lsblk -o TYPE | grep -q "crypt"; then
  log_warn "Chiffrement LUKS détecté sur une partition."
  log_warn "Ce script ne gère pas LUKS — tu devras configurer manuellement"
  log_warn "GRUB_ENABLE_CRYPTODISK=y dans /etc/default/grub."
  confirm "Continuer quand même ?"
fi

# Vérifier efibootmgr disponible (ou installable)
if ! check_command efibootmgr; then
  log_warn "efibootmgr non trouvé — sera installé avec grub."
fi

log_ok "Vérifications terminées"

# ─── Résumé avant action ──────────────────────────────────────────────────────
log_step "Résumé des actions qui vont être effectuées"

echo ""
echo -e "  ${CYAN}1.${NC} Installer les paquets : ${BOLD}grub efibootmgr${NC}"
echo -e "  ${CYAN}2.${NC} Installer GRUB dans l'ESP : ${BOLD}grub-install${NC} → ${ESP_MOUNT}"
echo -e "  ${CYAN}3.${NC} Générer la configuration : ${BOLD}grub-mkconfig${NC}"
echo -e "  ${CYAN}4.${NC} Vérifier l'entrée EFI GRUB : ${BOLD}efibootmgr${NC}"
echo -e "  ${CYAN}5.${NC} Supprimer systemd-boot : ${BOLD}bootctl remove${NC}"
echo -e "  ${CYAN}6.${NC} Afficher le bilan et rappeler le redémarrage"
echo ""
echo -e "  ${YELLOW}⚠${NC}  Partition EFI : ${BOLD}${ESP_DEVICE}${NC} → ${BOLD}${ESP_MOUNT}${NC}"
echo -e "  ${YELLOW}⚠${NC}  systemd-boot sera supprimé ${BOLD}après${NC} vérification de GRUB"
echo ""

confirm "Lancer la migration ?"

# ─── Étape 1 : Installation des paquets ───────────────────────────────────────
log_step "1/5 — Installation de grub et efibootmgr"

run "sudo pacman -S --needed --noconfirm grub efibootmgr"
log_ok "Paquets installés"

# os-prober optionnel (détection multi-boot)
if lsblk -o PARTTYPE | grep -qi "0fc63daf\|ebd0a0a2" 2>/dev/null; then
  log_info "Autres partitions détectées — installation de os-prober pour le multi-boot"
  run "sudo pacman -S --needed --noconfirm os-prober"
fi

# ─── Étape 2 : grub-install ───────────────────────────────────────────────────
log_step "2/5 — Installation de GRUB dans l'ESP"

log_info "Commande : grub-install --target=x86_64-efi --efi-directory=${ESP_MOUNT} --bootloader-id=GRUB"

run "sudo grub-install \
  --target=x86_64-efi \
  --efi-directory=${ESP_MOUNT} \
  --bootloader-id=GRUB \
  --recheck"

if ! $DRY_RUN; then
  # Vérifier que le fichier .efi a bien été créé
  GRUB_EFI="${ESP_MOUNT}/EFI/GRUB/grubx64.efi"
  if [[ -f "$GRUB_EFI" ]]; then
    log_ok "GRUB EFI installé : ${GRUB_EFI}"
  else
    log_error "Le fichier grubx64.efi est introuvable après installation !"
    log_error "NE PAS supprimer systemd-boot — diagnostique avec : ls ${ESP_MOUNT}/EFI/"
    exit 1
  fi
fi

# ─── Étape 3 : grub-mkconfig ──────────────────────────────────────────────────
log_step "3/5 — Génération de /boot/grub/grub.cfg"

# Activer os-prober si installé
if check_command os-prober; then
  if ! $DRY_RUN; then
    if ! grep -q "^GRUB_DISABLE_OS_PROBER=false" /etc/default/grub; then
      log_info "Activation de os-prober dans /etc/default/grub"
      sudo sed -i 's/^#*GRUB_DISABLE_OS_PROBER=.*/GRUB_DISABLE_OS_PROBER=false/' /etc/default/grub
      # Ajouter la ligne si elle n'existe pas
      if ! grep -q "GRUB_DISABLE_OS_PROBER" /etc/default/grub; then
        echo "GRUB_DISABLE_OS_PROBER=false" | sudo tee -a /etc/default/grub > /dev/null
      fi
    fi
  else
    log_dry "sed -i 's/GRUB_DISABLE_OS_PROBER/.../' /etc/default/grub"
  fi
fi

run "sudo grub-mkconfig -o /boot/grub/grub.cfg"

if ! $DRY_RUN; then
  if [[ -f /boot/grub/grub.cfg ]]; then
    ENTRY_COUNT=$(grep -c "menuentry " /boot/grub/grub.cfg 2>/dev/null || echo 0)
    log_ok "grub.cfg généré — ${ENTRY_COUNT} entrée(s) de boot détectée(s)"
    echo ""
    echo -e "  ${CYAN}Entrées de boot :${NC}"
    grep "menuentry " /boot/grub/grub.cfg | grep -v "^#" | head -10 | while read -r line; do
      echo -e "    ${GREEN}•${NC} $line"
    done
  else
    log_error "grub.cfg introuvable après grub-mkconfig !"
    exit 1
  fi
fi

# ─── Étape 4 : Vérification entrée EFI ───────────────────────────────────────
log_step "4/5 — Vérification de l'entrée UEFI"

if ! $DRY_RUN; then
  if check_command efibootmgr; then
    echo ""
    echo -e "  ${CYAN}Entrées UEFI enregistrées :${NC}"
    efibootmgr | while read -r line; do
      if echo "$line" | grep -qi "grub"; then
        echo -e "    ${GREEN}✔${NC} $line  ${GREEN}← GRUB${NC}"
      elif echo "$line" | grep -qi "linux\|arch\|systemd\|loader"; then
        echo -e "    ${YELLOW}•${NC} $line"
      else
        echo -e "    ${CYAN}•${NC} $line"
      fi
    done

    echo ""
    if ! efibootmgr | grep -qi "grub"; then
      log_error "L'entrée GRUB n'apparaît PAS dans efibootmgr !"
      log_error "NE PAS supprimer systemd-boot — vérifie grub-install manuellement."
      exit 1
    fi
    log_ok "Entrée GRUB confirmée dans le firmware UEFI"
  else
    log_warn "efibootmgr non disponible — vérification manuelle recommandée"
  fi
else
  log_dry "efibootmgr -v  (vérification entrée GRUB)"
fi

# ─── Point de non-retour ──────────────────────────────────────────────────────
if ! $DRY_RUN; then
  echo ""
  hr2
  echo -e "  ${GREEN}${BOLD}GRUB est installé et enregistré dans le firmware UEFI.${NC}"
  echo -e "  ${YELLOW}L'étape suivante supprime systemd-boot — c'est irréversible sans live USB.${NC}"
  hr2
  confirm "Supprimer systemd-boot maintenant ?"
fi

# ─── Étape 5 : Suppression de systemd-boot ────────────────────────────────────
log_step "5/5 — Suppression de systemd-boot"

# bootctl remove supprime les fichiers EFI de systemd-boot ET l'entrée UEFI
run "sudo bootctl remove"

if ! $DRY_RUN; then
  # Vérifier que l'entrée systemd-boot a disparu
  if efibootmgr | grep -qi "linux boot manager\|systemd"; then
    log_warn "Une entrée systemd-boot est encore visible dans efibootmgr."
    log_warn "Elle sera ignorée au prochain boot car GRUB est prioritaire."
  else
    log_ok "systemd-boot retiré du firmware UEFI"
  fi

  # Supprimer le paquet systemd-boot (inclus dans systemd, on supprime juste les fichiers)
  # Note : systemd-boot fait partie du paquet systemd, on ne peut pas le désinstaller
  # bootctl remove suffit — il retire les fichiers EFI et l'entrée NVRAM
  log_info "Note : systemd-boot fait partie du paquet 'systemd' et ne peut pas"
  log_info "être désinstallé séparément. bootctl remove a retiré ses fichiers EFI"
  log_info "et son entrée NVRAM — il ne sera plus utilisé au démarrage."
fi

# ─── Bilan final ──────────────────────────────────────────────────────────────
hr2
if $DRY_RUN; then
  echo -e "${MAGENTA}${BOLD}  [DRY-RUN] Aucune modification effectuée.${NC}"
  echo -e "  Relance sans -n pour appliquer la migration."
else
  echo -e "${GREEN}${BOLD}  ✅ Migration terminée${NC}"
  echo ""
  echo -e "  ${CYAN}Résumé :${NC}"
  echo -e "    ${GREEN}✔${NC} GRUB installé dans ${ESP_MOUNT}/EFI/GRUB/"
  echo -e "    ${GREEN}✔${NC} grub.cfg généré dans /boot/grub/grub.cfg"
  echo -e "    ${GREEN}✔${NC} Entrée UEFI GRUB enregistrée"
  echo -e "    ${GREEN}✔${NC} systemd-boot supprimé"
  echo ""
  echo -e "  ${YELLOW}${BOLD}⚠  Redémarre maintenant pour valider :${NC}"
  echo -e "     ${BOLD}sudo reboot${NC}"
  echo ""
  echo -e "  ${CYAN}En cas de problème au boot :${NC}"
  echo -e "    • Démarre sur un live USB Arch"
  echo -e "    • Monte ta partition racine et chroot dedans"
  echo -e "    • Relance : grub-install + grub-mkconfig"
  echo -e "    • Ou réinstalle systemd-boot : bootctl install"
fi
hr2
