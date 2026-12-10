#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  install.sh — roda no TERMUX
#  Instala as dependências, o Ubuntu (proot-distro) e dispara o
#  setup-ubuntu.sh dentro dele. Pode ser executado várias vezes.
# =====================================================================
set -Eeuo pipefail

# ----------------------------- CONFIGURAÇÃO ---------------------------
# Edite aqui OU passe por variável de ambiente, ex.:
#   USUARIO=toni SENHA=minhasenha bash install.sh
SISTEMA_NOME="${SISTEMA_NOME:-DroidNux}"
USUARIO="${USUARIO:-user}"
SENHA="${SENHA:-user}"                       # TROQUE depois: passwd
FUSO_HORARIO="${FUSO_HORARIO:-America/Sao_Paulo}"
IDIOMA="${IDIOMA:-pt_BR.UTF-8}"
DISTRO="${DISTRO:-ubuntu}"                   # alias do proot-distro
DPI="${DPI:-120}"                            # 96 = pequeno | 120 = bom p/ celular | 144 = grande
PACOTES_EXTRAS="${PACOTES_EXTRAS:-git python3 python3-pip python3-venv nodejs npm neovim firefox}"
BAIXAR_APK_X11="${BAIXAR_APK_X11:-1}"        # 1 = baixa o app Termux:X11 se não estiver instalado
INSTALAR_VIBEMUSIC="${INSTALAR_VIBEMUSIC:-1}"  # 0 = não instalar o VibeMusic Hub
VIBEMUSIC_REPO="${VIBEMUSIC_REPO:-https://github.com/tonysantquees95-code/vibemusic-hub.git}"
FORCAR_CONFIG="${FORCAR_CONFIG:-0}"          # 1 = reaplica visual/configs do XFCE (sobrescreve ajustes seus)
# ---------------------------------------------------------------------

export DEBIAN_FRONTEND=noninteractive
export APT_LISTCHANGES_FRONTEND=none
export TZ="$FUSO_HORARIO"

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
DIR_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DIR_SISTEMA="$HOME/.meu-sistema"
# Pasta do rootfs: proot-distro novo usa containers/<nome>/rootfs; o antigo, installed-rootfs/<nome>
rootfs_dir() {
  local base="$PREFIX/var/lib/proot-distro"
  if [ -d "$base/containers/$DISTRO/rootfs" ]; then echo "$base/containers/$DISTRO/rootfs"
  elif [ -d "$base/installed-rootfs/$DISTRO" ]; then echo "$base/installed-rootfs/$DISTRO"
  else echo "$base/containers/$DISTRO/rootfs"; fi
}
ROOTFS="$(rootfs_dir)"
LOG="$DIR_SISTEMA/install.log"
TOTAL=5

# ------------------------------ VISUAL --------------------------------
VERMELHO=$'\033[1;31m'; VERDE=$'\033[1;32m'; AMARELO=$'\033[1;33m'
AZUL=$'\033[1;34m'; CIANO=$'\033[1;36m'; NEGRITO=$'\033[1m'; RESET=$'\033[0m'

info()  { printf '%s[ i ]%s %s\n' "$CIANO"    "$RESET" "$*"; }
ok()    { printf '%s[ ✔ ]%s %s\n' "$VERDE"    "$RESET" "$*"; }
aviso() { printf '%s[ ! ]%s %s\n' "$AMARELO"  "$RESET" "$*"; }
erro()  { printf '%s[ ✘ ]%s %s\n' "$VERMELHO" "$RESET" "$*" >&2; }
etapa() { printf '\n%s[%s/%s]%s %s%s%s\n' "$AZUL" "$1" "$TOTAL" "$RESET" "$NEGRITO" "$2" "$RESET"; }
fatal() { erro "$*"; exit 1; }

trap 'erro "Algo falhou perto da linha $LINENO. Verifique a internet e rode ./install.sh de novo (é seguro repetir)."' ERR

# Repete um comando até N vezes (falhas de rede são comuns no celular)
tentar() {
  local n="$1"; shift
  local i=1
  until "$@"; do
    if (( i >= n )); then return 1; fi
    aviso "Falhou (tentativa $i de $n). Aguardando 5s para tentar de novo..."
    sleep 5
    i=$((i + 1))
  done
}

checar_rede() {
  curl -fsSI --max-time 10 https://github.com >/dev/null 2>&1 \
    || curl -fsSI --max-time 10 https://packages-cf.termux.dev >/dev/null 2>&1
}

