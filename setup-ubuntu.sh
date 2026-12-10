#!/bin/bash
# =====================================================================
#  setup-ubuntu.sh — roda DENTRO do Ubuntu (proot), como root.
#  Instala XFCE, temas estilo Mint, apps, cria o usuário e aplica as
#  configurações. Idempotente: pode rodar várias vezes.
# =====================================================================
set -Eeuo pipefail

export DEBIAN_FRONTEND=noninteractive
export APT_LISTCHANGES_FRONTEND=none
export TZ="${TZ:-America/Sao_Paulo}"
export LANG=C.UTF-8

SISTEMA_NOME="${SISTEMA_NOME:-DroidNux}"
USUARIO="${USUARIO:-user}"
SENHA="${SENHA:-user}"
IDIOMA="${IDIOMA:-pt_BR.UTF-8}"
DPI="${DPI:-120}"
PACOTES_EXTRAS="${PACOTES_EXTRAS:-git python3 python3-pip python3-venv nodejs npm neovim firefox}"
FORCAR_CONFIG="${FORCAR_CONFIG:-0}"
# --- VibeMusic Hub (hub de música: Spotify, Deezer e outros) ---
INSTALAR_VIBEMUSIC="${INSTALAR_VIBEMUSIC:-1}"   # 0 = não instalar
VIBEMUSIC_REPO="${VIBEMUSIC_REPO:-https://github.com/tonysantquees95-code/vibemusic-hub.git}"
VIBEMUSIC_REF="${VIBEMUSIC_REF:-main}"          # branch ou tag (ex.: v0.1.2)
VIBEMUSIC_DIR="${VIBEMUSIC_DIR:-/opt/vibemusic-hub}"
TOTAL=6
DIR_SETUP="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# ------------------------------ VISUAL --------------------------------
VERMELHO=$'\033[1;31m'; VERDE=$'\033[1;32m'; AMARELO=$'\033[1;33m'
AZUL=$'\033[1;34m'; CIANO=$'\033[1;36m'; NEGRITO=$'\033[1m'; RESET=$'\033[0m'

info()  { printf '%s[ i ]%s %s\n' "$CIANO"    "$RESET" "$*"; }
ok()    { printf '%s[ ✔ ]%s %s\n' "$VERDE"    "$RESET" "$*"; }
aviso() { printf '%s[ ! ]%s %s\n' "$AMARELO"  "$RESET" "$*"; }
erro()  { printf '%s[ ✘ ]%s %s\n' "$VERMELHO" "$RESET" "$*" >&2; }
etapa() { printf '\n%s[%s/%s]%s %s%s%s\n' "$AZUL" "$1" "$TOTAL" "$RESET" "$NEGRITO" "$2" "$RESET"; }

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

# ------------------------------- APT ----------------------------------
APT_FLAGS=(-y -q
  -o Dpkg::Options::=--force-confdef
  -o Dpkg::Options::=--force-confold)
INDICES_OK=0

atualizar_indices() {
  if [ "$INDICES_OK" = 1 ]; then return 0; fi
  info "Atualizando lista de pacotes (apt update)..."
  tentar 3 apt-get update -q
  INDICES_OK=1
}

pacote_instalado() {
  dpkg-query -W -f='${Status}' "$1" 2>/dev/null | grep -q "install ok installed"
}

# instalar [--sem-recomendados] pacote...   (só instala o que falta)
instalar() {
  local extra=()
  if [ "${1:-}" = "--sem-recomendados" ]; then extra=(--no-install-recommends); shift; fi
  local falta=() p
  for p in "$@"; do pacote_instalado "$p" || falta+=("$p"); done
  if [ "${#falta[@]}" -eq 0 ]; then return 0; fi
  atualizar_indices
  info "Instalando: ${falta[*]}"
  tentar 3 apt-get install "${APT_FLAGS[@]}" "${extra[@]}" "${falta[@]}"
}

# Pacotes que podem não existir nessa versão do Ubuntu: nunca abortam
instalar_opcional() {
  local p
  for p in "$@"; do
    pacote_instalado "$p" && continue
    atualizar_indices
    if apt-cache show "$p" >/dev/null 2>&1; then
      if ! tentar 2 apt-get install "${APT_FLAGS[@]}" --no-install-recommends "$p"; then
        aviso "Não consegui instalar '$p' (opcional) — seguindo sem ele."
      fi
    else
      aviso "Pacote '$p' não existe nesta versão do Ubuntu — ignorado."
    fi
  done
}

# ====================================================================
#  GERAÇÃO DAS CONFIGURAÇÕES  (separada em funções para poder ser testada)
# ====================================================================
PAINEL_IDS=""
PAINEL_PLUGINS=""

painel_add() {  # painel_add <id> <tipo> [xml-filhos]
  PAINEL_IDS+="        <value type=\"int\" value=\"$1\"/>"$'\n'
  if [ -n "${3:-}" ]; then
    PAINEL_PLUGINS+="    <property name=\"plugin-$1\" type=\"string\" value=\"$2\">"$'\n'
    PAINEL_PLUGINS+="$3"$'\n'
    PAINEL_PLUGINS+="    </property>"$'\n'
  else
    PAINEL_PLUGINS+="    <property name=\"plugin-$1\" type=\"string\" value=\"$2\"/>"$'\n'
  fi
}

