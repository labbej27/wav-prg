#!/bin/sh
# Test d'aller-retour PRG -> WAV -> PRG avec la même chaîne que sous Windows
# (wavshim -> audiotap -> tapencoder/tapdecoder), compilée pour Linux.
#   tests/aller-retour.sh fichier.prg
set -eu
ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD=${BUILD:-$HOME/.cache/wav-prg}
L=$BUILD/linux
PRG=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")

rm -rf "$L"; mkdir -p "$L/lib" "$L/essai"
for d in libtap libaudiotap wav-prg wavshim; do cp -r "$ROOT/$d" "$L/"; done
find "$L" -name .git -prune -exec rm -rf {} + \
    -o \( -name '*.o' -o -name '*.dll' -o -name '*.so' -o -name '*.a' \) -exec rm -f {} +
(cd "$L/libtap" && make -s CFLAGS="-O2 -fPIC" libtapencoder.so libtapdecoder.so)
cp "$L"/libtap/*.so "$L/lib/"
gcc -O2 -fPIC -shared -o "$L/lib/libaudiofile.so.1" "$L/wavshim/wavshim.c"
(cd "$L/libaudiotap" && CFLAGS="-O2 -fPIC -Wno-attributes" make -s LINUX64BIT=1 libaudiotap.so)
cp "$L/libaudiotap/libaudiotap.so" "$L/lib/"
(cd "$L/wav-prg" && make -s CC="gcc -fcommon -O2" AUDIOTAP_HDR="$L/libaudiotap" AUDIOTAP_LIB="$L/lib" \
    cmdline/prg2wav cmdline/wav2prg)
(cd "$L/wav-prg/loaders" && make -s LINUX64BIT=1 sos)

export LD_LIBRARY_PATH=$L/lib
cd "$L/essai"
P=$L/wav-prg/cmdline
echo "== normal (sans turbo)"
"$P/prg2wav" -s -w normal.wav "$PRG" >/dev/null
mkdir normal && (cd normal && "$P/wav2prg" -P "$L/wav-prg/loaders" -p . ../normal.wav >/dev/null 2>&1)
cmp normal/*.prg "$PRG" && echo "   identique"
echo "== turbo (Turbo Tape 64)"
"$P/prg2wav" -w turbo.wav "$PRG" >/dev/null
mkdir turbo && (cd turbo && "$P/wav2prg" -P "$L/wav-prg/loaders" -s "Turbo Tape 64" -p . ../turbo.wav >/dev/null 2>&1)
cmp turbo/*.prg "$PRG" && echo "   identique"
echo "Aller-retour réussi."
