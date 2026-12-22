#!/usr/bin/env bash
#
# This script:
#   1. creates the starting inputs (the seed corpus) for the fuzzer
#   2. builds the fuzzer with libFuzzer and the sanitizers
#   3. runs the fuzzer for a limited time and prints what it found
#
# The fuzzer gives random (and mutated) bytes to the deserialization of
# tsl::robin_map, and the sanitizers report memory errors and undefined behavior.
#
# All results are stored in fuzzing/results/.
#
# Usage (from any directory):
#   ./fuzzing/run_fuzzing.sh
#

# The script stops on an error (-e), on the use of an undefined variable (-u),
# and on an error in any part of a pipeline (pipefail).
# This way, errors are not skipped silently.
set -euo pipefail

# Go to the root of the repository. $0 is the path of this script, dirname takes
# the directory in which the script is located (fuzzing).
# After this, all paths below are relative to the repository root.
cd "$(dirname "$0")/.."

# The compiler. libFuzzer is a part of Clang. Change the name if you have a
# different version of clang (for example clang++).
CXX_COMPILER=clang++-18

# Directory where the programs and the corpus are built (temporary, not stored in git).
BUILD_DIR=build/fuzzing

# Directory where the results are stored (stored in git).
RESULTS_DIR=fuzzing/results

# How long the fuzzer runs, in seconds.
FUZZ_SECONDS=60

# --- Preparation --------------------------------------------------------------

# Delete the old files and create empty directories for the new ones.
# The directory "corpus" holds the inputs of the fuzzer.
rm -rf "$BUILD_DIR" "$RESULTS_DIR"
mkdir -p "$BUILD_DIR/corpus" "$RESULTS_DIR"

# --- 1. The starting inputs ---------------------------------------------------

# Build the generator of the starting inputs and run it. It writes several valid
# serialized maps into the directory "corpus".
#   -I robin-map/include   where the headers of the library are
"$CXX_COMPILER" -std=c++17 -O1 -I robin-map/include \
  fuzzing/corpus_generator.cpp -o "$BUILD_DIR/corpus_generator"
"$BUILD_DIR/corpus_generator" "$BUILD_DIR/corpus"

# --- 2. Build the fuzzer ------------------------------------------------------

# Build the fuzzer:
#   -std=c++17      the C++ standard
#   -g -O1          debug information (so that the reports show the lines of the
#                   code) and a light optimization
#   -fsanitize=...  the tools that are built into the program:
#       fuzzer              libFuzzer, which generates the inputs and calls the harness
#       address             AddressSanitizer: out-of-bounds access, use after free
#       undefined           UndefinedBehaviorSanitizer: undefined behavior such as
#                           integer overflow and invalid shifts
#       float-cast-overflow converting a floating-point value that does not fit
#                           into an integer (for example NaN), which is not
#                           a part of "undefined" in Clang
#   -fno-sanitize-recover=all   stop the program at the first problem, so that
#                               the fuzzer saves the input that caused it
#   -I robin-map/include   where the headers of the library are
"$CXX_COMPILER" -std=c++17 -g -O1 \
  -fsanitize=fuzzer,address,undefined,float-cast-overflow \
  -fno-sanitize-recover=all \
  -I robin-map/include \
  fuzzing/fuzz_deserialize.cpp -o "$BUILD_DIR/fuzz_deserialize"

# --- 3. Run the fuzzer --------------------------------------------------------

echo "Running the fuzzer for $FUZZ_SECONDS seconds ..."

# Run the fuzzer. Its output is written to a log file.
#   ASAN_OPTIONS=allocator_may_return_null=1
#                       when a very big allocation is requested, the allocation
#                       fails with an exception instead of stopping the program
#   first argument     the directory with the inputs (the fuzzer also saves the new
#                       interesting inputs there)
#   -max_total_time    how long to run, in seconds
#   -max_len           the maximal length of an input, in bytes
#   -rss_limit_mb      stop if the program uses more than this memory (in MB)
#   -artifact_prefix   where to save the input that caused a problem (the name of
#                       the file starts with crash-, leak-, timeout-, or oom-)
# The fuzzer returns an error code when it finds a problem. That is a result and
# not a failure of the script, so the code is saved into STATUS and not used to
# stop the script.
STATUS=0
ASAN_OPTIONS=allocator_may_return_null=1 \
  "$BUILD_DIR/fuzz_deserialize" "$BUILD_DIR/corpus" \
  -max_total_time="$FUZZ_SECONDS" -max_len=4096 -rss_limit_mb=2048 \
  -artifact_prefix="$RESULTS_DIR/" \
  > "$RESULTS_DIR/fuzzing_log.txt" 2>&1 || STATUS=$?

# --- Summary ------------------------------------------------------------------

# Count the files that the fuzzer saved for the problems it found.
FOUND=$(find "$RESULTS_DIR" -maxdepth 1 -type f \
  \( -name 'crash-*' -o -name 'leak-*' -o -name 'timeout-*' -o -name 'oom-*' \) | wc -l)

echo "Fuzzer exit status: $STATUS (0 means that no problem was found)"
echo "Inputs that caused a problem: $FOUND (saved in $RESULTS_DIR)"

# If a problem was found, print the first line of the report of the sanitizer.
if [ "$FOUND" -gt 0 ]; then
  grep -m 1 -E 'ERROR: |runtime error' "$RESULTS_DIR/fuzzing_log.txt" || true
fi