painel_lancador() {  # painel_lancador <id> <arquivo.desktop>   (usa $H)
  local id="$1" desk="$2"
  local origem="/usr/share/applications/$desk"
  # prefere a versão ajustada para o proot (sem sandbox), se existir
  [ -f "$H/.local/share/applications/$desk" ] && origem="$H/.local/share/applications/$desk"
  [ -f "$origem" ] || return 0
  mkdir -p "$H/.config/xfce4/panel/launcher-$id"
  cp -f "$origem" "$H/.config/xfce4/panel/launcher-$id/$desk"
  painel_add "$id" launcher "      <property name=\"items\" type=\"array\">
        <value type=\"string\" value=\"$desk\"/>
      </property>"
}

# Atalhos (.desktop) dos navegadores já ajustados para o proot:
#  - Firefox não tem flag --no-sandbox: usa variáveis de ambiente MOZ_*
#  - Chromium usa --no-sandbox --disable-dev-shm-usage --disable-gpu
# Ficam em ~/.local/share/applications (têm prioridade e sobrevivem a updates).
VARS_FIREFOX="env MOZ_FAKE_NO_SANDBOX=1 MOZ_DISABLE_CONTENT_SANDBOX=1 MOZ_DISABLE_RDD_SANDBOX=1 MOZ_DISABLE_GMP_SANDBOX=1 LIBGL_ALWAYS_SOFTWARE=1"

gerar_lancadores_navegador() {   # gerar_lancadores_navegador <diretório-home>
  local dest="$1/.local/share/applications" c f
  mkdir -p "$dest"
  f=/usr/share/applications/firefox.desktop
  if [ -f "$f" ]; then
    sed -E "s#^Exec=([^ ]*/)?firefox#Exec=$VARS_FIREFOX firefox#" "$f" > "$dest/firefox.desktop"
  fi
  for c in chromium chromium-browser; do
    f="/usr/share/applications/$c.desktop"
    if [ -f "$f" ]; then
      sed -E "s#^Exec=([^ ]*/)?$c#Exec=$c --no-sandbox --disable-dev-shm-usage --disable-gpu#" "$f" > "$dest/$c.desktop"
    fi
  done
}

