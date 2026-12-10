#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  update-system.sh — roda no TERMUX  (comando global: minipc-update)
#  Atualiza os pacotes do Termux e do Ubuntu, sem perguntas.
#
#    minipc-update              atualiza Termux + Ubuntu
#    minipc-update --termux     só o Termux
#    minipc-update --ubuntu     só o Ubuntu
# =====================================================================
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive
export APT_LISTCHANGES_FRONTEND=none

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
CONF="$HOME/.meu-sistema.conf"
# shellcheck source=/dev/null
[ -f "$CONF" ] && . "$CONF"
DISTRO="${DISTRO:-ubuntu}"
# Pasta do rootfs: proot-distro novo usa containers/<nome>/rootfs; o antigo, installed-rootfs/<nome>
rootfs_dir() {
  local base="$PREFIX/var/lib/proot-distro"
  if [ -d "$base/containers/$DISTRO/rootfs" ]; then echo "$base/containers/$DISTRO/rootfs"
  elif [ -d "$base/installed-rootfs/$DISTRO" ]; then echo "$base/installed-rootfs/$DISTRO"
  else echo "$base/containers/$DISTRO/rootfs"; fi
}
ROOTFS="$(rootfs_dir)"

VERMELHO=$'\033[1;31m'; VERDE=$'\033[1;32m'; AMARELO=$'\033[1;33m'
AZUL=$'\033[1;34m'; CIANO=$'\033[1;36m'; NEGRITO=$'\033[1m'; RESET=$'\033[0m'
info()  { printf '%s[ i ]%s %s\n' "$CIANO"    "$RESET" "$*"; }
ok()    { printf '%s[ ✔ ]%s %s\n' "$VERDE"    "$RESET" "$*"; }
aviso() { printf '%s[ ! ]%s %s\n' "$AMARELO"  "$RESET" "$*"; }
erro()  { printf '%s[ ✘ ]%s %s\n' "$VERMELHO" "$RESET" "$*" >&2; }
etapa() { printf '\n%s[%s/%s]%s %s%s%s\n' "$AZUL" "$1" "$2" "$RESET" "$NEGRITO" "$3" "$RESET"; }

tentar() {
  local n="$1"; shift
  local i=1
  until "$@"; do
    if (( i >= n )); then return 1; fi
    aviso "Falhou (tentativa $i de $n). Aguardando 5s..."
    sleep 5
    i=$((i + 1))
  done
}

FAZ_TERMUX=1; FAZ_UBUNTU=1
case "${1:-}" in
  --termux) FAZ_UBUNTU=0 ;;
  --ubuntu) FAZ_TERMUX=0 ;;
  "") ;;
  -h|--ajuda|--help) sed -n '3,9p' "$0" | sed 's/^# \{0,2\}//'; exit 0 ;;
  *) erro "Opção desconhecida: $1"; exit 1 ;;
esac

# Scripts do próprio DroidNux (correções novas chegam por aqui, sem reinstalar)
atualizar_scripts() {
  local base="https://raw.githubusercontent.com/tonysantquees95-code/Droidnux/main"
  local dest="$HOME/.meu-sistema" f tmp trocou=0
  for f in start-desktop.sh start-minipc.sh minipc-info.sh ms-ponte.sh update-system.sh corrigir-quedas.sh; do
    tmp="$(mktemp)"
    if curl -fsSL --max-time 30 "$base/$f" -o "$tmp" && bash -n "$tmp" 2>/dev/null; then
      if ! cmp -s "$tmp" "$dest/$f"; then cp -f "$tmp" "$dest/$f"; chmod +x "$dest/$f"; trocou=1; fi
    fi
    rm -f "$tmp"
  done
  if [ ! -x "$PREFIX/bin/minipc-corrigir" ] && [ -f "$dest/corrigir-quedas.sh" ]; then
    printf '#!%s/bin/bash\nexec bash "%s/corrigir-quedas.sh" "$@"\n' "$PREFIX" "$dest" > "$PREFIX/bin/minipc-corrigir"
    chmod +x "$PREFIX/bin/minipc-corrigir"
  fi
  if [ "$trocou" = 1 ]; then ok "Scripts do DroidNux atualizados."; else ok "Scripts do DroidNux já estavam em dia."; fi
}
atualizar_scripts || aviso "Não consegui atualizar os scripts do DroidNux agora."

TOTAL=$((FAZ_TERMUX + FAZ_UBUNTU)); N=0
FALHAS=0

curl -fsSI --max-time 10 https://github.com >/dev/null 2>&1 \
  || { erro "Sem internet. Conecte-se e tente de novo."; exit 1; }

if pgrep -f 'proot.*xfce' >/dev/null 2>&1; then
  aviso "O desktop está aberto. Recomendo fechar (minipc --parar) antes de atualizar."
fi

if [ "$FAZ_TERMUX" = 1 ]; then
  N=$((N + 1)); etapa "$N" "$TOTAL" "Atualizando o Termux..."
  if tentar 3 pkg update -y && tentar 2 pkg upgrade -y -o Dpkg::Options::=--force-confold; then
    ok "Termux atualizado."
  else
    erro "Falha ao atualizar o Termux."; FALHAS=$((FALHAS + 1))
  fi
fi

if [ "$FAZ_UBUNTU" = 1 ]; then
  N=$((N + 1)); etapa "$N" "$TOTAL" "Atualizando o Ubuntu ($DISTRO)..."
  if [ ! -f "$ROOTFS/etc/os-release" ]; then
    erro "Ubuntu não instalado. Rode o install.sh."; FALHAS=$((FALHAS + 1))
  elif proot-distro login "$DISTRO" --shared-tmp -- env \
        DEBIAN_FRONTEND=noninteractive APT_LISTCHANGES_FRONTEND=none \
        bash -c 'set -e
          apt-get update -q
          apt-get upgrade -y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold
          apt-get autoremove -y -q
          apt-get clean'; then
    ok "Ubuntu atualizado."
  else
    erro "Falha ao atualizar o Ubuntu (rede instável? tente de novo)."; FALHAS=$((FALHAS + 1))
  fi
fi

if [ "$FALHAS" -eq 0 ]; then
  printf '\n%sTudo atualizado com sucesso.%s\n' "$VERDE" "$RESET"
else
  printf '\n%s%s etapa(s) falharam. Veja as mensagens acima.%s\n' "$VERMELHO" "$FALHAS" "$RESET"
  exit 1
fi
