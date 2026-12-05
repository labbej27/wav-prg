# WAV-PRG pour Windows 10/11 64 bits (et pour Mac, voir mac/).
#   make windows   → ~/.cache/wav-prg/WAV-PRG-win64.zip (MinGW-w64, cmake, zip)
#   make test      → aller-retour PRG → WAV → PRG sous Linux
#   make clean
BUILD ?= $(HOME)/.cache/wav-prg
export BUILD

.PHONY: windows test clean
windows:
	windows/build.sh

test:
	tests/aller-retour.sh tests/demo.prg

clean:
	rm -rf $(BUILD)/win64/src $(BUILD)/win64/WAV-PRG $(BUILD)/linux $(BUILD)/WAV-PRG-win64.zip