gerar_configs() {   # gerar_configs <diretório-home>
  local H="$1"
  local XC="$H/.config/xfce4/xfconf/xfce-perchannel-xml"
  mkdir -p "$XC" "$H/.config/xfce4/terminal" "$H/.config/xfce4/panel" \
           "$H/.config/gtk-3.0" "$H/.config/autostart" "$H/.local/bin" \
           "$H/Armazenamento"

  # --- escolha de temas (usa Mint-Y se existir; senão Arc-Dark, bem parecido)
  local TEMA_GTK="Arc-Dark" TEMA_ICONES="Adwaita" TEMA_CURSOR="Adwaita"
  [ -d /usr/share/themes/Mint-Y-Dark-Aqua ] && TEMA_GTK="Mint-Y-Dark-Aqua"
  [ -d /usr/share/icons/Papirus-Dark ]      && TEMA_ICONES="Papirus-Dark"
  [ -d /usr/share/icons/DMZ-White ]         && TEMA_CURSOR="DMZ-White"

  # --- papel de parede (SVG leve, verde-escuro estilo Mint)
  mkdir -p /usr/share/backgrounds
  cat > /usr/share/backgrounds/meu-sistema.svg <<'EOF'
<svg xmlns="http://www.w3.org/2000/svg" width="1920" height="1080" viewBox="0 0 1920 1080">
  <defs>
    <linearGradient id="fundo" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#0f1f17"/>
      <stop offset="0.55" stop-color="#16301f"/>
      <stop offset="1" stop-color="#0a1410"/>
    </linearGradient>
    <radialGradient id="brilho" cx="0.78" cy="0.22" r="0.55">
      <stop offset="0" stop-color="#87cf3e" stop-opacity="0.32"/>
      <stop offset="1" stop-color="#87cf3e" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <rect width="1920" height="1080" fill="url(#fundo)"/>
  <rect width="1920" height="1080" fill="url(#brilho)"/>
  <circle cx="1500" cy="260" r="360" fill="none" stroke="#87cf3e" stroke-opacity="0.10" stroke-width="2"/>
  <circle cx="1500" cy="260" r="520" fill="none" stroke="#87cf3e" stroke-opacity="0.06" stroke-width="2"/>
  <circle cx="1500" cy="260" r="700" fill="none" stroke="#87cf3e" stroke-opacity="0.04" stroke-width="2"/>
</svg>
EOF

  # --- xsettings: tema, ícones, fontes, DPI
  cat > "$XC/xsettings.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="$TEMA_GTK"/>
    <property name="IconThemeName" type="string" value="$TEMA_ICONES"/>
    <property name="EnableEventSounds" type="bool" value="false"/>
    <property name="EnableInputFeedbackSounds" type="bool" value="false"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="CursorThemeName" type="string" value="$TEMA_CURSOR"/>
    <property name="CursorThemeSize" type="int" value="32"/>
    <property name="FontName" type="string" value="Noto Sans 10"/>
    <property name="MonospaceFontName" type="string" value="Fira Code 10"/>
    <property name="ButtonImages" type="bool" value="true"/>
    <property name="MenuImages" type="bool" value="true"/>
  </property>
  <property name="Xft" type="empty">
    <property name="DPI" type="int" value="$DPI"/>
    <property name="Antialias" type="int" value="1"/>
    <property name="Hinting" type="int" value="1"/>
    <property name="HintStyle" type="string" value="hintslight"/>
    <property name="RGBA" type="string" value="rgb"/>
  </property>
</channel>
EOF

  # --- gerenciador de janelas (sem compositor = muito mais fluido sem GPU)
  cat > "$XC/xfwm4.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="$TEMA_GTK"/>
    <property name="title_font" type="string" value="Noto Sans Bold 10"/>
    <property name="button_layout" type="string" value="O|HMC"/>
    <property name="use_compositing" type="bool" value="false"/>
    <property name="workspace_count" type="int" value="2"/>
    <property name="double_click_action" type="string" value="maximize"/>
    <property name="tile_on_move" type="bool" value="true"/>
    <property name="snap_to_border" type="bool" value="true"/>
    <property name="show_dock_shadow" type="bool" value="false"/>
    <property name="show_frame_shadow" type="bool" value="false"/>
  </property>
</channel>
EOF

  # --- sessão: não salvar estado ao sair (evita sessões quebradas)
  cat > "$XC/xfce4-session.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xfce4-session" version="1.0">
  <property name="general" type="empty">
    <property name="SaveOnExit" type="bool" value="false"/>
  </property>
</channel>
EOF

  # --- área de trabalho: papel de parede (vários nomes possíveis de monitor)
  {
    cat <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xfce4-desktop" version="1.0">
  <property name="backdrop" type="empty">
    <property name="screen0" type="empty">
EOF
    local mon
    for mon in monitorscreen monitor0 monitorVNC-0; do
      cat <<EOF
      <property name="$mon" type="empty">
        <property name="workspace0" type="empty">
          <property name="color-style" type="int" value="0"/>
          <property name="image-style" type="int" value="5"/>
          <property name="last-image" type="string" value="/usr/share/backgrounds/meu-sistema.svg"/>
        </property>
      </property>
EOF
    done
    cat <<'EOF'
    </property>
  </property>
  <property name="desktop-icons" type="empty">
    <property name="style" type="int" value="2"/>
    <property name="file-icons" type="empty">
      <property name="show-home" type="bool" value="true"/>
      <property name="show-trash" type="bool" value="true"/>
      <property name="show-filesystem" type="bool" value="false"/>
      <property name="show-removable" type="bool" value="false"/>
    </property>
  </property>
</channel>
EOF
  } > "$XC/xfce4-desktop.xml"

  # --- painel inferior estilo Mint
  PAINEL_IDS=""; PAINEL_PLUGINS=""
  painel_add 1 whiskermenu
  painel_add 2 showdesktop
  painel_lancador 3 firefox.desktop
  painel_lancador 4 thunar.desktop
  painel_lancador 5 xfce4-terminal.desktop
  painel_add 7 tasklist '      <property name="grouping" type="uint" value="0"/>
      <property name="show-labels" type="bool" value="true"/>
      <property name="flat-buttons" type="bool" value="true"/>'
  painel_add 8 separator '      <property name="style" type="uint" value="0"/>
      <property name="expand" type="bool" value="true"/>'
  painel_add 9 systray '      <property name="square-icons" type="bool" value="true"/>
      <property name="show-frame" type="bool" value="false"/>'
  painel_add 10 pulseaudio
  painel_add 11 clock '      <property name="mode" type="uint" value="2"/>
      <property name="digital-layout" type="uint" value="3"/>
      <property name="digital-time-format" type="string" value="%H:%M"/>
      <property name="digital-date-format" type="string" value="%d/%m/%Y"/>'

  cat > "$XC/xfce4-panel.xml" <<EOF
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="dark-mode" type="bool" value="true"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=10;x=0;y=0"/>
      <property name="mode" type="uint" value="0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="size" type="uint" value="44"/>
      <property name="icon-size" type="uint" value="28"/>
      <property name="plugin-ids" type="array">
${PAINEL_IDS}      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
${PAINEL_PLUGINS}  </property>
</channel>
EOF

  cat > "$H/.config/xfce4/panel/whiskermenu-1.rc" <<'EOF'
favorites=firefox.desktop,thunar.desktop,xfce4-terminal.desktop,mousepad.desktop,atril.desktop,xfce4-taskmanager.desktop
button-icon=start-here
show-button-title=false
launcher-show-description=false
EOF

  # --- atalhos de teclado
  cat > "$XC/xfce4-keyboard-shortcuts.xml" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>

<channel name="xfce4-keyboard-shortcuts" version="1.0">
  <property name="commands" type="empty">
    <property name="custom" type="empty">
      <property name="override" type="bool" value="true"/>
      <property name="Super_L" type="string" value="xfce4-popup-whiskermenu"/>
      <property name="&lt;Primary&gt;Escape" type="string" value="xfce4-popup-whiskermenu"/>
      <property name="&lt;Super&gt;e" type="string" value="thunar"/>
      <property name="&lt;Super&gt;t" type="string" value="xfce4-terminal"/>
      <property name="&lt;Primary&gt;&lt;Alt&gt;t" type="string" value="xfce4-terminal"/>
      <property name="&lt;Super&gt;b" type="string" value="firefox"/>
      <property name="&lt;Primary&gt;&lt;Shift&gt;Escape" type="string" value="xfce4-taskmanager"/>
      <property name="Print" type="string" value="xfce4-screenshooter"/>
      <property name="&lt;Alt&gt;F2" type="string" value="xfce4-appfinder --collapsed"/>
    </property>
  </property>
</channel>
EOF

  # --- terminal escuro
  cat > "$H/.config/xfce4/terminal/terminalrc" <<'EOF'
[Configuration]
FontName=Fira Code 11
MiscAlwaysShowTabs=FALSE
MiscMenubarDefault=FALSE
MiscDefaultGeometry=100x30
ScrollingBar=TERMINAL_SCROLLBAR_NONE
BackgroundMode=TERMINAL_BACKGROUND_SOLID
ColorForeground=#d3dae3
ColorBackground=#2b2d36
ColorCursor=#87cf3e
ColorPalette=#2e3436;#cc0000;#4e9a06;#c4a000;#3465a4;#75507b;#06989a;#d3d7cf;#555753;#ef2929;#8ae234;#fce94f;#729fcf;#ad7fa8;#34e2e2;#eeeeec
EOF

  # --- GTK 3 / GTK 2 (apps fora do XFCE respeitam o tema escuro)
  cat > "$H/.config/gtk-3.0/settings.ini" <<EOF
[Settings]
gtk-theme-name=$TEMA_GTK
gtk-icon-theme-name=$TEMA_ICONES
gtk-cursor-theme-name=$TEMA_CURSOR
gtk-font-name=Noto Sans 10
gtk-application-prefer-dark-theme=1
EOF
  cat > "$H/.gtkrc-2.0" <<EOF
gtk-theme-name="$TEMA_GTK"
gtk-icon-theme-name="$TEMA_ICONES"
gtk-cursor-theme-name="$TEMA_CURSOR"
gtk-font-name="Noto Sans 10"
EOF
  echo "file://$H/Armazenamento Armazenamento" > "$H/.config/gtk-3.0/bookmarks"

  # --- pós-início: aplica o papel de parede em qualquer monitor (uma vez)
  cat > "$H/.local/bin/ms-posinit" <<'EOF'
#!/bin/bash
sleep 6
xset s off -dpms 2>/dev/null || true
FLAG="$HOME/.cache/ms-wallpaper-aplicado"
if [ ! -f "$FLAG" ]; then
  for p in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep '/last-image$'); do
    xfconf-query -c xfce4-desktop -p "$p" -s /usr/share/backgrounds/meu-sistema.svg 2>/dev/null || true
  done
  mkdir -p "$HOME/.cache" && touch "$FLAG"
