#!/usr/bin/env python3
"""
Module utilitaire pour gérer les couleurs via X resources.

Permet à tous les widgets (calendrier, disque, VPN) de lire
les couleurs depuis ~/.Xresources pour une configuration centralisée.

Utilisation:
    from xresources_config import get_xresource, load_colors
    
    # Charger toutes les couleurs au démarrage
    colors = load_colors('mywidget')
    
    # Ou accéder directement
    bg = get_xresource('mywidget.background', '#1e1e1e')
"""

import subprocess
import os
from typing import Dict, Optional


# Cache des X resources (évite de les relire à chaque fois)
_xresources_cache: Optional[Dict[str, str]] = None


def _load_xresources() -> Dict[str, str]:
    """
    Charge toutes les X resources disponibles dans le système.
    
    Retourne un dictionnaire {resource_name: value}.
    
    Stratégie de chargement (par ordre de préférence):
    1. Lire directement le fichier ~/.Xresources (PLUS FIABLE au démarrage)
    2. Utiliser xrdb -query si le serveur X l'a chargé
    3. Fallback sur les valeurs par défaut si rien n'existe
    
    Cette stratégie résout le problème de timing: si polybar se lance
    avant que xrdb ait chargé les ressources dans le serveur X,
    on lit directement le fichier.
    
    Le résultat est mis en cache pour éviter de relire à chaque appel.
    """
    global _xresources_cache
    
    # Si déjà chargé, retourner le cache
    if _xresources_cache is not None:
        return _xresources_cache
    
    _xresources_cache = {}
    
    # ===== Stratégie 1: Lire le fichier ~/.Xresources directement =====
    # C'est plus rapide et plus fiable au démarrage (ne dépend pas de xrdb)
    try:
        xresources_file = os.path.expanduser('~/.Xresources')
        if os.path.exists(xresources_file):
            with open(xresources_file, 'r') as f:
                for line in f:
                    line = line.strip()
                    # Ignore les commentaires (lignes commençant par !)
                    # et les lignes vides
                    if line and not line.startswith('!') and ':' in line:
                        resource_name, value = line.split(':', 1)
                        _xresources_cache[resource_name.strip()] = value.strip()
    except Exception:
        pass
    
    # ===== Stratégie 2: Fallback sur xrdb si le fichier n'existe pas =====
    # ou si on n'a rien trouvé (pour les cas où xrdb a chargé les ressources
    # dans le serveur X mais pas depuis le fichier)
    if not _xresources_cache:
        try:
            result = subprocess.run(
                ["xrdb", "-query"],
                capture_output=True,
                text=True,
                timeout=2
            )
            
            # Parse la sortie ligne par ligne
            # Format: resource.name: value
            for line in result.stdout.split('\n'):
                line = line.strip()
                if line and ':' in line and not line.startswith('!'):
                    # Sépare le nom et la valeur
                    resource_name, value = line.split(':', 1)
                    _xresources_cache[resource_name.strip()] = value.strip()
        except (FileNotFoundError, subprocess.TimeoutExpired, Exception):
            # xrdb n'existe pas ou a échoué, c'est ok
            # On utilisera les valeurs par défaut
            pass
    
    return _xresources_cache


def normalize_color(color: str) -> str:
    """
    Normalise une couleur en format RGB valide pour tkinter.
    
    Convertit:
    - #RRGGBBAA (RGBA) -> #RRGGBB (RGB) - enlève le canal alpha
    - #RRGGBB (RGB) -> #RRGGBB (RGB) - laisse tel quel
    - Named colors -> inchangé
    
    Args:
        color: La couleur à normaliser (hex ou nom)
    
    Returns:
        La couleur normalisée en format RGB
    
    Exemples:
        normalize_color('#24273ae6')  -> '#24273a'
        normalize_color('#2ecc71')    -> '#2ecc71'
        normalize_color('red')        -> 'red'
    """
    # Si c'est une couleur hex
    if color.startswith('#'):
        # Si RGBA (8 caractères), enlève les 2 derniers (alpha)
        if len(color) == 9:  # #RRGGBBAA
            return color[:7]  # #RRGGBB
        # Si déjà RGB ou autre, retourne tel quel
        return color
    
    # Sinon, c'est un nom de couleur, retourne tel quel
    return color


