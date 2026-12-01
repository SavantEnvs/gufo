#!/usr/bin/env bash
# gufo: build the Rust components (src/core/rust -> libgufo_rust.a, SanitizerCoverage on, so libFuzzer
# sees the Rust parsers), the C++ wrappers under ASan+UBSan, and one libFuzzer + standalone binary per
# harness in mayhem/harnesses/. Upstream's CMake build needs XRT/NPU and ROCm pieces even on CPU, so the
# C++ sources the harnesses need are compiled directly with upstream's include layout.
set -euo pipefail

: "${SRC:=/mayhem}"
: "${SANITIZER_FLAGS=-fsanitize=address,undefined -fno-sanitize-recover=all -fno-omit-frame-pointer -g}"
: "${DEBUG_FLAGS:=-g -gdwarf-3}"
: "${CC:=clang}" ; : "${CXX:=clang++}" ; : "${LIB_FUZZING_ENGINE:=-fsanitize=fuzzer}"
: "${MAYHEM_JOBS:=$(nproc)}"
: "${COVERAGE_FLAGS=}"
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
cd "$SRC"

OUT="$SRC/mayhem/out"           # gitignored (mayhem/.gitignore)
OBJ="$OUT/obj"
mkdir -p "$OBJ"

# 1) Rust staticlib, twice: with SanitizerCoverage for the fuzzers, plain for the test suite.
#    --target keeps RUSTFLAGS (sancov) off build scripts and proc macros. CARGO_TARGET_DIR is the
#    repo's gitignored /target.
RUST_TARGET=x86_64-unknown-linux-gnu
SANCOV_RUSTFLAGS="-C passes=sancov-module -C llvm-args=-sanitizer-coverage-level=3 \
-C llvm-args=-sanitizer-coverage-inline-8bit-counters -C llvm-args=-sanitizer-coverage-pc-table \
-C llvm-args=-sanitizer-coverage-trace-compares"
RUST_DEBUG="-C debuginfo=2 -C dwarf-version=3 -C force-frame-pointers=yes"
(
  cd src/core/rust
  CARGO_TARGET_DIR="$SRC/target/fuzz" RUSTFLAGS="$SANCOV_RUSTFLAGS $RUST_DEBUG" \
    cargo build -j "$MAYHEM_JOBS" --profile checked --locked --target "$RUST_TARGET"
  CARGO_TARGET_DIR="$SRC/target/plain" \
    cargo build -j "$MAYHEM_JOBS" --profile checked --locked --target "$RUST_TARGET"
)
RUST_FUZZ_LIB="$SRC/target/fuzz/$RUST_TARGET/checked/libgufo_rust.a"
RUST_PLAIN_LIB="$SRC/target/plain/$RUST_TARGET/checked/libgufo_rust.a"
SYS_LIBS=($(pkg-config --libs libwebp opus icu-uc icu-i18n libcurl) -lgcc_s -lutil -lrt -lpthread -lm -ldl)