fi
EOF
  chmod +x "$H/.local/bin/ms-posinit"
  cat > "$H/.config/autostart/ms-posinit.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Pos-inicializacao
Exec=$H/.local/bin/ms-posinit
Terminal=false
X-GNOME-Autostart-enabled=true
EOF
}

# Integração Android <-> Linux: favoritos do Thunar, ação "Abrir no Android" e
# atalhos para tel:/geo:. Roda sempre (idempotente): não mexe no que o usuário criou.
gerar_integracao() {   # gerar_integracao <diretório-home>
  local H="$1" linha B
  B="$H/.config/gtk-3.0/bookmarks"
  mkdir -p "$H/.config/gtk-3.0" "$H/.config/Thunar" "$H/.local/share/applications" "$H/Armazenamento"
  touch "$B"
  for linha in \
    "file://$H/Armazenamento Armazenamento (celular)" \
    "file://$H/Armazenamento/Download Downloads (celular)" \
    "file://$H/Armazenamento/Documents Documentos (celular)" \
    "file://$H/Armazenamento/Pictures Imagens (celular)"; do
    grep -qxF "$linha" "$B" || echo "$linha" >> "$B"
  done
  # a linha antiga (só "Armazenamento") fica redundante
  sed -i "\#^file://$H/Armazenamento Armazenamento\$#d" "$B"

  # Thunar: botão direito > "Abrir no Android"
  local UCA="$H/.config/Thunar/uca.xml"
  local ACAO='<action><icon>phone</icon><name>Abrir no Android</name><unique-id>droidnux-abrir-android</unique-id><command>android-open %F</command><description>Abre no app do Android</description><patterns>*</patterns><directories/><audio-files/><image-files/><other-files/><text-files/><video-files/></action>'
  if [ ! -f "$UCA" ]; then
    printf '<?xml version="1.0" encoding="UTF-8"?>\n<actions>\n%s\n</actions>\n' "$ACAO" > "$UCA"
  elif ! grep -q 'droidnux-abrir-android' "$UCA"; then
    sed -i "s#</actions>#$ACAO\n</actions>#" "$UCA"
  fi

  # tel:, geo: e market: abrem no Android
  cat > "$H/.local/share/applications/android-open.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Abrir no Android
Exec=android-open %u
NoDisplay=true
MimeType=x-scheme-handler/tel;x-scheme-handler/geo;x-scheme-handler/market;
EOF
  local mime
  for mime in x-scheme-handler/tel x-scheme-handler/geo x-scheme-handler/market; do
    su - "$USUARIO" -c "xdg-mime default android-open.desktop $mime" >/dev/null 2>&1 || true
  done
}

# fix-apps: --no-sandbox automático para Chromium/Electron + hook do apt
gerar_fix_apps() {
  install -m 0755 "$DIR_SETUP/fix-apps.sh" /usr/local/bin/fix-apps
  install -m 0755 "$DIR_SETUP/android-open.sh" /usr/local/bin/android-open
  cat > /etc/apt/apt.conf.d/99fix-sandbox <<'EOF'
// DroidNux: depois de cada instalação/atualização, reaplica --no-sandbox nos atalhos
DPkg::Post-Invoke { "[ -x /usr/local/bin/fix-apps ] && /usr/local/bin/fix-apps --silencioso >/dev/null 2>&1 || true"; };
EOF
  /usr/local/bin/fix-apps --silencioso || true
}

