#!/bin/bash

# Script pour configurer UFW avec les ports identifiés dans `ss -tulnp`
# A exécuter avec sudo : `sudo bash configure_ufw.sh`

# Réinitialiser UFW (désactive les règles existantes)
echo "Réinitialisation de UFW..."
ufw disable
ufw reset

# Règles par défaut : bloquer tout ce qui entre, autoriser tout ce qui sort
echo "Configuration des règles par défaut..."
ufw default deny incoming
ufw default allow outgoing

# Autoriser les ports pour les services locaux (loopback)
echo "Autorisation des ports pour l'interface loopback (127.0.0.1)..."
ufw allow in on lo to any
ufw allow out on lo to any

# --- Règles pour les services identifiés ---

# 1. Steam (ports UDP/TCP 27036, 27060, etc.)
echo "Autorisation des ports pour Steam..."
ufw allow 27036/udp comment "Steam"
ufw allow 27036/tcp comment "Steam"
ufw allow 27060/tcp comment "Steam"
ufw allow from 127.0.0.1 to any port 35631,40523,57343,27060 proto tcp comment "Steam"

# 2. DNS (port 53 UDP/TCP)
echo "Autorisation des ports DNS (53)..."
ufw allow 53/udp comment "DNS"
ufw allow 53/tcp comment "DNS"

# 3. mDNS (ports 5353 UDP/TCP)
echo "Autorisation des ports mDNS (5353)..."
ufw allow 5353/udp comment "mDNS"
ufw allow 5353/tcp comment "mDNS"

# 4. CUPS (port 631 TCP)
echo "Autorisation du port CUPS (631)..."
ufw allow 631/tcp comment "Serveur CUPS"

# 5. PostgreSQL (port 5432 TCP) - À COMMENTER SI TU NE L'UTILISES PAS
echo "Autorisation du port PostgreSQL (5432) - Désactive cette ligne si tu n'utilises pas PostgreSQL."
ufw allow 5432/tcp comment "PostgreSQL"
# Pour bloquer PostgreSQL, remplace la ligne ci-dessus par :
# ufw deny 5432/tcp comment "PostgreSQL"

# 6. Port 8080 (HTTP alternatif)
echo "Autorisation du port 8080 (HTTP alternatif)..."
ufw allow 8080/tcp comment "nginx"

# 7. Codium (port 65379 TCP)
echo "Autorisation du port Codium (65379)..."
ufw allow from 127.0.0.1 to any port 65379 proto tcp

# 8. Ports dynamiques (ex: 41117)
echo "Autorisation des ports dynamiques locaux..."
ufw allow from 127.0.0.1 to any port 41117 proto tcp

# --- Règles pour IPv6 (si activé) ---
echo "Configuration des règles pour IPv6..."
ufw allow in on lo to any
ufw allow out on lo to any
ufw allow 5353/udp comment "mDNS"
ufw allow 5353/tcp comment "mDNS"
ufw allow 5432/tcp comment "PostgreSQL"
ufw allow 8080/tcp comment "nginx"

# Activer UFW
echo "Activation de UFW..."
ufw --force enable

# Afficher les règles
echo "Règles UFW configurées :"
ufw status verbose
