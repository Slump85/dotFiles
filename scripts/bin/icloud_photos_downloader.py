#!/usr/bin/env python3
"""
iCloud Photos Downloader
------------------------
Télécharge les photos depuis iCloud en utilisant la bibliothèque pyicloud.

Installation des dépendances :
    pip install pyicloud

Sources :
    - pyicloud : https://github.com/picklepete/pyicloud
    - iCloud API (reverse-engineered) : https://github.com/picklepete/pyicloud#photo-library
"""

import argparse
import os
import sys
import keyring
from pathlib import Path
from datetime import datetime

try:
    from pyicloud import PyiCloudService
    from pyicloud.exceptions import PyiCloudFailedLoginException, PyiCloud2SARequiredException
except ImportError:
    print("❌ pyicloud n'est pas installé. Lance : pip install pyicloud")
    sys.exit(1)


# ──────────────────────────────────────────────
# Authentification
# ──────────────────────────────────────────────

def authenticate(apple_id: str, password: str | None) -> PyiCloudService:
    """
    Authentifie l'utilisateur sur iCloud.
    Gère automatiquement la double authentification (2FA).
    """
    if password is None:
        import getpass
        password = getpass.getpass(f"Mot de passe Apple ID ({apple_id}) : ")

    print(f"🔐 Connexion à iCloud avec {apple_id}...")

    try:
        api = PyiCloudService(apple_id, password)
    except PyiCloudFailedLoginException:
        print("❌ Identifiants incorrects.")
        sys.exit(1)

    # Gestion de la double authentification (2FA / 2SA)
    if api.requires_2fa:
        print("🔒 Double authentification requise (2FA).")
        code = input("Entre le code reçu sur ton appareil Apple : ")
        result = api.validate_2fa_code(code)
        if not result:
            print("❌ Code 2FA invalide.")
            sys.exit(1)
        if not api.is_trusted_session:
            print("⚠️  Session non approuvée, envoi de la confiance...")
            api.trust_session()

    elif api.requires_2sa:
        print("🔒 Double authentification requise (2SA).")
        devices = api.trusted_devices
        for i, device in enumerate(devices):
            print(f"  [{i}] {device.get('deviceName', 'Appareil inconnu')}")
        idx = int(input("Choisis un appareil : "))
        device = devices[idx]
        if not api.send_verification_code(device):
            print("❌ Impossible d'envoyer le code.")
            sys.exit(1)
        code = input("Code de vérification : ")
        if not api.validate_verification_code(device, code):
            print("❌ Code invalide.")
            sys.exit(1)

    print("✅ Authentification réussie.")
    return api


# ──────────────────────────────────────────────
# Téléchargement des photos
# ──────────────────────────────────────────────

def download_photos(
    api: PyiCloudService,
    output_dir: Path,
    album: str = "All Photos",
    max_photos: int | None = None,
    date_from: datetime | None = None,
    date_to: datetime | None = None,
    dry_run: bool = False,
) -> None:
    """
    Télécharge les photos depuis un album iCloud.

    Args:
        api         : Instance authentifiée PyiCloudService
        output_dir  : Répertoire de destination
        album       : Nom de l'album (défaut : "All Photos")
        max_photos  : Limite du nombre de photos à télécharger
        date_from   : Filtre : photos à partir de cette date
        date_to     : Filtre : photos jusqu'à cette date
        dry_run     : Si True, liste les photos sans télécharger
    """
    output_dir.mkdir(parents=True, exist_ok=True)

    # Récupération de la bibliothèque photo
    photos_lib = api.photos

    # Sélection de l'album
    if album == "All Photos":
        collection = photos_lib.all
    else:
        if album not in photos_lib.albums:
            print(f"❌ Album '{album}' introuvable.")
            print("Albums disponibles :", list(photos_lib.albums.keys()))
            sys.exit(1)
        collection = photos_lib.albums[album]

    print(f"\n📂 Album sélectionné : {album}")
    print(f"📁 Destination       : {output_dir}")

    downloaded = 0
    skipped = 0
    errors = 0

    for photo in collection:
        # Filtrage par date
        created_date = photo.asset_date
        if date_from and created_date < date_from:
            continue
        if date_to and created_date > date_to:
            continue

        # Limite
        if max_photos and downloaded >= max_photos:
            print(f"\n⏹  Limite atteinte ({max_photos} photos).")
            break

        filename = photo.filename
        dest_path = output_dir / filename

        if dest_path.exists():
            print(f"  ⏭  {filename} (déjà présent)")
            skipped += 1
            continue

        print(f"  ⬇️  {filename} ({_format_size(photo.size)})...", end=" ")

        if dry_run:
            print("[dry-run]")
            downloaded += 1
            continue

        try:
            download = photo.download()
            with open(dest_path, "wb") as f:
                f.write(download.raw.read())
            print("✅")
            downloaded += 1
        except Exception as e:
            print(f"❌ Erreur : {e}")
            errors += 1

    # Résumé
    print(f"\n{'='*45}")
    print(f"  ✅ Téléchargés : {downloaded}")
    print(f"  ⏭  Ignorés     : {skipped}")
    print(f"  ❌ Erreurs     : {errors}")
    print(f"{'='*45}")