# VibeMusic Hub: Electron da castlabs (com Widevine) em /opt/vibemusic-hub.
# Os instaladores publicados no GitHub são só amd64; aqui compilamos do código-fonte,
# o que funciona também em ARM64 (celular). Nunca aborta o setup: só avisa.
instalar_vibemusic() {
  if [ "$INSTALAR_VIBEMUSIC" != "1" ]; then
    info "VibeMusic Hub desativado (INSTALAR_VIBEMUSIC=0)."
    return 0
  fi
  local arq bin ev
  arq="$(dpkg --print-architecture)"
  bin="$VIBEMUSIC_DIR/node_modules/electron/dist/electron"
  info "Instalando o VibeMusic Hub ($arq)..."

  # 1) Codecs de áudio e dependências gráficas/mídia (nomes t64 do Ubuntu 24.04 quando existirem)
  atualizar_indices
  local t64_dep
  t64_dep() { if apt-cache show "${1}t64" >/dev/null 2>&1; then echo "${1}t64"; else echo "$1"; fi; }
  instalar_opcional ffmpeg libnss3 "$(t64_dep libasound2)" "$(t64_dep libatk-bridge2.0-0)" \
    "$(t64_dep libgtk-3-0)" libgbm1 libxss1 libnotify4 libxkbcommon0 xdg-utils git ca-certificates
  command -v npm >/dev/null 2>&1 || instalar nodejs npm \
    || { aviso "Node.js/npm indisponível — VibeMusic Hub não instalado."; return 0; }

  # 2) Código em /opt/vibemusic-hub (clona na 1ª vez; depois só atualiza)
  mkdir -p "$(dirname "$VIBEMUSIC_DIR")"
  if [ -d "$VIBEMUSIC_DIR/.git" ]; then
    git -C "$VIBEMUSIC_DIR" fetch -q --depth 1 origin "$VIBEMUSIC_REF" \
      && git -C "$VIBEMUSIC_DIR" reset -q --hard FETCH_HEAD \
      || aviso "Não consegui atualizar o VibeMusic Hub — mantendo a versão atual."
  else
    if [ -e "$VIBEMUSIC_DIR" ]; then mv "$VIBEMUSIC_DIR" "$VIBEMUSIC_DIR.antigo.$(date +%s)"; fi
    tentar 3 git clone -q --depth 1 --branch "$VIBEMUSIC_REF" "$VIBEMUSIC_REPO" "$VIBEMUSIC_DIR" \
      || { aviso "Não consegui baixar $VIBEMUSIC_REPO — VibeMusic Hub não instalado."; return 0; }
  fi
  if [ ! -x "$bin" ] || [ "$VIBEMUSIC_DIR/package.json" -nt "$bin" ]; then
    info "Baixando o Electron (castlabs) e as dependências — pode demorar..."
    ( cd "$VIBEMUSIC_DIR" \
      && tentar 2 npm install --no-audit --no-fund \
      && node node_modules/electron/install.js ) \
      || { aviso "Falha no npm install do VibeMusic Hub. Tente depois: cd $VIBEMUSIC_DIR && npm install"; return 0; }
  fi

  # 3) O engine precisa ser a build com Widevine (castlabs), senão Spotify/Deezer não tocam
  ev="$(sed -n 's/.*"version": *"\([^"]*\)".*/\1/p' "$VIBEMUSIC_DIR/node_modules/electron/package.json" 2>/dev/null | head -n1)"
  case "$ev" in
    *wvcus*) ok "Engine com suporte a Widevine (castlabs $ev)." ;;
    *)       aviso "O Electron instalado (${ev:-?}) não é a build da castlabs: áudio protegido (DRM) não vai tocar." ;;
  esac
  if [ "$arq" = "arm64" ]; then
    aviso "ARM64: a Google não distribui o Widevine para Linux ARM64 pelo componente padrão. Se o Spotify não tocar, é essa a causa (veja Ajustes > Áudio protegido no app)."
  fi

  # Permissões de leitura/execução para qualquer usuário
  chown -R root:root "$VIBEMUSIC_DIR" 2>/dev/null || true
  chmod -R a+rX "$VIBEMUSIC_DIR"
  chmod a+rx "$bin" 2>/dev/null || true
  if ! env PULSE_SERVER=127.0.0.1 "$bin" --no-sandbox --version >/dev/null 2>&1; then
    aviso "O Electron não abriu no teste (faltam bibliotecas?). Veja: ldd $bin | grep 'not found'"
  fi

  # Comando de terminal
  cat > /usr/local/bin/vibemusic-hub <<EOF
#!/bin/bash
# VibeMusic Hub no proot: sem sandbox, sem /dev/shm, áudio pelo PulseAudio do Termux
export PULSE_SERVER=127.0.0.1
exec "$bin" --no-sandbox --disable-dev-shm-usage --ozone-platform=x11 "$VIBEMUSIC_DIR" "\$@"
EOF
  chmod 0755 /usr/local/bin/vibemusic-hub

  # 4) Atalho no menu (categoria AudioVideo), já com --no-sandbox e PULSE_SERVER
  cat > /usr/share/applications/vibemusic-hub.desktop <<EOF
[Desktop Entry]
Type=Application
Name=VibeMusic Hub
Comment=Deezer, Spotify e outros streamings em um só app
Exec=env PULSE_SERVER=127.0.0.1 /usr/local/bin/vibemusic-hub --no-sandbox %U
Icon=$VIBEMUSIC_DIR/build/icon.png
Terminal=false
Categories=AudioVideo;Audio;Player;Music;
StartupWMClass=vibemusic-hub
EOF
  chmod 0644 /usr/share/applications/vibemusic-hub.desktop
  command -v update-desktop-database >/dev/null 2>&1 && update-desktop-database /usr/share/applications 2>/dev/null || true
  ok "VibeMusic Hub instalado em $VIBEMUSIC_DIR (comando: vibemusic-hub)."
}

