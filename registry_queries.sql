-- Kinosoma — Requêtes de référence par cas d'usage
-- À exécuter avec : sqlite3 ~/kinosoma-data/registry.db

-- ─────────────────────────────────────────────
-- TRIAGE — items inbox par source
-- ─────────────────────────────────────────────

-- Tous les items inbox
SELECT id, source_type, source_key, title, authors, year
FROM items
WHERE curation_status = 'inbox'
ORDER BY source_type, year DESC;

-- Items inbox par source_type
SELECT source_type, COUNT(*) AS nb
FROM items
WHERE curation_status = 'inbox'
GROUP BY source_type;

-- Items inbox Zotero avec abstract (pour triage LLM)
SELECT id, source_key, title, authors, year, abstract
FROM items
WHERE curation_status = 'inbox'
  AND source_type = 'zotero'
  AND abstract IS NOT NULL
ORDER BY year DESC;

-- ─────────────────────────────────────────────
-- FULLTEXT — items à extraire par outil
-- ─────────────────────────────────────────────

-- Tous les items sans fulltext
SELECT id, source_type, source_key, title
FROM items
WHERE fulltext_status = 'not_processed'
ORDER BY source_type, curation_status;

-- Comptage par statut fulltext
SELECT fulltext_status, COUNT(*) AS nb
FROM items
GROUP BY fulltext_status
ORDER BY nb DESC;

-- Items en échec d'extraction
SELECT id, source_type, source_key, title, fulltext_tool
FROM items
WHERE fulltext_status = 'extraction_failed'
ORDER BY updated_at DESC;

-- ─────────────────────────────────────────────
-- INGESTION — items d'un wiki non encore ingérés
-- ─────────────────────────────────────────────

-- Items screened comme pertinents mais pas encore ingérés dans un wiki
SELECT i.id, i.source_type, i.source_key, i.title, ws.score
FROM items i
JOIN wiki_screening ws ON ws.item_id = i.id AND ws.wiki_name = 'philaidu' AND ws.relevant = 1
LEFT JOIN wiki_ingestions wi ON wi.item_id = i.id AND wi.wiki_name = 'philaidu'
WHERE wi.item_id IS NULL
   OR wi.status IN ('pending', 'failed')
ORDER BY ws.score DESC;

-- Progression d'ingestion par wiki
SELECT wiki_name, status, COUNT(*) AS nb
FROM wiki_ingestions
GROUP BY wiki_name, status
ORDER BY wiki_name, nb DESC;

-- ─────────────────────────────────────────────
-- EXPLORATION — entités les plus connectées
-- ─────────────────────────────────────────────

-- Entités avec le plus de liens (toutes relations)
SELECT e.name, e.type, COUNT(l.id) AS nb_links
FROM entities e
JOIN links l ON (l.source_type = 'entity' AND l.source_id = e.id)
             OR (l.target_type = 'entity' AND l.target_id = e.id)
GROUP BY e.id
ORDER BY nb_links DESC
LIMIT 20;

-- Auteurs les plus cités dans un wiki
SELECT e.name, COUNT(l.id) AS nb
FROM entities e
JOIN links l ON l.target_type = 'entity' AND l.target_id = e.id
             AND l.relation_type = 'authored_by'
WHERE e.type = 'author'
GROUP BY e.id
ORDER BY nb DESC
LIMIT 10;

-- ─────────────────────────────────────────────
-- LINT — entités orphelines et items modifiés depuis ingestion
-- ─────────────────────────────────────────────

-- Entités sans aucun lien
SELECT e.id, e.name, e.type, e.created_at
FROM entities e
LEFT JOIN links l ON (l.source_type = 'entity' AND l.source_id = e.id)
                  OR (l.target_type = 'entity' AND l.target_id = e.id)
WHERE l.id IS NULL
ORDER BY e.created_at DESC;

-- Items modifiés après leur dernière ingestion (potentiellement à ré-ingérer)
SELECT i.id, i.source_type, i.source_key, i.title,
       i.updated_at, wi.ingested_at, wi.wiki_name
FROM items i
JOIN wiki_ingestions wi ON wi.item_id = i.id AND wi.status = 'ingested'
WHERE i.updated_at > wi.ingested_at
ORDER BY i.updated_at DESC;

-- Pages wiki sans page correspondante dans entity_wiki_pages (orphelines)
SELECT ewp.page_path, ewp.wiki_name
FROM entity_wiki_pages ewp
LEFT JOIN entities e ON e.id = ewp.entity_id
WHERE e.id IS NULL;

-- Productions dont les sources n'existent plus dans entity_wiki_pages
SELECT p.id, p.slug, p.wiki_name, ps.page_path
FROM productions p
JOIN production_sources ps ON ps.production_id = p.id
LEFT JOIN entity_wiki_pages ewp ON ewp.page_path = ps.page_path AND ewp.wiki_name = ps.wiki_name
WHERE ewp.entity_id IS NULL;

-- ─────────────────────────────────────────────
-- UTILITAIRES
-- ─────────────────────────────────────────────

-- Recherche plein texte (FTS5)
-- SELECT items.id, items.title, items.source_key
-- FROM fulltext_search
-- JOIN items ON items.id = fulltext_search.rowid
-- WHERE fulltext_search MATCH 'intelligence artificielle éducation'
-- ORDER BY rank;

-- Tags les plus fréquents
SELECT tag, COUNT(*) AS nb
FROM item_tags
GROUP BY tag
ORDER BY nb DESC
LIMIT 20;

-- Log récent d'un wiki
SELECT wiki_name, operation, item_id, details, created_at
FROM wiki_log
WHERE wiki_name = 'philaidu'
ORDER BY created_at DESC
LIMIT 50;