# Instala só o que ainda não está instalado no Termux
instalar_termux() {
  local faltam=() p
  for p in "$@"; do
    dpkg -s "$p" >/dev/null 2>&1 || faltam+=("$p")
  done
  if [ "${#faltam[@]}" -gt 0 ]; then
    info "Instalando: ${faltam[*]}"
    tentar 3 pkg install -y -o Dpkg::Options::=--force-confold "${faltam[@]}"
  else
    ok "Já instalados: $*"
  fi
}

app_x11_instalado() {
  command -v pm >/dev/null 2>&1 || return 1
  local lista
  lista="$(pm list packages 2>/dev/null || true)"
  case "$lista" in *"package:com.termux.x11"*) return 0 ;; *) return 1 ;; esac
}

baixar_apk_x11() {
  local arq
  case "$(uname -m)" in
    aarch64|arm64) arq="app-arm64-v8a-debug.apk" ;;
    armv7l|armv8l|arm) arq="app-armeabi-v7a-debug.apk" ;;
    x86_64) arq="app-x86_64-debug.apk" ;;
    *) arq="app-universal-debug.apk" ;;
  esac
  local destino="$HOME"
  [ -d "$HOME/storage/downloads" ] && destino="$HOME/storage/downloads"
  local url="https://github.com/termux/termux-x11/releases/download/nightly/$arq"
  info "Baixando o app Termux:X11 ($arq)..."
  if tentar 2 curl -fL --retry 3 -o "$destino/$arq" "$url"; then
    ok "APK salvo em: $destino/$arq"
    aviso "Abra esse arquivo (app Arquivos > Downloads) e instale o Termux:X11 manualmente."
  else
    aviso "Não consegui baixar o APK. Baixe em: https://github.com/termux/termux-x11/releases (tag nightly)"
  fi
}

# ------------------------------ INÍCIO --------------------------------
mkdir -p "$DIR_SISTEMA"
clear 2>/dev/null || true
printf '%s%s — instalador%s\n' "$NEGRITO" "$SISTEMA_NOME" "$RESET"
printf 'Distro: %s | Usuário: %s | Fuso: %s\n' "$DISTRO" "$USUARIO" "$FUSO_HORARIO"

[ -d "$PREFIX" ] || fatal "Este script deve ser executado dentro do Termux."
[ -f "$DIR_SCRIPT/setup-ubuntu.sh" ] || fatal "setup-ubuntu.sh não encontrado em $DIR_SCRIPT"
[ -f "$DIR_SCRIPT/start-desktop.sh" ] || fatal "start-desktop.sh não encontrado em $DIR_SCRIPT"
[ -f "$DIR_SCRIPT/start-minipc.sh" ] || fatal "start-minipc.sh não encontrado em $DIR_SCRIPT"
[ -f "$DIR_SCRIPT/update-system.sh" ] || fatal "update-system.sh não encontrado em $DIR_SCRIPT"
[ -f "$DIR_SCRIPT/configs/bashrc-custom" ] || fatal "configs/bashrc-custom não encontrado"

if [ "$SENHA" = "user" ]; then
  aviso "Você está usando a senha padrão ('user'). Depois de instalar, troque com: meu-desktop-shell e comando passwd"
fi

# ------------------------------- [1/5] --------------------------------
etapa 1 "Atualizando o Termux..."
checar_rede || fatal "Sem conexão com a internet. Conecte-se e rode novamente."
tentar 3 pkg update -y
tentar 2 pkg upgrade -y -o Dpkg::Options::=--force-confold
ok "Termux atualizado."

# ------------------------------- [2/5] --------------------------------
etapa 2 "Instalando proot-distro, Termux:X11 e PulseAudio..."
instalar_termux x11-repo
tentar 3 pkg update -y
instalar_termux proot-distro termux-x11-nightly pulseaudio curl wget tar

# Aceleração gráfica (Zink/Turnip + VirGL). Opcionais: se algum nome de pacote não
# existir no seu repositório, o desktop continua funcionando por software.
for p in mesa-zink virglrenderer-android vulkan-loader-android mesa-vulkan-icd-freedreno; do
  if ! dpkg -s "$p" >/dev/null 2>&1; then
    tentar 2 pkg install -y -o Dpkg::Options::=--force-confold "$p" \
      || aviso "Pacote opcional '$p' indisponível — seguindo (modo software continua valendo)."
  fi
done

if [ ! -d "$HOME/storage/shared" ]; then
  info "Pedindo permissão de armazenamento (aceite o aviso na tela do Android)..."
  termux-setup-storage >/dev/null 2>&1 || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [ -d "$HOME/storage/shared" ] && break
    sleep 2
  done
  [ -d "$HOME/storage/shared" ] || aviso "Sem permissão de armazenamento ainda. O ~/Armazenamento só funcionará depois de permitir (rode: termux-setup-storage)."
