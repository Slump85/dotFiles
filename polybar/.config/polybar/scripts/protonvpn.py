#!/usr/bin/env python3
"""
Widget Proton VPN optimisé pour Polybar

Logique optimisée:
- Affichage: juste un appel léger à 'protonvpn status' (pas d'API)
- Connexion: vérifie l'IP avec retries (3-5 essais max)
- Stockage: cache l'IP pour que l'affichage la relise sans API
- Déconnexion: efface le cache

Cela évite de marteler les API et garde le widget réactif.
"""

import subprocess
import json
import sys
import time
import requests
from pathlib import Path
from xresources import load_colors

# Charge les couleurs depuis les X resources
# Si une couleur n'existe pas dans les X resources, utilise la valeur par défaut
colors = load_colors('protonvpn', {
    'connected': '#1e1e1e',
    'disconnected': '#ffffff',
})

# ========== Configuration ==========
CACHE_DIR = Path.home() / ".cache"
CACHE_DIR.mkdir(exist_ok=True)
CACHE_FILE = CACHE_DIR / "protonvpn_widget_ip"

# Icônes simples et lisibles
ICON_CONNECTED = "🔒"
ICON_DISCONNECTED = "🔓"

# Couleurs polybar
COLOR_CONNECTED = colors['connected']      # Vert
COLOR_DISCONNECTED = colors['disconnected']  # Rouge

# Configuration des retries à la connexion
MAX_IP_RETRIES = 4      # Nombre d'essais avant d'abandonner
INITIAL_WAIT = 2        # Attendre 2s avant le 1er essai (la VPN prend du temps à se connecter)
RETRY_DELAY = 1         # Attendre 1s entre les retries

# ========== Fonctions principales ==========

def get_vpn_status():
    """
    Récupère l'état ACTUEL de la connexion Proton VPN en interrogeant la CLI.
    
    Cette fonction est appelée:
    - À chaque rafraîchissement de polybar (toutes les 5 secondes)
    - Avant de décider si on connecte ou déconnecte
    
    Elle parse la sortie de 'protonvpn status' qui ressemble à:
        Status: Connected
        IP: 185.217.116.18
        Country: France
        Server: FR#1
        Protocol: UDP
    
    Retourne un dict avec {'status', 'ip', 'country'}.
    """
    try:
        result = subprocess.run(
            ["protonvpn", "status"],
            capture_output=True,
            text=True,
            timeout=5
        )
        
        output = result.stdout
        lines = output.split('\n')
        
        # Initialise avec des valeurs par défaut
        status_info = {
            'status': 'disconnected',
            'ip': 'N/A',
            'country': 'N/A'
        }
        
        # Parse chaque ligne
        for line in lines:
            if line.startswith("Status:"):
                status_info['status'] = "connected" if "Connected" in line else "disconnected"
            elif line.startswith("IP:"):
                ip = line.split(":", 1)[1].strip()
                status_info['ip'] = ip
            elif line.startswith("Country:"):
                country = line.split(":", 1)[1].strip()
                status_info['country'] = country
        
        return status_info
    except (subprocess.TimeoutExpired, FileNotFoundError, Exception):
        # Si ça échoue (VPN pas installé, timeout, etc.), retourne un état d'erreur
        return {'status': 'error', 'ip': 'N/A', 'country': 'N/A'}


def get_ip_from_api():
    """
    Récupère l'IP publique actuelle via l'API ipapi.co.
    
    Utilisé UNIQUEMENT lors des retries après une connexion VPN.
    
    API ipapi.co:
    - Très rapide (~100-200ms)
    - Gratuite, sans authentification
    - Retourne IP, pays, ville, timezone, etc.
    
    Retourne {'ip': str, 'country': str} ou None si échec.
    """
    try:
        response = requests.get("https://ipapi.co/json/", timeout=3)
        if response.status_code == 200:
            data = response.json()
            return {
                'ip': data.get('ip', 'N/A'),
                'country': data.get('country_name', 'N/A')
            }
    except Exception:
        # Si la requête échoue (pas d'internet, timeout, etc.), on retourne None
        pass
    
    return None


def verify_ip_with_retries(max_retries=MAX_IP_RETRIES):
    """
    Après une connexion VPN, essaie de récupérer l'IP avec retries.
    
    Workflow:
    1. Attendre INITIAL_WAIT secondes (la connexion VPN prend du temps à s'établir)
    2. Essayer de récupérer l'IP via l'API
    3. Si succès: retourner les données
    4. Si échec: attendre RETRY_DELAY et réessayer
    5. Répéter jusqu'à max_retries essais
    6. Si toujours rien: retourner None
    
    Cette fonction est BLOQUANTE pendant quelques secondes (c'est intentionnel).
    On la met en arrière-plan depuis 'connect_vpn()', donc l'utilisateur ne voit pas.
    
    Retourne {'ip': str, 'country': str} ou None.
    """
    for attempt in range(max_retries):
        # Avant le 1er essai, attendre que la VPN s'établisse
        if attempt == 0:
            time.sleep(INITIAL_WAIT)
        else:
            time.sleep(RETRY_DELAY)
        
        # Essayer de récupérer l'IP
        ip_info = get_ip_from_api()
        
        # Si on a une IP valide, on retourne immédiatement
        if ip_info is not None and ip_info['ip'] != 'N/A':
            return ip_info
    
    # Tous les essais ont échoué
    return None


