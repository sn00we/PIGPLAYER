# 🗺️ PIGPLAYER — Mapa Completo do Projeto iOS (iPhone)

> **Documento de referência permanente** do aplicativo **PIGPLAYER para iOS (iPhone)**, consolidando arquitetura, mapa de arquivos, motor de áudio DSP, recursos, persistência, regras de ouro (bugs já resolvidos que nunca devem voltar) e processo de build/instalação.
>
> **Última versão consolidada:** `v2.4+` (commit `4aae51c` — Build GitHub Actions `#50070908537` ✅)

---

## 1. Visão Geral Técnica

| Item | Configuração Atual |
| :--- | :--- |
| **Nome do App** | `PIGPLAYER` |
| **Bundle ID** | `com.pigplayer.app` |
| **Plataforma / Min. iOS** | iOS `16.0+` (`TARGETED_DEVICE_FAMILY: "1"` — iPhone; testado em iPhone físico com **iOS 27**) |
| **Linguagem / UI** | Swift 5 + SwiftUI |
| **Gerador de Projeto** | XcodeGen (`ios/project.yml`, Xcode `16.0`) |
| **Build na Nuvem** | GitHub Actions (`.github/workflows/build-ios.yml`, runner `macos-15`) |
| **Instalação no iPhone** | Sideloadly (`.ipa` assinado com Apple ID + Modo de Desenvolvedor ativado no iPhone) |
| **Frameworks Apple** | `AVFoundation`, `MediaPlayer`, `AudioToolbox`, `Accelerate`, `Network`, `UniformTypeIdentifiers` |
| **Identidade Visual** | Design 100% original Carbon Black + Laranja Fogo (console automotivo/estúdio), com 5 temas de LED selecionáveis |

---

## 2. Arquitetura Geral (Fluxo de Dados e Telas)

```mermaid
flowchart TD
    App["PIGPLAYERApp.swift<br/>(StateObjects globais)"] --> Main["MainPlayerView.swift<br/>(4 Abas: Player / Pastas / EQ / Config)"]

    Main --> Tab1["Aba 1: Player<br/>• Emblema Acústico / FFT 20 bandas<br/>• VUMeterView (L/R + Peak Hold)<br/>• ProFaderView (Volume 0–100% / 0 dB)<br/>• Troca rápida de pasta ‹ 📁 ›<br/>• Fila (QueueView) + Add Playlist"]
    Main --> Tab2["Aba 2: Pastas<br/>MusicLibraryView.swift<br/>• Favoritas + Playlists Inteligentes<br/>• Pastas (Recentes / A–Z)<br/>• Atualizar Pastas (1 toque)"]
    Main --> Tab3["Aba 3: EQ<br/>EqualizerView.swift<br/>• 10 Bandas + Presets + Custom<br/>• Loudness + Grave 60Hz<br/>• Modo Ao Vivo / Trio Elétrico"]
    Main --> Tab4["Aba 4: Config<br/>SettingsView.swift<br/>• 5 Temas • Cores VU & FFT<br/>• Sleep Timer • Câmera/Mix<br/>• Wi-Fi Transfer • Filtro 30Hz"]

    Tab2 --> SmartPL["SmartPlaylistViews.swift<br/>• Entrar na Playlist<br/>• Mover 1º / Último / Arrastar<br/>• Adicionar várias por Pasta"]

    Main --> Audio["AudioEngineManager.swift<br/>(Motor AVAudioEngine 48kHz + DSP)"]
    Main --> Lib["FolderLibraryManager.swift<br/>(Scanner rápido + Cache JSON + Bookmarks)"]
    Audio --> FFT["FFTSpectrumAnalyzer.swift<br/>(vDSP 20 bandas)"]
    Audio --> NP["NowPlayingController.swift<br/>(Tela Bloqueada / CarPlay / Bluetooth)"]
    Tab4 --> WiFi["WiFiTransferServer.swift<br/>(Servidor HTTP local via Network)"]
```

---

## 3. Cadeia de Áudio Hi-Fi (`AudioEngineManager.swift`)

O motor de áudio opera em **48 kHz nativo** (casando com o DAC do iPhone para evitar dupla reamostragem) e usa topologia de **Aux Send Paralelo** (igual mesa de som profissional):

