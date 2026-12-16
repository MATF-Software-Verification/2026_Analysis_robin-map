#!/usr/bin/env bash
#
# This script:
#   1. builds a small benchmark program that fills a hash map
#   2. runs the program under Valgrind Massif, once for tsl::robin_map and once
#      for std::unordered_map
#   3. creates readable reports and prints the peak heap usage of both maps
#
# Massif measures how much heap memory a program uses over time.
#
# All results are stored in valgrind/massif/results/.
#
# Usage (from any directory):
#   ./valgrind/massif/run_massif.sh
#

# The script stops on an error (-e), on the use of an undefined variable (-u),
# and on an error in any part of a pipeline (pipefail).
# This way, errors are not skipped silently.
set -euo pipefail

# Go to the root of the repository. $0 is the path of this script, dirname takes
# the directory in which the script is located (valgrind/massif), and "../.."
# goes two levels up. After this, all paths below are relative to the repository root.
cd "$(dirname "$0")/../.."

# Directory where the benchmark program is built (temporary, not stored in git).
BUILD_DIR=build/massif

# Directory where the results are stored (stored in git).
RESULTS_DIR=valgrind/massif/results

# The number of elements that the benchmark inserts into the map.
N=1000000

# The maps that are measured. These are the names that the benchmark program
# understands.
MAPS=(robin_map unordered_map)

# --- Preparation --------------------------------------------------------------

# Delete the old files and create empty directories for the new ones.
rm -rf "$BUILD_DIR" "$RESULTS_DIR"
mkdir -p "$BUILD_DIR" "$RESULTS_DIR"

# --- 1. Build the benchmark ---------------------------------------------------

# Build the benchmark program with g++:
#   -std=c++17         the C++ standard
#   -O2                optimization, as in a real program (without TSL_DEBUG the
#                      internal assertions of the library are off)
#   -g                 debug information, so that Massif can show the places in
#                      the code where memory is allocated
#   -I robin-map/include   where the headers of the library are
g++ -std=c++17 -O2 -g -I robin-map/include \
  valgrind/massif/massif_benchmark.cpp -o "$BUILD_DIR/massif_benchmark"

# --- 2. Run Massif ------------------------------------------------------------

echo "Running Massif (this can take a while) ..."

for MAP in "${MAPS[@]}"; do
  # Run the benchmark under Valgrind with the tool Massif:
  #   --tool=massif          measure the usage of heap memory
  #   --quiet                do not print the messages of Valgrind
  #   --time-unit=B          the time axis is the number of allocated bytes
  #                          (instead of executed instructions), which gives a
  #                          result that is the same on every run
  #   --massif-out-file=...  the file that Massif writes the measurements to
  # The output of the benchmark itself is not needed here (> /dev/null).
  valgrind --tool=massif --quiet --time-unit=B \
    --massif-out-file="$RESULTS_DIR/massif.out.$MAP" \
    "$BUILD_DIR/massif_benchmark" "$MAP" "$N" > /dev/null

  # ms_print turns the file of Massif into a readable text report with a graph
  # of the memory usage over time and a list of the places that allocate memory.
  ms_print "$RESULTS_DIR/massif.out.$MAP" > "$RESULTS_DIR/massif_$MAP.txt"
done

# --- 3. Peak heap usage -------------------------------------------------------

# The file of Massif consists of snapshots of the memory. Every snapshot has the
# lines mem_heap_B (the memory that the program requested) and mem_heap_extra_B
# (the extra memory that the allocator uses for its bookkeeping). The peak is
# the biggest sum of these two numbers in any snapshot. The awk program remembers
# the value of mem_heap_B, adds mem_heap_extra_B when it reads it, and keeps the
# maximum. At the end it prints the peak in MiB (1 MiB = 1048576 bytes).
peak_mib() {
  awk -F= '/^mem_heap_B=/ {heap=$2}
           /^mem_heap_extra_B=/ {total=heap+$2; if (total>max) max=total}
           END {printf "%.1f", max/1048576}' "$1"
}

PEAK_ROBIN=$(peak_mib "$RESULTS_DIR/massif.out.robin_map")
PEAK_STD=$(peak_mib "$RESULTS_DIR/massif.out.unordered_map")

# Write the summary to a file and print it. tee shows the text on the screen and
# writes it to the file at the same time.
{
  echo "Elements inserted: $N"
  echo "Peak heap usage of tsl::robin_map:      $PEAK_ROBIN MiB"
  echo "Peak heap usage of std::unordered_map:  $PEAK_STD MiB"
} | tee "$RESULTS_DIR/peak_memory.txt"