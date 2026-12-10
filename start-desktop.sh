#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  start-desktop.sh — roda no TERMUX
#  Sobe PulseAudio (TCP local), o servidor Termux:X11 e a sessão XFCE
#  dentro do Ubuntu. Uso:  meu-desktop   |   meu-desktop --parar
# =====================================================================
set -Eeuo pipefail

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
CONF="$HOME/.meu-sistema.conf"
# shellcheck source=/dev/null
[ -f "$CONF" ] && . "$CONF"

SISTEMA_NOME="${SISTEMA_NOME:-DroidNux}"
USUARIO="${USUARIO:-user}"
DISTRO="${DISTRO:-ubuntu}"
TELA=":0"
DIR_SISTEMA="$HOME/.meu-sistema"
PONTE="$DIR_SISTEMA/ms-ponte.sh"
MS_GPU="${MS_GPU:-auto}"      # auto | gpu | virgl | software (vem do start-minipc.sh)
# Pasta do rootfs: proot-distro novo usa containers/<nome>/rootfs; o antigo, installed-rootfs/<nome>
rootfs_dir() {
  local base="$PREFIX/var/lib/proot-distro"
  if [ -d "$base/containers/$DISTRO/rootfs" ]; then echo "$base/containers/$DISTRO/rootfs"
  elif [ -d "$base/installed-rootfs/$DISTRO" ]; then echo "$base/installed-rootfs/$DISTRO"
  else echo "$base/containers/$DISTRO/rootfs"; fi
}
ROOTFS="$(rootfs_dir)"
TMP_TERMUX="${TMPDIR:-$PREFIX/tmp}"

VERMELHO=$'\033[1;31m'; VERDE=$'\033[1;32m'; AMARELO=$'\033[1;33m'
AZUL=$'\033[1;34m'; CIANO=$'\033[1;36m'; NEGRITO=$'\033[1m'; RESET=$'\033[0m'
info()  { printf '%s[ i ]%s %s\n' "$CIANO"    "$RESET" "$*"; }
ok()    { printf '%s[ ✔ ]%s %s\n' "$VERDE"    "$RESET" "$*"; }
aviso() { printf '%s[ ! ]%s %s\n' "$AMARELO"  "$RESET" "$*"; }
erro()  { printf '%s[ ✘ ]%s %s\n' "$VERMELHO" "$RESET" "$*" >&2; }
etapa() { printf '\n%s[%s/4]%s %s%s%s\n' "$AZUL" "$1" "$RESET" "$NEGRITO" "$2" "$RESET"; }

ajuda() {
  cat <<EOF
Uso: meu-desktop [opção]
  (sem opção)   inicia o desktop
  --parar       encerra o desktop, o servidor X e o áudio
  --ajuda       mostra esta mensagem
EOF
}

parar_tudo() {
  pkill -f 'proot.*xfce' 2>/dev/null || true
  pkill -f 'com.termux.x11.CmdEntryPoint' 2>/dev/null || true
  pkill -f 'virgl_test_server' 2>/dev/null || true
  [ -f "$PONTE" ] && bash "$PONTE" --parar 2>/dev/null || true
  pulseaudio --kill 2>/dev/null || true
  rm -f "$TMP_TERMUX/.X11-unix/X0" "$TMP_TERMUX/.X0-lock" "$TMP_TERMUX/ms-gpu-ativo" "$TMP_TERMUX/.virgl_test" 2>/dev/null || true
}

case "${1:-}" in
  --ajuda|-h|--help) ajuda; exit 0 ;;
  --parar|--stop)    info "Encerrando o desktop..."; parar_tudo; termux-wake-unlock 2>/dev/null || true; ok "Tudo encerrado."; exit 0 ;;
  "") ;;
  *) erro "Opção desconhecida: $1"; ajuda; exit 1 ;;
esac

[ -f "$ROOTFS/etc/os-release" ] || { erro "Ubuntu não encontrado. Rode o install.sh primeiro."; exit 1; }
command -v termux-x11 >/dev/null 2>&1 || { erro "termux-x11 não instalado. Rode o install.sh novamente."; exit 1; }

limpeza() {
  printf '\n'
  info "Encerrando serviços..."
  parar_tudo
  termux-wake-unlock 2>/dev/null || true
}
trap limpeza EXIT
trap 'exit 130' INT TERM

printf '%s%s%s\n' "$NEGRITO" "$SISTEMA_NOME" "$RESET"

# ------------------------------- [1/4] --------------------------------
etapa 1 "Limpando sessões antigas..."
parar_tudo
termux-wake-lock 2>/dev/null || true
export XDG_RUNTIME_DIR="$TMP_TERMUX"
sleep 1
ok "Pronto."

# ------------------------------- [2/4] --------------------------------
etapa 2 "Iniciando o áudio (PulseAudio via TCP 127.0.0.1)..."
pulseaudio --start --exit-idle-time=-1 >/dev/null 2>&1 || true
for _ in 1 2 3 4 5 6 7 8 9 10; do
  pulseaudio --check >/dev/null 2>&1 && break
  sleep 0.5
done
if pulseaudio --check >/dev/null 2>&1; then
  modulos="$(pactl list short modules 2>/dev/null || true)"
  case "$modulos" in
    *module-native-protocol-tcp*) ;;
    *) pactl load-module module-native-protocol-tcp auth-ip-acl=127.0.0.1 auth-anonymous=1 >/dev/null 2>&1 \
         || aviso "Não consegui abrir o módulo TCP do PulseAudio." ;;
  esac
  saidas="$(pactl list short sinks 2>/dev/null || true)"
  if [ -z "$saidas" ]; then
    pactl load-module module-sles-sink >/dev/null 2>&1 || aviso "Sem saída de áudio (module-sles-sink falhou)."
  fi
  ok "Áudio ativo."
