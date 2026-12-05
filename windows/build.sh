#!/bin/sh
# Construit WAV-PRG pour Windows 10/11 64 bits avec MinGW-w64, depuis Linux.
#
#   windows/build.sh            → $BUILD/win64/WAV-PRG/ et $BUILD/WAV-PRG-win64.zip
#
# Les sous-modules ne sont jamais modifiés : leurs sources sont copiées dans
# $BUILD/win64/src avant la compilation.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
BUILD=${BUILD:-$HOME/.cache/wav-prg}
VERSION=${VERSION:-1.0}
X=${CROSS:-x86_64-w64-mingw32-}
W=$BUILD/win64
SRC=$W/src
DIST=$W/WAV-PRG

PA_VER=19.7.0
PA_SHA=5af29ba58bbdbb7bbcefaaecc77ec8fc413f0db6f4c4e286c40c3e1b83174fa0

rm -rf "$SRC" "$DIST"
mkdir -p "$SRC" "$DIST/loaders" "$DIST/licences" "$W/outils"
for d in libtap libaudiotap wav-prg wavshim; do
    cp -r "$ROOT/$d" "$SRC/"
done
find "$SRC" -name .git -prune -exec rm -rf {} + \
    -o \( -name '*.o' -o -name '*.dll' -o -name '*.so' -o -name '*.a' -o -name '*.exe' \) -exec rm -f {} +

# dlltool lance « as » : il lui faut l'assembleur de MinGW.
printf '#!/bin/sh\nexec %sdlltool -S %sas "$@"\n' "$X" "$X" > "$W/outils/dlltool"
chmod +x "$W/outils/dlltool"
PATH=$W/outils:$PATH

echo "== libtap : tapencoder.dll, tapdecoder.dll"
(cd "$SRC/libtap" && make -s CC="${X}gcc" WINDRES="${X}windres" WITH_VERSION=1 CFLAGS=-O2 \
    tapencoder.dll tapdecoder.dll)

echo "== libaudiotap : audiotap.dll"
# La variante « delayload » de libaudiotap repose sur la gestion d'exceptions
# 32 bits de MinGW (__try1) et ne compile pas en 64 bits : on prend la variante
# LoadLibrary/GetProcAddress, qui charge aussi les DLL facultatives à la demande.
(cd "$SRC/libaudiotap"
 for f in libaudiotap libaudiotap_external_symbols windows_wait_event; do
     "${X}gcc" -O2 -DWIN32 -isystem ext -Wno-attributes -c $f.c -o $f.o
 done
 "${X}windres" -o libaudiotap-resource.o libaudiotap-resource.rc
 "${X}gcc" -shared -static-libgcc -Wl,--out-implib=libaudiotap.a -o audiotap.dll \
     libaudiotap.o libaudiotap_external_symbols.o windows_wait_event.o \
     libaudiotap-resource.o audiotap.def)

echo "== wavshim : libaudiofile-1.dll (lecture et écriture des WAV)"
"${X}gcc" -O2 -Wall -shared -static-libgcc -o "$SRC/wavshim/libaudiofile-1.dll" \
    "$SRC/wavshim/wavshim.c" "$SRC/libaudiotap/ext-weaklink/audiofile.def"

echo "== PortAudio $PA_VER : libportaudio-2.dll (carte son)"
PA_TGZ=$W/portaudio-$PA_VER.tar.gz
if [ ! -f "$PA_TGZ" ]; then
    curl -fsSL -o "$PA_TGZ.part" "https://github.com/PortAudio/portaudio/archive/refs/tags/v$PA_VER.tar.gz"
    mv "$PA_TGZ.part" "$PA_TGZ"
