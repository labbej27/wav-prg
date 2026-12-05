# WAV-PRG pour Mac

Petite application macOS (13 Ventura ou plus récent) qui convertit des
programmes Commodore `.prg` en fichiers `.wav` (ou `.tap`), à jouer dans
l'interface cassette d'un Commodore 64 ou d'un VIC-20, et qui peut lire le
WAV directement sur la sortie audio du Mac.

C'est une interface graphique SwiftUI autour de `prg2wav`, l'outil de
[WAV-PRG](https://github.com/fabzzap/wav-prg) de Fabrizio Gennari. Tout le
travail de conversion est le sien.

Machines proposées : Commodore 64 PAL et NTSC, VIC-20 PAL et NTSC.

## Contenu du dépôt

| Dossier | Rôle |
|---|---|
| `app/WavPrgApp.swift` | l'interface : liste de fichiers, conversion, lecture |
| `wavshim/wavshim.c` | remplace `libaudiofile.1.dylib` : le sous-ensemble WAV PCM de l'API d'Audio File Library dont Audiotap a besoin (19 fonctions), car la bibliothèque complète n'est pas dans Homebrew |
| `wav-prg`, `audiotap`, `libaudiotap`, `libtap`, `audiofile` | sous-modules : les projets d'origine de Fabrizio Gennari, sans modification |

Récupérer les sous-modules :

```sh
git clone --recurse-submodules https://github.com/labbej27/wav-prg-mac.git
```

## Assemblage

L'application (`WAV-PRG.app`) range dans `Contents/Resources/bin` le
programme `prg2wav` et les bibliothèques `libaudiotap.dylib`,
`libtapencoder.so`, `libtapdecoder.so` et `libaudiofile.1.dylib` (construite à
partir de `wavshim/wavshim.c`). L'interface lance `prg2wav` depuis ce dossier.

## Licences

- Interface (`app/`) : GPL 2 ou ultérieure, comme WAV-PRG ; voir `LICENSE`.
- `wavshim/` : LGPL 2.1 ou ultérieure, comme libaudiotap ; voir
  `wavshim/COPYING.LGPL`.
- Les sous-modules gardent leurs propres licences.

(c) 2026 LABBEJ27
