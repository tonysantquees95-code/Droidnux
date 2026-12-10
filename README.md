# DroidNux — Mini PC no celular

Desktop Linux completo (Ubuntu + XFCE com visual estilo Linux Mint) rodando no Android via **Termux + proot-distro + Termux:X11**. Use na tela do aparelho ou conectado a um monitor/TV com teclado e mouse.

## Requisitos

- **Termux** instalado pelo F-Droid ou pelo GitHub (a versão da Play Store está desatualizada e não funciona).
- App **Termux:X11** (APK nightly: baixe o `termux-x11-default-release.apk`): https://github.com/termux/termux-x11/releases — o instalador tenta baixar o APK para você, mas a instalação do APK é manual.
- ~6 GB livres e internet.
- Android 8+ (testado em desenho para Android 12–16).

## Instalação em 1 comando

Direto do GitHub (dentro do Termux):

```bash
curl -fsSL https://raw.githubusercontent.com/tonysantquees95-code/Droidnux/main/get.sh | bash
```

A partir do pacote `.tar.gz` (salvo em Downloads):

```bash
termux-setup-storage && tar -xzf ~/storage/downloads/droidnux.tar.gz && bash droidnux/install.sh
```

Personalizar (opcional):

```bash
USUARIO=toni SENHA=minhasenha DPI=160 PACOTES_EXTRAS="git python3 nodejs npm neovim firefox" bash droidnux/install.sh
```

O instalador é **idempotente**: pode rodar de novo sem quebrar nada. Para reaplicar o visual do XFCE (sobrescreve ajustes seus): `FORCAR_CONFIG=1 bash install.sh`.

## Uso diário

| Comando | O que faz |
|---|---|
| `minipc` | Menu para escolher o modo de tela |
| `minipc --mobile` | Celular: DPI 160, resolução nativa |
| `minipc --mobile-grande` | Celular: DPI 192 |
| `minipc --monitor` | Mini PC: 1920x1080, DPI 96 (TV/monitor HDMI) |
| `minipc --dpi 140` | DPI personalizado |
| `minipc --parar` | Encerra desktop, servidor X e áudio |
| `minipc-update` | Atualiza Termux + Ubuntu (`--termux` ou `--ubuntu` para um só) |
| `meu-desktop-shell` | Terminal do Ubuntu sem abrir a interface (`--root` para root) |
| `meu-desktop-remover` | Desinstala tudo |

Seus arquivos do celular aparecem em `~/Armazenamento` dentro do Ubuntu.

## Novidades da fase 2

- **Aceleração gráfica automática:** em GPUs Adreno o desktop usa Zink + Turnip; se o teste falhar, tenta VirGL e por fim software. Opções: `minipc --gpu`, `minipc --virgl`, `minipc --software`.
- **Sandbox corrigido sozinho:** o comando `fix-apps` (e um hook do apt) coloca `--no-sandbox` em Chromium, Chrome, Brave, VS Code e apps Electron depois de cada instalação.
- **Android ↔ Linux:** `android-open <arquivo|link>` abre no app do Android; botão direito no Thunar > "Abrir no Android"; área de transferência sincronizada; favoritos do celular (Downloads, Documentos, Imagens) na barra lateral do Thunar.
- **Diagnóstico:** `minipc-info` mostra arquitetura, RAM, modo gráfico, resolução do X11 e áudio.

## VibeMusic Hub

O hub de música (Spotify, Deezer e outros) é instalado automaticamente em `/opt/vibemusic-hub`, a partir do código-fonte, com atalho no menu (Áudio e Vídeo) e o comando `vibemusic-hub`. Para pular: `INSTALAR_VIBEMUSIC=0 bash install.sh`. Para usar outro repositório: `VIBEMUSIC_REPO=<url>`. Rodar o `install.sh` de novo atualiza o hub.

Observação: o áudio protegido (Widevine) pode não funcionar em ARM64, porque a Google não distribui o Widevine para Linux ARM64 pelo componente padrão.

## O que vem instalado

- **XFCE** leve, tema escuro, ícones Papirus, painel inferior estilo Mint, sem compositor (mais fluido sem GPU).
- **Menu iniciar** (whiskermenu), **Thunar** com suporte a compactados, **File Roller**, **Mousepad**, **Atril** (PDF), **Ristretto** (imagens), terminal e gerenciador de tarefas.
- **Firefox** de .deb (PPA da Mozilla, sem Snap), com atalho já ajustado: variáveis `MOZ_FAKE_NO_SANDBOX` e `MOZ_DISABLE_*_SANDBOX` (o Firefox não tem flag `--no-sandbox`; ele usa variáveis).
- **Chromium** opcional: adicione `chromium` em `PACOTES_EXTRAS` (vem do PPA xtradeb/apps, mantido pela comunidade; o atalho usa `--no-sandbox --disable-dev-shm-usage --disable-gpu`).
- git, python3 + pip + venv, nodejs + npm, neovim.
- Áudio via PulseAudio TCP (127.0.0.1), usuário comum com `sudo` sem senha.

## Dicas para o modo monitor

1. Conecte o celular ao monitor/TV (USB-C → HDMI, ou espelhamento/modo desktop do aparelho) e abra com `minipc --monitor`.
2. A resolução é aplicada via `termux-x11-preference`. Se não pegar, no app Termux:X11 vá em *Preferences → Display resolution mode → exact* e use `1920x1080`.
3. Teclado e mouse Bluetooth/USB funcionam normalmente dentro do Termux:X11.

## Solução de problemas

- **Termux fecha o desktop sozinho (Android 12+)**: o Android mata processos filhos. No Android 14+ ative em *Opções do desenvolvedor → "Desativar restrições de processos secundários"*. No 12/13, via ADB: `adb shell device_config put activity_manager max_phantom_processes 2147483647` e `adb shell settings put global settings_enable_monitor_phantom_procs false`.
- **Tela preta no Termux:X11**: rode `minipc --parar` e inicie de novo; confirme que o APK é a versão *nightly* (mesma do pacote `termux-x11-nightly`).
- **Sem som**: o PulseAudio sobe no `minipc`; teste `pactl info` no Termux.
- **Barra no topo em vez de embaixo**: clique direito na barra → Painel → Preferências → Modo/Posição.
- **Firefox fecha ao abrir**: abra pelo atalho do menu (ele carrega as variáveis certas). Pelo terminal, use `meu-desktop-shell` — as variáveis já vêm do perfil.
- **Log da instalação**: `~/.meu-sistema/install.log`.

## Estrutura

```
droidnux/
├── get.sh              # instalação em 1 linha via GitHub
├── install.sh          # Termux: dependências + Ubuntu + dispara o setup interno
├── setup-ubuntu.sh     # dentro do Ubuntu: XFCE, temas, apps, usuário, configs
├── start-desktop.sh    # PulseAudio + Termux:X11 + sessão gráfica
├── start-minipc.sh     # modos de tela (comando: minipc)
├── update-system.sh    # atualiza Termux + Ubuntu (comando: minipc-update)
├── uninstall.sh        # remoção limpa
├── configs/bashrc-custom
└── README.md
```

## Gerar o pacote .tar.gz

Na pasta que contém `droidnux/`:

```bash
tar --owner=0 --group=0 -czvf droidnux.tar.gz droidnux/
```

## Repositório

https://github.com/tonysantquees95-code/Droidnux — o repositório precisa ser **público** para o `curl` funcionar sem login. Se mudar o nome ou o usuário, ajuste `GH_USUARIO` e `GH_REPO` no topo do `get.sh`.
