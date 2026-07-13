#!/usr/bin/env python3
"""
Widget polybar pour l'utilisation disque

Fonctionnement:
- Sans argument: affiche l'utilisation de /home (défaut)
- Avec argument 'notify': affiche une notification avec tous les disques

Le script utilise psutil pour récupérer les informations disque de façon
fiable et cross-platform.
"""

import subprocess
import sys
import os
from pathlib import Path
from xresources import load_colors

# Charge les couleurs depuis les X resources
# Si une couleur n'existe pas dans les X resources, utilise la valeur par défaut
colors = load_colors('disk', {
    'low': '#1e1e1e',
    'medium': '#ffffff',
    'high': '#2ecc71',
})

try:
    import psutil
except ImportError:
    print("psutil not installed")
    sys.exit(1)

# ========== Configuration ==========

# Disque par défaut à afficher dans polybar
DEFAULT_MOUNT = "/home"

# Format de couleur pour polybar (optionnel)
# À adapter selon ta config polybar
COLOR_LOW = colors['low']         # Vert: <50%
COLOR_MEDIUM = colors['medium']      # Orange: 50-75%
COLOR_HIGH = colors['high']       # Rouge: >75%

# Points de montage à inclure dans la notification
# (tu peux en retirer ou en ajouter selon tes besoins)
IMPORTANT_MOUNTS = [
    "/",
    "/home",
    "/var",
    "/tmp"
]


# ========== Fonctions utilitaires ==========

def format_size(bytes_size):
    """
    Convertit une taille en bytes en format lisible (KB, MB, GB, TB).
    
    Par exemple:
    - 1024 -> "1.0 KB"
    - 1048576 -> "1.0 MB"
    - 1099511627776 -> "1.0 TB"
    """
    for unit in ['B', 'KB', 'MB', 'GB', 'TB']:
        if bytes_size < 1024.0:
            return f"{bytes_size:.1f} {unit}"
        bytes_size /= 1024.0
    return f"{bytes_size:.1f} PB"


def get_disk_usage(path):
    """
    Récupère l'utilisation disque d'un point de montage.
    
    Retourne un dict avec:
    - total: taille totale en bytes
    - used: taille utilisée en bytes
    - free: taille libre en bytes
    - percent: pourcentage utilisé (0-100)
    - path: le chemin du point de montage
    
    Retourne None si le chemin n'existe pas ou si psutil échoue.
    """
    try:
        # psutil.disk_usage() retourne un objet nommé avec (total, used, free, percent)
        usage = psutil.disk_usage(path)
        
        return {
            'path': path,
            'total': usage.total,
            'used': usage.used,
            'free': usage.free,
            'percent': usage.percent
        }
    except (OSError, FileNotFoundError):
        # Le chemin n'existe pas ou n'est pas accessible
        return None


def get_color_for_usage(percent):
    """
    Retourne la couleur polybar selon le pourcentage d'utilisation.
    
    La logique:
    - <50%: vert (c'est bon)
    - 50-75%: orange (attention)
    - >75%: rouge (critique)
    """
    if percent < 50:
        return COLOR_LOW
    elif percent < 75:
        return COLOR_MEDIUM
    else:
        return COLOR_HIGH


def format_output_for_polybar(usage_info):
    """
    Formate l'output pour l'affichage dans polybar.
    
    Retourne quelque chose comme:
    "Home: 45%" ou avec couleur: "%{Fcolor}Home: 45%%{F-}"
    
    On ajoute des balises polybar pour la couleur.
    """
    if not usage_info:
        return "N/A"
    
    percent = usage_info['percent']
    path = usage_info['path']
    
    # Extrait juste le nom du point de montage (pas le chemin complet)
    mount_name = path.split('/')[-1] if path != '/' else 'root'
    
    # Format simple sans couleur
    output = f"{mount_name}: {percent:.0f}%"
    
    # Optionnel: ajouter la couleur selon le pourcentage
    # Décommente les lignes ci-dessous si tu veux la couleur
    color = get_color_for_usage(percent)
    output = f"%{{F{color}}}{output}%{{F-}}"
    
    return output


def format_notification(all_mounts_info):
    """
    Génère le contenu de la notification pour notify-send.
    
    Le contenu affiche tous les points de montage avec:
    - Le chemin
    - L'utilisation en pourcentage
    - La taille utilisée / taille totale
    
    Exemple:
    /home
    45.2% - 234.5 GB / 512.0 GB
    
    /
    62.1% - 125.3 GB / 200.0 GB
    """
    lines = []
    
    for info in all_mounts_info:
        if not info:
            continue
        
        path = info['path']
        percent = info['percent']
        used = format_size(info['used'])
        total = format_size(info['total'])
        
        # Ajoute une ligne au format lisible
        lines.append(f"{path}")
        lines.append(f"{percent:.1f}% - {used} / {total}\n")
    
    # Joint toutes les lignes avec des retours à la ligne
    return "\n".join(lines)


def show_notification(all_mounts_info):
    """
    Affiche une notification avec notify-send.
    
    La notification contient un résumé de tous les points de montage.
    
    On utilise notify-send (d'où le nom du module!) qui affiche
    une notification système standard sur Linux avec polybar/i3.
    """
    content = format_notification(all_mounts_info)
    
    # Détermine l'urgence selon le disque qui a le plus d'utilisation
    max_usage = max(info['percent'] for info in all_mounts_info if info)
    urgency = "critical" if max_usage > 90 else "normal"
    
    try:
        # Appelle notify-send pour afficher la notification
        # L'option -u définit l'urgence (normal, critical)
        # L'option -t définit la durée d'affichage en ms (0 = reste jusqu'au clic)
        subprocess.run(
            ["notify-send", "-u", urgency, "-t", "0", "Disk Usage", content],
            timeout=2
        )
    except (FileNotFoundError, subprocess.TimeoutExpired):
        # Si notify-send n'existe pas ou timeout, on affiche juste dans le terminal
        # (utile pour le debug)
        print(content)


# ========== Point d'entrée ==========

def main():
    """
    Point d'entrée du script.
    
    Modes:
    - Sans argument: affiche l'utilisation de /home pour polybar
    - Avec 'notify': affiche une notification avec tous les disques
    """
    
    # Vérifie si on demande la notification
    show_notif = len(sys.argv) > 1 and sys.argv[1] == 'notify'
    
    if show_notif:
        # Mode notification: récupère tous les disques intéressants
        all_mounts = []
        
        for mount_point in IMPORTANT_MOUNTS:
            usage = get_disk_usage(mount_point)
            all_mounts.append(usage)
        
        # Affiche la notification
        show_notification(all_mounts)
    else:
        # Mode polybar: affiche juste le disque par défaut
        usage = get_disk_usage(DEFAULT_MOUNT)
        output = format_output_for_polybar(usage)
        print(output)


if __name__ == "__main__":
    main()
