#!/usr/bin/env bash
# Sourced by the js-ts and typescript modules so their rules also cover the
# <script> blocks of .svelte components. Markup and <style> are not code those
# rules understand (Tailwind class lists, HTML text), so they are left out.
#
# svelte_prepare FILE_PATH TOOL_NAME CONTENT OLD_CONTENT sets:
#   SVELTE_LANG     "ts", "js" or "none" (nothing to check)
#   SVELTE_CONTENT  CONTENT with every line outside a <script> block blanked,
#                   so grep line numbers still point at the component's lines

SVELTE_OPEN_RE='<script([[:space:]][^>]*)?>'
SVELTE_TS_LANG_RE='lang=["'"'"']?(ts|typescript)["'"'"' >]'

# Prints "ts" when any <script> tag in $1 declares TypeScript, "js" when there
# are only plain <script> tags, nothing when there are none.
svelte_lang_of() {
  local tags tag
  tags="$(printf '%s\n' "$1" | grep -oE "$SVELTE_OPEN_RE" || true)"
  [[ -z "$tags" ]] && return 0
  while IFS= read -r tag; do
    if [[ "$tag" =~ $SVELTE_TS_LANG_RE ]]; then
      echo "ts"
      return 0
    fi
  done <<< "$tags"
  echo "js"
}

# Prints $1 with lines outside <script> blocks blanked. $2=1 starts inside a
# block, for an Edit whose new_string begins mid-script and closes it.
svelte_script_only() {
  local in_script="$2" out="" line kept
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    kept=""
    while :; do
      if [[ "$in_script" -eq 1 ]]; then
        if [[ "$line" == *"</script>"* ]]; then
          kept="$kept${line%%</script>*}"
          line="${line#*</script>}"
          in_script=0
        else
          kept="$kept$line"
          break
        fi
      elif [[ "$line" =~ $SVELTE_OPEN_RE ]]; then
        line="${line#*"${BASH_REMATCH[0]}"}"
        in_script=1
      else
        break
      fi
    done
    out="$out$kept"$'\n'
  done <<< "$1"
  printf '%s' "${out%$'\n'}"
}

# 1 when the first script tag in $1 is a closing one (the text starts inside a
# block), 0 otherwise.
svelte_starts_in_script() {
  local before_close="${1%%</script>*}"
  if [[ "$before_close" != "$1" && ! "$before_close" =~ $SVELTE_OPEN_RE ]]; then
    echo 1
  else
    echo 0
  fi
}

svelte_prepare() {
  local file_path="$1" tool_name="$2" content="$3" old_content="$4"
  local disk="" disk_script
  SVELTE_LANG="none"
  SVELTE_CONTENT=""

  [[ -f "$file_path" ]] && disk="$(cat "$file_path" 2>/dev/null | tr -d '\r')"

  SVELTE_LANG="$(svelte_lang_of "$content")"
  [[ -z "$SVELTE_LANG" ]] && SVELTE_LANG="$(svelte_lang_of "$disk")"
  [[ -z "$SVELTE_LANG" ]] && SVELTE_LANG="none"
  [[ "$SVELTE_LANG" == "none" ]] && return 0

  if [[ "$content" == *"<script"* || "$content" == *"</script>"* ]]; then
    SVELTE_CONTENT="$(svelte_script_only "$content" "$(svelte_starts_in_script "$content")")"
    return 0
  fi

  # An Edit with no script tag in new_string is inside a <script> block only
  # when the text it replaces sits in one of the file's script blocks.
  old_content="${old_content//$'\r'/}"
  if [[ "$tool_name" == "Edit" && -n "$old_content" && -n "$disk" ]]; then
    disk_script="$(svelte_script_only "$disk" 0)"
    if [[ "$disk_script" == *"$old_content"* ]]; then
      SVELTE_CONTENT="$content"
      return 0
    fi
  fi

  SVELTE_LANG="none"
}