fi

if app_x11_instalado; then
  ok "App Termux:X11 detectado."
elif [ "$BAIXAR_APK_X11" = "1" ]; then
  aviso "App Termux:X11 não detectado (ou não consegui verificar)."
  baixar_apk_x11
else
  aviso "Instale o app Termux:X11: https://github.com/termux/termux-x11/releases (tag nightly)"
fi

# ------------------------------- [3/5] --------------------------------
etapa 3 "Instalando o Ubuntu (proot-distro)..."
if [ -f "$ROOTFS/etc/os-release" ]; then
  ok "Ubuntu já instalado — pulando o download."
else
  if [ -d "$ROOTFS" ]; then
    aviso "Instalação anterior incompleta encontrada. Limpando..."
    proot-distro remove "$DISTRO" >/dev/null 2>&1 || true
  fi
  tentar 3 proot-distro install "$DISTRO"
  ROOTFS="$(rootfs_dir)"
  [ -f "$ROOTFS/etc/os-release" ] || fatal "A instalação do Ubuntu não terminou corretamente."
  ok "Ubuntu instalado."
fi

# ------------------------------- [4/5] --------------------------------
etapa 4 "Configurando o Ubuntu (desktop XFCE, temas, apps, usuário)... isso demora."
ROOTFS="$(rootfs_dir)"
PASTA_SETUP="$ROOTFS/root/ms-install"
mkdir -p "$PASTA_SETUP/configs"
cp -f "$DIR_SCRIPT/setup-ubuntu.sh" "$PASTA_SETUP/setup-ubuntu.sh"
cp -f "$DIR_SCRIPT/configs/bashrc-custom" "$PASTA_SETUP/configs/bashrc-custom"
cp -f "$DIR_SCRIPT/fix-apps.sh"     "$PASTA_SETUP/fix-apps.sh"
cp -f "$DIR_SCRIPT/android-open.sh" "$PASTA_SETUP/android-open.sh"
chmod +x "$PASTA_SETUP/setup-ubuntu.sh" "$PASTA_SETUP/fix-apps.sh" "$PASTA_SETUP/android-open.sh"

if ! proot-distro login "$DISTRO" --shared-tmp -- env \
      DEBIAN_FRONTEND=noninteractive \
      TZ="$FUSO_HORARIO" \
      SISTEMA_NOME="$SISTEMA_NOME" \
      USUARIO="$USUARIO" \
      SENHA="$SENHA" \
      IDIOMA="$IDIOMA" \
      DPI="$DPI" \
      PACOTES_EXTRAS="$PACOTES_EXTRAS" \
      FORCAR_CONFIG="$FORCAR_CONFIG" \
      INSTALAR_VIBEMUSIC="$INSTALAR_VIBEMUSIC" \
      VIBEMUSIC_REPO="$VIBEMUSIC_REPO" \
      bash /root/ms-install/setup-ubuntu.sh 2>&1 | tee -a "$LOG"; then
  fatal "O setup interno falhou. Veja o log: $LOG — depois rode ./install.sh de novo."
fi
ok "Ubuntu configurado."

# ------------------------------- [5/5] --------------------------------
etapa 5 "Criando atalhos..."
cp -f "$DIR_SCRIPT/start-desktop.sh" "$DIR_SISTEMA/start-desktop.sh"
cp -f "$DIR_SCRIPT/start-minipc.sh"  "$DIR_SISTEMA/start-minipc.sh"
cp -f "$DIR_SCRIPT/update-system.sh" "$DIR_SISTEMA/update-system.sh"
cp -f "$DIR_SCRIPT/ms-ponte.sh"      "$DIR_SISTEMA/ms-ponte.sh"
cp -f "$DIR_SCRIPT/minipc-info.sh"   "$DIR_SISTEMA/minipc-info.sh"
[ -f "$DIR_SCRIPT/corrigir-quedas.sh" ] && cp -f "$DIR_SCRIPT/corrigir-quedas.sh" "$DIR_SISTEMA/corrigir-quedas.sh"
if [ -f "$DIR_SCRIPT/uninstall.sh" ]; then
  cp -f "$DIR_SCRIPT/uninstall.sh" "$DIR_SISTEMA/uninstall.sh"
fi
chmod +x "$DIR_SISTEMA/"*.sh

{
  printf 'SISTEMA_NOME=%q\n' "$SISTEMA_NOME"
  printf 'USUARIO=%q\n'      "$USUARIO"
  printf 'DISTRO=%q\n'       "$DISTRO"
  printf 'FUSO_HORARIO=%q\n' "$FUSO_HORARIO"
  printf 'IDIOMA=%q\n'       "$IDIOMA"
} > "$HOME/.meu-sistema.conf"