# Arquivos de sistema (sempre regravados: são nossos)
gerar_sistema() {
  cat > /etc/profile.d/meu-sistema.sh <<EOF
# Variáveis para rodar apps gráficos dentro do proot (sem GPU / sem sandbox)
export LANG=$IDIOMA
export LC_ALL=$IDIOMA
# Sem perfil de GPU definido pela sessão, usa renderização por software
if [ -z "\${MS_GPU_ATIVO:-}" ]; then
  export LIBGL_ALWAYS_SOFTWARE=1
  export GALLIUM_DRIVER=llvmpipe
fi
export MOZ_FAKE_NO_SANDBOX=1
export MOZ_DISABLE_CONTENT_SANDBOX=1
export MOZ_DISABLE_RDD_SANDBOX=1
export MOZ_DISABLE_GMP_SANDBOX=1
EOF

  cat > /usr/local/bin/ms-iniciar-sessao <<'EOF'
#!/bin/bash
# Chamado pelo start-desktop.sh (no Termux). Sobe a sessão XFCE sem systemd.
export DISPLAY="${DISPLAY:-:0}"
export PULSE_SERVER="${PULSE_SERVER:-127.0.0.1}"
export XDG_RUNTIME_DIR="/tmp/runtime-$(id -u)"
mkdir -p "$XDG_RUNTIME_DIR" && chmod 700 "$XDG_RUNTIME_DIR"
export XDG_CURRENT_DESKTOP=XFCE
export XDG_SESSION_DESKTOP=xfce
export XDG_SESSION_TYPE=x11
export GDK_BACKEND=x11
export NO_AT_BRIDGE=1
export QT_X11_NO_MITSHM=1
export _JAVA_AWT_WM_NONREPARENTING=1
unset SESSION_MANAGER DBUS_SESSION_BUS_ADDRESS

# Modo de tela (vem do start-minipc.sh): ajusta DPI, cursor e tamanho do painel
if [ -n "${MS_DPI:-}" ] && [ "${MS_DPI}" -gt 0 ] 2>/dev/null; then
  XC="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
  if [ -f "$XC/xsettings.xml" ]; then
    if [ "$MS_DPI" -ge 150 ]; then CURSOR=48; elif [ "$MS_DPI" -le 100 ]; then CURSOR=24; else CURSOR=32; fi
    sed -i -E "s#(name=\"DPI\" type=\"int\" value=\")[0-9]+#\1${MS_DPI}#" "$XC/xsettings.xml"
    sed -i -E "s#(name=\"CursorThemeSize\" type=\"int\" value=\")[0-9]+#\1${CURSOR}#" "$XC/xsettings.xml"
  fi
  if [ -f "$XC/xfce4-panel.xml" ]; then
    sed -i -E "s#(name=\"size\" type=\"uint\" value=\")[0-9]+#\1$((MS_DPI * 44 / 120))#" "$XC/xfce4-panel.xml"
    sed -i -E "s#(name=\"icon-size\" type=\"uint\" value=\")[0-9]+#\1$((MS_DPI * 28 / 120))#" "$XC/xfce4-panel.xml"
  fi
  echo "Xft.dpi: $MS_DPI" > "$HOME/.Xresources"
fi

# --- Aceleração gráfica. O start-desktop.sh (Termux) escolhe o perfil em MS_GPU_PERFIL:
#     zink (Turnip/Adreno) | virgl | software. Testamos com glxinfo e, se falhar,
#     caímos para VirGL (se o servidor existir) e por fim para software.
ms_aplicar_perfil() {
  unset MESA_LOADER_DRIVER_OVERRIDE TU_DEBUG LIBGL_ALWAYS_SOFTWARE MESA_GL_VERSION_OVERRIDE
  case "$1" in
    zink)  export MESA_LOADER_DRIVER_OVERRIDE=zink GALLIUM_DRIVER=zink TU_DEBUG=noconform ;;
    virgl) export GALLIUM_DRIVER=virpipe MESA_GL_VERSION_OVERRIDE=4.0 ;;
    *)     export LIBGL_ALWAYS_SOFTWARE=1 GALLIUM_DRIVER=llvmpipe ;;
  esac
}
ms_renderer() { timeout 25 glxinfo -B 2>/dev/null | sed -n 's/^OpenGL renderer string: *//p' | head -n1; }
ms_gpu_ok() {
  local r; r="$(ms_renderer)"
  [ -n "$r" ] && ! printf '%s' "$r" | grep -qiE 'llvmpipe|softpipe|software'
}
MS_PEDIDO="${MS_GPU_PERFIL:-software}"; MS_ATIVO=software; MS_NOTA=""
if [ "$MS_PEDIDO" != software ] && command -v glxinfo >/dev/null 2>&1; then
  ms_aplicar_perfil "$MS_PEDIDO"
  if ms_gpu_ok; then
    MS_ATIVO="$MS_PEDIDO"
  else
    MS_NOTA="o perfil $MS_PEDIDO não passou no teste"
    if [ "$MS_PEDIDO" = zink ] && [ -S /tmp/.virgl_test ]; then
      ms_aplicar_perfil virgl
      ms_gpu_ok && MS_ATIVO=virgl
    fi
  fi
