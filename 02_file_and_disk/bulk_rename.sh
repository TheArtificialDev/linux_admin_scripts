#!/usr/bin/env bash
# =============================================================================
# bulk_rename.sh — Rename files by pattern with preview before applying
# =============================================================================
set -euo pipefail
source "$(dirname "$0")/../lib/common.sh"

log_header "Bulk Rename"

TARGET_DIR=$(prompt_input "Directory containing files" ".")
PATTERN=$(prompt_input "File pattern to match (e.g. *.jpg, *.log)" "*")

ACTION=$(menu "Rename operation" \
  "Replace string in filename" \
  "Add prefix" \
  "Add suffix (before extension)" \
  "Change extension" \
  "Convert to lowercase" \
  "Convert to uppercase" \
  "Number files sequentially")

FILES=()
while IFS= read -r f; do FILES+=("$f"); done < <(find "$TARGET_DIR" -maxdepth 1 -name "$PATTERN" -type f | sort)

if [[ ${#FILES[@]} -eq 0 ]]; then
  log_warn "No files matching '$PATTERN' in '$TARGET_DIR'."; exit 0
fi

log_step "Preview of changes (${#FILES[@]} files)"

declare -A RENAME_MAP

for f in "${FILES[@]}"; do
  base=$(basename "$f")
  dir=$(dirname "$f")
  newname=""

  case "$ACTION" in
    "Replace string in filename")
      [[ -z "${SEARCH_STR:-}" ]] && SEARCH_STR=$(prompt_input "String to find")
      [[ -z "${REPLACE_STR:-}" ]] && REPLACE_STR=$(prompt_input "Replace with")
      newname="${base//$SEARCH_STR/$REPLACE_STR}" ;;
    "Add prefix")
      [[ -z "${PREFIX:-}" ]] && PREFIX=$(prompt_input "Prefix to add")
      newname="${PREFIX}${base}" ;;
    "Add suffix (before extension)")
      [[ -z "${SUFFIX:-}" ]] && SUFFIX=$(prompt_input "Suffix to add")
      ext="${base##*.}"; stem="${base%.*}"
      newname="${stem}${SUFFIX}.${ext}" ;;
    "Change extension")
      [[ -z "${NEW_EXT:-}" ]] && NEW_EXT=$(prompt_input "New extension (without dot)")
      stem="${base%.*}"
      newname="${stem}.${NEW_EXT}" ;;
    "Convert to lowercase")
      newname=$(echo "$base" | tr '[:upper:]' '[:lower:]') ;;
    "Convert to uppercase")
      newname=$(echo "$base" | tr '[:lower:]' '[:upper:]') ;;
    "Number files sequentially")
      [[ -z "${SEQ_START:-}" ]] && SEQ_START=$(prompt_input "Start number" "1")
      [[ -z "${SEQ_PAD:-}" ]] && SEQ_PAD=$(prompt_input "Pad width" "3")
      SEQ_N="${SEQ_START:-1}"
      ext="${base##*.}"
      newname=$(printf "%0${SEQ_PAD}d.%s" "$SEQ_N" "$ext")
      (( SEQ_N++ )) || true ;;
  esac

  if [[ "$base" != "$newname" ]]; then
    printf "  ${DIM}%-40s${RESET}→  ${GREEN}%s${RESET}\n" "$base" "$newname"
    RENAME_MAP["$f"]="$dir/$newname"
  fi
done

if [[ ${#RENAME_MAP[@]} -eq 0 ]]; then
  log_info "No files need renaming."; exit 0
fi

separator
confirm "Apply ${#RENAME_MAP[@]} rename(s)?" "n" || { log_info "Aborted."; exit 0; }

for src in "${!RENAME_MAP[@]}"; do
  dst="${RENAME_MAP[$src]}"
  if [[ -f "$dst" ]]; then
    log_warn "Destination exists — skipping: $dst"
  else
    mv "$src" "$dst"
  fi
done

log_success "${#RENAME_MAP[@]} file(s) renamed."
