-- Kinosoma — Schéma registry.db
-- SQLite 3.x avec FTS5

PRAGMA journal_mode = WAL;
PRAGMA foreign_keys = ON;

-- ─────────────────────────────────────────────
-- WIKIS
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS wikis (
    name        TEXT PRIMARY KEY,
    label       TEXT NOT NULL,
    description TEXT,
    created_at  TEXT NOT NULL DEFAULT (datetime('now'))
);

-- ─────────────────────────────────────────────
-- ITEMS — registre central
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS items (
    id                      INTEGER PRIMARY KEY AUTOINCREMENT,
    source_type             TEXT NOT NULL CHECK (source_type IN ('zotero', 'readwise', 'youtube')),
    source_key              TEXT NOT NULL,
    title                   TEXT,
    authors                 TEXT,   -- JSON array
    year                    INTEGER,
    abstract                TEXT,
    url                     TEXT,
    item_type               TEXT,   -- article, book, video, etc.
    language                TEXT,
    -- Curation
    curation_status         TEXT NOT NULL DEFAULT 'inbox'
                                CHECK (curation_status IN (
                                    'inbox', 'triaged', 'queued', 'skimmed',
                                    'read', 'processed', 'archived', 'excluded'
                                )),
    relevance_score         REAL,
    priority                INTEGER,
    estimated_read_minutes  INTEGER,
    -- Fulltext
    fulltext_status         TEXT NOT NULL DEFAULT 'not_processed'
                                CHECK (fulltext_status IN (
                                    'not_processed', 'native_extracted', 'ocr_extracted',
                                    'epub_extracted', 'transcript_yt', 'transcript_whisper',
                                    'readwise_imported', 'office_extracted',
                                    'not_applicable', 'extraction_failed'
                                )),
    fulltext_path           TEXT,
    fulltext_tool           TEXT,
    fulltext_extracted_at   TEXT,
    fulltext_options        TEXT,   -- JSON: {"images": false, "tables": "basic"}
    canonical_of            INTEGER REFERENCES items(id),
    -- Metadata
    source_metadata         TEXT,   -- JSON blob source-specific
    created_at              TEXT NOT NULL DEFAULT (datetime('now')),
    updated_at              TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE (source_type, source_key)
);

CREATE INDEX IF NOT EXISTS idx_items_curation_status  ON items (curation_status);
CREATE INDEX IF NOT EXISTS idx_items_fulltext_status  ON items (fulltext_status);
CREATE INDEX IF NOT EXISTS idx_items_source_type      ON items (source_type);
CREATE INDEX IF NOT EXISTS idx_items_year             ON items (year);

-- ─────────────────────────────────────────────
-- ITEM_TAGS
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS item_tags (
    item_id INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    tag     TEXT    NOT NULL,
    PRIMARY KEY (item_id, tag)
);

CREATE INDEX IF NOT EXISTS idx_item_tags_tag ON item_tags (tag);

-- ─────────────────────────────────────────────
-- ITEM_COLLECTIONS (Zotero)
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS item_collections (
    item_id         INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    collection_key  TEXT    NOT NULL,
    collection_name TEXT,
    PRIMARY KEY (item_id, collection_key)
);

-- ─────────────────────────────────────────────
-- ITEM_MEDIA — images extraites
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS item_media (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    item_id     INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    media_path  TEXT    NOT NULL,
    page_number INTEGER,
    media_type  TEXT    DEFAULT 'image',
    description TEXT,   -- description LLM
    created_at  TEXT    NOT NULL DEFAULT (datetime('now'))
);

CREATE INDEX IF NOT EXISTS idx_item_media_item_id ON item_media (item_id);

-- ─────────────────────────────────────────────
-- ENTITIES — auteurs, concepts, thèmes
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS entities (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    name        TEXT NOT NULL,
    type        TEXT NOT NULL CHECK (type IN ('author', 'concept', 'topic', 'organization', 'place', 'other')),
    description TEXT,
    created_at  TEXT NOT NULL DEFAULT (datetime('now')),
    updated_at  TEXT NOT NULL DEFAULT (datetime('now')),
    UNIQUE (name, type)
);

CREATE INDEX IF NOT EXISTS idx_entities_type ON entities (type);
CREATE INDEX IF NOT EXISTS idx_entities_name ON entities (name);

-- ─────────────────────────────────────────────
-- ENTITY_WIKI_PAGES — lien entité → page wiki
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS entity_wiki_pages (
    entity_id   INTEGER NOT NULL REFERENCES entities(id) ON DELETE CASCADE,
    wiki_name   TEXT    NOT NULL REFERENCES wikis(name)  ON DELETE CASCADE,
    page_path   TEXT    NOT NULL,   -- chemin relatif dans le vault
    PRIMARY KEY (entity_id, wiki_name)
);