```mermaid
flowchart LR
    P["playerNode<br/>(Arquivo nativo)"] --> IM["inputMixer<br/>(Converte para stereo 48kHz)"]
    IM --> EQ["eqNode (14 bandas)<br/>• 10 bandas gráficas<br/>• Banda 10: Bass 60Hz<br/>• Bandas 11-12: Loudness<br/>• Banda 13: HPF 30Hz<br/>• Auto-Headroom (-7.5dB max)<br/>• True Bypass em FLAT"]

    EQ -->|"Bus 0 (Dry 100% puro)"| FM["faderMixer<br/>(Volume 0–100%, máx. 0 dB)"]
    EQ -->|"Aux Send"| RSM["reverbSendMixer<br/>(0.0 em OFF = zero eco)"]
    RSM --> REV["reverbNode<br/>(Palco / Trio / Arena)"]
    REV -->|"Bus 1 (Wet)"| FM

    FM --> LIM["peakLimiter<br/>(Attack 2ms / Decay 45ms<br/>Só liga se houver boost > 0dB)"]
    LIM --> MM["meterMixer<br/>(Tap VU L/R + FFT vDSP)"]
    MM --> OUT["mainMixerNode<br/>(Saída DAC / Bluetooth / P2)"]
```

### Detalhes críticos de áudio
- **Volume limpo (`0%–100%`, máx. `0 dB`):** curva suave `-40 dB` a `0 dB` (ganho linear `<= 1.0`), sem distorção e sem overboost.
- **Play/Pause e MUTE instantâneos:** Play/Pause usa fast-path (`isPausedWithScheduledBuffer`) sem re-agendar arquivo (`< 1 ms`); MUTE zera `faderMixer.outputVolume` imediatamente (`0 ms`) e derruba as barras de VU na hora.
- **Zero eco fantasma:** em `liveReverbMode == .off`, o `reverbSendMixer.outputVolume` fica em `0.0`, `reverbNode.wetDryMix = 0.0`, `reverbNode.bypass = true` e `reverbNode.reset()` (reafirmado **após** `engine.start()` e após reconfigurações de hardware).
- **Voz limpa (sem ficar rouca):**
  - `True Bypass` real no `eqNode` quando tudo está em `FLAT`.
  - Bandas individuais com ganho `0 dB` ficam em `bypass = true`.
  - **Auto-Headroom** dinâmico (`eqNode.globalGain = -min(7.5, peakPositiveBoost * 0.55)`) evita que músicas comerciais estourem no limiter.
  - **Loudness** calibrado (`+4.0 dB` graves em `85 Hz` / `+3.0 dB` brilho em `10 kHz`).
  - **Filtro Subsônico `30 Hz`** opcional (limpa excursão de alto-falantes).
- **Selo de formato Hi-Fi:** exibe formato e taxa de amostragem do arquivo atual (ex.: `MP3 • 44.1 kHz`, `FLAC • 48 kHz • HI-FI`).

---

## 4. Mapa Completo de Arquivos (`ios/`)

### Núcleo & Configuração
| Arquivo | Linhas | Responsabilidade |
| :--- | :---: | :--- |
| `ios/project.yml` | 45 | Definição XcodeGen (target, bundle ID, frameworks, exclusão de `Info.plist` das sources). |
| `ios/PIGPLAYER/Info.plist` | 75 | Permissões iOS (`UIBackgroundModes: audio`, acesso a pastas/arquivos, rede local Wi-Fi, orientações). |
| `ios/PIGPLAYER/App/PIGPLAYERApp.swift` | 36 | Entrada do app; instancia `FolderLibraryManager` e `AudioEngineManager`, injeta no `MainPlayerView`. |
| `.github/workflows/build-ios.yml` | 62 | Pipeline automático `macos-15`: instala XcodeGen, gera `.xcodeproj`, compila Release iPhoneOS e empacota `PIGPLAYER.ipa`. |

### Modelos & Tema
| Arquivo | Linhas | Tipos / Conteúdo |
| :--- | :---: | :--- |
| `ios/PIGPLAYER/Models/Track.swift` | 209 | `Track`, `MusicFolder`, `FolderSortMode` (`Recentes`/`A–Z`), `RepeatMode`, `VUMeterStyle` (6 modos), `LiveReverbMode` (`OFF`, `Palco`, `Trio Elétrico`, `Arena`), `EQPreset` (7 presets + `Personalizado`), `UserPlaylist`, `CustomEQPreset`, `TimeFormatterHelper`. |
| `ios/PIGPLAYER/Theme/PigTheme.swift` | 127 | `AppColorTheme` (5 temas: Laranja Fogo, Vermelho Esportivo, Verde Esmeralda, Dourado Luxo, Roxo Cyber) e tokens de cor `PigTheme`. |

### Motor de Áudio & Controle do Sistema
| Arquivo | Linhas | Responsabilidade |
| :--- | :---: | :--- |
| `ios/PIGPLAYER/Audio/AudioEngineManager.swift` | 1.344 | Todo o motor `AVAudioEngine`, fila (`Tocar a Seguir`, Shuffle, Repeat, pular pasta), EQ/Bass/Loudness/Reverb/Limiter, Sleep Timer com fade-out, interrupções (WhatsApp/ligações), reconfiguração de Câmera/hardware, retomada da última faixa/posição e `StorageKeys`. |
| `ios/PIGPLAYER/Audio/FFTSpectrumAnalyzer.swift` | 100 | Analisador FFT em tempo real via `Accelerate / vDSP` com 20 bandas suavizadas (só consome CPU quando o espectro está ativado em Config). |
| `ios/PIGPLAYER/Audio/NowPlayingController.swift` | 91 | Integração com `MPNowPlayingInfoCenter` e `MPRemoteCommandCenter` (Tela Bloqueada, Central de Controle, Bluetooth, CarPlay/volante). |

