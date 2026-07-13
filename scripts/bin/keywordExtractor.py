#!/usr/bin/env python3
"""
Keyword extractor FR : scrape + YAKE + KeyBERT (multilingue)
Deps: pip install requests beautifulsoup4 yake keybert sentence-transformers
"""

import re
import requests
import yake
from bs4 import BeautifulSoup
from keybert import KeyBERT
from sentence_transformers import SentenceTransformer


# ── Config ──────────────────────────────────────────────
URLS = [
    "https://techlydev.fr/winston-ai-detecteur-ia-seo/",
]

LANG         = "fr"
MAX_KEYWORDS = 15
NGRAM_MAX    = 3


# ── Stop words français ──────────────────────────────────
# YAKE a ses propres stop words intégrés pour le français (via LANG="fr").
# KeyBERT n'en a pas nativement → on fournit une liste personnalisée.
FRENCH_STOP_WORDS = [
    "a", "au", "aux", "avec", "ce", "ces", "cet", "cette",
    "dans", "de", "des", "du", "elle", "elles", "en", "et",
    "eux", "il", "ils", "je", "la", "le", "les", "leur",
    "leurs", "lui", "ma", "mais", "me", "même", "mes", "mon",
    "ni", "nos", "notre", "nous", "on", "ou", "où", "par",
    "pas", "pour", "qu", "que", "qui", "sa", "se", "ses",
    "si", "son", "sur", "ta", "te", "tes", "toi", "ton",
    "tu", "un", "une", "vos", "votre", "vous", "y",
    "plus", "très", "bien", "aussi", "tout", "tous", "toute",
    "toutes", "dont", "car", "comme", "après", "avant",
    "lors", "depuis", "jusqu", "entre", "sans", "sous", "vers",
    "est", "sont", "été", "être", "avoir", "fait", "faire",
    "peut", "ont", "été", "ainsi", "alors", "donc",
]


# ── 1. Scraping ─────────────────────────────────────────
def scrape(url: str) -> str:
    headers = {
        "User-Agent": "Mozilla/5.0",
        # Demande explicitement du contenu en français
        "Accept-Language": "fr-FR,fr;q=0.9",
    }
    resp = requests.get(url, headers=headers, timeout=10)
    resp.raise_for_status()

    soup = BeautifulSoup(resp.text, "html.parser")

    # Supprimer les balises non pertinentes
    for tag in soup(["script", "style", "nav", "footer", "header", "aside", "table"]):
        tag.decompose()

    # Cibler le contenu principal
    main = soup.find("main") or soup.find("article") or soup.find("body")
    text = main.get_text(separator=" ", strip=True)

    # Nettoyage spécifique au français
    text = re.sub(r"\s+", " ", text)
    text = re.sub(r"\[.*?\]", "", text)       # retire [1], [note], [réf]
    text = re.sub(r"\(.*?\)", "", text)       # retire les parenthèses (optionnel)
    text = re.sub(r"[«»„""]", '"', text)     # normalise les guillemets français
    text = re.sub(r"[^\w\sàâäéèêëîïôùûüçœæ.,;:!?'\"-]", " ", text)  # garde accents

    return text.strip()


# ── 2. YAKE ─────────────────────────────────────────────
def extract_yake(text: str) -> list[tuple[str, float]]:
    """
    YAKE gère nativement le français avec LANG='fr'.
    Score : plus il est BAS, plus le mot clé est pertinent.
    https://github.com/LIAAD/yake
    """
    extractor = yake.KeywordExtractor(
        lan=LANG,
        n=NGRAM_MAX,
        dedupLim=0.7,
        dedupFunc="seqm",    # meilleure déduplication pour le français
        windowsSize=2,       # fenêtre de co-occurrence
        top=MAX_KEYWORDS,
    )
    return extractor.extract_keywords(text)


# ── 3. KeyBERT ──────────────────────────────────────────
def load_keybert_fr() -> KeyBERT:
    """
    Modèle multilingue recommandé pour le français.
    Alternatives :
      - "distiluse-base-multilingual-cased-v1"  (plus léger, ~260 Mo)
      - "paraphrase-multilingual-mpnet-base-v2" (plus précis, ~420 Mo)
    """
    model = SentenceTransformer("paraphrase-multilingual-MiniLM-L12-v2")  # ~470 Mo
    return KeyBERT(model=model)


def extract_keybert(text: str, kw_model: KeyBERT) -> list[tuple[str, float]]:
    """
    Score : plus il est HAUT, plus le mot clé est pertinent.
    https://maartengr.github.io/KeyBERT/
    """
    keywords = kw_model.extract_keywords(
        text,
        keyphrase_ngram_range=(1, NGRAM_MAX),
        stop_words=FRENCH_STOP_WORDS,
        use_mmr=True,        # Maximum Marginal Relevance → diversité des résultats
        diversity=0.6,       # 0 = redondant, 1 = très diversifié
        top_n=MAX_KEYWORDS,
    )
    return keywords


# ── Affichage ────────────────────────────────────────────
def display_results(label: str, keywords: list[tuple[str, float]], ascending: bool):
    arrow = "↓ = meilleur" if ascending else "↑ = meilleur"
    print(f"\n── {label} (score {arrow}) ──")
    for kw, score in keywords:
        print(f"  {kw:<40} {score:.4f}")


# ── Main ─────────────────────────────────────────────────
def main():
    print("Chargement du modèle KeyBERT multilingue...")
    kw_model = load_keybert_fr()
    print("Modèle chargé.\n")

    for url in URLS:
        print(f"\n{'='*60}")
        print(f"URL : {url}")

        try:
            text = scrape(url)
            print(f"Texte extrait : {len(text)} caractères")

            display_results("YAKE", extract_yake(text), ascending=True)
            display_results("KeyBERT", extract_keybert(text, kw_model), ascending=False)

        except requests.HTTPError as e:
            print(f"  ⚠ Erreur HTTP : {e}")
        except Exception as e:
            print(f"  ⚠ Erreur inattendue : {e}")


if __name__ == "__main__":
    main()
