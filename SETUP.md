# Kinosoma — Guide d'installation

## Prérequis

- macOS avec iCloud Drive activé
- Python 3.11+
- Git + GitHub CLI (`gh`)
- Obsidian
- Claude Desktop avec MCP configuré

## Structure des dossiers

Kinosoma utilise deux racines :

- `~/Library/Mobile Documents/com~apple~CloudDocs/kinosoma/` — vault iCloud, versionné Git
- `~/kinosoma-data/` — données lourdes, local uniquement (Time Machine + rsync)

## Installation

### 1. Cloner le repo

```bash
git clone git@github.com:<votre-compte>/kinosoma.git \
  ~/Library/Mobile\ Documents/com~apple~CloudDocs/kinosoma
```

### 2. Créer kinosoma-data/

```bash
mkdir -p ~/kinosoma-data/fulltext/{zotero,readwise,youtube}
mkdir -p ~/kinosoma-data/fulltext/.archive/zotero
```

### 3. Copier et adapter config.toml

```bash
cp system/config.toml.template config.toml
# Éditer config.toml avec vos chemins réels
```

### 4. Initialiser registry.db

```bash
sqlite3 ~/kinosoma-data/registry.db < system/registry_schema.sql
```

### 5. Fonction shell ckinosoma

Ajouter dans `~/.zshrc` :

```bash
ckinosoma() {
  local msg="${1:-auto}"
  local vault=~/Library/Mobile\ Documents/com~apple~CloudDocs/kinosoma
  git -C "$vault" add -A && git -C "$vault" commit -m "$msg" && git -C "$vault" push origin main
}
```

### 6. Autocommit (optionnel)

Créer `~/scripts/autocommit_kinosoma.sh` et un launchd plist pour l'exécuter à 9h et 18h.
Voir `system/SETUP.md` pour le template de plist.

### 7. MCP Obsidian — deux instances

Dans `claude_desktop_config.json`, ajouter deux entrées :

```json
"obsidian-sonomaki": {
  "command": "npx",
  "args": ["-y", "@modelcontextprotocol/server-obsidian",
           "/chemin/vers/sonomaki"]
},
"obsidian-kinosoma": {
  "command": "npx",
  "args": ["-y", "@modelcontextprotocol/server-obsidian",
           "/chemin/vers/kinosoma"]
}
```

Redémarrer Claude Desktop après modification.

### 8. Git subtree (repo public)

```bash
cd ~/Library/Mobile\ Documents/com~apple~CloudDocs/kinosoma
git remote add kinosoma-system git@github.com:<votre-compte>/kinosoma-system.git
# Pour publier system/ vers le repo public :
git subtree push --prefix=system kinosoma-system main
```
