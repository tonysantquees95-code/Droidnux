#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  minipc-info — roda no TERMUX (comando global: minipc-info)
#  Painel rápido: arquitetura, RAM, modo gráfico, resolução e áudio.
# =====================================================================
set -u

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
CONF="$HOME/.meu-sistema.conf"
# shellcheck source=/dev/null
[ -f "$CONF" ] && . "$CONF"
SISTEMA_NOME="${SISTEMA_NOME:-DroidNux}"
USUARIO="${USUARIO:-user}"
DISTRO="${DISTRO:-ubuntu}"
DIR_SISTEMA="$HOME/.meu-sistema"
TMP_TERMUX="${TMPDIR:-$PREFIX/tmp}"

NEGRITO=$'\033[1m'; CIANO=$'\033[1;36m'; VERDE=$'\033[1;32m'
AMARELO=$'\033[1;33m'; VERMELHO=$'\033[1;31m'; CINZA=$'\033[0;90m'; RESET=$'\033[0m'

linha() { local pad=$((18 - ${#1})); [ "$pad" -lt 1 ] && pad=1; printf '  %s%s%s%*s %s\n' "$CIANO" "$1" "$RESET" "$pad" '' "$2"; }
bom()   { printf '%s%s%s' "$VERDE" "$1" "$RESET"; }
ruim()  { printf '%s%s%s' "$VERMELHO" "$1" "$RESET"; }
meio()  { printf '%s%s%s' "$AMARELO" "$1" "$RESET"; }

printf '\n%s%s — diagnóstico%s\n\n' "$NEGRITO" "$SISTEMA_NOME" "$RESET"

# --- Arquitetura
arq="$(uname -m)"
case "$arq" in
  aarch64|arm64) linha "Arquitetura" "$(bom "ARM64 ($arq)")" ;;
  *)             linha "Arquitetura" "$(meio "$arq (esperado: ARM64)")" ;;
esac
linha "Android" "$(getprop ro.build.version.release 2>/dev/null || echo '?') · $(getprop ro.product.model 2>/dev/null || echo '?')"

# --- RAM
if [ -r /proc/meminfo ]; then
  total_kb="$(awk '/^MemTotal:/ {print $2}' /proc/meminfo)"
  disp_kb="$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)"
  if [ -n "$total_kb" ] && [ -n "$disp_kb" ] && [ "$total_kb" -gt 0 ]; then
    usada_mb=$(( (total_kb - disp_kb) / 1024 ))
    total_mb=$(( total_kb / 1024 ))
    pct=$(( (total_kb - disp_kb) * 100 / total_kb ))
    txt="${usada_mb} MB de ${total_mb} MB (${pct}%)"
    if [ "$pct" -ge 90 ]; then v="$(ruim "$txt")"; elif [ "$pct" -ge 75 ]; then v="$(meio "$txt")"; else v="$(bom "$txt")"; fi
    linha "Memória RAM" "$v"
  fi
fi

# --- Estado do desktop
x_rodando=0
[ -S "$TMP_TERMUX/.X11-unix/X0" ] && x_rodando=1
sessao=0
pgrep -f 'xfce4-session' >/dev/null 2>&1 && sessao=1
if [ "$sessao" = 1 ]; then linha "Desktop" "$(bom "em execução")"
elif [ "$x_rodando" = 1 ]; then linha "Desktop" "$(meio "servidor X ativo, sessão XFCE parada")"
else linha "Desktop" "$(ruim "parado") ${CINZA}(abra com: minipc)${RESET}"; fi

# --- Modo de tela salvo
if [ -f "$DIR_SISTEMA/ultimo-modo" ]; then
  linha "Modo de tela" "$(head -n1 "$DIR_SISTEMA/ultimo-modo")"
fi

# --- Modo gráfico (escrito pela sessão em /tmp/ms-gpu-ativo)
GPU_ARQ="$TMP_TERMUX/ms-gpu-ativo"
if [ -f "$GPU_ARQ" ]; then
  ativo="$(sed -n 's/^ativo=//p' "$GPU_ARQ" | head -n1)"
  pedido="$(sed -n 's/^pedido=//p' "$GPU_ARQ" | head -n1)"
  rend="$(sed -n 's/^renderer=//p' "$GPU_ARQ" | head -n1)"
  nota="$(sed -n 's/^nota=//p' "$GPU_ARQ" | head -n1)"
  case "$ativo" in
    zink)  m="$(bom "GPU (Zink + Turnip)")" ;;
    virgl) m="$(bom "GPU (VirGL)")" ;;
    *)     m="$(meio "Software (llvmpipe)")" ;;
  esac
  linha "Modo gráfico" "$m"
  [ -n "$rend" ] && linha "Renderizador" "$rend"
  if [ -n "$nota" ]; then linha "Aviso" "$(meio "$nota — caiu para $ativo")"; fi
  [ "$pedido" != "$ativo" ] && [ -z "$nota" ] && linha "Pedido" "$pedido"
else
  linha "Modo gráfico" "${CINZA}sem dados (abra o desktop com 'minipc')${RESET}"
fi
gpu_soc="$(getprop ro.hardware.vulkan 2>/dev/null)"
[ -n "$gpu_soc" ] && linha "GPU do aparelho" "$gpu_soc$([ -e /dev/kgsl-3d0 ] && echo ' · kgsl ok')"

# --- Resolução atual do X11 (consulta de dentro do Ubuntu)
if [ "$x_rodando" = 1 ]; then
  res="$(proot-distro login "$DISTRO" --user "$USUARIO" --shared-tmp -- \
          env DISPLAY=:0 xdpyinfo 2>/dev/null | awk '/dimensions:/ {print $2}' | head -n1)"
  dpi="$(proot-distro login "$DISTRO" --user "$USUARIO" --shared-tmp -- \
          env DISPLAY=:0 xrdb -query 2>/dev/null | awk '/Xft.dpi/ {print $2}' | head -n1)"
  if [ -n "$res" ]; then linha "Resolução X11" "$res${dpi:+ · DPI $dpi}"
  else linha "Resolução X11" "${CINZA}indisponível (instale x11-utils no Ubuntu)${RESET}"; fi
else
  linha "Resolução X11" "${CINZA}servidor X parado${RESET}"
fi

# --- Áudio (PulseAudio)
if command -v pulseaudio >/dev/null 2>&1 && pulseaudio --check >/dev/null 2>&1; then
  sink="$(pactl list short sinks 2>/dev/null | awk 'NR==1 {print $2}')"
  tcp="não"
  pactl list short modules 2>/dev/null | grep -q module-native-protocol-tcp && tcp="sim"
  if [ -n "$sink" ]; then linha "Áudio" "$(bom "ativo") · saída: $sink · TCP local: $tcp"
  else linha "Áudio" "$(meio "servidor ativo, sem saída de áudio")"; fi
else
  linha "Áudio" "$(ruim "PulseAudio parado")"
fi

# --- Ponte com o Android
if [ -p "$TMP_TERMUX/ms-ponte.fifo" ]; then linha "Ponte Android" "$(bom "ativa") (android-open)"
else linha "Ponte Android" "${CINZA}inativa${RESET}"; fi

printf '\n'