else
  aviso "PulseAudio não iniciou — o desktop abre, mas sem som."
fi

# ---- Perfil gráfico: Adreno -> Zink/Turnip; outras GPUs -> software (seguro) ----
eh_adreno() {
  [ -e /dev/kgsl-3d0 ] && return 0
  getprop ro.hardware.vulkan 2>/dev/null | grep -qi adreno && return 0
  getprop ro.hardware.egl 2>/dev/null | grep -qi adreno && return 0
  return 1
}
PERFIL_GPU="software"
case "$MS_GPU" in
  software) ;;
  gpu)    PERFIL_GPU="zink"
          eh_adreno || aviso "Esta GPU não parece Adreno: o Zink/Turnip provavelmente não vai funcionar (há fallback automático)." ;;
  virgl)  PERFIL_GPU="virgl" ;;
  *)      if eh_adreno; then PERFIL_GPU="zink"; fi ;;
esac
if [ "$PERFIL_GPU" != "software" ] && command -v virgl_test_server_android >/dev/null 2>&1; then
  # Servidor VirGL: perfil "virgl" e também o plano B do Zink
  virgl_test_server_android >/dev/null 2>&1 &
fi
if [ "$PERFIL_GPU" = "virgl" ] && ! command -v virgl_test_server_android >/dev/null 2>&1; then
  aviso "virglrenderer-android não instalado: usando software."
  PERFIL_GPU="software"
fi
info "Perfil gráfico pedido: $PERFIL_GPU"

# Ponte Android <-> Linux (android-open)
[ -f "$PONTE" ] && bash "$PONTE" || true

# ------------------------------- [3/4] --------------------------------
etapa 3 "Iniciando o Termux:X11..."
termux-x11 "$TELA" -ac >/dev/null 2>&1 &
for _ in $(seq 1 40); do
  [ -S "$TMP_TERMUX/.X11-unix/X${TELA#:}" ] && break
  sleep 0.5
done
if [ ! -S "$TMP_TERMUX/.X11-unix/X${TELA#:}" ]; then
  erro "O servidor X não subiu. Confirme que o app Termux:X11 está instalado (mesma versão nightly)."
  exit 1
fi
am start --user 0 -n com.termux.x11/com.termux.x11.MainActivity >/dev/null 2>&1 \
  || aviso "Não consegui abrir o app Termux:X11 sozinho — abra-o manualmente."
ok "Servidor X pronto em $TELA."

# Resolução (vem do start-minipc.sh via MS_RESOLUCAO; vazio = nativa do aparelho)
if command -v termux-x11-preference >/dev/null 2>&1; then
  sleep 2
  if [ -n "${MS_RESOLUCAO:-}" ]; then
    if termux-x11-preference "displayResolutionMode=exact" "displayResolutionExact=$MS_RESOLUCAO" >/dev/null 2>&1; then
      ok "Resolução definida: $MS_RESOLUCAO"
    else
      aviso "Não consegui definir a resolução. No app Termux:X11: Preferências > Display resolution mode > exact > $MS_RESOLUCAO."
    fi
  else
    termux-x11-preference "displayResolutionMode=native" >/dev/null 2>&1 || true
  fi
else
  [ -n "${MS_RESOLUCAO:-}" ] && aviso "Defina a resolução $MS_RESOLUCAO nas preferências do app Termux:X11."
fi
# Sincroniza a área de transferência com o Android (se esta versão do app tiver a opção)
command -v termux-x11-preference >/dev/null 2>&1 && termux-x11-preference "clipboardEnable=true" >/dev/null 2>&1 || true

# ------------------------------- [4/4] --------------------------------
etapa 4 "Iniciando a sessão XFCE como '$USUARIO'..."
BINDS=()
if [ -d /sdcard ] && [ -r /sdcard ]; then
  BINDS=(--bind "/sdcard:/home/$USUARIO/Armazenamento")
elif [ -d "$HOME/storage/shared" ]; then
  BINDS=(--bind "$HOME/storage/shared:/home/$USUARIO/Armazenamento")
else
  aviso "Sem acesso ao armazenamento: ~/Armazenamento ficará vazio. Rode: termux-setup-storage"
fi

info "O desktop aparece no app Termux:X11. Para sair: feche a sessão pelo menu ou use 'meu-desktop --parar'."
# GPU: expõe o dispositivo da Adreno ao Ubuntu quando o perfil usa Zink/Turnip
if [ "$PERFIL_GPU" = "zink" ] && [ -e /dev/kgsl-3d0 ]; then
  BINDS+=(--bind /dev/kgsl-3d0)
fi
proot-distro login "$DISTRO" --user "$USUARIO" --shared-tmp "${BINDS[@]}" -- \
  env DISPLAY="$TELA" PULSE_SERVER=127.0.0.1 MS_DPI="${MS_DPI:-}" MS_GPU_PERFIL="$PERFIL_GPU" \
    MOZ_DISABLE_CONTENT_SANDBOX=1 MOZ_DISABLE_GMP_SANDBOX=1 MOZ_DISABLE_RDD_SANDBOX=1 MOZ_DISABLE_SOCKET_PROCESS_SANDBOX=1 \
    /usr/local/bin/ms-iniciar-sessao || true
