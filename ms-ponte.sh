#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  ms-ponte.sh — roda no TERMUX (iniciado pelo start-desktop.sh)
#
#  Ponte Linux -> Android: recebe pedidos do Ubuntu (comando
#  "android-open") por um FIFO em /tmp e abre URLs e arquivos nos apps
#  do Android. Só aceita dois tipos de pedido, nunca executa texto
#  recebido como comando:
#    url      <http(s)|mailto|tel|geo>
#    arquivo  <caminho dentro do armazenamento do celular>
#
#    ms-ponte.sh            inicia em segundo plano
#    ms-ponte.sh --parar    encerra
# =====================================================================
set -u

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
TMP_TERMUX="${TMPDIR:-$PREFIX/tmp}"
FIFO="$TMP_TERMUX/ms-ponte.fifo"
PIDFILE="$TMP_TERMUX/ms-ponte.pid"

parar() {
  if [ -f "$PIDFILE" ]; then
    kill "$(cat "$PIDFILE" 2>/dev/null)" 2>/dev/null || true
  fi
  rm -f "$FIFO" "$PIDFILE"
}

abrir_url() {
  if command -v termux-open-url >/dev/null 2>&1; then
    termux-open-url "$1"
  else
    am start --user 0 -a android.intent.action.VIEW -d "$1" >/dev/null 2>&1
  fi
}

abrir_arquivo() {
  local alvo="$1"
  case "$alvo" in *..*|*$'\n'*) return 1 ;; esac
  case "$alvo" in
    /sdcard/*|/storage/emulated/0/*|"$HOME"/storage/shared/*) ;;
    *) return 1 ;;
  esac
  [ -e "$alvo" ] || return 1
  if command -v termux-open >/dev/null 2>&1; then
    termux-open "$alvo"
  else
    return 1
  fi
}

laco() {
  echo $$ > "$PIDFILE"
  trap 'rm -f "$FIFO" "$PIDFILE"' EXIT
  trap 'exit 0' INT TERM
  rm -f "$FIFO"
  mkfifo -m 600 "$FIFO" || exit 1
  # Abre leitura e escrita juntas: o FIFO nunca devolve EOF.
  exec 3<>"$FIFO"
  local acao alvo
  while IFS=$'\t' read -r -u 3 acao alvo; do
    case "$acao" in
      url)
        if [[ "$alvo" =~ ^(https?|mailto|tel|geo):[^[:space:]]+$ ]]; then
          abrir_url "$alvo" || true
        fi ;;
      arquivo)
        abrir_arquivo "$alvo" || true ;;
    esac
  done
}

case "${1:-}" in
  --parar|--stop) parar; exit 0 ;;
  --laco) laco; exit 0 ;;
  "")
    parar
    nohup setsid bash "$0" --laco >/dev/null 2>&1 &
    exit 0 ;;
  *) echo "Uso: ms-ponte.sh [--parar]" >&2; exit 1 ;;
esac
