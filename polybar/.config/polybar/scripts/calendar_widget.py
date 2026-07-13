#!/usr/bin/env python3
"""
Widget calendrier interactif pour polybar - Version X Resources

Fonctionnalités:
- Calendrier du mois courant avec navigation mois/année
- Numéros de semaine ISO sur le côté
- Clic sur une date pour voir quel jour de la semaine ça tombe
- Fenêtre flottante positionnée sous polybar
- Transparence compatible Picom
- Fermeture au clic en dehors de la fenêtre
- Couleurs chargées depuis ~/.Xresources avec fallback intelligent
- Supporte les couleurs RGBA (les convertit automatiquement en RGB)

Architecture:
- Utilise xresources_config.py pour charger les couleurs
- Détecte automatiquement la position de polybar avec wmctrl
- Crée une fenêtre tkinter borderless, always-on-top
"""

import tkinter as tk
from tkinter import font
import calendar
import subprocess
from datetime import datetime, timedelta
import os
import sys
from pathlib import Path

# Importe le module de configuration X resources
# S'il n'existe pas, on utilise des valeurs par défaut
try:
    from xresources_config import load_colors, normalize_color
    XRESOURCES_AVAILABLE = True
except ImportError:
    XRESOURCES_AVAILABLE = False
    def normalize_color(c):
        """Fallback simple si xresources_config n'existe pas"""
        if c.startswith('#') and len(c) == 9:
            return c[:7]
        return c
    def load_colors(app_name, specs):
        return {k: normalize_color(v) for k, v in specs.items()}


# ========== Configuration ==========

# Charge les couleurs depuis ~/.Xresources
# Si une couleur n'existe pas dans les X resources, utilise la valeur par défaut
colors = load_colors('calendar', {
    'background': '#1e1e1e',     # Fond de la fenêtre
    'foreground': '#ffffff',     # Texte principal
    'header': '#2ecc71',         # Titre du mois/année
    'today': '#e74c3c',          # Jour courant (surbrillance)
    'weekend': '#555555',        # Week-ends (légèrement grisé)
    'button': '#2d2d2d',         # Boutons de navigation
    'hover': '#3a3a3a',          # Effet hover
})

# Paramètres supplémentaires
WINDOW_ALPHA = 0.95          # Opacité: 0.0 (transparent) à 1.0 (opaque)
WINDOW_PADDING = 15          # Padding interne de la fenêtre

BG_COLOR = colors['background']
FG_COLOR = colors['foreground']
HEADER_COLOR = colors['header']
TODAY_COLOR = colors['today']
WEEKEND_COLOR = colors['weekend']
HOVER_COLOR = colors['hover']
BUTTON_COLOR = colors['button']

# Dimensions
WINDOW_WIDTH = 350
WINDOW_HEIGHT = 350
CELL_SIZE = 40


# ========== Classe principale ==========

