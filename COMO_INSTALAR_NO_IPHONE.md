# PIGPLAYER para iPhone (iOS) — Guia Completo de Uso e Instalação

Este repositório contém o **PIGPLAYER** completo:
1. **`ios/`** — Aplicativo nativo iOS em **SwiftUI + AVAudioEngine** (áudio profissional em segundo plano, controles de Tela Bloqueada e Bluetooth do som automotivo, VU Meter estéreo L/R em tempo real, fader metálico de `-40 dB` a `+10 dB`, Equalizador de 10 bandas + **FLAT** + Presets Paredão/Grave/Forró + Bass Boost + Limiter Anti-Clip, navegador nativo de Pastas -> Músicas e Transferência Wi-Fi).
2. **`.github/workflows/build-ios.yml`** — Compilação automática gratuita na nuvem (macOS do GitHub Actions) que gera o arquivo **`PIGPLAYER.ipa`** sem você precisar de um Mac!
3. **`preview/`** — Prévia interativa com Web Audio API real para você testar a interface e o áudio agora mesmo no Windows ou celular.

---

## 1. Como testar a Prévia Interativa agora no Windows

Abra o arquivo `preview/index.html` no Chrome ou Edge (ou rode no terminal dentro da pasta `PIGPLAYER`):

```powershell
python -m http.server 8000 --directory preview
```

Depois acesse `http://localhost:8000` no navegador.
- Clique em **Play** para ouvir a batida demo e ver o **VU Meter L/R** reagindo em tempo real.
- Clique em **MÚSICAS -> Selecionar Pasta** para abrir uma pasta real de MP3s do seu computador (o player lista todas as subpastas e músicas).

---

## 2. Como gerar o `PIGPLAYER.ipa` na nuvem (Grátis, sem Mac!)

1. Crie uma conta gratuita no [GitHub](https://github.com) (se ainda não tiver) e crie um novo repositório chamado `PIGPLAYER` (pode ser **Privado** ou **Público**).
2. Suba todos os arquivos desta pasta (`c:\Users\JORGE\Desktop\PIGPLAYER`) para o repositório GitHub (via GitHub Desktop ou `git push`).
3. No GitHub, clique na aba **Actions** no topo.
4. Clique em **Build PIGPLAYER iOS (.ipa)** -> clique em **Run workflow** (ou aguarde o build que já inicia automaticamente após o push).
5. Em cerca de **2 a 4 minutos**, o build ficará verde ✅.
6. Clique no build concluído e, na seção **Artifacts** (embaixo), baixe **`PIGPLAYER-iOS-IPA`** (dentro do ZIP estará o **`PIGPLAYER.ipa`**).

---

## 3. Como instalar o `PIGPLAYER.ipa` no iPhone (pelo Windows)

### Opção Gratuita (sem conta Apple Developer paga) — usando Sideloadly
1. Baixe e instale o **iTunes** (versão direta da Apple, não da Microsoft Store) e o **Sideloadly** no Windows.
2. Conecte seu iPhone no PC via cabo USB e toque em **Confiar** no iPhone.
3. Abra o **Sideloadly**, arraste o arquivo **`PIGPLAYER.ipa`** para o ícone de IPA, digite seu Apple ID e clique em **Start**.
4. No iPhone, vá em **Ajustes -> Geral -> Gestão de VPN e Dispositivos**, toque no seu e-mail e toque em **Confiar**.
5. Pronto! O **PIGPLAYER** já aparece na tela inicial do seu iPhone!
   > *Nota da Apple:* Com Apple ID gratuito, o app precisa ser re-assinado a cada 7 dias (o Sideloadly faz isso automaticamente pelo Wi-Fi quando o PC está ligado). Com **SideStore** você renova direto no iPhone sem PC, e com conta Apple Developer (US\$ 99/ano) vale por 1 ano sem renovar.

---

## 4. Como selecionar a pasta de músicas do Sua Música no iPhone

1. Abra o **PIGPLAYER** no iPhone.
2. Toque no botão **MÚSICAS** (canto inferior esquerdo).
3. Toque em **Selecionar Pasta** -> escolha a pasta do seu iPhone onde as músicas/CDs do Sua Música ficam salvos (ex.: **No Meu iPhone -> Downloads** ou a pasta onde você baixou os CDs) e toque em **Abrir**.
4. O **PIGPLAYER** salva a permissão dessa pasta automaticamente e passa a listar **todas as pastas (CDs/Álbuns)** encontradas — basta tocar em qualquer pasta para ver e tocar todas as músicas dela!
5. **Bônus (Wi-Fi):** Em **CONFIG**, você também pode ativar o **Envio via Wi-Fi** para enviar CDs/MP3s do Windows direto para o iPhone pelo navegador.