def get_xresource(resource_name: str, default: Optional[str] = None) -> str:
    """
    Récupère une valeur depuis les X resources.
    
    Cherche d'abord la ressource exacte, puis essaie avec des wildcards.
    Normalise automatiquement les couleurs RGBA en RGB pour tkinter.
    
    Exemples:
        # Cherche exactement 'calendar.background'
        bg = get_xresource('calendar.background', '#1e1e1e')
        
        # Cherche 'myapp.foreground'
        fg = get_xresource('myapp.foreground', '#ffffff')
    
    Args:
        resource_name: Le nom de la ressource (ex: 'myapp.color')
        default: Valeur par défaut si la ressource n'existe pas
    
    Returns:
        La valeur de la ressource (normalisée) ou le default
    """
    resources = _load_xresources()
    
    # Cherche la ressource exacte
    if resource_name in resources:
        value = resources[resource_name]
        # Normalise la couleur (convertit RGBA en RGB)
        return normalize_color(value)
    
    # Fallback: retourne la valeur par défaut (normalisée aussi)
    return normalize_color(default) if default else '#000000'


def load_colors(app_name: str, color_specs: Dict[str, str]) -> Dict[str, str]:
    """
    Charge un ensemble de couleurs pour une application depuis les X resources.
    
    Normalise automatiquement les couleurs RGBA en RGB pour tkinter.
    
    Cette fonction rend la configuration très facile: tu définis juste
    les noms des couleurs et les valeurs par défaut, et elle charge
    les valeurs depuis les X resources si elles existent.
    
    Exemple d'utilisation:
        # Dans ton script (ex: calendar_widget.py)
        colors = load_colors('calendar', {
            'background': '#1e1e1e',
            'foreground': '#ffffff',
            'header': '#2ecc71',
            'accent': '#e74c3c',
        })
        
        # Maintenant tu peux utiliser:
        root.configure(bg=colors['background'])
        label.configure(fg=colors['foreground'])
        
        # Les X resources peuvent surcharger ces valeurs.
        # Par exemple, dans ~/.Xresources:
        # calendar.background: #2d2d2d
        # calendar.foreground: #e0e0e0
    
    Args:
        app_name: Le nom de l'application (ex: 'calendar', 'disk')
        color_specs: Dict des {color_name: default_value}
    
    Returns:
        Dict avec les couleurs chargées et normalisées
    """
    colors = {}
    
    for color_name, default_value in color_specs.items():
        # Construit le nom complet de la ressource
        resource_name = f"{app_name}.{color_name}"
        
        # Récupère la valeur (X resources ou default)
        # get_xresource normalise déjà les couleurs
        colors[color_name] = get_xresource(resource_name, default_value)
    
    return colors


def print_xresources_template(app_name: str, color_specs: Dict[str, str]):
    """
    Affiche un template de X resources que tu peux coller dans ~/.Xresources.
    
    Utile pour générer la template qu'on montre à l'utilisateur.
    
    Exemple:
        print_xresources_template('calendar', {
            'background': '#1e1e1e',
            'foreground': '#ffffff',
        })
        
    Affiche:
        ! Calendar widget configuration
        calendar.background: #1e1e1e
        calendar.foreground: #ffffff
    """
    print(f"! {app_name.capitalize()} widget configuration")
    print(f"! Add these lines to ~/.Xresources")
    print()
    
    for color_name, default_value in color_specs.items():
        resource_name = f"{app_name}.{color_name}"
        print(f"{resource_name}: {default_value}")


# ========== Exemple d'utilisation ==========

if __name__ == "__main__":
    # Test: affiche les X resources disponibles
    resources = _load_xresources()
    
    print("X Resources disponibles:")
    for name, value in sorted(resources.items()):
        print(f"  {name}: {value}")
    
    print("\nTemplate de configuration pour un widget 'test':")
    print_xresources_template('test', {
        'background': '#1e1e1e',
        'foreground': '#ffffff',
        'accent': '#2ecc71',
    })
