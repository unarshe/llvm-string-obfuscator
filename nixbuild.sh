#!/usr/bin/env bash
set -euo pipefail

SRC="${1:-example.nim}"
PASS="./build/StringObfuscator/libLLVMStringObfuscator.so"
BUILD="build_nim"
OUT="prog"

rm -rf "$BUILD"
mkdir -p "$BUILD/nimcache"

echo "[1/7] locating Nim runtime"
NIM_LIB=$(nim dump 2>&1 | tail -1)
echo "Using Nim runtime: $NIM_LIB"

test -f "$NIM_LIB/nimbase.h" || { echo "ERROR: nimbase.h not found in $NIM_LIB"; exit 1; }

# sanitizer-off bundle
NOSAN=(
  -fno-sanitize=all
  -fno-sanitize-trap=all
  -fno-sanitize-recover=all
)

echo "[2/7] Nim -> C"
nim c \
  --compileOnly \
  --noLinking \
  --nimcache:"$BUILD/nimcache" \
  -d:release \
  -d:danger \
  --stacktrace:off \
  --lineTrace:off \
  --panics:on \
  "$SRC"

echo "[3/7] compile Nim C files -> LLVM bitcode"
BCFILES=()

for cfile in "$BUILD/nimcache"/*.c; do
  bcfile="$BUILD/$(basename "$cfile").bc"

  zig cc \
    -emit-llvm \
    -c "$cfile" \
    -O0 \
    "${NOSAN[@]}" \
    -fno-ident \
    -fno-stack-protector \
    -fno-asynchronous-unwind-tables \
    -fno-unwind-tables \
    -I "$BUILD/nimcache" \
    -I "$NIM_LIB" \
    -o "$bcfile"

  BCFILES+=("$bcfile")
done

echo "[4/7] linking LLVM modules"
llvm-link "${BCFILES[@]}" -o "$BUILD/combined.bc"

echo "[5/7] run string obfuscation pass"
opt \
  -load-pass-plugin="$PASS" \
  -passes="string-obfuscator-pass" \
  "$BUILD/combined.bc" \
  -o "$BUILD/obf.bc"

echo "[6/7] optimize IR"
opt -O2 "$BUILD/obf.bc" -o "$BUILD/final.bc"

echo "[7/7] link with zig"
zig cc \
  "$BUILD/final.bc" \
  -O2 \
  -static \
  "${NOSAN[@]}" \
  -flto=thin \
  -s \
  -Wl,--gc-sections \
  -Wl,--build-id=none \
  -o "$OUT"

# Safe metadata stripping for dynamic binaries
objcopy \
  --remove-section .comment \
  --remove-section .note \
  --remove-section .note.gnu.property \
  --remove-section .note.gnu.build-id \
  "$OUT" 2>/dev/null || true

strip --strip-all "$OUT" 2>/dev/null || true

echo
echo "done -> $OUT"
