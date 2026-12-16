#!/usr/bin/env bash
#
# This script:
#   1. prepares Lizard (a tool that measures the complexity of code)
#   2. runs Lizard on the headers of the robin-map library
#   3. creates reports (text, CSV, and HTML) and opens the HTML report
#
# All results are stored in lizard/results/.
#
# Usage (from any directory):
#   ./lizard/run_lizard.sh
#

# The script stops on an error (-e), on the use of an undefined variable (-u),
# and on an error in any part of a pipeline (pipefail).
# This way, errors are not skipped silently.
set -euo pipefail

# Go to the root of the repository. $0 is the path of this script, dirname takes
# the directory in which the script is located (lizard).
# After this, all paths below are relative to the repository root.
cd "$(dirname "$0")/.."

# The code that is analyzed: the headers of the library.
TARGET_DIR=robin-map/include

# Directory where the results are stored (stored in git).
RESULTS_DIR=lizard/results

# Directory of the Python virtual environment (not stored in git). Lizard is a
# Python program. Ubuntu does not allow installing Python packages system-wide,
# so Lizard is installed in its own environment in the repository.
VENV_DIR=.venv

# The Lizard program inside the virtual environment.
LIZARD=$VENV_DIR/bin/lizard

# A function is reported as a warning if it exceeds ANY of these limits:
#   CCN     cyclomatic complexity (the number of independent paths through a function)
#   LENGTH  the length of a function in lines
#   ARGS    the number of parameters of a function
CCN=10
LENGTH=100
ARGS=5

# --- Preparation --------------------------------------------------------------

# If Lizard is not installed yet, create the virtual environment and install the
# version that is listed in lizard/requirements.txt. This happens only the
# first time, because later the program is already there.
#   -x checks that the file exists and can be executed
#   --quiet   less output of pip (the Python installer)
if [ ! -x "$LIZARD" ]; then
  python3 -m venv "$VENV_DIR"
  "$VENV_DIR/bin/python" -m pip install --quiet -r lizard/requirements.txt
fi

# Delete the old results and create an empty directory for the new ones.
rm -rf "$RESULTS_DIR"
mkdir -p "$RESULTS_DIR"

# --- Analysis -----------------------------------------------------------------

# The options that are the same in every Lizard run:
#   -l cpp   analyze C++ code
#   -C       the limit for the cyclomatic complexity
#   -L       the limit for the length of a function
#   -a       the limit for the number of parameters
COMMON_ARGS=(-l cpp -C "$CCN" -L "$LENGTH" -a "$ARGS")

# Lizard returns an error code when it finds a function above a limit. That is
# expected here, and it should not stop the script, so every Lizard command
# below ends with "|| true".

# 1) The full text report: every function with its numbers, the totals per
#    file, and the list of warnings at the end.
"$LIZARD" "$TARGET_DIR" "${COMMON_ARGS[@]}" > "$RESULTS_DIR/lizard_full.txt" || true

# 2) Only the functions that are above a limit (-w = warnings only).
"$LIZARD" "$TARGET_DIR" "${COMMON_ARGS[@]}" -w > "$RESULTS_DIR/lizard_warnings.txt" || true

# 3) All functions as a CSV file, which is convenient for sorting in a table.
"$LIZARD" "$TARGET_DIR" "${COMMON_ARGS[@]}" --csv > "$RESULTS_DIR/lizard_functions.csv" || true

# 4) The HTML report (-H), written to a file (-o). It needs the Python package
#    jinja2, which has to be listed in lizard/requirements.txt.
"$LIZARD" "$TARGET_DIR" "${COMMON_ARGS[@]}" -H -o "$RESULTS_DIR/lizard_report.html" || true

# Print the number of functions that are above a limit.
echo "Lizard warnings: $(grep -c 'warning:' "$RESULTS_DIR/lizard_warnings.txt" || true)"

# --- Open the report ----------------------------------------------------------

# Open the report in the default browser (xdg-open is the Linux command for
# opening files). The & at the end runs the command in the background, and
# > /dev/null 2>&1 hides its messages.
xdg-open "$RESULTS_DIR/lizard_report.html" > /dev/null 2>&1 &