# 2) The C++ sources the harnesses and tests reach (gufo_json, gufo_safetensors and the CPU part of
#    gufo_core, CMakeLists.txt), as one static library per flavor.
INCS=(-I"$SRC" -I"$SRC/include")
for d in src/core/*/include; do INCS+=(-I"$SRC/$d"); done
PKG_CFLAGS=($(pkg-config --cflags libwebp opus icu-uc icu-i18n))
COMMON=(-std=c++20 -include "$SRC/src/core/hip/libstdcxx_noinline.hpp" "${INCS[@]}" "${PKG_CFLAGS[@]}")
CXXFLAGS_FUZZ=(-O1 $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link -UNDEBUG "${COMMON[@]}")
CXXFLAGS_TEST=(-O2 -g $COVERAGE_FLAGS -UNDEBUG "${COMMON[@]}")

LIB_SOURCES=(
  src/core/json.cpp src/core/safetensors.cpp src/core/base64.cpp src/core/image.cpp src/core/png.cpp
  src/core/crypto/sha256.cpp src/core/gguf_reader.cpp src/core/gguf_identity.cpp
  src/core/json_constraint.cpp src/core/json_schema_lexeme.cpp src/core/json_schema_regex.cpp
  src/core/audio.cpp src/core/quant/ggml_dequant.cpp src/core/sampling.cpp src/core/sampling_logit_row.cpp
  src/core/platform/env.cpp src/core/platform/mapped_file.cpp src/core/platform/os_info.cpp
  src/core/platform/fs_posix.cpp src/core/platform/pages_posix.cpp
  src/cli/serve/chat_request.cpp
)

# build_lib <out.a> <flags...>: compile LIB_SOURCES in parallel and archive them.
build_lib() {
  local lib="$1"; shift
  local dir="${lib%.a}.obj" objs=() running=0 s o extra
  mkdir -p "$dir"
  for s in "${LIB_SOURCES[@]}"; do
    o="$dir/$(echo "$s" | tr / _).o"; objs+=("$o")
    # upstream sweeps sampling_logit_row.cpp's error bounds without FMA contraction (CMakeLists.txt)
    extra=(); [ "$s" = src/core/sampling_logit_row.cpp ] && extra=(-ffp-contract=off)
    "$CXX" "$@" "${extra[@]}" -c "$s" -o "$o" &
    running=$((running + 1))
    if [ "$running" -ge "$MAYHEM_JOBS" ]; then wait -n; running=$((running - 1)); fi
  done
  while [ "$running" -gt 0 ]; do wait -n; running=$((running - 1)); done
  rm -f "$lib"; ar rcs "$lib" "${objs[@]}"
}
build_lib "$OUT/libgufo_fuzz.a" "${CXXFLAGS_FUZZ[@]}"
build_lib "$OUT/libgufo_test.a" "${CXXFLAGS_TEST[@]}"

# 3) Harnesses: libFuzzer binary + standalone reproducer each, LeakSanitizer off (mayhem/lsan_off.cc).
"$CXX" $SANITIZER_FLAGS $DEBUG_FLAGS -c mayhem/lsan_off.cc -o "$OUT/lsan_off.o"
"$CC" $SANITIZER_FLAGS $DEBUG_FLAGS -c "$STANDALONE_FUZZ_MAIN" -o "$OUT/standalone_main.o"
HARNESSES=()
for h in mayhem/harnesses/fuzz_*.c mayhem/harnesses/fuzz_*.cpp; do
  name="$(basename "${h%.*}")"; HARNESSES+=("$name")
  case "$h" in
    *.c) "$CC" -O1 $SANITIZER_FLAGS $DEBUG_FLAGS -fsanitize=fuzzer-no-link "${INCS[@]}" -c "$h" -o "$OUT/$name.o" ;;
    *) "$CXX" "${CXXFLAGS_FUZZ[@]}" -c "$h" -o "$OUT/$name.o" ;;
  esac
  link=("$OUT/$name.o" "$OUT/lsan_off.o" "$OUT/libgufo_fuzz.a" "$RUST_FUZZ_LIB" "${SYS_LIBS[@]}")
  "$CXX" $SANITIZER_FLAGS $DEBUG_FLAGS $LIB_FUZZING_ENGINE "${link[@]}" -o "$SRC/$name"
  # The standalone driver carries no SanitizerCoverage runtime; -fsanitize=fuzzer-no-link at link
  # time is not enough, so it links libFuzzer's no-main runtime for the __sancov_* callbacks.
  "$CXX" $SANITIZER_FLAGS $DEBUG_FLAGS "$OUT/standalone_main.o" "${link[@]}" \
    -fsanitize=fuzzer-no-link -o "$SRC/$name-standalone"
done

# 4) Upstream's CPU unit tests for these components (tests/core/*_test.cpp), normal flags, plain
#    Rust library; mayhem/test.sh runs them.
TESTS=(json_parse_test json_write_test json_test json_schema_test json_constraint_test
  safetensors_header_test gguf_reader_test png_test jpeg_decode_test audio_decode_test)
mkdir -p "$OUT/tests"
for t in "${TESTS[@]}"; do
  defs=()
  case "$t" in
    json_constraint_test) defs=(-DGUFO_LLAMA_TOOL_GRAMMAR_GOLDENS="\"$SRC/tests/fixtures/llama_cpp_tool_grammar.json\""
                                -DGUFO_JSON_CONSTRAINT_GRAMMARS="\"$SRC/tests/fixtures/json_constraint_grammars.json\"") ;;
    jpeg_decode_test) defs=(-DGUFO_JPEG_FIXTURES="\"$SRC/tests/fixtures/jpeg\"") ;;
    audio_decode_test) defs=(-DGUFO_AUDIO_DECODE_FIXTURES="\"$SRC/tests/fixtures/audio\"") ;;
  esac
  "$CXX" "${CXXFLAGS_TEST[@]}" "${defs[@]}" "tests/core/$t.cpp" "$OUT/libgufo_test.a" "$RUST_PLAIN_LIB" \
    "${SYS_LIBS[@]}" $COVERAGE_FLAGS -o "$OUT/tests/$t" &
done
wait
for t in "${TESTS[@]}"; do [ -x "$OUT/tests/$t" ] || { echo "missing test $t" >&2; exit 1; }; done
echo "built: ${HARNESSES[*]}"