-- ─────────────────────────────────────────────
-- LINKS — relations item↔entité et entité↔entité
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS links (
    id            INTEGER PRIMARY KEY AUTOINCREMENT,
    source_type   TEXT NOT NULL CHECK (source_type IN ('item', 'entity')),
    source_id     INTEGER NOT NULL,
    target_type   TEXT NOT NULL CHECK (target_type IN ('item', 'entity')),
    target_id     INTEGER NOT NULL,
    relation_type TEXT NOT NULL,
    -- authored_by, discusses, mentions, references, extends, opposes, part_of, related_to, cites, responds_to
    wiki_name     TEXT REFERENCES wikis(name),  -- NULL = universel
    confidence    REAL DEFAULT 1.0,
    created_at    TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE INDEX IF NOT EXISTS idx_links_source ON links (source_type, source_id);
CREATE INDEX IF NOT EXISTS idx_links_target ON links (target_type, target_id);
CREATE INDEX IF NOT EXISTS idx_links_wiki   ON links (wiki_name);
CREATE INDEX IF NOT EXISTS idx_links_relation ON links (relation_type);

-- ─────────────────────────────────────────────
-- WIKI_INGESTIONS — suivi par wiki
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS wiki_ingestions (
    item_id     INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    wiki_name   TEXT    NOT NULL REFERENCES wikis(name) ON DELETE CASCADE,
    status      TEXT    NOT NULL DEFAULT 'pending'
                    CHECK (status IN ('pending', 'ingested', 'skipped', 'failed')),
    page_path   TEXT,   -- chemin de la page source créée
    ingested_at TEXT,
    PRIMARY KEY (item_id, wiki_name)
);

CREATE INDEX IF NOT EXISTS idx_wiki_ingestions_status    ON wiki_ingestions (status);
CREATE INDEX IF NOT EXISTS idx_wiki_ingestions_wiki_name ON wiki_ingestions (wiki_name);

-- ─────────────────────────────────────────────
-- WIKI_SCREENING — pré-classification LLM
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS wiki_screening (
    item_id     INTEGER NOT NULL REFERENCES items(id) ON DELETE CASCADE,
    wiki_name   TEXT    NOT NULL REFERENCES wikis(name) ON DELETE CASCADE,
    relevant    INTEGER NOT NULL DEFAULT 0,  -- 0 / 1
    score       REAL,
    rationale   TEXT,
    screened_at TEXT    NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (item_id, wiki_name)
);

-- ─────────────────────────────────────────────
-- WIKI_LOG — journal structuré
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS wiki_log (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    wiki_name   TEXT    REFERENCES wikis(name),
    operation   TEXT    NOT NULL,  -- ingest, triage, skim, lint, seed, etc.
    item_id     INTEGER REFERENCES items(id),
    details     TEXT,   -- JSON ou texte libre
    created_at  TEXT    NOT NULL DEFAULT (datetime('now'))
);

CREATE INDEX IF NOT EXISTS idx_wiki_log_wiki_name  ON wiki_log (wiki_name);
CREATE INDEX IF NOT EXISTS idx_wiki_log_created_at ON wiki_log (created_at);

-- ─────────────────────────────────────────────
-- PRODUCTIONS
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS productions (
    id          INTEGER PRIMARY KEY AUTOINCREMENT,
    wiki_name   TEXT    NOT NULL REFERENCES wikis(name),
    prod_type   TEXT    NOT NULL,  -- article, questionnaire, formation, support
    slug        TEXT    NOT NULL,
    title       TEXT,
    status      TEXT    NOT NULL DEFAULT 'draft'
                    CHECK (status IN ('draft', 'review', 'delivered', 'archived')),
    path        TEXT,   -- chemin relatif dans le vault
    created_at  TEXT    NOT NULL DEFAULT (datetime('now')),
    updated_at  TEXT    NOT NULL DEFAULT (datetime('now')),
    UNIQUE (wiki_name, prod_type, slug)
);

-- ─────────────────────────────────────────────
-- PRODUCTION_SOURCES — fiches wiki mobilisées
-- ─────────────────────────────────────────────

CREATE TABLE IF NOT EXISTS production_sources (
    production_id   INTEGER NOT NULL REFERENCES productions(id) ON DELETE CASCADE,
    wiki_name       TEXT    NOT NULL,
    page_path       TEXT    NOT NULL,
    PRIMARY KEY (production_id, wiki_name, page_path)
);

-- ─────────────────────────────────────────────
-- FTS5 — index plein texte
-- ─────────────────────────────────────────────

CREATE VIRTUAL TABLE IF NOT EXISTS fulltext_search USING fts5(
    source_type,
    source_key,
    title,
    authors,
    abstract,
    content='items',
    content_rowid='id',
    tokenize='unicode61'
);

-- Triggers de synchronisation FTS5 ↔ items
CREATE TRIGGER IF NOT EXISTS items_ai AFTER INSERT ON items BEGIN
    INSERT INTO fulltext_search (rowid, source_type, source_key, title, authors, abstract)
    VALUES (new.id, new.source_type, new.source_key, new.title, new.authors, new.abstract);
END;

CREATE TRIGGER IF NOT EXISTS items_ad AFTER DELETE ON items BEGIN
    INSERT INTO fulltext_search (fulltext_search, rowid, source_type, source_key, title, authors, abstract)
    VALUES ('delete', old.id, old.source_type, old.source_key, old.title, old.authors, old.abstract);
END;

CREATE TRIGGER IF NOT EXISTS items_au AFTER UPDATE ON items BEGIN
    INSERT INTO fulltext_search (fulltext_search, rowid, source_type, source_key, title, authors, abstract)
    VALUES ('delete', old.id, old.source_type, old.source_key, old.title, old.authors, old.abstract);
    INSERT INTO fulltext_search (rowid, source_type, source_key, title, authors, abstract)
    VALUES (new.id, new.source_type, new.source_key, new.title, new.authors, new.abstract);
END;

-- Trigger updated_at sur items
CREATE TRIGGER IF NOT EXISTS items_updated_at AFTER UPDATE ON items
BEGIN
    UPDATE items SET updated_at = datetime('now') WHERE id = new.id;
END;

-- ─────────────────────────────────────────────
-- VUES
-- ─────────────────────────────────────────────

CREATE VIEW IF NOT EXISTS v_items_pending_fulltext AS
    SELECT * FROM items WHERE fulltext_status = 'not_processed';

CREATE VIEW IF NOT EXISTS v_items_inbox AS
    SELECT * FROM items WHERE curation_status = 'inbox';
