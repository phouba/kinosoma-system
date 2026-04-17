# Kinosoma — Architecture du système de connaissances unifié
*Document de référence — v1.2 — 17 avril 2026*

---

## 1. Vision

Kinosoma est un système de gestion de connaissances personnelles qui unifie les ressources dispersées dans Zotero (~8000 documents, 400+ Go), Readwise (~300 articles), YouTube (~9000 vidéos classifiées) et Obsidian (vault sonomaki) en un système explorable, requêtable et maintenu par des agents Claude.

Le nom fait écho à sonomaki (vault Obsidian) et somakino (projet musique).

### Inspirations

- **LLM Wiki (Karpathy, avril 2026)** — Pattern `raw/ → wiki/ → schema` où le LLM compile et maintient un wiki persistant à partir de sources brutes. Le savoir est compilé une fois, pas re-dérivé à chaque requête.
- **"Stop Calling It Memory" (Jonathan Edwards, mars 2026)** — Critique des systèmes markdown-only à grande échelle. Préconise SQLite pour les faits structurés + graph DB pour les relations, markdown comme couche lisible.
- **WikiWise (Tristan Homsi / Readwise, avril 2026)** — App macOS implémentant le pattern Karpathy avec Claude Code intégré, import Readwise natif, rendu HTML navigable.
- **Améliorations Zettelkasten (403-html)** — Aplatissement entités/topics avec MOCs, citations en footnotes, dossier questions/, log sans backlinks.

### Principes

1. **Quatre couches** : sources brutes (immutables) → registre structuré (SQLite) → wikis compilés (markdown) → productions livrables (markdown versionné)
2. **Un registre, plusieurs wikis** : chaque projet est une vue filtrée sur le même registre
3. **Curation explicite** : chaque item a un cycle de vie visible (inbox → triaged → read → processed)
4. **Incrémental** : le système grandit au quotidien sans retraitement massif
5. **Multi-agent** : accessible depuis Claude Chat, Claude Code et Cowork via MCP + skills
6. **Livrables externalisables** : les productions destinées à l'extérieur du système ne contiennent pas de wikilinks, uniquement des citations bibliographiques standard

---

## 2. Architecture quatre couches

```
┌─────────────────────────────────────────────────────────────┐
│  Couche 1 — fulltext/ (sources brutes extraites)            │
│  Non versionné. Stockage local (hors iCloud). Append-only.  │
│  PDFs natifs (pymupdf4llm) · PDFs scannés (GLM-OCR/Tess.)  │
│  EPUBs (Calibre) · Transcripts YouTube (yt-dlp/Whisper)    │
│  Articles Readwise (export) · DOCX/PPTX (MarkItDown)       │
│  Nommage : fulltext/{source}/{partition}/{clé}.md           │
└──────────────────────────┬──────────────────────────────────┘
                           │ extraction automatique
┌──────────────────────────▼──────────────────────────────────┐
│  Couche 2 — registry.db (index structuré central)           │
│  SQLite + FTS5. Stockage local (hors iCloud).               │
│  8000+ items · tags · collections · entités · relations     │
│  Cycle de curation · statut fulltext · ingestions par wiki  │
└──────────────────────────┬──────────────────────────────────┘
                           │ vues filtrées par projet
┌──────────────────────────▼──────────────────────────────────┐
│  Couche 3 — wiki/ (connaissances compilées)                 │
│  Versionné (Git + GitHub). Dans iCloud. Léger.              │
│  wiki/philaidu/ · wiki/general/ · wiki/somakino/            │
│  Chaque wiki : SCHEMA.md, index.md, log.md, fiches .md      │
└──────────────────────────┬──────────────────────────────────┘
                           │ mobilisation éditoriale
┌──────────────────────────▼──────────────────────────────────┐
│  Couche 4 — productions/ (livrables éditoriaux)             │
│  Versionné (Git + GitHub). Dans iCloud.                     │
│  Articles, questionnaires, formations, supports graphiques  │
│  Chaque livrable : drafts/ (wikilinks OK) + versions livrées│
│  (citations standard seulement)                             │
└─────────────────────────────────────────────────────────────┘
```

### Chargement par couches dans Claude Chat

| Couche | Contenu | Taille | Chargement |
|--------|---------|--------|------------|
| L0 | SCHEMA.md + index.md + log.md (dernières entrées) | ~500 tokens | Toujours synced (GitHub) |
| L1 | Fiches wiki (auteurs, concepts, problèmes, sources) | ~50-100 Ko | Toujours synced (GitHub) |
| L2 | Productions en cours (drafts, versions) | ~100-300 Ko | Toujours synced (GitHub) |
| L3 | Résumés de sources détaillés | ~200 Ko | Synced ou via MCP Obsidian |
| L4 | Fulltexts intégraux | Plusieurs Go | Jamais synced, accès filesystem direct |

