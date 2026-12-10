#!/data/data/com.termux/files/usr/bin/bash
# =====================================================================
#  get.sh — instalação em 1 linha, direto do GitHub (roda no Termux):
#
#    curl -fsSL https://raw.githubusercontent.com/tonysantquees95-code/Droidnux/main/get.sh | bash
#
#  Variáveis opcionais (vão antes do bash):
#    curl -fsSL <url> | USUARIO=toni SENHA=1234 DPI=160 bash
# =====================================================================
set -Eeuo pipefail

# >>> AJUSTE quando o repositório for criado <<<
GH_USUARIO="${GH_USUARIO:-tonysantquees95-code}"
GH_REPO="${GH_REPO:-Droidnux}"
GH_BRANCH="${GH_BRANCH:-main}"

PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
[ -d "$PREFIX" ] || { echo "[ ✘ ] Execute dentro do Termux." >&2; exit 1; }

echo "[ i ] Baixando $GH_USUARIO/$GH_REPO ($GH_BRANCH)..."
export DEBIAN_FRONTEND=noninteractive
for p in curl tar; do
  command -v "$p" >/dev/null 2>&1 || pkg install -y "$p"
done

TMP="$(mktemp -d "${TMPDIR:-$PREFIX/tmp}/meu-sistema.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT

URL="https://github.com/$GH_USUARIO/$GH_REPO/archive/refs/heads/$GH_BRANCH.tar.gz"
curl -fL --retry 3 --retry-delay 3 -o "$TMP/pacote.tar.gz" "$URL" \
  || { echo "[ ✘ ] Não consegui baixar $URL (repositório privado ou nome errado?)" >&2; exit 1; }
tar -xzf "$TMP/pacote.tar.gz" -C "$TMP"

DIR="$(find "$TMP" -mindepth 1 -maxdepth 1 -type d | head -n 1)"
[ -f "$DIR/install.sh" ] || { echo "[ ✘ ] install.sh não encontrado no pacote." >&2; exit 1; }

cd "$DIR"
bash install.sh </dev/null