fi
ms_aplicar_perfil "$MS_ATIVO"
export MS_GPU_ATIVO="$MS_ATIVO"
{
  echo "pedido=$MS_PEDIDO"
  echo "ativo=$MS_ATIVO"
  echo "renderer=$(ms_renderer)"
  [ -n "$MS_NOTA" ] && echo "nota=$MS_NOTA"
} > /tmp/ms-gpu-ativo 2>/dev/null || true

# --- Área de transferência: sincroniza CLIPBOARD <-> PRIMARY. O Termux:X11 leva o
#     CLIPBOARD do X para o teclado/área de transferência do Android e vice-versa.
if command -v autocutsel >/dev/null 2>&1 && ! pgrep -u "$(id -u)" autocutsel >/dev/null 2>&1; then
  autocutsel -fork
  autocutsel -selection PRIMARY -fork
fi

[ -f /etc/profile.d/meu-sistema.sh ] && . /etc/profile.d/meu-sistema.sh
cd "$HOME" || true
exec dbus-launch --exit-with-session startxfce4
EOF
  chmod +x /usr/local/bin/ms-iniciar-sessao
}

# ====================================================================
#  PRINCIPAL
# ====================================================================
main() {
  trap 'erro "Falha na linha $LINENO do setup-ubuntu.sh. Rode o install.sh de novo (é seguro repetir)."' ERR

  [ "$(id -u)" -eq 0 ] || { erro "Este script precisa rodar como root dentro do Ubuntu."; exit 1; }

  # ---------------------------- [1/6] ---------------------------------
  etapa 1 "Preparando o sistema base..."
  mkdir -p /etc/apt/apt.conf.d
  cat > /etc/apt/apt.conf.d/01-proot <<'EOF'
APT::Sandbox::User "root";
Acquire::Retries "3";
APT::Install-Recommends "false";
EOF
  instalar ca-certificates curl wget gnupg sudo locales tzdata dbus dbus-x11 \
           nano unzip zip xz-utils procps software-properties-common \
           xdg-utils xdg-user-dirs

  ln -sf "/usr/share/zoneinfo/$TZ" /etc/localtime
  echo "$TZ" > /etc/timezone
  dpkg-reconfigure -f noninteractive tzdata >/dev/null 2>&1 || true

  grep -q "^$IDIOMA UTF-8" /etc/locale.gen 2>/dev/null || echo "$IDIOMA UTF-8" >> /etc/locale.gen
  locale-gen >/dev/null 2>&1 || true
  update-locale LANG="$IDIOMA" >/dev/null 2>&1 || true

  mkdir -p /run/dbus
  dbus-uuidgen --ensure=/etc/machine-id 2>/dev/null || true
  local nome_host
  nome_host="$(hostname 2>/dev/null || true)"
  if [ -n "$nome_host" ] && ! grep -qw "$nome_host" /etc/hosts 2>/dev/null; then
    echo "127.0.0.1 $nome_host" >> /etc/hosts
  fi
  ok "Sistema base pronto (fuso $TZ, idioma $IDIOMA)."

  # ---------------------------- [2/6] ---------------------------------
  etapa 2 "Criando o usuário '$USUARIO'..."
  if id -u "$USUARIO" >/dev/null 2>&1; then
    ok "Usuário '$USUARIO' já existe."
  else
    useradd -m -s /bin/bash "$USUARIO"
    ok "Usuário '$USUARIO' criado."
  fi
  local g
  for g in sudo audio video; do
    if getent group "$g" >/dev/null 2>&1; then usermod -aG "$g" "$USUARIO" || true; fi
  done
  echo "$USUARIO:$SENHA" | chpasswd
  local tmp_sudo
  tmp_sudo="$(mktemp)"
  echo "$USUARIO ALL=(ALL) NOPASSWD:ALL" > "$tmp_sudo"
  if visudo -cf "$tmp_sudo" >/dev/null 2>&1; then
    install -m 0440 "$tmp_sudo" "/etc/sudoers.d/90-$USUARIO"
    ok "sudo sem senha configurado para '$USUARIO'."
  else
    aviso "Não consegui validar o sudoers — pulei essa parte."
  fi
  rm -f "$tmp_sudo"

  # ---------------------------- [3/6] ---------------------------------
  etapa 3 "Instalando o desktop XFCE, temas e fontes..."
  instalar --sem-recomendados \
    xfce4-session xfwm4 xfdesktop4 xfce4-panel xfce4-settings xfconf \
    xfce4-appfinder xfce4-terminal thunar thunar-archive-plugin \
    libxfce4ui-utils xfce4-whiskermenu-plugin xfce4-pulseaudio-plugin \
    xfce4-taskmanager xfce4-notifyd xfce4-screenshooter mousepad ristretto \
    file-roller atril dbus-x11 x11-xserver-utils at-spi2-core librsvg2-common \
    libgl1-mesa-dri mesa-utils fonts-noto-core fonts-noto-color-emoji \
    fonts-firacode papirus-icon-theme arc-theme gtk2-engines-murrine \
    adwaita-icon-theme
  instalar_opcional gnome-themes-extra dmz-cursor-theme gvfs mint-themes mint-y-icons
  # Aceleração gráfica (Turnip/Zink), diagnóstico e área de transferência
  instalar_opcional libgl1-mesa-dri mesa-vulkan-drivers vulkan-tools mesa-utils x11-utils autocutsel
  # Traduções: no Ubuntu as traduções ficam nos pacotes de idioma (sem eles o desktop fica em inglês)
  if [ "${IDIOMA%%_*}" = "pt" ]; then
    instalar_opcional language-pack-pt language-pack-pt-base language-pack-gnome-pt language-pack-gnome-pt-base firefox-locale-pt
  fi
  ok "Desktop instalado."

  # ---------------------------- [4/6] ---------------------------------
  etapa 4 "Instalando aplicativos (navegador e ferramentas)..."
  local extra
  for extra in $PACOTES_EXTRAS; do
    if [ "$extra" = "firefox" ]; then
      if ! pacote_instalado firefox || dpkg-query -W -f='${Version}' firefox 2>/dev/null | grep -q snap; then
        info "Configurando o Firefox via PPA da Mozilla (o pacote padrão do Ubuntu é snap e não roda no proot)..."
        if ! grep -rqs "mozillateam" /etc/apt/sources.list.d/ 2>/dev/null; then
          tentar 3 add-apt-repository -y ppa:mozillateam/ppa || aviso "PPA da Mozilla indisponível."
        fi
        cat > /etc/apt/preferences.d/mozilla-firefox <<'EOF'
Package: *
Pin: release o=LP-PPA-mozillateam
Pin-Priority: 1001
EOF
        echo 'Unattended-Upgrade::Allowed-Origins:: "LP-PPA-mozillateam:${distro_codename}";' \
          > /etc/apt/apt.conf.d/51unattended-upgrades-firefox
        INDICES_OK=0
      fi
      if ! pacote_instalado firefox; then
        atualizar_indices
        tentar 2 apt-get install "${APT_FLAGS[@]}" firefox \
          || aviso "Não consegui instalar o Firefox. Tente depois: sudo apt install firefox"
      fi
    elif [ "$extra" = "chromium" ]; then
      # Chromium .deb (sem snap) vem do PPA xtradeb/apps (mantido pela comunidade, não oficial)
      if ! pacote_instalado chromium; then
        if ! grep -rqs "xtradeb" /etc/apt/sources.list.d/ 2>/dev/null; then
          tentar 3 add-apt-repository -y ppa:xtradeb/apps || aviso "PPA do Chromium indisponível."
          INDICES_OK=0
        fi
        instalar chromium || aviso "Não consegui instalar o Chromium — seguindo."
      fi
    else
      if ! pacote_instalado "$extra"; then
        instalar "$extra" || aviso "Não consegui instalar '$extra' — seguindo."
      fi
    fi
  done
  ok "Aplicativos prontos."
  instalar_vibemusic

  # ---------------------------- [5/6] ---------------------------------
  etapa 5 "Aplicando visual estilo Linux Mint e atalhos..."
  local home_user
  home_user="$(getent passwd "$USUARIO" | cut -d: -f6)"
  [ -n "$home_user" ] || home_user="/home/$USUARIO"
  gerar_sistema
  gerar_lancadores_navegador "$home_user"

  local marca="$home_user/.config/meu-sistema-configurado"
  if [ -f "$marca" ] && [ "$FORCAR_CONFIG" != "1" ]; then
    ok "Configurações já aplicadas (use FORCAR_CONFIG=1 para reaplicar)."
  else
    gerar_configs "$home_user"
    touch "$marca"
    ok "Visual aplicado (DPI $DPI)."
  fi

  gerar_integracao "$home_user"
  gerar_fix_apps
  ok "Integração com o Android e correção de sandbox prontas."

  # bashrc personalizado (aliases, prompt, variáveis)
  install -m 0644 "$DIR_SETUP/configs/bashrc-custom" "$home_user/.bashrc-custom"
  touch "$home_user/.bashrc"
  if ! grep -q 'bashrc-custom' "$home_user/.bashrc"; then
    printf '\n# %s\n[ -f ~/.bashrc-custom ] && . ~/.bashrc-custom\n' "$SISTEMA_NOME" >> "$home_user/.bashrc"
  fi
  install -m 0644 "$DIR_SETUP/configs/bashrc-custom" /root/.bashrc-custom
  if ! grep -q 'bashrc-custom' /root/.bashrc 2>/dev/null; then
    printf '\n[ -f ~/.bashrc-custom ] && . ~/.bashrc-custom\n' >> /root/.bashrc
  fi

  chown -R "$USUARIO:$USUARIO" "$home_user" 2>/dev/null || chown -R "$USUARIO" "$home_user" || true
  su - "$USUARIO" -c "LANG=$IDIOMA xdg-user-dirs-update" >/dev/null 2>&1 || true

  # ---------------------------- [6/6] ---------------------------------
  etapa 6 "Finalizando e limpando..."
  apt-get clean >/dev/null 2>&1 || true
  rm -rf /var/lib/apt/lists/partial 2>/dev/null || true
  ok "Tudo pronto dentro do Ubuntu."
}

# Só executa se rodado diretamente (permite "source" para testes)
if [ "${BASH_SOURCE[0]}" = "$0" ]; then
  main "$@"
fi