cat > "$PREFIX/bin/meu-desktop" <<EOF
#!$PREFIX/bin/bash
exec bash "$DIR_SISTEMA/start-desktop.sh" "\$@"
EOF
cat > "$PREFIX/bin/meu-desktop-shell" <<EOF
#!$PREFIX/bin/bash
# Terminal do Ubuntu (como usuário comum). Use "--root" para entrar como root.
if [ "\${1:-}" = "--root" ]; then
  exec proot-distro login $DISTRO --shared-tmp
fi
exec proot-distro login $DISTRO --user $USUARIO --shared-tmp
EOF
cat > "$PREFIX/bin/meu-desktop-remover" <<EOF
#!$PREFIX/bin/bash
exec bash "$DIR_SISTEMA/uninstall.sh" "\$@"
EOF
# Comando global "minipc": funciona de qualquer diretório
cat > "$PREFIX/bin/minipc" <<EOF
#!$PREFIX/bin/bash
exec bash "$DIR_SISTEMA/start-minipc.sh" "\$@"
EOF
cat > "$PREFIX/bin/minipc-info" <<EOF
#!$PREFIX/bin/bash
exec bash "$DIR_SISTEMA/minipc-info.sh" "\$@"
EOF
cat > "$PREFIX/bin/minipc-corrigir" <<EOF
#!$PREFIX/bin/bash
exec bash "$DIR_SISTEMA/corrigir-quedas.sh" "\$@"
EOF
cat > "$PREFIX/bin/minipc-update" <<EOF
#!$PREFIX/bin/bash
exec bash "$DIR_SISTEMA/update-system.sh" "\$@"
EOF
chmod +x "$PREFIX/bin/meu-desktop" "$PREFIX/bin/meu-desktop-shell" "$PREFIX/bin/meu-desktop-remover" \
         "$PREFIX/bin/minipc" "$PREFIX/bin/minipc-update" "$PREFIX/bin/minipc-info" "$PREFIX/bin/minipc-corrigir"

# Libera o app DroidNux (e outros apps) a abrir comandos no Termux (RUN_COMMAND)
mkdir -p "$HOME/.termux"
if ! grep -qs '^allow-external-apps *= *true' "$HOME/.termux/termux.properties"; then
  sed -i '/^#\? *allow-external-apps/d' "$HOME/.termux/termux.properties" 2>/dev/null || true
  echo "allow-external-apps = true" >> "$HOME/.termux/termux.properties"
  command -v termux-reload-settings >/dev/null 2>&1 && termux-reload-settings || true
fi

# Atalho para o Termux:Widget (opcional)
mkdir -p "$HOME/.shortcuts"
cat > "$HOME/.shortcuts/Iniciar-Desktop.sh" <<EOF
#!$PREFIX/bin/bash
exec bash "$DIR_SISTEMA/start-desktop.sh"
EOF
chmod 700 "$HOME/.shortcuts/Iniciar-Desktop.sh"
ok "Atalhos criados."

printf '\n%s============================================================%s\n' "$VERDE" "$RESET"
printf '%s  %s instalado com sucesso!%s\n' "$VERDE" "$SISTEMA_NOME" "$RESET"
printf '%s============================================================%s\n' "$VERDE" "$RESET"
cat <<EOF

  Iniciar (menu de modos):     ${NEGRITO}minipc${RESET}
  Modo celular / monitor:      ${NEGRITO}minipc --mobile${RESET}  |  ${NEGRITO}minipc --monitor${RESET}
  Aceleração gráfica:          ${NEGRITO}minipc --gpu${RESET}  |  ${NEGRITO}minipc --software${RESET}
  Diagnóstico rápido:          ${NEGRITO}minipc-info${RESET}
  Abrir arquivo/link no Android (dentro do Linux): ${NEGRITO}android-open <arquivo|url>${RESET}
  Atualizar tudo:              ${NEGRITO}minipc-update${RESET}
  Terminal do Ubuntu:          ${NEGRITO}meu-desktop-shell${RESET}
  Parar tudo:                  ${NEGRITO}minipc --parar${RESET}
  Desinstalar:                 ${NEGRITO}meu-desktop-remover${RESET}

  Usuário: ${NEGRITO}${USUARIO}${RESET}   Senha: ${NEGRITO}${SENHA}${RESET}
  Seus arquivos do celular aparecem em: ~/Armazenamento

  Importante: o app ${NEGRITO}Termux:X11${RESET} precisa estar instalado.
  Log da instalação: $LOG
EOF
