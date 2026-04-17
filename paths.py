"""Résolution canonique des chemins Kinosoma."""

import tomllib
from pathlib import Path

_CONFIG = None


def config() -> dict:
    global _CONFIG
    if _CONFIG is None:
        cfg_path = Path(
            "~/Library/Mobile Documents/com~apple~CloudDocs/kinosoma/config.toml"
        ).expanduser()
        with open(cfg_path, "rb") as f:
            _CONFIG = tomllib.load(f)
    return _CONFIG


def fulltext_path(source_type: str, source_key: str) -> Path:
    """Chemin canonique du fulltext pour une clé donnée."""
    root = Path(config()["paths"]["fulltext"]).expanduser()
    if source_type == "zotero":
        prefix_len = config()["partition"]["zotero_prefix_length"]
        prefix = source_key[:prefix_len].upper()
        return root / "zotero" / prefix / f"{source_key}.md"
    elif source_type == "readwise":
        return root / "readwise" / f"rw_{source_key}.md"
    elif source_type == "youtube":
        return root / "youtube" / f"yt_{source_key}.md"
    else:
        raise ValueError(f"Unknown source_type: {source_type}")


def fulltext_assets_dir(source_type: str, source_key: str) -> Path:
    """Dossier d'assets (images extraites) pour un item."""
    md_path = fulltext_path(source_type, source_key)
    return md_path.parent / f"{md_path.stem}_assets"


def archive_path(source_type: str, source_key: str, date: str, tool: str) -> Path:
    """Chemin d'archive pour une version précédente du fulltext."""
    root = Path(config()["paths"]["fulltext"]).expanduser() / ".archive"
    if source_type == "zotero":
        prefix_len = config()["partition"]["zotero_prefix_length"]
        prefix = source_key[:prefix_len].upper()
        return root / "zotero" / prefix / f"{source_key}_{date}_{tool}.md"
    elif source_type == "readwise":
        return root / "readwise" / f"rw_{source_key}_{date}_{tool}.md"
    elif source_type == "youtube":
        return root / "youtube" / f"yt_{source_key}_{date}_{tool}.md"
    else:
        raise ValueError(f"Unknown source_type: {source_type}")


def wiki_path(wiki_name: str) -> Path:
    """Chemin canonique du dossier d'un wiki."""
    root = Path(config()["paths"]["wiki"]).expanduser()
    return root / wiki_name


def production_path(project: str, prod_type: str, slug: str) -> Path:
    """Chemin canonique d'une production."""
    root = Path(config()["paths"]["productions"]).expanduser()
    return root / project / prod_type / slug
