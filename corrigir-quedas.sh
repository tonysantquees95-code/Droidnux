#!/data/data/com.termux/files/usr/bin/bash
# minipc-corrigir — desliga o "phantom process killer" do Android (guiado).
# É ele que mata o desktop/Firefox em segundo plano. Precisa de Depuração sem fio.
set -u
PREFIX="${PREFIX:-/data/data/com.termux/files/usr}"
V=$'\033[1;32m'; A=$'\033[1;33m'; R=$'\033[1;31m'; C=$'\033[1;36m'; N=$'\033[1m'; Z=$'\033[0m'
ok(){ printf '%s[ ✔ ]%s %s\n' "$V" "$Z" "$*"; }
av(){ printf '%s[ ! ]%s %s\n' "$A" "$Z" "$*"; }
er(){ printf '%s[ ✘ ]%s %s\n' "$R" "$Z" "$*" >&2; }
inf(){ printf '%s[ i ]%s %s\n' "$C" "$Z" "$*"; }

if ! command -v adb >/dev/null 2>&1; then
  inf "Instalando o adb (android-tools)..."
  pkg install -y android-tools >/dev/null 2>&1 || { er "Não consegui instalar o android-tools. Verifique a internet."; exit 1; }
fi

printf '\n%sCorrigir as quedas do desktop%s\n' "$N" "$Z"
cat <<'TXT'

Vai levar 2 minutos. Faça assim:
 1. Configurações > Opções do desenvolvedor > ative "Depuração sem fio".
 2. Toque em "Depuração sem fio" (o nome, não o botão) para abrir a tela dela.
 3. Toque em "Parear dispositivo com código de pareamento".
    Deixe essa janelinha aberta (use a tela dividida ou a notificação do Termux).
 4. Volte aqui e responda o que for pedido.

TXT

ler(){ local p="$1" v=""; printf '%s' "$p" >&2; read -r v </dev/tty; printf '%s' "$v"; }

PAR="$(ler 'IP:porta do PAREAMENTO (ex.: 192.168.0.5:37123): ')"
COD="$(ler 'Código de 6 dígitos: ')"
[ -n "$PAR" ] && [ -n "$COD" ] || { er "Faltou IP:porta ou código."; exit 1; }
if ! printf '%s\n' "$COD" | adb pair "$PAR" 2>&1 | tee /dev/stderr | grep -qi "successfully paired"; then
  er "Pareamento falhou. Confira o código (ele muda) e tente de novo: minipc-corrigir"; exit 1
fi
ok "Pareado."

printf '\nAgora feche a janelinha do código. Na tela principal da "Depuração sem fio" aparece\n"Endereço IP e porta" (a porta é outra, diferente da do pareamento).\n\n'
CON="$(ler 'IP:porta da CONEXÃO (ex.: 192.168.0.5:41234): ')"
[ -n "$CON" ] || { er "Faltou o IP:porta."; exit 1; }
adb connect "$CON" 2>&1 | grep -qiE "connected to" || { er "Não consegui conectar. Confira a porta e tente de novo."; exit 1; }
ok "Conectado."

aplicar(){ adb -s "$CON" shell "$@" >/dev/null 2>&1; }
aplicar device_config set_sync_disabled_for_tests persistent || av "set_sync_disabled_for_tests não aceito (ok em alguns aparelhos)."
aplicar device_config put activity_manager max_phantom_processes 2147483647 || av "max_phantom_processes não aceito."
aplicar settings put global settings_enable_monitor_phantom_procs false || av "settings_enable_monitor_phantom_procs não aceito."

mp="$(adb -s "$CON" shell device_config get activity_manager max_phantom_processes 2>/dev/null | tr -d '\r')"
mon="$(adb -s "$CON" shell settings get global settings_enable_monitor_phantom_procs 2>/dev/null | tr -d '\r')"
inf "max_phantom_processes = ${mp:-?}   monitor = ${mon:-?}"
# Diagnóstico: por que o Android encerrou o Termux por último (Android 11+)
printf '\n%sÚltimos encerramentos do Termux (motivo dado pelo Android):%s\n' "$N" "$Z"
adb -s "$CON" shell dumpsys activity exit-info com.termux 2>/dev/null \
  | grep -E "timestamp=|reason=|description=" | head -n 12 || true
adb -s "$CON" shell settings put global development_settings_enabled 1 >/dev/null 2>&1 || true
adb disconnect "$CON" >/dev/null 2>&1 || true

printf '\n%sIMPORTANTE (Android 14 ou mais novo, inclusive o 16):%s\n' "$A" "$Z"
printf ' Em Configurações > Opções do desenvolvedor, ative a chave\n'
printf ' "Desativar restrições de processos filhos" (em inglês: "Disable child process restrictions").\n'
printf ' Sem ela, o comando acima costuma ser ignorado. Depois reabra o desktop.\n'
printf ' Também: Configurações > Apps > Termux > Bateria > "Sem restrições".\n\n'

if [ "$mp" = "2147483647" ] || [ "$mon" = "false" ]; then
  ok "Pronto! O Android não deve mais matar o desktop."
  inf "Pode desligar a Depuração sem fio. Se voltar a cair depois de reiniciar o celular, rode: minipc-corrigir"
else
  av "Não consegui confirmar a mudança. No Android 16, ative também em Opções do desenvolvedor: 'Desativar restrições de processos filhos'."
fi