**Bénéfice immédiat** : résout le problème d'offloading. Le wiki compact est toujours synced ; les fulltexts sont accessibles via filesystem sans passer par le sync GitHub.

---

## 3. Topologie de stockage

### Vault séparé

Kinosoma est un vault Obsidian et un repo GitHub distincts de `sonomaki`. Raisons principales :

- Configuration Obsidian indépendante (plugins, graph view ciblé wiki)
- Historique git centré sur la connaissance, sans bruit des autres workflows
- Unité partageable isolée du vault personnel
- Cohérence nominale : `kinosoma/` (iCloud, git) ↔ `kinosoma-data/` (local)

Le vault `sonomaki` conserve son rôle de vault personnel (journal, workflows opérationnels, notes de travail instables). Les wikilinks inter-vault ne sont pas supportés nativement par Obsidian mais restent accessibles aux agents Claude via les deux instances MCP nommées (voir section 9).

### Séparation iCloud / local

Deux racines distinctes, pour des raisons de fiabilité et de performance.

**`kinosoma/` — dans iCloud** (versionné par Git + GitHub)
- Contenu léger, édité interactivement, partagé avec l'iPad
- iCloud gère bien les petits volumes versionnés
- L'iPad accède en lecture aux wikis et productions

**`kinosoma-data/` — hors iCloud** (sauvegarde par rsync vers disque externe)
- Contenu lourd (plusieurs Go de fulltexts, base SQLite active)
- iCloud a une performance dégradée sur les milliers de petits fichiers et une histoire de corruption sur les SQLite WAL
- Backup via Time Machine + rsync hebdomadaire vers un disque externe ou un NAS

### Structure

```
~/Library/Mobile Documents/com~apple~CloudDocs/kinosoma/   ← iCloud
├── system/                            ← SYNCED, git subtree public (voir section 11)
│   ├── ARCHITECTURE.md               ← CE FICHIER
│   ├── SETUP.md                      ← guide d'installation
│   ├── CLAUDE_CONTEXT.template.md    ← convention de passation (générique)
│   ├── config.toml.template          ← chemins génériques commentés
│   ├── paths.py                      ← résolution canonique des chemins
│   ├── registry_schema.sql
│   ├── registry_queries.sql
│   ├── scripts/
│   │   ├── populate_from_zotero.py
│   │   ├── populate_from_readwise.py
│   │   ├── populate_from_youtube.py
│   │   └── extract_fulltext.py
│   └── skills/                       ← skills génériques (triage, ingest, etc.)
├── wiki/                              ← SYNCED (Git + GitHub)
│   ├── philaidu/
│   │   ├── SCHEMA.md
│   │   ├── index.md
│   │   ├── log.md
│   │   ├── auteurs/
│   │   ├── concepts/
│   │   ├── problemes/
│   │   ├── sources/
│   │   └── questions/
│   ├── general/
│   │   ├── SCHEMA.md, index.md, log.md
│   │   └── topics/, entities/, sources/
│   └── somakino/
│       ├── SCHEMA.md, index.md, log.md
│       └── instruments/, techniques/, plugins/, playlists/
├── productions/                       ← SYNCED (Git + GitHub)
│   ├── philaidu/
│   │   ├── articles/
│   │   ├── questionnaires/
│   │   ├── formations/
│   │   └── supports/
│   ├── general/
│   └── somakino/
├── config.toml                        ← GITIGNORED (chemins réels)
└── CLAUDE_CONTEXT.md                  ← GITIGNORED (état courant de session)

~/kinosoma-data/                       ← LOCAL (non iCloud, non versionné)
├── fulltext/
│   ├── zotero/
│   │   ├── AB/ABCD1234.md
│   │   ├── AB/ABCD1234_assets/
│   │   │   ├── p3_0.png
│   │   │   └── p3_1.png
│   │   └── CD/CDEF5678.md
│   ├── readwise/rw_98765.md
│   ├── youtube/yt_dQw4w9WgXcQ.md
│   └── .archive/
│       └── zotero/AB/ABCD1234_2026-04-17_pymupdf4llm.md
├── registry.db
├── registry.db-wal
└── registry.db-shm

/Volumes/External/kinosoma-backup/    ← rsync hebdomadaire
├── fulltext/
└── registry_dumps/
    └── registry_2026-04-14.sql.gz
```

### Fichiers gitignorés à la racine de `kinosoma/`

```gitignore
config.toml
CLAUDE_CONTEXT.md
```

### Migration progressive depuis sonomaki

Les dossiers suivants restent dans `sonomaki` et migrent progressivement vers `kinosoma` :