def save_ip_cache(ip_info):
    """
    Sauvegarde l'IP et le pays dans un fichier JSON.
    
    Permet à l'affichage polybar de relire l'IP sans faire d'appel API.
    L'IP est sauvegardée AU MOMENT DE LA CONNEXION et reste la même
    jusqu'à la déconnexion.
    
    Fichier: ~/.cache/protonvpn_widget_ip
    Format: {"ip": "185.217.116.18", "country": "France"}
    """
    try:
        if ip_info:
            with open(CACHE_FILE, 'w') as f:
                json.dump(ip_info, f)
    except Exception:
        # Si la sauvegarde échoue (permission, etc.), on ignore
        pass


def load_ip_cache():
    """
    Charge l'IP et le pays depuis le cache.
    
    Utilisé à chaque rafraîchissement d'affichage pour LIRE l'IP sans faire d'API.
    
    Retourne {'ip': str, 'country': str} ou None si le cache n'existe pas.
    """
    try:
        if CACHE_FILE.exists():
            with open(CACHE_FILE, 'r') as f:
                return json.load(f)
    except Exception:
        pass
    
    return None


def clear_ip_cache():
    """
    Efface le fichier de cache d'IP.
    
    Appelé à la déconnexion pour que le widget affiche "Déconnecté"
    au lieu de garder l'ancienne IP.
    """
    try:
        if CACHE_FILE.exists():
            CACHE_FILE.unlink()
    except Exception:
        pass


def connect_vpn():
    """
    Connecte au VPN Proton avec vérification d'IP.
    
    Workflow:
    1. Exécute 'protonvpn connect' (bloquant)
    2. Lance les retries pour récupérer l'IP (bloquant, quelques secondes)
    3. Sauvegarde l'IP en cache si trouvée
    4. Efface le cache si l'IP n'a pas pu être récupérée
    
    Cette fonction est appelée lors du clic sur le widget.
    Elle est bloquante pendant ~2-6 secondes (c'est volontaire).
    """
    try:
        # Connecte au VPN
        subprocess.run(["protonvpn", "connect"], timeout=15)
        
        # Essaie de récupérer l'IP avec retries
        ip_info = verify_ip_with_retries()
        
        if ip_info:
            # IP trouvée: sauvegarde en cache
            save_ip_cache(ip_info)
        else:
            # IP pas trouvée après retries: efface le cache
            clear_ip_cache()
    except Exception:
        # Si quelque chose échoue (subprocess timeout, etc.), efface le cache
        clear_ip_cache()


def disconnect_vpn():
    """
    Déconnecte du VPN Proton et efface le cache.
    
    Simple: on exécute juste 'protonvpn disconnect' et on efface l'IP du cache.
    """
    try:
        subprocess.run(["protonvpn", "disconnect"], timeout=10)
        clear_ip_cache()
    except Exception:
        # Même si ça échoue, on efface le cache
        clear_ip_cache()


def toggle_vpn():
    """
    Alterne l'état du VPN: connecte si déconnecté, déconnecte si connecté.
    
    Appelé quand l'utilisateur clique sur le widget dans polybar.
    """
    status = get_vpn_status()
    
    if status.get('status') == 'connected':
        disconnect_vpn()
    else:
        connect_vpn()


def format_output(status_info):
    """
    Formate l'output pour l'affichage dans polybar.
    
    Format affichage:
    - Connecté: 🔒 185.217.116.18 (France)
    - Déconnecté: 🔓 Déconnecté
    
    Les balises polybar %{F...} permettent de colorer le texte.
    """
    status = status_info.get('status', 'error')
    ip = status_info.get('ip', 'N/A')
    country = status_info.get('country', 'N/A')
    
    if status == 'connected':
        icon = ICON_CONNECTED
        # Colore le texte en vert
        output = f"%{{F{COLOR_CONNECTED}}}{icon}%{{F-}} {ip} ({country})"
    else:
        icon = ICON_DISCONNECTED
        # Colore le texte en rouge
        output = f"%{{F{COLOR_DISCONNECTED}}}{icon}%{{F-}} Déconnecté"
    
    return output


# ========== Point d'entrée ==========

def main():
    """
    Point d'entrée du script.
    
    Deux modes:
    - Sans argument: affiche juste l'état actuel (léger et rapide)
    - 'toggle': change l'état du VPN (bloquant pendant quelques secondes)
    """
    # Vérifie si l'utilisateur a cliqué (mode 'toggle')
    if len(sys.argv) > 1 and sys.argv[1] == 'toggle':
        toggle_vpn()
        # Petit délai pour laisser l'état se mettre à jour
        time.sleep(0.5)
    
    # Récupère l'état actuel (toujours appelé, même après toggle)
    status_info = get_vpn_status()
    
    # Si connecté, essaie de charger l'IP depuis le cache
    # Cela évite de faire un appel API à chaque rafraîchissement polybar
    if status_info.get('status') == 'connected':
        cached_ip = load_ip_cache()
        if cached_ip:
            # Met à jour avec les données en cache
            status_info.update(cached_ip)
    
    # Formate et affiche pour polybar
    output = format_output(status_info)
    print(output)


if __name__ == "__main__":
    main()
