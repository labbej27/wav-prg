# WAV-PRG pour Windows 11 64 bits et macOS

*WAV-PRG for 64-bit Windows 10/11 and macOS — English below.*

[WAV-PRG](https://github.com/fabzzap/wav-prg), de Fabrizio Gennari, convertit
les cassettes Commodore (C64, VIC-20, C16/Plus4) dans les deux sens :

- **PRG → WAV/TAP** : un programme `.prg` ou `.t64` devient un fichier audio
  à jouer dans l'interface cassette d'un Commodore, ou directement sur la
  sortie son de l'ordinateur ;
- **WAV/TAP → PRG** : un enregistrement de cassette (fichier ou entrée son)
  redevient des fichiers `.prg`/`.t64`, avec une cinquantaine de formats
  turbo reconnus (Turbo Tape, Novaload, Freeload…).

Ce dépôt en fournit deux versions récentes :

| | Contenu |
|---|---|
| **Windows 10/11 64 bits** | l'interface Windows d'origine de WAV-PRG, compilée en 64 bits avec la lecture/écriture des WAV, la carte son (PortAudio) et les 50 loaders ; plus `prg2wav.exe` et `wav2prg.exe` en ligne de commande |
| **macOS 13+** | une petite application SwiftUI autour de `prg2wav` (PRG → WAV, lecture directe sur la sortie son) |

## Windows : installation

Télécharger `WAV-PRG-win64.zip` dans les
[Releases](https://github.com/labbej27/wav-prg/releases), décompresser le
dossier entier et lancer `wavprg.exe`. Les DLL et le dossier `loaders` doivent
rester à côté. Le programme n'est pas signé : si SmartScreen l'arrête,
« Informations complémentaires » puis « Exécuter quand même ».

## Mac : installation

Télécharger `WAV-PRG-macOS-arm64.zip` (Mac Apple Silicon, macOS 13 ou plus
récent) dans les [Releases](https://github.com/labbej27/wav-prg/releases) et
glisser `WAV-PRG.app` dans Applications. L'application n'est pas notariée :
au premier lancement, clic droit puis « Ouvrir » ; si macOS la dit
endommagée : `xattr -dr com.apple.quarantine /Applications/WAV-PRG.app`.
Testée sur un vrai Commodore 64, en WAV joué depuis le Mac.

## Windows : compilation

Depuis Linux (testé sous Debian 13), avec MinGW-w64, cmake, curl et zip :

```sh
git clone --recurse-submodules https://github.com/labbej27/wav-prg.git
cd wav-prg
make windows     # → ~/.cache/wav-prg/WAV-PRG-win64.zip
make test        # aller-retour PRG → WAV → PRG (normal et turbo) sous Linux
```

`windows/build.sh` copie les sources des sous-modules hors du dépôt, puis
construit :

- `tapencoder.dll`, `tapdecoder.dll` (libtap) ;
- `audiotap.dll` (libaudiotap), dans sa variante `LoadLibrary` : la variante
  « delay-load » dépend de la gestion d'exceptions 32 bits de MinGW et ne
  compile pas en 64 bits ;
- `libaudiofile-1.dll` à partir de `wavshim/wavshim.c` (voir plus bas) ;
- `libportaudio-2.dll` : PortAudio 19.7.0, téléchargé et vérifié (SHA-256),
  avec WASAPI, WDM-KS, DirectSound et MME ;
- `wavprg.exe`, `prg2wav.exe`, `wav2prg.exe` et les loaders de WAV-PRG.

Deux ajouts sont liés à `wavprg.exe` sans modifier le code d'origine :
`windows/init_controles.c` (enregistre les contrôles communs que l'interface
utilise sans les initialiser) et `windows/wavprg.manifest` (contrôles
Windows modernes, affichage net en haute résolution).

## wavshim

Audiotap lit et écrit les fichiers audio avec Audio File Library, qu'il
charge à la demande. `wavshim/wavshim.c` en est un remplaçant réduit aux
fichiers WAV PCM (les 19 fonctions dont Audiotap a besoin) : 8 bits non
signé ou 16/24/32 bits signé, mono ou multicanal. Il sert de
`libaudiofile-1.dll` sous Windows et de `libaudiofile.1.dylib` sous macOS.

## macOS

`mac/WavPrgApp.swift` est l'interface. L'application (`WAV-PRG.app`) range
dans `Contents/Resources/bin` le programme `prg2wav` et les bibliothèques
`libaudiotap.dylib`, `libtapencoder.so`, `libtapdecoder.so` et
`libaudiofile.1.dylib` (construite à partir de `wavshim/wavshim.c`).

## Licences

- WAV-PRG et les ajouts de ce dépôt (`mac/`, `windows/`) : GPL 2 ou
  ultérieure, voir `LICENSE`.
- `wavshim/` : LGPL 2.1 ou ultérieure, comme libaudiotap, voir
  `wavshim/COPYING.LGPL`.
- Les sous-modules (`wav-prg`, `audiotap`, `libaudiotap`, `libtap`,
  `audiofile`) gardent leurs licences ; PortAudio a la sienne (fournie dans
  le zip).

## English

This repository packages Fabrizio Gennari's
[WAV-PRG](https://github.com/fabzzap/wav-prg) Commodore tape converter for
today's systems: a **64-bit Windows 10/11 build** of the original Windows GUI
(with sound card support through PortAudio and all 50 turbo loaders, plus the
`prg2wav`/`wav2prg` command-line tools), and a small **macOS SwiftUI app**
around `prg2wav` (Apple Silicon, tested on a real C64). Download
`WAV-PRG-win64.zip` or `WAV-PRG-macOS-arm64.zip` from the Releases page; on
Windows, unzip the whole folder and run `wavprg.exe`. To build it from Linux:
`git clone --recurse-submodules …`, then `make windows`; `make test` runs a
PRG → WAV → PRG round trip. All conversion work is Fabrizio Gennari's;
`wavshim` is a minimal WAV-only stand-in for Audio File Library.

(c) 2026 LABBEJ27