- `PhilAIDU/SESSIONS/` — conservé en l'état dans sonomaki (notes de travail instables)
- `PhilAIDU/AUTEURS/`, `CONCEPTS/`, `PROBLEMES/` → migrent vers `kinosoma/wiki/philaidu/` au fil des sessions
- `PhilAIDU/textes/` → migrent vers `kinosoma-data/fulltext/zotero/`

Les nouvelles fiches sont créées directement dans `kinosoma/wiki/philaidu/`. Les fiches existantes migrent à la demande.

### Backup

- **Time Machine** : couvre `~/kinosoma-data/` par défaut.
- **rsync hebdomadaire** : launchd job qui sauvegarde `~/kinosoma-data/fulltext/` vers disque externe.
- **Dump SQL hebdomadaire** : `sqlite3 registry.db .dump | gzip > backup.sql.gz`.
- **iCloud automatique** : tout ce qui est dans `kinosoma/` est sauvegardé côté Apple.

---

## 4. Séparation public / privé

### Principe

Le dossier `system/` contient exclusivement des éléments réutilisables et sans données personnelles : schémas, scripts, templates, documentation. Il est conçu pour être publié séparément.

Le contenu personnel (wiki, productions, config réelle, contexte de session) reste dans le repo privé et n'est jamais publié.

### Deux repos GitHub

| Repo | Visibilité | Contenu |
|------|------------|---------|
| `phouba/kinosoma` (privé) | Privé | Vault complet : `system/` + `wiki/` + `productions/` (hors gitignorés) |
| `phouba/kinosoma-system` (public) | Public | Uniquement le contenu de `system/` |

### Mécanisme : git subtree

`system/` est maintenu comme git subtree dans le repo privé. La commande de publication vers le repo public :

```bash
git subtree push --prefix=system kinosoma-system main
```

Aucune duplication manuelle. Une seule commande publie les derniers changements de `system/` vers `phouba/kinosoma-system`.

### Règles de contenu pour `system/`

- Aucun chemin personnel (utilisateur, machine)
- Aucune référence à des projets spécifiques (noms de wikis, noms de collections)
- Aucune clé ou token
- Les templates (`config.toml.template`, `CLAUDE_CONTEXT.template.md`) utilisent des placeholders documentés
- La documentation reste générique : "votre vault", "votre registre", pas de références à des workflows personnels

---

## 5. Configuration centrale (config.toml)

Un fichier TOML unique centralise tous les chemins et options globales. Modifiable sans toucher au code. Lu par tous les scripts Python via `tomllib` (stdlib Python 3.11+).

### Emplacement

`~/Library/Mobile Documents/com~apple~CloudDocs/kinosoma/config.toml` (gitignored)

Un template public est disponible dans `system/config.toml.template`.

### Contenu de référence

```toml
# Kinosoma — Configuration globale
# Copier depuis system/config.toml.template et adapter les chemins.

[paths]
# Racines
vault = "~/Library/Mobile Documents/com~apple~CloudDocs/kinosoma"
data = "~/kinosoma-data"
backup = "/Volumes/External/kinosoma-backup"

# Données lourdes (hors iCloud)
fulltext = "~/kinosoma-data/fulltext"
registry = "~/kinosoma-data/registry.db"

# Contenu versionné (iCloud + Git)
wiki = "~/Library/Mobile Documents/com~apple~CloudDocs/kinosoma/wiki"
productions = "~/Library/Mobile Documents/com~apple~CloudDocs/kinosoma/productions"

# Sources externes
zotero_storage = "~/Zotero/storage"
readwise_cache = "~/kinosoma-data/readwise_cache"

[wikis]
active = ["philaidu", "general", "somakino"]
default = "philaidu"

[extraction]
default_tool = "pymupdf4llm"
extract_images_by_default = false
extract_tables_by_default = false
ocr_engine = "glm-ocr"
ocr_languages = ["fra", "eng"]

[extraction.tools]
pymupdf4llm = { binary = "python", module = "pymupdf4llm" }
marker = { binary = "marker_single" }
docling = { binary = "python", module = "docling" }
markitdown = { binary = "markitdown" }
glm_ocr = { endpoint = "http://localhost:11973" }

[partition]
zotero_prefix_length = 2
readwise_partitioned = false
youtube_partitioned = false

[archive]
keep_previous_versions = true
archive_retention_days = 30

[rag]
enabled = false
scope = "wiki"
embeddings_model = "all-MiniLM-L6-v2"

[git]
vault_remote = "phouba/kinosoma"
system_remote = "phouba/kinosoma-system"
autocommit_script = "~/scripts/autocommit_kinosoma.sh"
```

### Fonction de résolution des chemins

Toute la logique de résolution (`source_type` + `source_key` → chemin fulltext) vit dans `system/paths.py`. Si la stratégie de partition change, une seule fonction est modifiée.