def list_albums(api: PyiCloudService) -> None:
    """Affiche la liste des albums disponibles."""
    albums = api.photos.albums
    print(f"\n📚 Albums disponibles ({len(albums)}) :")
    for name in albums:
        print(f"  - {name}")


# ──────────────────────────────────────────────
# Utilitaires
# ──────────────────────────────────────────────

def _format_size(size_bytes: int) -> str:
    for unit in ["B", "KB", "MB", "GB"]:
        if size_bytes < 1024:
            return f"{size_bytes:.1f} {unit}"
        size_bytes /= 1024
    return f"{size_bytes:.1f} TB"


def _parse_date(date_str: str) -> datetime:
    return datetime.strptime(date_str, "%Y-%m-%d")


# ──────────────────────────────────────────────
# CLI
# ──────────────────────────────────────────────

def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(
        description="📷 Télécharge tes photos depuis iCloud",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Exemples :
  # Lister les albums disponibles
  python icloud_photos_downloader.py --apple-id toi@icloud.com --list-albums

  # Télécharger toutes les photos
  python icloud_photos_downloader.py --apple-id toi@icloud.com --output ./photos

  # Télécharger un album spécifique avec limite
  python icloud_photos_downloader.py --apple-id toi@icloud.com --album "Vacances" --max 50

  # Filtrer par date
  python icloud_photos_downloader.py --apple-id toi@icloud.com --from 2024-01-01 --to 2024-12-31

  # Simulation sans téléchargement réel
  python icloud_photos_downloader.py --apple-id toi@icloud.com --dry-run
        """
    )

    parser.add_argument("--apple-id", required=True, help="Ton Apple ID (email)")
    parser.add_argument("--password", default=None, help="Mot de passe (sinon demandé interactivement)")
    parser.add_argument("--output", default="./icloud_photos", help="Répertoire de destination (défaut: ./icloud_photos)")
    parser.add_argument("--album", default="All Photos", help="Nom de l'album à télécharger (défaut: All Photos)")
    parser.add_argument("--max", type=int, default=None, dest="max_photos", help="Nombre max de photos à télécharger")
    parser.add_argument("--from", dest="date_from", default=None, help="Date de début (format: YYYY-MM-DD)")
    parser.add_argument("--to", dest="date_to", default=None, help="Date de fin (format: YYYY-MM-DD)")
    parser.add_argument("--list-albums", action="store_true", help="Lister les albums et quitter")
    parser.add_argument("--dry-run", action="store_true", help="Simulation sans téléchargement réel")

    return parser.parse_args()


def main() -> None:
    args = parse_args()

    api = authenticate(args.apple_id, args.password)

    if args.list_albums:
        list_albums(api)
        return

    date_from = _parse_date(args.date_from) if args.date_from else None
    date_to   = _parse_date(args.date_to)   if args.date_to   else None

    download_photos(
        api=api,
        output_dir=Path(args.output),
        album=args.album,
        max_photos=args.max_photos,
        date_from=date_from,
        date_to=date_to,
        dry_run=args.dry_run,
    )


if __name__ == "__main__":
    main()