### Serviços (Pastas, Cache, Playlists & Wi-Fi)
| Arquivo | Linhas | Responsabilidade |
| :--- | :---: | :--- |
| `ios/PIGPLAYER/Services/FolderLibraryManager.swift` | 788 | Scanner ultrarrápido filename-first (sem travar lendo tags no scan inicial), cache instantâneo em JSON no disco, Security-Scoped Bookmarks persistentes (para não selecionar pasta toda hora), `Atualizar Pastas` com 1 toque, Favoritas, ordenação `Recentes / A–Z`, enriquecimento lazy de metadados/capa, e todos os métodos de **Playlists Inteligentes** (`create`, `rename`, `delete`, `addTrack`, `addTracks`, `removeTrack`, `moveTrackToTop`, `moveTrackToBottom`, `moveTrack`, `reorderPlaylistTracks`, `shufflePlaylistOrder`). |
| `ios/PIGPLAYER/Services/WiFiTransferServer.swift` | 296 | Servidor HTTP local (`NWListener`) para enviar músicas MP3/M4A/FLAC/WAV do PC/celular pelo navegador na mesma rede Wi-Fi direto para a pasta local do app. |

### Telas & Componentes de Interface (`Views/`)
| Arquivo | Linhas | Responsabilidade |
| :--- | :---: | :--- |
| `ios/PIGPLAYER/Views/MainPlayerView.swift` | 883 | Tela principal com barra de 4 abas flutuante, Mini-Player opcional, Emblema Acústico / Espectro FFT opcional, gesto de deslizar (swipe) para trocar faixa, botões `‹ 📁 PASTA ›` de troca rápida de pasta, scrubber, transportes e sheets (Fila / Add Playlist). |
| `ios/PIGPLAYER/Views/MusicLibraryView.swift` | 614 | Aba Pastas: botão `Atualizar Pastas`, seletor `Recentes / A–Z`, seção Favoritas, seção Playlists Inteligentes, lista de pastas e `FolderTracksView` com botão `‹ Pastas` bem visível. |
| `ios/PIGPLAYER/Views/SmartPlaylistViews.swift` | 852 | `PlaylistTracksView` (Tocar, Aleatório, Adicionar por Pasta, menu Mover para 1º / Último / Subir / Descer, arrastar para reordenar, renomear), `AddToPlaylistSheet` (tocar na linha entra na playlist; pílula direita alterna `+ Add / ✓` sem fechar), `PlaylistFolderPickerSheet` e `FolderMultiSelectTracksView` (seleção múltipla por pasta com busca e "Selecionar todas"). |
| `ios/PIGPLAYER/Views/EqualizerView.swift` | 424 | Aba EQ: liga/desliga, 10 sliders verticais, presets de fábrica + salvar/apagar presets personalizados, `FLAT`, `LOUDNESS`, slider de Grave `60 Hz`, seletor `Modo Ao Vivo / Trio Elétrico` + intensidade, e Anti-Clip. |
| `ios/PIGPLAYER/Views/SettingsView.swift` | 277 | Aba Config: 5 temas de cor, personalização de cores do VU e do FFT (6 estilos + 3 ColorPickers), toggles de recursos opcionais (Espectro FFT e Mini-Player — **desligados por padrão**), Sleep Timer, Manter Tela Acesa, Filtro Subsônico `30 Hz`, Modo Câmera/Mix e Wi-Fi Transfer. |
| `ios/PIGPLAYER/Views/QueueView.swift` | 93 | Sheet da Fila de Reprodução (ver próximas, pular, reordenar e remover). |
| `ios/PIGPLAYER/Views/Components/ProFaderView.swift` | 240 | Volume Deck horizontal `0%–100%` (máx. `0 dB`), 20 micro-LEDs animados, botão MUTE instantâneo e botão `100%`. |
| `ios/PIGPLAYER/Views/Components/VUMeterView.swift` | 138 | Medidor VU estéreo L/R horizontal com Peak Hold e suporte aos 6 estilos de cor (incluindo Arco-Íris animado e 3 cores customizadas). |
| `ios/PIGPLAYER/Views/Components/FolderPicker.swift` | 33 | Bridge `UIViewControllerRepresentable` para `UIDocumentPickerViewController` selecionar pastas do iPhone (ex.: pasta do *Sua Música*). |
| `ios/PIGPLAYER/Views/Components/MarqueeText.swift` | 64 | Texto rolante suave para títulos longos de músicas. |