```python
# paths.py (extrait)
import tomllib
from pathlib import Path

_CONFIG = None

def config():
    global _CONFIG
    if _CONFIG is None:
        cfg_path = Path("~/Library/Mobile Documents/com~apple~CloudDocs/kinosoma/config.toml").expanduser()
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
```

---

## 6. Schéma de la base de données (registry.db)

### Tables principales

| Table | Rôle | Clé |
|-------|------|-----|
| `items` | Registre central — un item par document (toutes sources) | `(source_type, source_key)` UNIQUE |
| `item_tags` | Tags multivalués par item | `(item_id, tag)` PK |
| `item_collections` | Collections Zotero (mapping) | `(item_id, collection_key)` PK |
| `item_media` | Images extraites des fulltexts | Auto-increment |
| `entities` | Auteurs, concepts, thèmes extraits par LLM | `(name, type)` UNIQUE |
| `entity_wiki_pages` | Liens entité → page wiki par projet | `(entity_id, wiki_name)` PK |
| `links` | Relations item↔entité et entité↔entité, scopées par wiki | Auto-increment |
| `wiki_ingestions` | Suivi d'ingestion par wiki | `(item_id, wiki_name)` PK |
| `wiki_screening` | Pré-classification LLM pour nouveaux wikis | `(item_id, wiki_name)` PK |
| `wiki_log` | Journal structuré des opérations | Auto-increment |
| `wikis` | Registre des wikis eux-mêmes | `name` PK |
| `productions` | Livrables en cours ou finalisés | Auto-increment |
| `production_sources` | Mobilisation de fiches wiki dans un livrable | `(production_id, wiki_name, page_path)` PK |
| `fulltext_search` | Index FTS5 pour recherche plein texte | Virtuelle |

### Champs fulltext sur `items`

```sql
ALTER TABLE items ADD COLUMN fulltext_path TEXT;
ALTER TABLE items ADD COLUMN fulltext_tool TEXT;
ALTER TABLE items ADD COLUMN fulltext_extracted_at TEXT;
ALTER TABLE items ADD COLUMN fulltext_options TEXT;     -- JSON: {"images": false, "tables": "basic"}
ALTER TABLE items ADD COLUMN canonical_of INTEGER;      -- FK items.id pour doublons cross-source
```

### Cycle de curation (champ `items.curation_status`)

```
inbox → triaged → queued → skimmed → read → processed → archived
                                                 ↑
                                            excluded (hors sujet)
```

### Cycle d'extraction fulltext (champ `items.fulltext_status`)

```
not_processed → native_extracted    (PDF natif, pymupdf4llm)
              → ocr_extracted       (PDF scanné, GLM-OCR/Tesseract)
              → epub_extracted      (EPUB, Calibre)
              → transcript_yt       (sous-titres YouTube, yt-dlp)
              → transcript_whisper  (audio transcrit, Whisper)
              → readwise_imported   (contenu Readwise)
              → office_extracted    (DOCX/PPTX, MarkItDown)
              → not_applicable      (vidéo musicale, image...)
              → extraction_failed   (à réessayer)
```

### Relations (champ `links.relation_type`)

