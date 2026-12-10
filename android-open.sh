#!/bin/bash
# =====================================================================
#  android-open — roda DENTRO do Ubuntu (/usr/local/bin/android-open)
#
#  Abre URLs e arquivos do Linux nos apps do Android, pela ponte que o
#  Termux mantém enquanto o desktop está aberto.
#
#    android-open https://exemplo.com
#    android-open ~/Armazenamento/Download/foto.jpg
#    android-open ~/Documentos/relatorio.pdf   (é copiado antes)
#
#  Arquivos fora de ~/Armazenamento não são visíveis ao Android; eles
#  são copiados para Download/DroidNux e aberto de lá.
# =====================================================================
FIFO="/tmp/ms-ponte.fifo"
ARM="$HOME/Armazenamento"

if [ "$#" -eq 0 ] || [ "${1:-}" = "-h" ] || [ "${1:-}" = "--ajuda" ]; then
  sed -n '3,16p' "$0" | sed 's/^# \{0,2\}//'
  exit 0
fi

[ -p "$FIFO" ] || { echo "A ponte com o Android não está ativa. Abra o desktop pelo comando 'minipc'." >&2; exit 1; }

enviar() { timeout 3 bash -c 'printf "%s\t%s\n" "$1" "$2" > "$3"' _ "$1" "$2" "$FIFO"; }

urldecode() { local s="${1//+/ }"; printf '%b' "${s//%/\\x}"; }

status=0
for alvo in "$@"; do
  case "$alvo" in
    http://*|https://*|mailto:*|tel:*|geo:*)
      enviar url "$alvo" || status=1
      continue ;;
    file://*) alvo="$(urldecode "${alvo#file://}")" ;;
  esac

  if [ ! -e "$alvo" ]; then
    echo "Não encontrei: $alvo" >&2; status=1; continue
  fi
  if [ ! -d "$ARM/Android" ]; then
    echo "O armazenamento do celular não está montado em ~/Armazenamento (rode 'termux-setup-storage' no Termux)." >&2
    status=1; continue
  fi

  real="$(readlink -f "$alvo")"
  case "$real" in
    "$ARM"/*) destino="/sdcard/${real#"$ARM"/}" ;;
    *)
      mkdir -p "$ARM/Download/DroidNux"
      cp -f "$real" "$ARM/Download/DroidNux/" 2>/dev/null || { echo "Não consegui copiar $real" >&2; status=1; continue; }
      destino="/sdcard/Download/DroidNux/$(basename "$real")" ;;
  esac
  enviar arquivo "$destino" || status=1
done
exit "$status"