fi
echo "$PA_SHA  $PA_TGZ" | sha256sum -c --quiet
tar xzf "$PA_TGZ" -C "$SRC"
cat > "$W/mingw64.cmake" <<EOF
set(CMAKE_SYSTEM_NAME Windows)
set(CMAKE_C_COMPILER ${X}gcc)
set(CMAKE_CXX_COMPILER ${X}g++)
set(CMAKE_RC_COMPILER ${X}windres)
set(CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
EOF
cmake -S "$SRC/portaudio-$PA_VER" -B "$W/portaudio" -DCMAKE_TOOLCHAIN_FILE="$W/mingw64.cmake" \
    -DCMAKE_BUILD_TYPE=Release -DPA_USE_ASIO=OFF -DPA_USE_DS=ON -DPA_USE_WMME=ON \
    -DPA_USE_WASAPI=ON -DPA_USE_WDMKS=ON -DPA_BUILD_SHARED=ON -DPA_BUILD_STATIC=OFF \
    -DCMAKE_SHARED_LINKER_FLAGS=-static-libgcc >/dev/null
cmake --build "$W/portaudio" -j"$(nproc)" >/dev/null

echo "== WAV-PRG : wavprg.exe, prg2wav.exe, wav2prg.exe et loaders"
"${X}gcc" -O2 -c "$ROOT/windows/init_controles.c" -o "$W/init_controles.o"
(cd "$ROOT/windows" && "${X}windres" manifest.rc -o "$W/manifest.o")
AT="AUDIOTAP_HDR=$SRC/libaudiotap AUDIOTAP_LIB=$SRC/libaudiotap"
# -fcommon : le code date d'avant GCC 10 (variables globales définies deux fois).
(cd "$SRC/wav-prg"
 make -s CC="${X}gcc -fcommon -O2" WINDRES="${X}windres" $AT \
     LDFLAGS="-mwindows $W/init_controles.o $W/manifest.o -lcomctl32" wavprg.exe
 make -s CC="${X}gcc -fcommon -O2" $AT prg2wav.exe wav2prg.exe
 cd loaders && make -s CC="${X}gcc -O2" dlls)

echo "== Assemblage"
cp "$SRC/wav-prg/wavprg.exe" "$SRC/wav-prg/prg2wav.exe" "$SRC/wav-prg/wav2prg.exe" \
   "$SRC/libaudiotap/audiotap.dll" "$SRC/libtap/tapencoder.dll" "$SRC/libtap/tapdecoder.dll" \
   "$SRC/wavshim/libaudiofile-1.dll" "$DIST/"
cp "$W/portaudio/libportaudio.dll" "$DIST/libportaudio-2.dll"
for f in "$SRC"/wav-prg/loaders/*.dll; do
    [ "$(basename "$f")" = dll_entry_point.dll ] || cp "$f" "$DIST/loaders/"
done
"${X}strip" "$DIST"/*.exe "$DIST"/*.dll "$DIST"/loaders/*.dll
sed "s/\$/\r/" "$ROOT/windows/LISEZMOI.txt" > "$DIST/LISEZMOI.txt"
cp "$ROOT/LICENSE" "$DIST/licences/GPL-2.txt"
cp "$ROOT/wavshim/COPYING.LGPL" "$DIST/licences/LGPL-2.1.txt"
cp "$SRC/portaudio-$PA_VER/LICENSE.txt" "$DIST/licences/PortAudio.txt"
# Versions exactes des sources, pour la GPL (offre de code source).
{
    echo "WAV-PRG pour Windows $VERSION - sources : https://github.com/labbej27/wav-prg"
    git -C "$ROOT" rev-parse HEAD 2>/dev/null | sed 's/^/wav-prg (labbej27) /' || true
    for d in wav-prg audiotap libaudiotap libtap; do
        git -C "$ROOT/$d" rev-parse HEAD 2>/dev/null | sed "s|^|$d (github.com/fabzzap/$d) |" || true
    done
    echo "PortAudio $PA_VER (github.com/PortAudio/portaudio)"
} > "$DIST/licences/SOURCES.txt"

rm -f "$BUILD/WAV-PRG-win64.zip"
(cd "$W" && zip -qr9 "$BUILD/WAV-PRG-win64.zip" WAV-PRG)
ls -l "$BUILD/WAV-PRG-win64.zip"
