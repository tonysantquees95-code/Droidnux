#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  start-minipc.sh — roda no TERMUX  (comando global: minipc)
#  Escolhe o modo de tela e inicia o desktop.
#
#    minipc                 menu interativo
#    minipc --mobile        celular: DPI 160, resolução nativa
#    minipc --mobile-grande celular: DPI 192, resolução nativa
#    minipc --monitor       Mini PC: 1920x1080, DPI 96 (TV / monitor HDMI)
#    minipc --dpi 140       DPI personalizado (resolução nativa)
#    minipc --parar         encerra tudo
#
#  Aceleração gráfica (combina com qualquer modo acima):
#    --gpu        força Zink/Turnip (GPUs Adreno)
#    --virgl      força VirGL (experimental, outras GPUs)
#    --software   renderização por CPU (sempre funciona)
#    (sem opção)  automático: Adreno -> GPU; outras -> software
# =====================================================================
set -Eeuo pipefail

DIR_SISTEMA="$HOME/.meu-sistema"
ARQ_MODO="$DIR_SISTEMA/ultimo-modo"
ARQ_GPU="$DIR_SISTEMA/ultimo-gpu"
START="$DIR_SISTEMA/start-desktop.sh"
# Se rodado direto da pasta do projeto (antes de instalar)
[ -f "$START" ] || START="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/start-desktop.sh"

NEGRITO=$'\033[1m'; CIANO=$'\033[1;36m'; VERDE=$'\033[1;32m'
AMARELO=$'\033[1;33m'; VERMELHO=$'\033[1;31m'; RESET=$'\033[0m'

ajuda() { sed -n '3,19p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,2\}//'; }

[ -f "$START" ] || { printf '%s[ ✘ ]%s start-desktop.sh não encontrado. Rode o install.sh.\n' "$VERMELHO" "$RESET" >&2; exit 1; }

MODO=""
DPI_CUSTOM=""
GPU=""
while [ $# -gt 0 ]; do
  case "$1" in
    --mobile|--celular)            MODO="mobile" ;;
    --mobile-grande|--celular-grande) MODO="mobile-grande" ;;
    --monitor|--minipc|--tv)       MODO="monitor" ;;
    --dpi)
      shift
      [ "${1:-}" -gt 0 ] 2>/dev/null || { printf '%s[ ✘ ]%s Use: minipc --dpi <número>\n' "$VERMELHO" "$RESET" >&2; exit 1; }
      MODO="custom"; DPI_CUSTOM="$1" ;;
    --gpu)       GPU="gpu" ;;
    --virgl)     GPU="virgl" ;;
    --software)  GPU="software" ;;
    --gpu-auto)  GPU="auto" ;;
    --parar|--stop) exec bash "$START" --parar ;;
    -h|--ajuda|--help) ajuda; exit 0 ;;
    *) printf '%s[ ✘ ]%s Opção desconhecida: %s\n' "$VERMELHO" "$RESET" "$1" >&2; ajuda; exit 1 ;;
  esac
  shift
done

ULTIMO="mobile"
[ -f "$ARQ_MODO" ] && ULTIMO="$(head -n1 "$ARQ_MODO" 2>/dev/null || echo mobile)"

menu() {
  printf '\n%sDroidNux — escolha o modo de tela%s\n\n' "$NEGRITO" "$RESET"
  printf '  1) Celular          (DPI 160, tela do aparelho)\n'
  printf '  2) Celular grande   (DPI 192, tela do aparelho)\n'
  printf '  3) Mini PC / Monitor (1920x1080, DPI 96 — TV ou monitor HDMI)\n'
  printf '  4) Parar o desktop\n'
  printf '  0) Sair\n\n'
  printf 'Último usado: %s%s%s\n' "$CIANO" "$ULTIMO" "$RESET"
  local r
  read -r -p "Opção [Enter = último modo]: " r
  case "$r" in
    1) MODO="mobile" ;;
    2) MODO="mobile-grande" ;;
    3) MODO="monitor" ;;
    4) exec bash "$START" --parar ;;
    0) exit 0 ;;
    "") MODO="$ULTIMO" ;;
    *) printf '%s[ ! ]%s Opção inválida.\n' "$AMARELO" "$RESET"; exit 1 ;;
  esac
}

if [ -z "$MODO" ]; then
  if [ -t 0 ]; then menu; else MODO="$ULTIMO"; fi
fi

case "$MODO" in
  mobile)         export MS_DPI=160; export MS_RESOLUCAO="" ;;
  mobile-grande)  export MS_DPI=192; export MS_RESOLUCAO="" ;;
  monitor)        export MS_DPI=96;  export MS_RESOLUCAO="1920x1080" ;;
  custom)         export MS_DPI="$DPI_CUSTOM"; export MS_RESOLUCAO="" ;;
  *)              export MS_DPI=160; export MS_RESOLUCAO=""; MODO="mobile" ;;
esac

mkdir -p "$DIR_SISTEMA"
echo "$MODO" > "$ARQ_MODO"

# Perfil gráfico: o escolhido agora vale e fica salvo; sem opção, usa o último (padrão: auto)
if [ -z "$GPU" ]; then
  GPU="auto"
  [ -f "$ARQ_GPU" ] && GPU="$(head -n1 "$ARQ_GPU" 2>/dev/null || echo auto)"
else
  echo "$GPU" > "$ARQ_GPU"
fi
case "$GPU" in auto|gpu|virgl|software) ;; *) GPU="auto" ;; esac
export MS_GPU="$GPU"

printf '%s[ i ]%s Modo: %s%s%s | DPI %s | Resolução: %s | Gráfico: %s\n' "$CIANO" "$RESET" "$VERDE" "$MODO" "$RESET" \
  "$MS_DPI" "${MS_RESOLUCAO:-nativa}" "$MS_GPU"
exec bash "$START"