class CalendarWidget:
    """
    Widget calendrier interactif pour tkinter.
    
    Cette classe gère:
    - L'affichage du calendrier avec navigation
    - La détection de la position de polybar
    - Les événements souris (fermeture au clic extérieur)
    - La transparence Picom
    - Les couleurs depuis les X resources
    """
    
    def __init__(self, root):
        """
        Initialise le widget calendrier.
        
        Args:
            root: la fenêtre tkinter racine
        """
        self.root = root
        self.current_date = datetime.now()
        
        # Configure la fenêtre
        self.setup_window()
        
        # Crée les widgets
        self.create_widgets()
        
        # Bind les événements
        self.bind_events()
        
        # Positionne sous polybar
        self.position_under_polybar()
        
        # Affiche le calendrier du mois courant
        self.display_calendar()
    
    
    def setup_window(self):
        """
        Configure les attributs de la fenêtre tkinter.
        
        - Borderless (pas de décoration WM)
        - Always-on-top (reste devant les autres fenêtres)
        - Transparent pour Picom (va respecter l'alpha)
        - Taille initiale
        """
        # Fenêtre sans bordure pour un look popup propre
        self.root.overrideredirect(True)
        
        # Toujours au-dessus des autres fenêtres (important pour i3)
        try:
            self.root.attributes('-topmost', True)
        except tk.TclError:
            pass
        
        # Type de fenêtre: dialog (hint pour le WM)
        try:
            self.root.attributes('-type', 'dialog')
        except tk.TclError:
            pass
        
        # Transparence pour Picom
        # ALPHA: 0.0 (transparent) à 1.0 (opaque)
        try:
            self.root.attributes('-alpha', WINDOW_ALPHA)
        except tk.TclError:
            pass
        
        # Taille et fond
        self.root.geometry(f"{WINDOW_WIDTH}x{WINDOW_HEIGHT}+0+0")
        self.root.configure(bg=BG_COLOR)
    
    
    def create_widgets(self):
        """
        Crée les widgets affichés dans le calendrier.
        
        Structure:
        - Frame en haut: titre + navigation (mois/année)
        - Frame au milieu: grid du calendrier avec semaines
        - Frame en bas: info de la date sélectionnée
        """
        # ===== Header avec navigation =====
        header_frame = tk.Frame(
            self.root,
            bg=BG_COLOR,
            height=50
        )
        header_frame.pack(fill=tk.X, padx=WINDOW_PADDING, pady=(WINDOW_PADDING, 5))
        
        # Bouton mois précédent
        prev_month_btn = tk.Button(
            header_frame,
            text="◀",
            command=self.prev_month,
            bg=BUTTON_COLOR,
            fg=FG_COLOR,
            relief=tk.FLAT,
            width=3
        )
        prev_month_btn.pack(side=tk.LEFT)
        
        # Label titre (Mois Année)
        self.title_label = tk.Label(
            header_frame,
            text="",
            bg=BG_COLOR,
            fg=HEADER_COLOR,
            font=("mono", 12, "bold")
        )
        self.title_label.pack(side=tk.LEFT, expand=True, fill=tk.X)
        
        # Bouton mois suivant
        next_month_btn = tk.Button(
            header_frame,
            text="▶",
            command=self.next_month,
            bg=BUTTON_COLOR,
            fg=FG_COLOR,
            relief=tk.FLAT,
            width=3
        )
        next_month_btn.pack(side=tk.LEFT)
        
        # ===== Calendrier (grille) =====
        calendar_frame = tk.Frame(
            self.root,
            bg=BG_COLOR
        )
        calendar_frame.pack(fill=tk.BOTH, expand=True, padx=WINDOW_PADDING, pady=5)
        
        # En-tête des jours de la semaine
        days_header_frame = tk.Frame(calendar_frame, bg=BG_COLOR)
        days_header_frame.pack(fill=tk.X)
        
        # Affiche "Sem" (semaine) et les jours
        tk.Label(
            days_header_frame,
            text="Sem",
            bg=BG_COLOR,
            fg=FG_COLOR,
            width=3,
            font=("mono", 9, "bold")
        ).pack(side=tk.LEFT)
        
        for day in ["Lun", "Mar", "Mer", "Jeu", "Ven", "Sam", "Dim"]:
            tk.Label(
                days_header_frame,
                text=day,
                bg=BG_COLOR,
                fg=FG_COLOR,
                width=4,
                font=("mono", 9)
            ).pack(side=tk.LEFT)
        
        # Frame pour les semaines du calendrier
        self.calendar_content = tk.Frame(calendar_frame, bg=BG_COLOR)
        self.calendar_content.pack(fill=tk.BOTH, expand=True)
        
        # ===== Info date en bas =====
        self.info_label = tk.Label(
            self.root,
            text="",
            bg=BG_COLOR,
            fg=FG_COLOR,
            font=("mono", 9),
            height=2
        )
        self.info_label.pack(fill=tk.X, padx=WINDOW_PADDING, pady=(5, WINDOW_PADDING))
    
    
    def display_calendar(self):
        """
        Affiche le calendrier pour le mois courant.
        
        Cette fonction:
        1. Met à jour le titre avec le mois/année
        2. Récupère le calendrier Python (cal.monthdayscalendar)
        3. Pour chaque semaine, affiche le numéro ISO et les jours
        4. Met en surbrillance le jour courant
        5. Ajoute des bindings pour les clics sur les dates
        """
        # Efface l'affichage précédent
        for widget in self.calendar_content.winfo_children():
            widget.destroy()
        
        year = self.current_date.year
        month = self.current_date.month
        
        # Met à jour le titre
        month_name = calendar.month_name[month]
        self.title_label.config(text=f"{month_name} {year}")
        
        # Récupère les jours du mois avec isocalendar pour les numéros de semaine
        # cal.monthdayscalendar retourne une liste de semaines (listes de 7 jours)
        cal_obj = calendar.monthcalendar(year, month)
        
        # Jour courant (pour la surbrillance)
        today = datetime.now()
        today_date = (today.year, today.month, today.day)
        
        # Pour chaque semaine du mois
        for week_idx, week_days in enumerate(cal_obj):
            week_frame = tk.Frame(self.calendar_content, bg=BG_COLOR)
            week_frame.pack(fill=tk.X)
            
            # Récupère le numéro de semaine ISO
            # Prend le premier jour non-zéro de la semaine pour le numéro ISO
            week_number = "—"  # Par défaut si la semaine n'a aucun jour du mois
            for day in week_days:
                if day != 0:  # 0 = jour du mois précédent/suivant
                    date_obj = datetime(year, month, day)
                    week_number = str(date_obj.isocalendar()[1])
                    break
            
            # Affiche le numéro de semaine ISO
            week_label = tk.Label(
                week_frame,
                text=week_number,
                bg=BG_COLOR,
                fg=FG_COLOR,
                width=3,
                font=("mono", 8)
            )
            week_label.pack(side=tk.LEFT)
            
            # Affiche les 7 jours de la semaine
            for day in week_days:
                if day == 0:
                    # Jours du mois précédent/suivant: affichage grisé
                    day_label = tk.Label(
                        week_frame,
                        text="",
                        bg=BG_COLOR,
                        fg=BG_COLOR,
                        width=4,
                        height=2
                    )
                else:
                    # Jour du mois courant
                    is_today = (year, month, day) == today_date
                    
                    # Couleur selon que c'est aujourd'hui ou un week-end
                    if is_today:
                        bg_color = TODAY_COLOR
                        fg_color = "white"
                    else:
                        # Week-end (samedi=5, dimanche=6 dans isocalendar)
                        day_obj = datetime(year, month, day)
                        is_weekend = day_obj.weekday() >= 5
                        bg_color = WEEKEND_COLOR if is_weekend else BG_COLOR
                        fg_color = FG_COLOR
                    
                    # Crée le label pour le jour
                    day_label = tk.Label(
                        week_frame,
                        text=str(day),
                        bg=bg_color,
                        fg=fg_color,
                        width=4,
                        height=2,
                        relief=tk.FLAT,
                        cursor="hand2"
                    )
                    
                    # Bind le clic pour afficher le jour de la semaine
                    day_label.bind(
                        "<Button-1>",
                        lambda e, d=day: self.on_day_click(d)
                    )
                
                day_label.pack(side=tk.LEFT)
    
    
    def on_day_click(self, day):
        """
        Callback quand on clique sur un jour du calendrier.
        
        Affiche le jour de la semaine et quelques infos utiles
        sur la date sélectionnée.
        """
        year = self.current_date.year
        month = self.current_date.month
        
        # Crée un objet date
        date_obj = datetime(year, month, day)
        
        # Noms des jours de la semaine en français
        weekday_names = [
            "Lundi", "Mardi", "Mercredi", "Jeudi",
            "Vendredi", "Samedi", "Dimanche"
        ]
        
        weekday_name = weekday_names[date_obj.weekday()]
        week_number = date_obj.isocalendar()[1]
        
        # Formate l'affichage
        date_str = date_obj.strftime("%d/%m/%Y")
        info_text = f"{weekday_name} - {date_str}\nSemaine ISO {week_number}"
        
        self.info_label.config(text=info_text)
    
    
    def prev_month(self):
        """Va au mois précédent."""
        if self.current_date.month == 1:
            self.current_date = self.current_date.replace(
                year=self.current_date.year - 1,
                month=12
            )
        else:
            self.current_date = self.current_date.replace(
                month=self.current_date.month - 1
            )
        self.display_calendar()
    
    
    def next_month(self):
        """Va au mois suivant."""
        if self.current_date.month == 12:
            self.current_date = self.current_date.replace(
                year=self.current_date.year + 1,
                month=1
            )
        else:
            self.current_date = self.current_date.replace(
                month=self.current_date.month + 1
            )
        self.display_calendar()
    
    
    def bind_events(self):
        """
        Bind les événements importants.
        
        - FocusOut: quand on clique en dehors, la fenêtre se ferme
        - Escape: pour fermer manuellement
        """
        # Ferme quand on perd le focus (clic en dehors)
        self.root.bind("<FocusOut>", lambda e: self.close_window())
        
        # Ferme avec la touche Escape
        self.root.bind("<Escape>", lambda e: self.close_window())
    
    
    def position_under_polybar(self):
        """
        Positionne la fenêtre sous le module date de polybar.
        
        Logique:
        1. Essaie de trouver polybar avec wmctrl
        2. Récupère sa position (généralement en haut à droite)
        3. Place le calendrier juste en dessous
        4. Fallback: positionne à droite de l'écran si wmctrl échoue
        """
        try:
            # Alternative: utiliser xdotool pour trouver la fenêtre
            try:
                result = subprocess.run(
                    ["xdotool", "search", "--name", "polybar"],
                    capture_output=True,
                    text=True,
                    timeout=2
                )
                
                if result.stdout.strip():
                    window_id = result.stdout.strip().split('\n')[0]
                    
                    # Récupère la géométrie de la fenêtre
                    result = subprocess.run(
                        ["xdotool", "getwindowgeometry", window_id],
                        capture_output=True,
                        text=True,
                        timeout=2
                    )
                    
                    # Parse: Position: x,y (screen: width x height)
                    for line in result.stdout.split('\n'):
                        if 'Position' in line:
                            # Extrait x,y
                            parts = line.split()
                            try:
                                x = int(parts[1].split(',')[0])
                                y = int(parts[1].split(',')[1].rstrip('('))
                                
                                # Positionne sous polybar (y + hauteur de polybar)
                                polybar_height = 30  # À ajuster selon ta config
                                self.root.geometry(
                                    f"+{x}+{y + polybar_height}"
                                )
                                return
                            except (ValueError, IndexError):
                                pass
            except (FileNotFoundError, subprocess.TimeoutExpired):
                pass
        
        except (FileNotFoundError, subprocess.TimeoutExpired):
            pass
        
        # Fallback: positionne en haut à droite de l'écran
        # La plupart du temps, polybar est en haut à droite
        screen_width = self.root.winfo_screenwidth()
        x_pos = screen_width - WINDOW_WIDTH - 10
        y_pos = 40  # Un peu en dessous de la barre de titre
        
        self.root.geometry(f"+{x_pos}+{y_pos}")
    
    
    def close_window(self):
        """Ferme la fenêtre du calendrier."""
        self.root.quit()
        self.root.destroy()


# ========== Point d'entrée ==========

def main():
    """
    Point d'entrée principal du widget calendrier.
    """
    root = tk.Tk()
    root.title("Calendar")
    
    # Lance le widget
    widget = CalendarWidget(root)
    
    # Affiche la fenêtre et lance la boucle événementielle
    root.mainloop()


if __name__ == "__main__":
    main()
