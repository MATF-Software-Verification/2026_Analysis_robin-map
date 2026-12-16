#!/usr/bin/env bash
#
# This script:
#   1. runs Cppcheck on the headers of the robin-map library
#   2. runs Cppcheck on the headers together with the tests
#   3. creates an HTML report of each analysis and opens them in the browser
#
# The tests are analyzed too, because robin-map is a template library:
# Cppcheck examines template code in depth only when it is used (instantiated),
# and the tests are the code that uses it.
#
# All results are stored in cppcheck/results/.
#
# Usage (from any directory):
#   ./cppcheck/run_cppcheck.sh
#

# The script stops on an error (-e), on the use of an undefined variable (-u),
# and on an error in any part of a pipeline (pipefail).
# This way, errors are not skipped silently.
set -euo pipefail

# Go to the root of the repository. $0 is the path of this script, dirname takes
# the directory in which the script is located (cppcheck).
# After this, all paths below are relative to the repository root.
cd "$(dirname "$0")/.."

# Directory where the results are stored (stored in git).
RESULTS_DIR=cppcheck/results

# Directory for temporary files (not stored in git).
BUILD_DIR=build/cppcheck

# The C++ standard used by the analysis.
CPP_STD=c++17

# The headers of the library. Cppcheck has to receive them one by one, because
# when it is given a directory, it analyzes only source files (.cpp) and skips
# headers (.h), and robin-map consists only of headers.
HEADERS=(robin-map/include/tsl/*.h)

# The directory with the tests (source files, .cpp).
TESTS_DIR=robin-map/tests

# The options that are the same in every Cppcheck run:
#   --enable=all      enable all checks (error, warning, style, performance,
#                     portability, information); by default only errors are on
#   --inconclusive    also report findings that Cppcheck is not sure about
#   --std=...         the C++ standard of the code
#   --language=c++    treat the files as C++ (the extension .h could mean C)
#   -I ...            where to look for the headers of the project
#   --suppress=...    do not report that Cppcheck did not receive the headers of
#                     the standard library (that is not a problem in the code)
#   --quiet           do not print the progress of the analysis
COMMON_ARGS=(
  --enable=all
  --inconclusive
  --std="$CPP_STD"
  --language=c++
  -I robin-map/include
  --suppress=missingIncludeSystem
  --quiet
)

# The format of one finding in the text report:
# file:line:column: severity: message [id of the check]
TEMPLATE='{file}:{line}:{column}: {severity}: {message} [{id}]'

# --- Preparation --------------------------------------------------------------

# Delete the old results and the temporary files.
rm -rf "$RESULTS_DIR" "$BUILD_DIR"

# Create empty directories for the new results and the temporary files.
mkdir -p "$RESULTS_DIR" "$BUILD_DIR"

# --- 1. Analysis of the headers -----------------------------------------------

# Tell the user that the analysis has started, because it can take a while
# (especially the analysis together with the tests).
echo "Running Cppcheck (this can take a while) ..."

# Cppcheck prints its findings to the error channel (stderr), so the file is
# written with 2> instead of >.
cppcheck "${COMMON_ARGS[@]}" --template="$TEMPLATE" "${HEADERS[@]}" \
  2> "$RESULTS_DIR/cppcheck_headers.txt"

# --- 2. Analysis of the headers together with the tests -----------------------

cppcheck "${COMMON_ARGS[@]}" --template="$TEMPLATE" "${HEADERS[@]}" "$TESTS_DIR" \
  2> "$RESULTS_DIR/cppcheck_with_tests.txt"

# --- 3. HTML reports ----------------------------------------------------------

# An HTML report is made from an XML file, so each analysis is repeated with the
# XML output. The XML files are only an intermediate step, so they are stored in
# the temporary directory and not in the results.
#   --xml --xml-version=2  write the findings as XML
#
# The report is then created from the XML file with cppcheck-htmlreport:
#   --file         the XML file with the findings
#   --report-dir   the directory the report is written to
#   --source-dir   where the source files are, so that the report can show the code
#   --title        title at the top of the report

# Report 1: the headers only.
cppcheck "${COMMON_ARGS[@]}" --xml --xml-version=2 "${HEADERS[@]}" \
  2> "$BUILD_DIR/cppcheck_headers.xml"

cppcheck-htmlreport \
  --file="$BUILD_DIR/cppcheck_headers.xml" \
  --report-dir="$RESULTS_DIR/html_headers" \
  --source-dir=. \
  --title="robin-map: Cppcheck report (headers)" \
  > /dev/null

# Report 2: the headers together with the tests.
cppcheck "${COMMON_ARGS[@]}" --xml --xml-version=2 "${HEADERS[@]}" "$TESTS_DIR" \
  2> "$BUILD_DIR/cppcheck_with_tests.xml"

cppcheck-htmlreport \
  --file="$BUILD_DIR/cppcheck_with_tests.xml" \
  --report-dir="$RESULTS_DIR/html_with_tests" \
  --source-dir=. \
  --title="robin-map: Cppcheck report (headers and tests)" \
  > /dev/null

# Print the number of findings in each analysis (one line per finding in the file).
echo "Findings in the headers: $(wc -l < "$RESULTS_DIR/cppcheck_headers.txt")"
echo "Findings in the headers and tests: $(wc -l < "$RESULTS_DIR/cppcheck_with_tests.txt")"

# --- 4. Open the reports ------------------------------------------------------

# Open both reports in the default browser (xdg-open is the Linux command for
# opening files). The & at the end runs the command in the background, and
# > /dev/null 2>&1 hides its messages.
xdg-open "$RESULTS_DIR/html_headers/index.html" > /dev/null 2>&1 &
xdg-open "$RESULTS_DIR/html_with_tests/index.html" > /dev/null 2>&1 &