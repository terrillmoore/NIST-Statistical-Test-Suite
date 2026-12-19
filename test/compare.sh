#!/bin/bash
#
# Module: compare.sh
#
# Function:
#	Check that sts-fast/assess-fast -nist writes the same files as
#	sts/assess.
#
# Copyright and license info:
#	See accompanying LICENSE.md file.
#
# Description:
#	See the --help output.
#

PNAME=$(basename "$0")

function _help {
cat <<HELP
Usage: $PNAME [--full]

Runs sts/assess and sts-fast/assess-fast -nist on the same input and
answers, case by case, and compares the files each writes under
sts/experiments/<generator>/. Both programs must already be built.
Prints PASS or FAIL for each case, and exits with status 1 if any case
fails.

Without --full, it runs the short cases: the NIST sample files, a test
subset with changed parameters, and generator 1. It also compares the
pi run's finalAnalysisReport.txt with test/expected/pi-finalAnalysisReport.txt,
which detects changes in the C library that would move both programs
alike, and runs one case that only assess-fast can handle (n < 1032).

--full adds the long cases: generated inputs (from test/make-inputs.py),
odd stream lengths, and generators 2 to 7. Generators 8 and 9 are left
out: the NIST build reads uninitialized memory there, so its output
differs from run to run.

ASSESS_FAST names the assess-fast to test instead of
sts-fast/assess-fast (for example, a sanitizer build).

The script deletes the files under sts/experiments/*/ as it goes.
HELP
}

FULL=0
case "${1-}" in
	"")		;;
	--full)		FULL=1 ;;
	--help)		_help; exit 0 ;;
	*)		_help >&2; exit 2 ;;
esac

ROOT=$(cd "$(dirname "$0")/.." && pwd)
STS=$ROOT/sts
FAST=${ASSESS_FAST:-$ROOT/sts-fast/assess-fast}
EXPECTED=$ROOT/test/expected
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

[[ -x $STS/assess ]] || { echo "$PNAME: $STS/assess not built" >&2; exit 2; }
[[ -x $FAST ]] || { echo "$PNAME: $FAST not built" >&2; exit 2; }

GENERATOR_DIRS=(AlgorithmTesting LCG QCG1 QCG2 CCG XOR MODEXP BBS MS G-SHA1)
FAILURES=0

cd "$STS" || exit 2

function _clear {
	# -mindepth 2: experiments/create-dir-script is tracked by git
	find experiments -mindepth 2 -type f -delete
}

function _fail {
	echo "FAIL $1: $2"
	FAILURES=$((FAILURES + 1))
}

# _compare NAME GENERATOR N ANSWERS
#	ANSWERS is passed to printf %b, so \n separates answers.
function _compare {
	local name=$1 dir=${GENERATOR_DIRS[$2]} n=$3 answers=$4 status

	_clear
	# assess returns 1 after a good run
	printf '%b' "$answers" | ./assess "$n" >"$WORK/nist.log" 2>&1
	if [[ ! -f experiments/$dir/finalAnalysisReport.txt ]]; then
		_fail "$name" "sts/assess wrote no final report"
		return
	fi
	rm -rf "$WORK/nist"
	cp -R "experiments/$dir" "$WORK/nist"

	_clear
	printf '%b' "$answers" | "$FAST" -nist "$n" >"$WORK/fast.log" 2>&1
	status=$?
	if [[ $status -ne 0 ]]; then
		_fail "$name" "assess-fast exited with status $status"
		tail -5 "$WORK/fast.log"
		return
	fi
	if ! diff -r "$WORK/nist" "experiments/$dir" >"$WORK/diff"; then
		_fail "$name" "output differs"
		head -20 "$WORK/diff"
		return
	fi
	echo "PASS $name"
}

# Answers for a data file: path, 1 = all tests, 0 = default parameters,
# streams, format (0 ASCII, 1 binary)
function _file {
	echo "0\n$1\n1\n0\n$2\n$3\n"
}

_compare pi 0 100000 "$(_file data/data.pi 10 0)"
if diff "$EXPECTED/pi-finalAnalysisReport.txt" "$WORK/nist/finalAnalysisReport.txt" >"$WORK/diff"; then
	echo "PASS pi-expected"
else
	_fail pi-expected "sts/assess report differs from test/expected/pi-finalAnalysisReport.txt"
	head -20 "$WORK/diff"
fi
_compare e 0 100000 "$(_file data/data.e 10 0)"
_compare sqrt2 0 100000 "$(_file data/data.sqrt2 10 0)"
# tests 2, 8, 9, 11, 14, 15 (the six with parameters), and 1, 3, 13;
# then every parameter changed
_compare subset-parameters 0 100000 \
	"0\ndata/data.sqrt3\n0\n1 1 1 0 0 0 0 1 1 0 1 0 1 1 1\n1\n64\n2\n10\n3\n10\n4\n8\n5\n12\n6\n1000\n0\n10\n0\n"
_compare generator-1 1 100000 "1\n1\n0\n10\n"

# n < 1032 crashes sts/assess in computeMetrics(); assess-fast must finish
_clear
printf '%b' "$(_file data/data.pi 10 0)" | "$FAST" 1000 >"$WORK/fast.log" 2>&1
status=$?
if [[ $status -eq 0 ]] && grep -q -- '----.*OverlappingTemplate' experiments/AlgorithmTesting/finalAnalysisReport.txt; then
	echo "PASS short-streams"
else
	_fail short-streams "assess-fast status $status, or no nan row for OverlappingTemplate"
fi

if [[ $FULL -eq 1 ]]; then
	INPUTS=$WORK/inputs
	python3 "$ROOT/test/make-inputs.py" "$INPUTS" || exit 2

	_compare bad-rng 0 1048576 "$(_file data/data.bad_rng 12 1)"
	_compare random 0 1000000 \
		"0\n$INPUTS/random.bin\n1\n1\n256\n2\n10\n3\n10\n4\n8\n5\n12\n6\n1000\n0\n10\n1\n"
	_compare biased 0 1000000 "$(_file "$INPUTS/biased.bin" 10 1)"
	_compare lfsr16-crlf 0 100000 "$(_file "$INPUTS/lfsr16.txt" 10 0)"
	_compare n-99991 0 99991 "$(_file data/data.e 10 0)"
	_compare n-65537 0 65537 \
		"0\ndata/data.sqrt2\n1\n1\n100\n2\n9\n3\n10\n4\n7\n5\n5\n6\n513\n0\n15\n0\n"
	for g in 2 3 4 5 6 7; do
		_compare "generator-$g" "$g" 100000 "$g\n1\n0\n10\n"
	done
fi

_clear
if [[ $FAILURES -ne 0 ]]; then
	echo "$PNAME: $FAILURES case(s) failed"
	exit 1
fi
echo "$PNAME: all cases passed"