- Item → entité : `authored_by`, `discusses`, `mentions`
- Entité → entité : `references`, `extends`, `opposes`, `part_of`, `related_to`
- Item → item : `cites`, `responds_to`
- Les relations `authored_by` ont `wiki_name = NULL` (universelles)
- Les relations `discusses` sont scopées par wiki (angle d'analyse différent)

### Fichiers SQL de référence

- `system/registry_schema.sql` — Schéma complet avec CREATE TABLE, index, vues, commentaires
- `system/registry_queries.sql` — Requêtes de référence par cas d'usage

---

## 7. Références aux sources dans les fiches wiki

### Format canonique

Chaque fiche référençant une source utilise deux niveaux complémentaires.

**Frontmatter (machine-readable)** :

```yaml
---
type: auteur
nom: Foucault, Michel
sources:
  - {source_type: zotero, source_key: ABCD1234}
  - {source_type: zotero, source_key: EFGH5678}
---
```

**Corps de la fiche (human-readable)** :

```markdown
## Foucault, Michel

Voir *Les mots et les choses* (1966) — [Zotero](zotero://select/library/items/ABCD1234)
```

### Rationale

- Le frontmatter est la source de vérité pour les scripts et `registry.db`. La clé Zotero est stable et résolvable via `paths.py` → chemin fulltext dans `kinosoma-data/`.
- L'URI `zotero://select/library/items/CLEF` ouvre directement l'item dans l'application Zotero depuis n'importe quel contexte (Obsidian, terminal, Claude).
- Pas de symlink ni de wikilinks vers `kinosoma-data/` : les fulltexts sont volumineux, non versionnés, et l'accès machine suffit.

---

## 8. Extraction et gestion des sources

### 8.1 Pipeline d'extraction par défaut

**Déclencheur** : launchd quotidien ou manuel
**Agent** : script Python (`system/scripts/extract_fulltext.py`)
**Entrée** : nouveaux items Zotero / Readwise / YouTube
**Sortie** : fichier fulltext dans `kinosoma-data/fulltext/` + mise à jour `items.fulltext_*`

Pipeline par source :

| Source | Outil par défaut | Particularités |
|--------|-----------------|----------------|
| Zotero PDF natif | `pymupdf4llm` | multi-colonnes géré nativement, pas d'images par défaut |
| Zotero PDF scanné | `pymupdf4llm` avec adaptateur GLM-OCR ou Tesseract | OCR automatique si texte non extractible |
| Zotero EPUB | `ebook-convert` (Calibre) | texte structuré natif |
| Zotero DOCX/PPTX | `markitdown` | fallback pour formats non-PDF |
| YouTube avec captions | `yt-dlp --write-auto-sub` → SRT → MD | ~70% des vidéos avec transcripts |
| YouTube sans captions | `yt-dlp -x` → `whisper large-v3` | ~25%, CPU intensif |
| YouTube sans parole | marqué `not_applicable` | ~5% (musique, ambient) |
| Readwise | export contenu article | |

**Par défaut, pas d'extraction d'images, pas de traitement poussé des tableaux.**

### 8.2 Re-extraction à la demande

**Déclencheur** : skill `/re-extract <clé> [options]`
**Options** :
- `--tool {pymupdf4llm|marker|docling}` : forcer un outil
- `--with-images` : extraire les images dans `{clé}_assets/`
- `--with-tables` : traitement renforcé des tableaux
- `--full-precision` : Marker `--use_llm` pour précision maximale

**Comportement** :
1. Archive la version précédente dans `fulltext/.archive/{source}/{partition}/{clé}_{date}_{tool}.md`
2. Relance l'extraction avec les nouvelles options
3. Met à jour `items.fulltext_tool`, `fulltext_options`, `fulltext_extracted_at`
4. Si images extraites : peuple `item_media` avec chemin, page, description LLM

### 8.3 Triage (quotidien, ~5 min)

**Déclencheur** : skill `/triage` ou session Claude Chat
**Entrée** : items avec `curation_status = 'inbox'`
**Sortie** : tags, `relevance_score`, `priority`, `estimated_read_minutes`, passage en `triaged`

Le LLM classe sur titre + auteur + abstract (pas besoin du fulltext).

### 8.4 Résumé express — skim (à la demande, ~10 min)

**Déclencheur** : skill `/skim` sur items prioritaires
**Entrée** : fulltext d'un item `triaged` ou `queued`
**Sortie** : résumé 5-10 lignes, passage en `skimmed`

### 8.5 Ingestion wiki (à la demande)

**Déclencheur** : skill `/ingest` ou commande Claude Code
**Entrée** : fulltext + index du wiki cible + SCHEMA du wiki
**Sortie** :
1. Création/mise à jour de la page source dans `wiki/{projet}/sources/`
2. Création/mise à jour des fiches auteurs, concepts, problèmes
3. Extraction d'entités et de relations dans `registry.db`
4. Mise à jour de `index.md` et `log.md`
5. Passage de `wiki_ingestions.status` à `ingested`

### 8.6 Peuplement d'un nouveau wiki — seed (ponctuel)

**Déclencheur** : création d'un nouveau wiki
**Entonnoir** :
```
8000 items
  ↓ filtre métadonnées (SQL, instant)         → ~500 candidats
  ↓ recherche fulltext FTS5 (instant)         → +200 supplémentaires
  ↓ propagation graphe relations (SQL)        → +50 inattendus
  ↓ dédoublonnage                             → ~600 uniques
  ↓ screening LLM léger (titre+abstract)      → ~120 confirmés
  ↓ ingestion complète (progressif)           → fiches wiki créées
```

### 8.7 Lint (périodique)

**Déclencheur** : skill `/lint` ou cron hebdomadaire
**Vérifie** : entités orphelines, relations à faible confiance, items modifiés depuis ingestion, pages wiki sans backlinks, contradictions entre sources, cohérence `production_sources` ↔ contenu effectif des livrables.

---

## 9. Productions et livrables

### 9.1 Structure d'une production

```
productions/{projet}/{type}/{slug}/
├── drafts/                       ← brouillons, wikilinks BIENVENUS
│   ├── plan.md
│   ├── v1-2025-10-01.md
│   └── NOTES.md
├── v1.md, v2.md, ..., FINAL.md  ← LIVRABLES, citations standard uniquement
├── sources.md                    ← bibliographie + tracker fiches wiki mobilisées
└── assets/                       ← figures, images, diagrammes du livrable
```

### 9.2 Principe fondamental : livrables externalisables

**Un livrable doit être lisible hors du système Kinosoma.**

- Les fichiers dans `drafts/` peuvent contenir des wikilinks `[[Auteur]]` sans restriction.
- Les fichiers hors de `drafts/` ne contiennent que des citations bibliographiques standard `(Auteur, année)`.

La traçabilité wiki → livrable vit à trois endroits :
1. `sources.md` : section "Fiches wiki mobilisées"
2. `registry.db.production_sources` : source de vérité structurée
3. Commentaires HTML `<!-- source: [[Auteur]] -->` à côté des citations converties

### 9.3 Compilation drafts → livrable

**Déclencheur** : skill `/compile-for-delivery <chemin-draft>`
**Opérations** :
1. Détection des wikilinks `[[Auteur]]` / `[[Concept]]`
2. Résolution via les frontmatters des fiches wiki → références Zotero canoniques
3. Remplacement par citations bibliographiques au format choisi dans le frontmatter du draft
4. Génération/mise à jour de la section Bibliographie dans `sources.md`
5. Ajout des commentaires HTML de traçabilité
6. Mise à jour de `registry.db.production_sources`
7. Création/mise à jour du fichier livrable

### 9.4 Traduction wiki → document linéaire

Skill `/compile-linear <wiki> <plan.md>` : prend un plan (liste ordonnée de fiches) et produit un draft linéaire. Le draft peut ensuite être édité puis passé par `/compile-for-delivery`.

---

## 10. Images et diagrammes

### 10.1 Images extraites des sources

**Emplacement** : `kinosoma-data/fulltext/{source}/{partition}/{clé}_assets/`
**Versionnement** : non (suit `fulltext/`, hors iCloud, hors Git)
**Extraction** : opt-in via `/re-extract --with-images`
**Indexation** : table `item_media` avec chemin, page d'origine, type, description LLM

### 10.2 Images intégrées au wiki

**Emplacement** : `kinosoma/wiki/{projet}/assets/`
**Versionnement** : oui (Git + GitHub, dans iCloud)
**Volume** : petit par design, quelques dizaines de fichiers par wiki

### 10.3 Images des productions

**Emplacement** : `kinosoma/productions/{projet}/{type}/{slug}/assets/`
**Versionnement** : oui (Git + GitHub, dans iCloud)

### 10.4 Diagrammes

1. **Mermaid** — flowcharts, séquences, états (diff-able, grep-able)
2. **SVG éditable** — diagrammes complexes, avec export PNG à côté
3. **PNG/JPEG** — dernier recours, toujours avec fichier source si possible

---

## 11. Accès par les agents Claude

| Agent | Accès registre | Accès wiki | Accès productions | Accès fulltext | Opérations typiques |
|-------|---------------|------------|------------------|----------------|-------------------|
| Claude Chat | Via skills Python | GitHub sync | GitHub sync | Filesystem via paths.py | Conception, query, triage, rédaction |
| Claude Code | sqlite3 CLI / Python | Fichiers directs | Fichiers directs | Fichiers directs | Ingest, lint, scripts, seed, compilation |
| Cowork | bash / Python | MCP Obsidian | MCP Obsidian | MCP Obsidian | Maintenance, batch |

### MCP Obsidian — deux instances nommées

`claude_desktop_config.json` déclare deux instances séparées :

```json
"obsidian-sonomaki": {
  "command": "...", "args": ["...path_to_sonomaki..."]
},
"obsidian-kinosoma": {
  "command": "...", "args": ["...path_to_kinosoma..."]
}
```

Les outils apparaissent préfixés : `obsidian-sonomaki:read_note`, `obsidian-kinosoma:write_note`, etc. Cela permet aux agents d'accéder aux deux vaults simultanément (utile pendant la migration progressive PhilAIDU).

### Autres MCP disponibles

- **Zotero** (`zotero_get_recent`, `zotero_get_item_metadata`, `zotero_get_item_fulltext`) — source de vérité bibliographique
- **Readwise** (`reader_list_documents`, `reader_get_document_details`) — articles et highlights
- **YouTube** (`transcripts_getTranscript`, `videos_getVideo`) — transcripts et métadonnées
- **Things** — gestion de tâches

### Outils externes en périphérie

- **NotebookLM / YouMind** : exploration conversationnelle d'un corpus ciblé. Alimentés par skill `/export-corpus <projet|thème>`. Flux : `registry.db` → export ciblé → NotebookLM/YouMind → livrable retourné dans `productions/`.

---

## 12. Décisions techniques

### Vault séparé de sonomaki

**Décision** : `kinosoma/` est un vault Obsidian et repo GitHub distincts de `sonomaki`.

**Rationale** :
- `wiki/` et `productions/` sont les pièces maîtresses du système, pas des sous-dossiers parmi d'autres dans un vault personnel
- Historique git propre centré sur la connaissance
- Unité partageable sans exposer `sonomaki`
- Cohérence nominale avec `kinosoma-data/`
- Coût : wikilinks inter-vault Obsidian non supportés nativement, compensé par deux instances MCP nommées

### Pas de symlink vers fulltext

**Décision** : aucun symlink depuis `kinosoma/` vers `kinosoma-data/fulltext/`.

**Rationale** :
- La clé Zotero dans le frontmatter suffit pour l'accès machine (via `paths.py`)
- L'URI `zotero://select/library/items/CLEF` suffit pour la navigation humaine
- Un symlink dans iCloud ajoute de la complexité sans apporter de bénéfice réel
- `fulltext/` non versionné : 8000+ fichiers .md poluteraient le vault

### Séparation public / privé par git subtree

**Décision** : `system/` est un git subtree publié séparément dans `phouba/kinosoma-system`.

**Rationale** :
- Permet de partager l'outillage générique sans exposer les données personnelles
- Aucune duplication manuelle : un seul `git subtree push`
- La frontière est structurelle (dossier), pas seulement `.gitignore`

### SQLite plutôt que Kuzu (graph DB)

**Décision** : SQLite seul avec table `links` pour les relations. Migration vers Kuzu possible plus tard si les traversées multi-hop deviennent fréquentes.

**Rationale** :
- Usage estimé 80% filtres / 20% traversées
- SQLite suffit avec CTE récursives pour les traversées modérées
- Un seul fichier, accessible par tous les agents
- La table `links` se mappe directement en nœuds/arêtes Kuzu si migration nécessaire

### Stockage des données lourdes hors iCloud

**Décision** : `fulltext/` et `registry.db` dans `~/kinosoma-data/` (local), pas dans iCloud.

**Rationale** :
- iCloud a une performance dégradée avec beaucoup de petits fichiers
- SQLite WAL a une histoire documentée de corruption en iCloud
- Volume potentiellement 5-15 Go de texte
- Time Machine + rsync vers disque externe suffit

### FTS5 progressif

**Décision** : commencer par indexer titre + abstract seulement.

**Rationale** :
- FTS5 titre+abstract ≈ 50 Mo pour 8000 items
- FTS5 texte complet ≈ 2-5 Go
- Les requêtes fulltext peuvent aussi être faites via grep/ripgrep

### Extraction PDF : pymupdf4llm par défaut

**Décision** : `pymupdf4llm` comme outil par défaut, re-extraction à la demande avec d'autres outils.

**Rationale** :
- Multi-colonnes géré nativement (priorité pour les articles académiques)
- 10x plus rapide que les solutions GPU, CPU-only
- OCR automatique via adaptateurs (Tesseract, GLM-OCR, RapidOCR)
- Images extractibles mais non extraites par défaut

### RAG sur wiki plutôt que sur raw

**Décision** : si un RAG vectoriel est introduit (phase 5), il portera sur le wiki compilé, pas sur le fulltext brut.

**Rationale** :
- Le wiki est un corpus propre, conceptuellement dense, petit (~10-12k fiches)
- NotebookLM/YouMind couvrent déjà le besoin de RAG conversationnel sur corpus ciblé

### Livrables sans wikilinks

**Décision** : les fichiers livrables (hors `drafts/`) ne contiennent que des citations bibliographiques standard.

**Rationale** :
- Un livrable doit être lisible hors du système Kinosoma
- Les wikilinks sont acceptables dans `drafts/` comme espace de pensée

### MemPalace non intégré

**Décision** : ne pas intégrer MemPalace dans l'architecture Kinosoma.

**Rationale** :
- Résout un problème différent (mémoire conversationnelle vs gestion de connaissances)
- La mémoire native Claude + les CLAUDE_CONTEXT.md (skill /handoff) couvrent le besoin de mémoire conversationnelle

### Configuration centralisée (config.toml)

**Décision** : un fichier TOML unique à la racine de `kinosoma/`, gitignored, avec un template public dans `system/`.

**Rationale** :
- Modifiable sans toucher au code
- TOML lu nativement par Python 3.11+ via `tomllib`
- Le template public ne contient aucun chemin personnel

---

## 13. Priorités d'implémentation

### Phase 0 — Fondations (prioritaire)

- [ ] Créer le vault `kinosoma/` dans iCloud
- [ ] Créer le repo privé `phouba/kinosoma` et initialiser le git subtree `system/`
- [ ] Créer le repo public `phouba/kinosoma-system`
- [ ] Copier `ARCHITECTURE.md` dans `kinosoma/system/`
- [ ] Créer `system/SETUP.md` (guide d'installation : kinosoma-data/, ckinosoma, autocommit, MCP)
- [ ] Créer `system/config.toml.template` et `system/CLAUDE_CONTEXT.template.md`
- [ ] Créer `kinosoma/config.toml` (chemins réels, gitignored)
- [ ] Créer `~/kinosoma-data/` avec `fulltext/`
- [ ] Créer `kinosoma/wiki/` et `kinosoma/productions/`
- [ ] Créer `registry.db` avec le schéma SQL
- [ ] Configurer rsync hebdomadaire vers disque externe (launchd)
- [ ] Ajouter la fonction zsh `ckinosoma` (pendant de `csonomaki`)
- [ ] Créer `~/scripts/autocommit_kinosoma.sh` + launchd 9h/18h
- [ ] Configurer les deux instances MCP Obsidian dans `claude_desktop_config.json`
- [ ] Migrer les fiches PhilAIDU existantes vers `kinosoma/wiki/philaidu/` (premier lot)

### Phase 1 — Peuplement du registre

- [ ] Script `system/scripts/populate_from_zotero.py`
- [ ] Script `system/scripts/populate_from_readwise.py`
- [ ] Script `system/scripts/populate_from_youtube.py` (à partir de `liked_classification.md`)

### Phase 2 — Pipeline fulltext

- [ ] Script `system/scripts/extract_fulltext.py`
- [ ] Script `system/scripts/extract_transcripts.py`
- [ ] launchd pour extraction incrémentale quotidienne
- [ ] Peuplement FTS5 (titre + abstract initialement)
- [ ] Skill `/re-extract` avec options

### Phase 3 — Skills d'ingestion wiki

- [ ] Skill `/triage`
- [ ] Skill `/skim`
- [ ] Skill `/ingest`
- [ ] Skill `/seed-wiki`
- [ ] Skill `/lint`

### Phase 4 — Productions et frontend

- [ ] Migrer l'article court PhilAIDU existant vers `productions/philaidu/articles/`
- [ ] Skill `/compile-for-delivery`
- [ ] Skill `/compile-linear`
- [ ] Skill `/export-corpus`
- [ ] Tester WikiWise sur `kinosoma/wiki/`
- [ ] Intégration avec Life Board : onglet "Knowledge"

### Phase 5 — Enrichissements futurs

- [ ] Test empirique : Claude + MCP wiki vs NotebookLM vs RAG local
- [ ] Si RAG justifié : embeddings du wiki via sqlite-vec
- [ ] Migration Kuzu si traversées complexes fréquentes
- [ ] FTS5 texte complet

---

## 14. Références

- Karpathy, A. (2026). *LLM Wiki*. https://gist.github.com/karpathy/442a6bf555914893e9891c11519de94f
- Edwards, J. (2026). *Stop Calling It Memory*. https://limitededitionjonathan.substack.com/p/stop-calling-it-memory-the-problem
- Homsi, T. (2026). *WikiWise*. https://github.com/TristanH/wikiwise
- 403-html. (2026). *Améliorations Zettelkasten au LLM Wiki*. Commentaire sur le gist Karpathy.

---

*Ce document est la référence architecturale du projet Kinosoma. Il sera mis à jour au fur et à mesure de l'implémentation. Pour le contexte de session, voir `CLAUDE_CONTEXT.md` (gitignored) ou le template dans `system/CLAUDE_CONTEXT.template.md`.*

---

## Changelog

**v1.2 — 17 avril 2026**
- Vault `kinosoma/` séparé de `sonomaki` (vault Obsidian + repo GitHub distincts)
- `sonomaki-data/` renommé en `kinosoma-data/` pour cohérence nominale
- `Workflows/knowledge-system/` supprimé : scripts et config migrent dans `kinosoma/system/`
- Structure public/privé : `system/` comme git subtree vers `phouba/kinosoma-system` (public)
- `config.toml` et `CLAUDE_CONTEXT.md` gitignorés ; templates génériques dans `system/`
- `CLAUDE_CONTEXT.template.md` sans références à des projets ou workflows privés
- Fulltext non versionné (suppression du symlink) : navigation via URI Zotero, accès machine via `paths.py`
- Format canonique de référence aux sources : frontmatter YAML + URI Zotero dans le corps
- MCP Obsidian : deux instances nommées (`obsidian-sonomaki`, `obsidian-kinosoma`)
- Migration PhilAIDU progressive : SESSIONS restent dans sonomaki, fiches migrent vers kinosoma/wiki/
- Phase 0 mise à jour avec les nouvelles étapes de fondation
- Fonction zsh `ckinosoma` et `autocommit_kinosoma.sh` documentés

**v1.1 — 17 avril 2026**
- Ajout de la 4ème couche `productions/`
- Topologie de stockage séparée : iCloud vs local
- Pipeline PDF révisé : pymupdf4llm par défaut
- Tables `productions` et `production_sources`
- Section dédiée aux images et diagrammes
- Configuration centralisée `config.toml`

**v1.0 — 17 avril 2026**
- Version initiale : trois couches (fulltext, registry, wiki)
