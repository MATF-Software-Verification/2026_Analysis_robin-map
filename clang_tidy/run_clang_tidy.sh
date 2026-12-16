#!/usr/bin/env bash
#
# This script:
#   1. prepares the tests of robin-map for clang-tidy (compilation database)
#   2. runs clang-tidy on every test source file
#   3. extracts the findings that are located in the library headers
#
# robin-map is header-only, and clang-tidy needs to know how a file is compiled.
# That information exists only for .cpp files, so clang-tidy is run on the test
# sources. The tests include the library and instantiate its templates, and
# the findings in the library headers (include/tsl/) are taken from the output.
#
# All results are stored in clang_tidy/results/.
#
# Usage (from any directory):
#   ./clang_tidy/run_clang_tidy.sh
#

# The script stops on an error (-e), on the use of an undefined variable (-u),
# and on an error in any part of a pipeline (pipefail).
# This way, errors are not skipped silently.
set -euo pipefail

# Go to the root of the repository. $0 is the path of this script, dirname takes
# the directory in which the script is located (clang_tidy).
# After this, all paths below are relative to the repository root.
cd "$(dirname "$0")/.."

# The compiler used to prepare the compilation database. Change the name if
# you have a different version of clang (for example clang++ or clang++-17).
CXX_COMPILER=clang++-18

# Directory where CMake writes its files (temporary, not stored in git).
BUILD_DIR=build/clang_tidy

# The configuration of clang-tidy: which checks are enabled.
CONFIG_FILE=clang_tidy/.clang-tidy

# Directory where the results are stored (stored in git).
RESULTS_DIR=clang_tidy/results

# The files of the results:
#   FULL     the complete output of clang-tidy for all test files
#   LIBRARY  only the findings located in the library headers, without duplicates
#   BY_CHECK how many findings each check reported (in the library headers)
FULL=$RESULTS_DIR/clang_tidy_full.txt
LIBRARY=$RESULTS_DIR/clang_tidy_library.txt
BY_CHECK=$RESULTS_DIR/clang_tidy_library_by_check.txt

# --- Preparation --------------------------------------------------------------

# Delete the old files: the temporary build directory and the old results.
rm -rf "$BUILD_DIR" "$RESULTS_DIR"

# Create an empty directory for the new results.
mkdir -p "$RESULTS_DIR"

# --- 1. Compilation database --------------------------------------------------

# Configure the tests with CMake. The tests are not built, because clang-tidy
# only needs the file compile_commands.json, which lists the exact compiler
# command for every test file.
#   -S robin-map/tests                  where the source code of the tests is
#   -B "$BUILD_DIR"                     where CMake writes its files
#   -DCMAKE_CXX_COMPILER=...            the compiler to use
#   -DCMAKE_EXPORT_COMPILE_COMMANDS=ON  write compile_commands.json
# "> /dev/null" hides the normal messages of CMake. Errors are printed to a
# different channel (stderr), so they are still shown.
cmake -S robin-map/tests -B "$BUILD_DIR" \
  -DCMAKE_CXX_COMPILER="$CXX_COMPILER" \
  -DCMAKE_EXPORT_COMPILE_COMMANDS=ON > /dev/null

# --- 2. Run clang-tidy --------------------------------------------------------

echo "Running clang-tidy on the tests (this can take a while) ..."

# Go through all test source files (robin-map/tests/*.cpp) one by one.
for src in robin-map/tests/*.cpp; do
  # Write the name of the file into the full output, so it is clear which
  # findings belong to which test file.
  echo "=== $src" >> "$FULL"

  # Run clang-tidy on the file:
  #   -p "$BUILD_DIR"           where to find compile_commands.json
  #   --config-file=...         which checks to run
  #   --quiet                   do not print the count of suppressed warnings
  #   >> "$FULL" 2>&1           append the output (and the errors) to the file
  # "|| true" is there because clang-tidy returns an error code when it finds
  # a compilation error in a file. That should not stop the whole script.
  clang-tidy -p "$BUILD_DIR" --config-file="$CONFIG_FILE" --quiet "$src" \
    >> "$FULL" 2>&1 || true
done

# --- 3. Extract the findings in the library headers ---------------------------

# The full output also has findings from the test files themselves, which are
# not findings of the library. This pipeline keeps only the findings located in
# the library headers:
#   sed         removes the absolute path of the repository from the beginning of
#               the file names, so that they are relative (the same on any computer)
#   grep -E     keeps only the lines that report a warning or an error in a file
#               in include/tsl/
#   sort -u     sorts the lines and removes duplicates (the same header is
#               included by several test files, so the same finding repeats)
# "|| true" is there because grep returns an error code when it finds nothing.
sed "s#$PWD/##g" "$FULL" \
  | grep -E '/include/tsl/[^ ]*:[0-9]+:[0-9]+: (warning|error):' \
  | sort -u > "$LIBRARY" || true

# Count how many findings each check reported:
#   grep -oE  prints only the name of the check, which is at the end of the line
#             in square brackets, for example [modernize-use-auto]
#   sort      puts the same names next to each other
#   uniq -c   counts the same names
#   sort -rn  orders the list from the most frequent check
# Some checks are aliases of each other, so a finding can be listed under
# several names, for example [check-a,check-b].
grep -oE '\[[^]]+\]$' "$LIBRARY" | sort | uniq -c | sort -rn > "$BY_CHECK" || true

# Print the number of findings (one line per finding in the file).
echo "Findings in the library headers: $(wc -l < "$LIBRARY") (details in $RESULTS_DIR)"