---

## 5. Persistência (`UserDefaults` & Cache Local)

### Chaves salvas em `AudioEngineManager.StorageKeys` (27 chaves)
- **Áudio & DSP:** `pig_volume_percent`, `pig_eq_enabled`, `pig_eq_preset`, `pig_eq_bands`, `pig_bass_boost`, `pig_loudness`, `pig_reverb_mode`, `pig_reverb_mix`, `pig_custom_eq_presets`, `pig_anti_clip`, `pig_subsonic_filter`.
- **Visual & Temas:** `pig_color_theme`, `pig_vu_style`, `pig_vu_custom_low`, `pig_vu_custom_mid`, `pig_vu_custom_high`, `pig_show_spectrum_fft`, `pig_fft_style`, `pig_fft_custom_low`, `pig_fft_custom_mid`, `pig_fft_custom_high`, `pig_show_mini_player`.
- **Sistema & Sessão:** `pig_keep_awake`, `pig_mix_camera_apps`, `pig_last_track_id`, `pig_last_folder_id`, `pig_last_position`.

### Dados salvos em `FolderLibraryManager`
- Bookmarks de segurança das pastas selecionadas (acesso contínuo sem pedir permissão toda vez).
- Cache JSON da biblioteca de pastas/faixas (abertura instantânea).
- Favoritas, Playlists Inteligentes e modo de ordenação (`Recentes / A–Z`).

---

## 6. Regras de Ouro & Bugs Já Resolvidos (NUNCA regredir!)

| Problema / Decisão | Regra Fixada no Projeto |
| :--- | :--- |
| **Tela Bloqueada sumindo** | `.mixWithOthers` no `AVAudioSession` esconde o player da Tela Bloqueada no iOS. Por isso `mixWithOtherAudio` fica **OFF por padrão** (opcional em Config). Para gravar vídeo com música sem perder a Tela Bloqueada, usar ajuste nativo do iPhone: *Ajustes → Câmera → Gravar Som → Permitir Reprodução de Áudio*. |
| **Música tocando sozinha após áudio do WhatsApp** | Em `handleAudioInterruption(.ended)`, **SEMPRE** exigir `wasPlayingBeforeInterruption == true` **E** `shouldResumeFlag == true` (nunca `||`). Em `handleEngineConfigurationChange`, nunca ativar `AVAudioSession` ou iniciar `engine` se estiver pausado. |
| **Eco fantasma em Reverb OFF** | Nunca ligar `AVAudioUnitReverb` em série no caminho seco. Manter topologia **Aux Send paralelo** com `reverbSendMixer.outputVolume = 0.0` + `reverbNode.reset()` + `bypass = true` reafirmados **após** `engine.start()`. |
| **Barra de progresso pulando após Pause/Resume** | Não sobrescrever `seekFrameOffset` dentro de `pause()` ao usar o fast-path `isPausedWithScheduledBuffer`. |
| **Volume máximo limpo** | Capado estritamente em `0%–100%` (`0 dB`). Nunca recolocar `+15 dB` ou alertas de overdrive. Manter o Volume Deck proporcional com 20 micro-LEDs (cápsula Liquid Glass foi descartada). |
| **Poluição visual** | Espectro FFT e Mini-Player vêm **desligados por padrão** e só aparecem se ativados em `Config`. |
| **XcodeGen & GitHub Actions** | Usar `runs-on: macos-15` (`macos-14` foi descontinuado). Em `ios/project.yml`, nunca adicionar bloco `info:` no target (ele sobrescreve o `Info.plist`); manter `INFOPLIST_FILE: PIGPLAYER/Info.plist` e excluir `Info.plist` de `sources`. |
| **Compilação Swift** | Sempre manter `import UIKit` onde houver `UIImpactFeedbackGenerator`/`UIColor`, `AudioUnitParameterID(...)` nos parâmetros do Limiter e `import SwiftUI` onde usar `Array.move(fromOffsets:toOffset:)`. |
| **Instalação em iPhone (iOS 27)** | Usar **Sideloadly** (3uTools apresenta erro de Anisette na assinatura com Apple ID) + confiar no perfil em *VPN e Gerenciamento de Dispositivos* + ativar *Modo de Desenvolvedor*. |

---

## 7. Preview de PC & Planos Futuros

- **Preview Web (PC):** pasta `preview/` (`index.html`, `styles.css`, `app.js`) espelha a interface, temas, VU/FFT, EQ, Reverb (com desconexão física em OFF) e Playlists Inteligentes sem dependências externas.
- **Expansão Multiplataforma (somente planejada):** o roteiro para **iPad**, **Android**, **Tablet** e **Multimídia Automotiva** já está documentado separadamente em `plano_multiplataforma.md` (não iniciado ainda).
