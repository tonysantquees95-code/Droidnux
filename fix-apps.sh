#!/bin/bash
# =====================================================================
#  fix-apps — roda DENTRO do Ubuntu (instalado em /usr/local/bin/fix-apps)
#
#  No proot o sandbox do Chromium/Electron não funciona e o app fecha
#  sem mensagem. Este script varre os atalhos (.desktop) e acrescenta
#  --no-sandbox em Chromium, Chrome, Brave, Edge, Opera, Vivaldi,
#  VS Code / VSCodium e em qualquer app Electron detectado.
#
#    fix-apps              aplica (idempotente)
#    fix-apps --silencioso sem mensagens (usado pelo hook do apt)
#    fix-apps --desfazer   remove o --no-sandbox dos atalhos
#
#  O hook /etc/apt/apt.conf.d/99fix-sandbox roda isto depois de cada
#  apt install/upgrade, porque os pacotes reescrevem os .desktop.
# =====================================================================
set -u

SILENCIOSO=0
DESFAZER=0
for a in "$@"; do
  case "$a" in
    --silencioso|-q) SILENCIOSO=1 ;;
    --desfazer)      DESFAZER=1 ;;
    -h|--ajuda|--help) sed -n '3,15p' "$0" | sed 's/^# \{0,2\}//'; exit 0 ;;
    *) echo "Opção desconhecida: $a" >&2; exit 1 ;;
  esac
done

dizer() { [ "$SILENCIOSO" = 1 ] || printf '%s\n' "$*"; }

# Comandos conhecidos que falham no proot sem --no-sandbox
CONHECIDOS='^(chromium|chromium-browser|ungoogled-chromium|chrome|google-chrome(-stable|-beta|-unstable)?|brave|brave-browser(-stable|-beta|-nightly)?|microsoft-edge(-stable|-beta|-dev)?|opera|vivaldi(-stable)?|code|code-insiders|codium|vscodium|electron[0-9.]*|discord|slack|obsidian|signal-desktop|teams-for-linux)$'

# Heurística: o app tem cara de Chromium/Electron?
parece_chromium() {   # parece_chromium <comando>
  local cmd="$1" base="${1##*/}" p d
  [[ "$base" =~ $CONHECIDOS ]] && return 0
  case "$cmd" in /*) p="$cmd" ;; *) p="$(command -v "$cmd" 2>/dev/null || true)" ;; esac
  [ -n "$p" ] || return 1
  p="$(readlink -f "$p" 2>/dev/null || echo "$p")"
  d="$(dirname "$p")"
  local dir
  for dir in "$d" "$(dirname "$d")"; do
    if [ -e "$dir/chrome-sandbox" ] || [ -e "$dir/resources/app.asar" ] || [ -e "$dir/chrome_100_percent.pak" ]; then
      return 0
    fi
  done
  return 1
}

# Reescreve uma linha Exec=; imprime a nova linha (igual à antiga se nada mudou)
reescrever_exec() {   # reescrever_exec <linha>
  local linha="$1" resto ate cmd
  resto="${linha#Exec=}"
  if [[ "$resto" =~ ^env([[:space:]]+[A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*)+[[:space:]]+([^[:space:]\"\']+) ]]; then
    ate="${BASH_REMATCH[0]}"
    cmd="${BASH_REMATCH[2]}"
  else
    cmd="${resto%%[[:space:]]*}"
    ate="$cmd"
  fi
  case "$cmd" in \"*|\'*|"") printf '%s' "$linha"; return ;; esac
  if parece_chromium "$cmd"; then
    printf 'Exec=%s --no-sandbox%s' "$ate" "${resto#"$ate"}"
  else
    printf '%s' "$linha"
  fi
}

processar() {   # processar <arquivo.desktop>
  local f="$1" tmp linha novo mudou=0
  [ -f "$f" ] && [ -w "$f" ] || return 0
  tmp="$(mktemp)" || return 0
  while IFS= read -r linha || [ -n "$linha" ]; do
    if [[ "$linha" == Exec=* ]]; then
      if [ "$DESFAZER" = 1 ]; then
        novo="${linha// --no-sandbox/}"
      elif [[ "$linha" == *--no-sandbox* ]]; then
        novo="$linha"
      else
        novo="$(reescrever_exec "$linha")"
      fi
      [ "$novo" != "$linha" ] && mudou=1
      printf '%s\n' "$novo" >> "$tmp"
    else
      printf '%s\n' "$linha" >> "$tmp"
    fi
  done < "$f"
  if [ "$mudou" = 1 ]; then
    cat "$tmp" > "$f"
    dizer "  ✔ $(basename "$f")"
    TOTAL=$((TOTAL + 1))
  fi
  rm -f "$tmp"
}

TOTAL=0
DIRS=(/usr/share/applications /usr/local/share/applications)
if [ "$(id -u)" = 0 ]; then
  for h in /root /home/*; do
    [ -d "$h/.local/share/applications" ] && DIRS+=("$h/.local/share/applications")
  done
else
  [ -d "$HOME/.local/share/applications" ] && DIRS+=("$HOME/.local/share/applications")
fi

for d in "${DIRS[@]}"; do
  [ -d "$d" ] || continue
  for f in "$d"/*.desktop; do
    [ -e "$f" ] || continue
    processar "$f"
  done
done

if [ "$DESFAZER" = 1 ]; then dizer "Removido de $TOTAL atalho(s)."
else dizer "Corrigido(s): $TOTAL atalho(s)."; fi
exit 0
