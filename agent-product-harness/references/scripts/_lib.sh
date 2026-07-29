#!/usr/bin/env bash
# _lib.sh — helpers comuns. Sourced por outros scripts.
#
# Uso:
#   SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
#   source "$SCRIPT_DIR/_lib.sh"

set -euo pipefail

# now :: ISO 8601 UTC
now() {
  date -u +"%Y-%m-%dT%H:%M:%SZ"
}

# repo_root :: encontra o diretório que contém docs/
repo_root() {
  local d="$PWD"
  while [[ "$d" != "/" ]]; do
    if [[ -d "$d/docs" ]]; then
      echo "$d"
      return 0
    fi
    d="$(dirname "$d")"
  done
  echo "" >&2
  echo "ERRO: nenhum diretório docs/ encontrado a partir de $PWD" >&2
  return 1
}

# frontmatter_get <file> <key> :: imprime valor do campo (string nua).
# Remove comentário YAML inline (" # …") e espaço em volta — templates do
# harness documentam campos com comentário na própria linha
# (ex.: "quality: ?   # A | B | C | D"), e o valor cru arrastava o comentário.
# Só corta em "#" precedido de espaço, para não estragar valores com "#".
frontmatter_get() {
  local file="$1"
  local key="$2"
  awk -v k="$key" '
    BEGIN { infm=0 }
    /^---$/ { infm = !infm; next }
    infm && $1 == k":" {
      sub(/^[^:]+: */, "")
      sub(/[[:space:]]+#.*$/, "")
      sub(/[[:space:]]+$/, "")
      print; exit
    }
  ' "$file"
}

# frontmatter_set <file> <key> <value> :: substitui in-place
frontmatter_set() {
  local file="$1"
  local key="$2"
  local value="$3"
  if grep -q "^${key}:" "$file"; then
    sed -i.bak "/^${key}:/c\\
${key}: ${value}" "$file"
    rm -f "$file.bak"
  else
    echo "AVISO: campo '$key' não existe em $file — não inserido" >&2
    return 1
  fi
}

# strip_frontmatter <file> :: imprime corpo sem frontmatter YAML
strip_frontmatter() {
  local file="$1"
  sed '1,/^---$/d; 1,/^---$/d' "$file"
}

# story_files <sprint-N?> :: lista todos os arquivos de story de uma sprint
# (tudo em docs/sprints/<N>/ exceto sprint-plan.md e *-analysis.md)
story_files() {
  local sprint="${1:-}"
  local root
  root="$(repo_root)" || return 1
  if [[ -n "$sprint" ]]; then
    find "$root/docs/sprints/$sprint" -maxdepth 1 -name '*.md' \
      ! -name 'sprint-plan.md' ! -name '*-analysis.md' 2>/dev/null | sort
  else
    find "$root/docs/sprints" -mindepth 2 -maxdepth 2 -name '*.md' \
      ! -name 'sprint-plan.md' ! -name '*-analysis.md' 2>/dev/null | sort
  fi
}

# phase_summary_exists <phase> :: 0 se _summary.md existe e tem conteúdo
phase_summary_exists() {
  local phase="$1"
  local root
  root="$(repo_root)" || return 1
  local f="$root/docs/memory/$phase/_summary.md"
  [[ -s "$f" ]]
}

# ---------------------------------------------------------------------------
# Behavior Map / State Register — parsers compartilhados
# (references/05-execution/16-behavior-map-protocol.md e 17-…-protocol.md)
# Determinísticos: nenhum destes helpers invoca LLM.
# ---------------------------------------------------------------------------

# path_to_slug <path> :: path de código → slug de módulo do codemap.
# Mesma transformação em codemap-update.sh, codemap-graph.sh e validate.sh.
path_to_slug() {
  echo "$1" \
    | sed -E 's@^src/@@; s@^app/@@; s@^lib/@@' \
    | sed -E 's@\.(ts|tsx|js|jsx)$@@' \
    | tr '/' '-' | tr -d '()'
}

# is_placeholder <valor> :: 0 quando é placeholder de template (<algo>), "?"
# ou vazio. Placeholder nunca entra em grafo nem em localização.
is_placeholder() {
  local v="$1"
  [[ -z "$v" || "$v" == *'<'* || "$v" == *'>'* || "$v" == '?' ]]
}

# is_valid_id <token> :: 0 quando o token é um identificador plausível de
# stage/estado (slug). Guarda contra prose que escapou de um parse de lista:
# um token com espaço vira N tokens no word-splitting e explode o fecho
# couples_via_state. Falha barulhenta é melhor que grafo inflado.
is_valid_id() {
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._/-]*$ ]]
}

