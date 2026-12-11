#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  uninstall.sh — roda no TERMUX
#  Remove o Ubuntu (proot-distro) e os atalhos criados pelo instalador.
#  Uso:  meu-desktop-remover [-y] [--remover-pacotes]
#    -y / --sim            não pergunta confirmação
#    --remover-pacotes     também desinstala termux-x11-nightly e pulseaudio
#  Seus arquivos em /sdcard NÃO são tocados.
# =====================================================================
set -Eeuo pipefail

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
CONF="$HOME/.meu-sistema.conf"
# shellcheck source=/dev/null
[ -f "$CONF" ] && . "$CONF"
DISTRO="${DISTRO:-ubuntu}"
SISTEMA_NOME="${SISTEMA_NOME:-DroidNux}"
# Pasta do rootfs: proot-distro novo usa containers/<nome>/rootfs; o antigo, installed-rootfs/<nome>
rootfs_dir() {
  local base="$PREFIX/var/lib/proot-distro"
  if [ -d "$base/containers/$DISTRO/rootfs" ]; then echo "$base/containers/$DISTRO/rootfs"
  elif [ -d "$base/installed-rootfs/$DISTRO" ]; then echo "$base/installed-rootfs/$DISTRO"
  else echo "$base/containers/$DISTRO/rootfs"; fi
}
ROOTFS="$(rootfs_dir)"
DIR_SISTEMA="$HOME/.meu-sistema"

VERMELHO=$'\033[1;31m'; VERDE=$'\033[1;32m'; AMARELO=$'\033[1;33m'
CIANO=$'\033[1;36m'; NEGRITO=$'\033[1m'; RESET=$'\033[0m'
info()  { printf '%s[ i ]%s %s\n' "$CIANO"    "$RESET" "$*"; }
ok()    { printf '%s[ ✔ ]%s %s\n' "$VERDE"    "$RESET" "$*"; }
aviso() { printf '%s[ ! ]%s %s\n' "$AMARELO"  "$RESET" "$*"; }
erro()  { printf '%s[ ✘ ]%s %s\n' "$VERMELHO" "$RESET" "$*" >&2; }

SIM=0; PACOTES=0
for a in "$@"; do
  case "$a" in
    -y|--sim|--yes) SIM=1 ;;
    --remover-pacotes) PACOTES=1 ;;
    -h|--ajuda|--help) sed -n '2,10p' "$0"; exit 0 ;;
    *) erro "Opção desconhecida: $a"; exit 1 ;;
  esac
done

printf '%s%s — desinstalador%s\n\n' "$NEGRITO" "$SISTEMA_NOME" "$RESET"
aviso "Isto apaga o Ubuntu '$DISTRO' e TUDO que está dentro dele (home do usuário, programas, configurações)."
aviso "Arquivos do celular (/sdcard, Downloads, Fotos...) não são afetados."

if [ "$SIM" != "1" ]; then
  if [ ! -t 0 ]; then
    erro "Sem terminal interativo. Use: meu-desktop-remover -y"
    exit 1
  fi
  read -r -p "Digite 'sim' para continuar: " resp
  [ "$resp" = "sim" ] || { info "Cancelado. Nada foi removido."; exit 0; }
fi

info "[1/4] Encerrando o desktop..."
pkill -f 'proot.*xfce' 2>/dev/null || true
pkill -f 'com.termux.x11.CmdEntryPoint' 2>/dev/null || true
pulseaudio --kill 2>/dev/null || true
termux-wake-unlock 2>/dev/null || true
ok "Encerrado."

info "[2/4] Removendo o Ubuntu ($DISTRO)..."
if [ -d "$ROOTFS" ]; then
  proot-distro remove "$DISTRO" >/dev/null 2>&1 || true
  # Plano B: sobras com permissão restrita
  case "$ROOTFS" in
    "$PREFIX"/var/lib/proot-distro/installed-rootfs/?*|"$PREFIX"/var/lib/proot-distro/containers/?*)
      if [ -d "$ROOTFS" ]; then
        chmod -R u+rwX "$ROOTFS" 2>/dev/null || true
        rm -rf "$ROOTFS"
      fi ;;
  esac
  [ -d "$ROOTFS" ] && { erro "Não consegui remover $ROOTFS por completo."; exit 1; }
  ok "Ubuntu removido."
else
  ok "Ubuntu já não estava instalado."
fi

info "[3/4] Removendo atalhos e configurações..."
rm -f "$PREFIX/bin/meu-desktop" "$PREFIX/bin/meu-desktop-shell" "$PREFIX/bin/minipc" "$PREFIX/bin/minipc-update" "$PREFIX/bin/minipc-info" "$PREFIX/bin/minipc-corrigir"
rm -f "$HOME/.shortcuts/Iniciar-Desktop.sh" "$HOME/.meu-sistema.conf"
rm -rf "$DIR_SISTEMA"
# O instalador ligou allow-external-apps no Termux (outros apps podiam mandar
# comandos ao Termux). Desinstalar desfaz isso: tira a linha que ele escreveu.
if [ -f "$HOME/.termux/termux.properties" ]; then
  sed -i '/^allow-external-apps *= *true$/d' "$HOME/.termux/termux.properties" 2>/dev/null || true
  info "allow-external-apps desligado no Termux (vale ao reabrir o Termux)."
fi
ok "Atalhos removidos."

info "[4/4] Pacotes do Termux..."
if [ "$PACOTES" = "1" ]; then
  DEBIAN_FRONTEND=noninteractive pkg uninstall -y termux-x11-nightly pulseaudio >/dev/null 2>&1 || true
  ok "termux-x11-nightly e pulseaudio removidos (proot-distro foi mantido)."
else
  info "Mantidos (use --remover-pacotes para removê-los)."
fi

# o próprio comando de remoção por último
rm -f "$PREFIX/bin/meu-desktop-remover"
printf '\n%sDesinstalação concluída.%s O app Termux:X11 é um APK separado: desinstale pelas configurações do Android, se quiser.\n' "$VERDE" "$RESET"
