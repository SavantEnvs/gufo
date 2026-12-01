#!/usr/bin/env bash
#
# mayhem/test.sh — RUN this repo's OWN functional test suite (already built by mayhem/build.sh).
# exit 0 = pass. EDIT per repo. PATCH-grade oracle: after an agent patches the source, the grader
# rebuilds (build.sh) then runs this. DELETE this file if the repo has no meaningful tests.
#
# IMPORTANT:
#  * Must assert BEHAVIOR/OUTPUT, not just exit status. The oracle has to check asserted values /
#    golden-output diffs / known-answer results — so a PATCH that "fixes" a bug by making the program
#    exit(0) (or any no-op) FAILS here. Running inputs and checking only "exit 0 / didn't crash" is
#    NOT a functional test (it's trivially reward-hackable) — use the project's real assertion suite.
#  * Do NOT build here — mayhem/build.sh already compiled the test suite (with the project's normal
#    flags). This script only RUNS the pre-built tests and reports counts. If the test runner is
#    missing, that's a build.sh bug — fail loudly rather than silently rebuilding.
#  * REQUIRED OUTPUT — a CTRF (https://ctrf.io) summary so Mayhem/the PATCH grader reads the counts:
#      - writes a CTRF JSON report to ${CTRF_REPORT:-$SRC/ctrf-report.json}, and
#      - prints a one-line `CTRF {...}` marker to stdout (same JSON, compact).
#    Only `results.summary` (with tests/passed/failed/pending/skipped/other) is required.
#    Use the emit_ctrf helper below; it computes tests = passed+failed+skipped and sets the exit
#    code (0 iff failed==0). Map your framework's output to passed/failed/skipped.
set -uo pipefail
[ -n "${SOURCE_DATE_EPOCH:-}" ] || unset SOURCE_DATE_EPOCH
: "${MAYHEM_JOBS:=$(nproc)}"   # build parallelism; env-overridable, falls back to nproc (use -j"$MAYHEM_JOBS")
cd "$SRC"

# emit_ctrf <tool> <passed> <failed> [skipped] [pending] [other]
# Writes a CTRF report (file + stdout `CTRF {...}` marker) and returns non-zero iff failed>0.
emit_ctrf() {
  local tool="$1" passed="$2" failed="$3" skipped="${4:-0}" pending="${5:-0}" other="${6:-0}"
  local tests=$(( passed + failed + skipped + pending + other ))
  cat > "${CTRF_REPORT:-$SRC/ctrf-report.json}" <<JSON
{
  "results": {
    "tool": { "name": "$tool" },
    "summary": {
      "tests": $tests,
      "passed": $passed,
      "failed": $failed,
      "pending": $pending,
      "skipped": $skipped,
      "other": $other
    }
  }
}
JSON
  printf 'CTRF {"results":{"tool":{"name":"%s"},"summary":{"tests":%d,"passed":%d,"failed":%d,"pending":%d,"skipped":%d,"other":%d}}}\n' \
    "$tool" "$tests" "$passed" "$failed" "$pending" "$skipped" "$other"
  [ "$failed" -eq 0 ]
}

# Runs upstream's CPU unit tests for the harnessed components (tests/core/*_test.cpp, built by
# build.sh with normal flags into mayhem/out/tests). Each is a known-answer test that exits non-zero
# on a mismatch; a test passes only if it exits 0 AND prints its own success line, so a neutered
# binary that exits 0 silently fails.
T="$SRC/mayhem/out/tests"
declare -A EXPECT=(
  [json_parse_test]='json_parse_test: expected results match'
  [json_write_test]='written alike by Rust and C++'
  [json_test]='Shared JSON checks passed.'
  [json_schema_test]='json_schema_test: expected results match'
  [json_constraint_test]='JSON constraints: language, schema, Unicode and sampler checks passed'
  [safetensors_header_test]='newly rejected'
  [gguf_reader_test]='All GgufReader tests passed successfully!'
  [jpeg_decode_test]='JPEG expected results match'
  [audio_decode_test]='audio decoding passes'
  [png_test]=''
)
passed=0 failed=0
for t in json_parse_test json_write_test json_test json_schema_test json_constraint_test \
         safetensors_header_test gguf_reader_test png_test jpeg_decode_test audio_decode_test; do
  if [ ! -x "$T/$t" ]; then echo "FAIL $t: not built (run mayhem/build.sh)"; failed=$((failed + 1)); continue; fi
  log="$(cd "$SRC" && "$T/$t" 2>&1)"; rc=$?
  want="${EXPECT[$t]}"
  if [ "$rc" -eq 0 ] && { [ -z "$want" ] || grep -qF -- "$want" <<<"$log"; }; then
    echo "PASS $t"; passed=$((passed + 1))
  else
    echo "FAIL $t (rc=$rc)"; tail -n 20 <<<"$log"; failed=$((failed + 1))
  fi
done
emit_ctrf "gufo-unit-tests" "$passed" "$failed" 0