# fm_list <file> <key> :: um item por linha de uma lista YAML no frontmatter
# (chave na linha, seguida de linhas "  - <valor>"). Tolera comentário YAML
# inline depois da chave e depois de cada item — os templates do harness
# documentam campos assim, e exigir a linha "limpa" fazia a lista ser lida
# como vazia, silenciosamente.
fm_list() {
  awk -v k="$2" '
    BEGIN { infm = 0; inkey = 0 }
    /^---[[:space:]]*$/ { if (infm) exit; infm = 1; next }
    infm {
      if ($0 ~ "^"k":[[:space:]]*(#.*)?$") { inkey = 1; next }
      if (inkey && $0 ~ /^[[:space:]]+-[[:space:]]+/) {
        line = $0
        sub(/^[[:space:]]+-[[:space:]]+/, "", line)
        sub(/[[:space:]]*#.*$/, "", line)
        gsub(/[`"]/, "", line)
        gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
        if (line != "") print line
        next
      }
      if (inkey && $0 ~ /^[^[:space:]]/) inkey = 0
    }
  ' "$1"
}

# l3_entries <file> :: "unit|anchor|status" por entrada L3 de um card de
# stage. Só lê depois do heading "## Unidades".
l3_entries() {
  awk '
    BEGIN { inunits = 0; unit = ""; anchor = ""; status = "" }
    function flush() {
      if (unit != "") print unit "|" anchor "|" (status == "" ? "active" : status)
      unit = ""; anchor = ""; status = ""
    }
    /^##[[:space:]]+Unidades/ { inunits = 1; next }
    inunits && /^##[[:space:]]/ { flush(); inunits = 0; next }
    inunits {
      if ($0 ~ /^-[[:space:]]+id:/) {
        flush()
        unit = $0; sub(/^-[[:space:]]+id:[[:space:]]*/, "", unit)
        gsub(/[`"]/, "", unit); gsub(/^[[:space:]]+|[[:space:]]+$/, "", unit)
        next
      }
      if ($0 ~ /^[[:space:]]+anchor:/) {
        anchor = $0; sub(/^[[:space:]]+anchor:[[:space:]]*/, "", anchor)
        gsub(/[`"]/, "", anchor); gsub(/^[[:space:]]+|[[:space:]]+$/, "", anchor)
        next
      }
      if ($0 ~ /^[[:space:]]+status:/) {
        status = $0; sub(/^[[:space:]]+status:[[:space:]]*/, "", status)
        gsub(/[`"]/, "", status); gsub(/^[[:space:]]+|[[:space:]]+$/, "", status)
        next
      }
    }
    END { flush() }
  ' "$1"
}

# state_blocks <file> :: "id|kind|locator|written_by|read_by" por registro do
# State Register; listas separadas por vírgula.
state_blocks() {
  awk '
    BEGIN { id = ""; kind = ""; loc = ""; wb = ""; rb = "" }
    function clean(s) {
      gsub(/[`"\[\]]/, "", s)
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", s)
      return s
    }
    function flush() {
      if (id != "") print id "|" kind "|" loc "|" wb "|" rb
      id = ""; kind = ""; loc = ""; wb = ""; rb = ""
    }
    /^-[[:space:]]+id:/ {
      flush(); id = $0; sub(/^-[[:space:]]+id:[[:space:]]*/, "", id); id = clean(id); next
    }
    /^[[:space:]]+kind:/       { kind = $0; sub(/^[[:space:]]+kind:[[:space:]]*/, "", kind); kind = clean(kind); next }
    /^[[:space:]]+locator:/    { loc = $0;  sub(/^[[:space:]]+locator:[[:space:]]*/, "", loc); loc = clean(loc); next }
    /^[[:space:]]+written_by:/ { wb = $0;   sub(/^[[:space:]]+written_by:[[:space:]]*/, "", wb); wb = clean(wb); gsub(/[[:space:]]*,[[:space:]]*/, ",", wb); next }
    /^[[:space:]]+read_by:/    { rb = $0;   sub(/^[[:space:]]+read_by:[[:space:]]*/, "", rb); rb = clean(rb); gsub(/[[:space:]]*,[[:space:]]*/, ",", rb); next }
    END { flush() }
  ' "$1"
}

# module_imports <file> :: paths internos declarados na seção
# "### Imports (afferent …)" de um card de módulo (ignora npm:).
module_imports() {
  awk '
    /^###[[:space:]]+Imports/ { inimp = 1; next }
    inimp && /^###[[:space:]]/ { inimp = 0 }
    inimp && /^-[[:space:]]+`[^`]+`[[:space:]]+—[[:space:]]+usa:/ {
      line = $0
      sub(/^-[[:space:]]+`/, "", line)
      sub(/`.*$/, "", line)
      if (line !~ /^npm:/) print line
    }
  ' "$1"
}

# color helpers (no-op se não TTY)
if [[ -t 1 ]]; then
  C_RED="\033[0;31m"; C_GREEN="\033[0;32m"; C_YEL="\033[0;33m"
  C_BLUE="\033[0;34m"; C_DIM="\033[2m"; C_OFF="\033[0m"
else
  C_RED=""; C_GREEN=""; C_YEL=""; C_BLUE=""; C_DIM=""; C_OFF=""
fi

ok()   { printf "${C_GREEN}OK${C_OFF}    %s\n" "$*"; }
fail() { printf "${C_RED}FAIL${C_OFF}  %s\n" "$*"; }
warn() { printf "${C_YEL}WARN${C_OFF}  %s\n" "$*"; }
info() { printf "${C_BLUE}INFO${C_OFF}  %s\n" "$*"; }
