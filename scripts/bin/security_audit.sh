#!/bin/bash

# Audit de sécurité Arch Linux - Credentials + Services
# Run: sudo bash security_audit.sh

set -e

RED='\033[0;31m'
YELLOW='\033[1;33m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
NC='\033[0m'

REPORT_FILE="/tmp/security_audit_$(date +%Y%m%d_%H%M%S).txt"

log_section() {
    echo -e "\n${BLUE}=== $1 ===${NC}" | tee -a "$REPORT_FILE"
}

log_warning() {
    echo -e "${RED}⚠ $1${NC}" | tee -a "$REPORT_FILE"
}

log_ok() {
    echo -e "${GREEN}✓ $1${NC}" | tee -a "$REPORT_FILE"
}

log_info() {
    echo -e "${YELLOW}ℹ $1${NC}" | tee -a "$REPORT_FILE"
}

echo "Audit de sécurité démarré - $(date)" > "$REPORT_FILE"

# ============= PHASE 1: CREDENTIALS & CLÉS SENSIBLES =============

log_section "1. AUDIT DES CLÉS SSH"

echo "=== Permissions ~/.ssh ===" | tee -a "$REPORT_FILE"
if [ -d ~/.ssh ]; then
    ls -la ~/.ssh | tee -a "$REPORT_FILE"
    
    # Vérifier permissions
    ssh_dir_perm=$(stat -c %a ~/.ssh)
    if [ "$ssh_dir_perm" != "700" ]; then
        log_warning "~/.ssh a permissions $ssh_dir_perm (devrait être 700)"
    else
        log_ok "Permissions ~/.ssh correctes (700)"
    fi
    
    # Vérifier permissions clés privées
    while IFS= read -r -d '' key_file; do
        key_perm=$(stat -c %a "$key_file")
        if [ "$key_perm" != "600" ]; then
            log_warning "$(basename $key_file): permissions $key_perm (devrait être 600)"
        fi
    done < <(find ~/.ssh -name "id_*" ! -name "*.pub" -print0 2>/dev/null)
    
else
    log_info "Pas de ~/.ssh trouvé"
fi

log_section "2. CREDENTIALS EXPOSÉS DANS FICHIERS"

echo "=== Patterns dangereux détectés ===" | tee -a "$REPORT_FILE"

# Chercher les credentials en clair
DANGER_PATTERNS=("password" "api_key" "secret" "token" "passwd" "pwd")

for pattern in "${DANGER_PATTERNS[@]}"; do
    log_info "Cherchant: $pattern"
    
    # Fichiers shell
    grep -ri "$pattern" ~/.bashrc ~/.zshrc ~/.profile 2>/dev/null | grep -v "^#" | while read line; do
        log_warning "$line"
    done
    
    # Fichiers config
    find ~/.config ~/.local -type f \( -name "*.conf" -o -name "*.json" -o -name "*.yaml" -o -name "*.yml" \) 2>/dev/null | while read conf; do
        if grep -qi "$pattern" "$conf" 2>/dev/null; then
            log_warning "$conf contient '$pattern'"
            grep -i "$pattern" "$conf" | head -2 >> "$REPORT_FILE"
        fi
    done
done

log_section "3. FICHIERS .ENV ET SECRETS"

echo "=== .env et fichiers credentials ===" | tee -a "$REPORT_FILE"
find ~ -type f \( -name ".env*" -o -name "*secret*" -o -name "*credential*" \) 2>/dev/null | while read f; do
    log_warning "Fichier trouvé: $f"
done

log_section "4. HISTORIQUE SHELL (dernières 20 lignes avec password)"

echo "=== Potentielles commandes dangereuses ===" | tee -a "$REPORT_FILE"
grep -i "password\|sudo.*-u\|ssh.*@" ~/.bash_history 2>/dev/null | tail -20 >> "$REPORT_FILE"

# ============= PHASE 2: SERVICES & PORTS ACTIFS =============

log_section "5. SERVICES SYSTEMD ACTIFS"

echo "=== Services en cours d'exécution ===" | tee -a "$REPORT_FILE"
systemctl list-units --type=service --state=running --no-pager | tee -a "$REPORT_FILE"

log_section "6. PORTS ÉCOUTANT"

echo "=== Ports actifs (netstat/ss) ===" | tee -a "$REPORT_FILE"
if command -v ss &> /dev/null; then
    ss -tulpn 2>/dev/null | tee -a "$REPORT_FILE"
else
    netstat -tulpn 2>/dev/null | tee -a "$REPORT_FILE"
fi

log_section "7. PROCESSUS ÉCOUTANT SUR LES PORTS"

echo "=== Processus par port ===" | tee -a "$REPORT_FILE"
sudo lsof -i -P -n 2>/dev/null | grep LISTEN | tee -a "$REPORT_FILE"

log_section "8. FIREWALL STATUS"

echo "=== UFW Status ===" | tee -a "$REPORT_FILE"
if command -v ufw &> /dev/null; then
    sudo ufw status verbose 2>/dev/null | tee -a "$REPORT_FILE"
    
    ufw_enabled=$(sudo ufw status | grep -i "active")
    if [ -z "$ufw_enabled" ]; then
        log_warning "UFW est DÉSACTIVÉ"
    else
        log_ok "UFW est actif"
    fi
else
    log_info "UFW non installé"
fi

log_section "9. ACCÈS SUDO SANS PASSWORD"

echo "=== Vérification sudoers ===" | tee -a "$REPORT_FILE"
sudo grep -E "NOPASSWD" /etc/sudoers* 2>/dev/null | while read line; do
    log_warning "Sudo sans password: $line"
done
log_ok "Sudoers vérifié"

log_section "10. UTILISATEURS AVEC SHELL"

echo "=== Utilisateurs actifs ===" | tee -a "$REPORT_FILE"
awk -F: '($7 ~ /bash|zsh|sh$/) {print $1 ":" $3 ":" $7}' /etc/passwd | tee -a "$REPORT_FILE"

log_section "11. MISES À JOUR DISPONIBLES"

echo "=== Pacman updates ===" | tee -a "$REPORT_FILE"
sudo pacman -Qu 2>/dev/null | tee -a "$REPORT_FILE"

log_section "12. RÉSUMÉ DES PROBLÈMES CRITIQUES"

echo "=== À vérifier/corriger ===" | tee -a "$REPORT_FILE"
log_info "1. SSH: vérifier PermitRootLogin no et PasswordAuthentication no"
log_info "2. Firewall: activer UFW si inactif"
log_info "3. Credentials: supprimer tous les fichiers .env/secrets avec credentials"
log_info "4. Services inutiles: désactiver les services non-essentiels"
log_info "5. Mises à jour: lancer sudo pacman -Syu"

echo -e "\n${GREEN}Rapport complet sauvegardé: $REPORT_FILE${NC}"
cat "$REPORT_FILE"
