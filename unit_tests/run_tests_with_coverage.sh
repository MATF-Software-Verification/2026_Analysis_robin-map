#!/usr/bin/env bash
#
# This script:
#   1. builds the robin-map tests so that they measure code coverage
#   2. runs the tests
#   3. creates an HTML coverage report and opens it in the browser
#
# All results are stored in unit_tests/results/.
#
# Usage (from any directory):
#   ./unit_tests/run_tests_with_coverage.sh
#

# The script stops on an error (-e), on the use of an undefined variable (-u),
# and on an error in any part of a pipeline (pipefail).
# This way, errors are not skipped silently.
set -euo pipefail

# Go to the root of the repository. $0 is the path of this script, dirname takes
# the directory in which the script is located (unit_tests).
# After this, all paths below are relative to the repository root.
cd "$(dirname "$0")/.."

# Directory where the tests are built (temporary files, not stored in git).
BUILD_DIR=build/coverage

# Directory where the results are stored (stored in git).
RESULTS_DIR=unit_tests/results

# Path of the test program that is created by the build
# (the name comes from robin-map/tests/CMakeLists.txt).
TEST_BINARY=$BUILD_DIR/tsl_robin_map_tests

# Path of the custom test program compiled from our tests in unit_tests/tests/.
CUSTOM_TEST_BINARY=$BUILD_DIR/custom_robin_map_tests

# The kind of error that lcov and genhtml should ignore. For template functions,
# gcov reports a different end line in different places of the same function.
# lcov 2.x treats this as an error ("mismatch") and would stop, although it does
# not affect the correctness of the coverage numbers.
# "mismatch" is written twice on purpose: with one mention the error is only
# turned into a warning that is printed for every function, and with two
# mentions the warning is not printed at all.
IGNORE=mismatch,mismatch

# --- Preparation --------------------------------------------------------------

# Delete the old files: the temporary build directory and the old results.
# The build must start from scratch, because an old CMake cache could keep the
# settings of an earlier build (for example with a different compiler), and then
# no coverage data would be created.
rm -rf "$BUILD_DIR" "$RESULTS_DIR"

# Create an empty directory for the new results.
mkdir -p "$RESULTS_DIR"

# --- 1. Build the tests with coverage measurement -----------------------------

# Configure the build with CMake:
#   -S robin-map/tests        where the source code of the tests is (it contains CMakeLists.txt)
#   -B "$BUILD_DIR"           where the built files will be placed
#   -DCMAKE_BUILD_TYPE=Debug  build for debugging (the code is not optimized)
#   -DCMAKE_CXX_COMPILER=g++  use the g++ compiler
#   -DCMAKE_CXX_FLAGS=...     extra options for the compiler:
#       --coverage  the compiler adds counters to the program: for every line of
#                   code it remembers how many times the line was executed
#       -O0         no optimization, so that every line of code really exists in
#                   the program and the counts are exact
cmake -S robin-map/tests -B "$BUILD_DIR" \
  -DCMAKE_BUILD_TYPE=Debug \
  -DCMAKE_CXX_COMPILER=g++ \
  -DCMAKE_CXX_FLAGS="--coverage -O0"

# Build the tests. -j"$(nproc)" uses all processor cores to make it faster
# (nproc prints the number of cores).
cmake --build "$BUILD_DIR" -j"$(nproc)"

# Compile our own tests from unit_tests/tests/ into a second test program. The
# options are the same as for the tests of the project, so that the coverage of
# both programs can be added together:
#   -std=c++17            the C++ standard (as in the tests of the project)
#   -g -O0                debug information and no optimization, so that the
#                         counts are exact
#   --coverage            the compiler adds the counters for the coverage
#   -DTSL_DEBUG -UNDEBUG  turn on the internal assertions of the library
#                         (tsl_rh_assert), as the tests of the project do
#   -Irobin-map/include   where the headers of the library are
#   -lboost_unit_test_framework
#                         link the Boost.Test library (this program has its own
#                         main function, which Boost.Test generates)
#   -o ...                the name of the program that is created
# The counters (.gcda) are written next to this program, in the build directory,
# so lcov collects them together with the counters of the tests of the project.
g++ -std=c++17 -g -O0 --coverage -DTSL_DEBUG -UNDEBUG \
  -Irobin-map/include \
  unit_tests/tests/*.cpp \
  -lboost_unit_test_framework \
  -o "$CUSTOM_TEST_BINARY"

# --- 2. Run the tests ---------------------------------------------------------

# Run the test program. When it finishes, it writes files with the counters
# (.gcda) next to the built files.
#   --report_level=short  short output (how many tests passed)
#   2>&1                  errors are printed to the same place as normal output
#   | tee file            the output is shown on the screen and also saved to a file
# Note: because of pipefail, the script stops here if a test fails,
# and no coverage report is created.
{
  "$TEST_BINARY" --report_level=short
  "$CUSTOM_TEST_BINARY" --report_level=short
} 2>&1 | tee "$RESULTS_DIR/test_output.txt"

# --- 3. Create the coverage report --------------------------------------------

# Collect all counters from the build directory into one file (.info).
# This file is only an intermediate step, so it is stored in the build directory
# (which is not kept in git), and not in the results.
#   --capture        collect the coverage data
#   --directory      where to look for the counters (.gcda files)
#   --ignore-errors  which errors to ignore: the same as above, plus "gcov" (gcov
#                    also complains about some code blocks in system headers).
#                    It is written twice so that the warning is not printed.
#                    It is added only here, because genhtml does not know "gcov".
#   --output-file    which file to write the result to
#   --quiet          less output on the screen
lcov --capture --directory "$BUILD_DIR" \
  --ignore-errors "$IGNORE,gcov,gcov" \
  --output-file "$BUILD_DIR/coverage_all.info" --quiet

# The collected data also contains the code of the tests, Boost, and the standard
# library. We are interested only in the headers of the robin-map library, that
# is, files whose path contains include/tsl/, so everything else is removed
# (--extract keeps only what matches the pattern). The result is also an
# intermediate file, so it is stored in the build directory as well.
lcov --extract "$BUILD_DIR/coverage_all.info" '*/include/tsl/*' \
  --ignore-errors "$IGNORE" \
  --output-file "$BUILD_DIR/coverage.info" --quiet

# Create the HTML report with genhtml. At its end genhtml also prints a short
# summary (percentage of covered lines and functions). The summary is shown on
# the screen and saved to a file: 2>&1 joins normal output and messages, and tee
# shows and saves them.
#   first argument      the file with the coverage data
#   --output-directory  the directory the report is written to
#   --title             title at the top of the report
#   --legend            adds an explanation of the colors to the pages
#   --demangle-cpp      shows the names of C++ functions in a readable form
#   --ignore-errors     same as above
#   --quiet             less output
genhtml "$BUILD_DIR/coverage.info" \
  --output-directory "$RESULTS_DIR/html" \
  --title "robin-map: code coverage" \
  --legend \
  --demangle-cpp \
  --ignore-errors "$IGNORE" \
  --quiet 2>&1 | tee "$RESULTS_DIR/coverage_summary.txt"

# --- 4. Open the report -------------------------------------------------------

# Open the report in the default browser (xdg-open is the Linux command for
# opening files). The & at the end runs the command in the background, and
# > /dev/null 2>&1 hides its messages.
xdg-open "$RESULTS_DIR/html/index.html" > /dev/null 2>&1 &