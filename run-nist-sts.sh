#!/bin/bash
#
# (c) 2026, Roberto A. Foglietta <roberto.foglietta@gmail.com>, GPLv2
#
# Run the terrillmoore/NIST-Statistical-Test-Suite against raw binary data.
#
# The STS program is interactive and opens its bitstream by filename, so stdin
# is first spooled to a temporary regular file when INPUT is '-'.
#
# USAGE
#
# git clone https://github.com/robang74/NIST-Statistical-Test-Suite.git
# cd NIST-Statistical-Test-Suite
# sh setup.sh
# make -C sts
#
# sh run-nist-sts.sh --sts-dir $src/sts --streams 100 --bits 1000000 data.bin
# sh run-nist-sts.sh --sts-dir $src/sts --tests 7,10 --streams 100 --bits 1000000 data.bin
#
# nist-sts-YYYYmmdd-HHMMSS/
# ├── run-info.txt
# ├── input.txt
# ├── console.log
# └── AlgorithmTesting/
#     ├── finalAnalysisReport.txt
#     ├── freq.txt
#     ├── Frequency/
#     ├── BlockFrequency/
#     ├── CumulativeSums/
#     └── ...
#
################################################################################

set -Eeuo pipefail

prog=${0##*/}

usage() {
    cat >&2 <<USAGE
Usage:
  $prog --sts-dir DIR [OPTIONS] INPUT

DIR must be the repository's sts/ directory (containing ./assess and
./experiments). INPUT is a raw binary file, or '-' to capture stdin.

Options:
  --sts-dir DIR     NIST STS directory (required)
  --streams N       Number of bitstreams (default: 100)
  --bits N          Bits per bitstream (default: 1000000)
  --tests LIST      Tests to run (default: all)
                    LIST is a comma-separated list of test numbers, 1..15.
  --output DIR      Output directory (default: ./nist-sts-YYYYmmdd-HHMMSS)
  --sha256 HASH     Use this hash for identify the file, otherwise it computes it
  -h, --help        Display this help

Test numbers:
   1  Frequency
   2  Block Frequency
   3  Cumulative Sums
   4  Runs
   5  Longest Run of Ones
   6  Rank
   7  Discrete Fourier Transform
   8  Nonperiodic Template Matchings
   9  Overlapping Template Matchings
  10  Universal Statistical
  11  Approximate Entropy
  12  Random Excursions
  13  Random Excursions Variant
  14  Serial
  15  Linear Complexity

Examples:
  $prog --sts-dir ~/src/NIST-Statistical-Test-Suite/sts data.bin

  $prog --sts-dir ~/src/NIST-Statistical-Test-Suite/sts \\
        --streams 128 --bits 1048576 --tests 7,10 data.bin

  ./generator | $prog --sts-dir ~/src/NIST-Statistical-Test-Suite/sts -

The binary reader in this STS version consumes input in 32-bit chunks.
Therefore BITS must be a positive multiple of 32.

For regular files, the script checks that at least STREAMS * BITS bits
are available before starting assess. This check is skipped for stdin.
USAGE
  exit $1
}

sts_dir=./sts
   # 1000000
bits=$((1024*1024))
  # 100
streams=0
tests_arg=all
out_dir=logs/$(date +%s)
input_sha=none
input_arg=

args_exit() {
echo "$prog: $@" >&2; exit 2;
}

while (($#)); do
    case "$1" in
        --sts-dir)
            (($# >= 2)) || args_exit "--sts-dir requires a directory"
            sts_dir=$2; shift 2
            ;;
        --streams)
            (($# >= 2)) || args_exit "--streams requires a number"
            streams=$2; shift 2
            ;;
        --bits)
            (($# >= 2)) || args_exit "--bits requires a number"
            bits=$2; shift 2
            ;;
        --tests)
            (($# >= 2)) || args_exit "--tests requires a list"
            tests_arg=$2; shift 2
            ;;
        --output)
            (($# >= 2)) || args_exit "--output requires a directory"
            out_dir=$2; shift 2
            ;;
        --sha256)
            (($# >= 2)) || args_exit "--sha256 requires a directory"
            input_sha=$2; shift 2
            ;;
        -h|--help)
            usage
            ;;
        --)
            shift
            (($# == 1)) || usage 2
            input_arg=$1
            shift
            break
            ;;
        -*)
            if [[ "$1" == "-" ]]; then
                [[ -z "$input_arg" ]] || args_exit "only one input is allowed"
                input_arg=-
                shift
            else
                args_exit "unknown option: $1 (use --help)"
            fi
            ;;
        *)
            [[ -z "$input_arg" ]] || args_exit "only one input is allowed"
            input_arg=$1
            shift
            ;;
    esac
done

[[ -n "$sts_dir" ]] || args_exit "--sts-dir is required (use --help)"
[[ -n "$input_arg" ]] || args_exit "INPUT is required"

if [ "$streams" == "0" ]; then
  printf "\nSetting streams by file size for $bits bits: "
  streams=$(du -b $input_arg | cut -f1)
  streams=$(( (8 * streams) / bits ))
  printf "%d\n\n" $streams
fi

is_uint() {
    [[ "$1" =~ ^[0-9]+$ ]]
}

is_uint "$streams" &&
    (( 10#$streams > 0 && 10#$streams <= 2147483647 )) ||\
      args_exit "--streams must be in the range 1..2147483647"

is_uint "$bits" &&
    (( 10#$bits > 0 && 10#$bits <= 2147483647 )) ||\
        args_exit "--bits must be in the range 1..2147483647"

streams=$((10#$streams))
bits=$((10#$bits))

(( bits % 32 == 0 )) ||\
    args_exit "--bits must be a multiple of 32 for this STS binary reader"

sizemb=$(( ((streams*bits)+7)/8 ))
sizemb=$(( ((sizemb)+ 512)/1024 ))
sizemb=$(( ((sizemb)+ 512)/1024 ))
printf "Command 'assess' starts on file and logs into:\n$input_arg\n$out_dir\n"
printf "Arguments are stream=%s and bitseq=%s\n" $streams $bits
printf "Total data size required: %ld MB\n\n" $sizemb

# Translate --tests into the 15-character selection vector expected by assess.
# Test numbers correspond to the menu displayed by the original NIST STS.

test_names=(
    ""
    "Frequency"
    "Block Frequency"
    "Cumulative Sums"
    "Runs"
    "Longest Run of Ones"
    "Rank"
    "Discrete Fourier Transform"
    "Nonperiodic Template Matchings"
    "Overlapping Template Matchings"
    "Universal Statistical"
    "Approximate Entropy"
    "Random Excursions"
    "Random Excursions Variant"
    "Serial"
    "Linear Complexity"
)

parameterized_tests=(2 8 9 11 14 15)
test_mask=
tests_description=
declare -a selected_tests=()

if [[ "$tests_arg" == all ]]; then
    test_choice=1
    tests_description="all 15 test families"
else
    test_choice=0

    IFS=',' read -r -a requested_tests <<< "$tests_arg"

    ((${#requested_tests[@]} > 0)) ||\
        args_exit "empty --tests list"

    for test_id in "${requested_tests[@]}"; do
        [[ "$test_id" =~ ^[0-9]{1,2}$ ]] ||\
            args_exit "invalid test number: $test_id"

        test_id=$((10#$test_id))

        (( test_id >= 1 && test_id <= 15 )) ||\
            args_exit "test number must be in the range 1..15: $test_id"

        selected_tests[$test_id]=1
    done

    for ((i = 1; i <= 15; i++)); do
        if [[ "${selected_tests[$i]:-0}" == 1 ]]; then
            test_mask+=1
            if [[ -n "$tests_description" ]]; then
                tests_description+=", "
            fi
            tests_description+="$i (${test_names[$i]})"
        else
            test_mask+=0
        fi
    done

    [[ "$test_mask" == *1* ]] ||\
        args_exit "no tests selected"
fi

need_parameter_prompt=0
if (( test_choice == 1 )); then
    need_parameter_prompt=1
else
    for id in "${parameterized_tests[@]}"; do
        if (( ${selected_tests[$id]:-0} )); then
            need_parameter_prompt=1
            break
        fi
    done
fi

command -v realpath >/dev/null 2>&1 ||\
    args_exit "realpath is required (coreutils)"

if [[ -z "$input_sha" ]]; then
    command -v sha256sum >/dev/null 2>&1 ||\
        args_exit "sha256sum is required (coreutils)"
fi

sts_dir=$(realpath -- "$sts_dir")

[[ -x "$sts_dir/assess" ]] ||\
    args_exit "executable not found: $sts_dir/assess (run setup.sh and make first)"

[[ -d "$sts_dir/experiments/AlgorithmTesting" ]] ||\
    args_exit "missing experiments/AlgorithmTesting; run the repository's ../setup.sh first"

stdin_tmp=
link_path="$sts_dir/.nist-sts-input-$$"

cleanup() {
    rm -f -- "$link_path"
    [[ -z "$stdin_tmp" ]] || rm -f -- "$stdin_tmp"
}

trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

# Resolve the input. assess requires a filename, so stdin is spooled.
if [[ "$input_arg" == "-" ]]; then
    stdin_tmp=$(mktemp "${TMPDIR:-/tmp}/nist-sts-stdin.XXXXXX")
    cat > "$stdin_tmp"
    input_path=$stdin_tmp
else
    input_path=$(realpath -- "$input_arg")

    [[ -f "$input_path" && -r "$input_path" ]] ||\
        args_exit "input is not a readable regular file: $input_arg"
fi

input_bytes=$(du -b "$input_path" | cut -f1)
required_bits=$(awk -v s="$streams" -v b="$bits" 'BEGIN { printf "%.0f", s * b }')
required_bytes=$(awk -v rb="$required_bits" 'BEGIN { printf "%.0f", int((rb + 7) / 8) }')

# Check regular files before starting assess. Stdin is deliberately exempt.
if [[ "$input_arg" != "-" ]]; then
    if awk -v have="$input_bytes" -v need="$required_bytes" 'BEGIN { exit !(have < need) }'; then
        printf '%s: input too short: have %s bytes, need at least %s bytes (%s streams x %s bits)\n' \
            "$prog" "$input_bytes" "$required_bytes" "$streams" "$bits" >&2
        exit 1
    fi
fi

if [[ -e "$link_path" || -L "$link_path" ]]; then
    args_exit "temporary input path already exists: $link_path"
fi

ln -s -- "$input_path" "$link_path"
link_name=${link_path##*/}

if [[ -z "$out_dir" ]]; then
    out_dir="$PWD/nist-sts-$(date +%Y%m%d-%H%M%S)"
fi

mkdir -p -- "$(dirname -- "$out_dir")"

if [[ -e "$out_dir" ]]; then
    args_exit "output directory already exists: $out_dir"
fi

mkdir -- "$out_dir"
out_dir=$(realpath -- "$out_dir")

[[ -n "$input_sha" ]] ||\
    input_sha=$(sha256sum -- "$input_path" | awk '{print $1}')

cat > "$out_dir/run-info.txt" <<INFO
NIST Statistical Test Suite run
Date: $(date --iso-8601=seconds)
STS directory: $sts_dir
Input: $input_arg
Input bytes: $input_bytes
Input SHA-256: $input_sha
Input mode: raw binary (MSB-first bit order as read by this STS implementation)
Bitstreams: $streams
Bits per bitstream: $bits
Total bits consumed: $required_bits
Total bytes required: $required_bytes
Input size pre-check: $([[ "$input_arg" == "-" ]] && echo "skipped (stdin)" || echo "passed")
Tests: $tests_description
Parameter prompt sent: $( (( need_parameter_prompt )) && echo "yes (0)" || echo "no (skipped by fixParameters)")
Parameters: STS defaults
INFO

# Interactive answers to assess:
#
# 0             use prescribed input file
# link_name     relative path, deliberately short (assess.c uses scanf %s
#               into a 200-byte buffer)
# test_choice   1 = all tests; 0 = individual selection follows
# test_mask     15 digits, one per test, when test_choice is 0
# 0             accept default test parameters
# streams       number of bitstreams
# 1             binary input mode

{
    printf '0\n%s\n' "$link_name"

    if (( test_choice == 1 )); then
        printf '1\n'
    else
        printf '0\n%s\n' "$test_mask"
    fi

    if (( need_parameter_prompt )); then
        printf '0\n'
    fi

    printf '%s\n1\n' "$streams"
} > "$out_dir/input.txt"

set +e
(cd "$sts_dir" && ./assess "$bits") < "$out_dir/input.txt" > "$out_dir/console.log" 2>&1
sts_status=$?
set -e

# Preserve the complete set of result files before the next run overwrites them.
if [[ -d "$sts_dir/experiments/AlgorithmTesting" ]]; then
    cp -a -- "$sts_dir/experiments/AlgorithmTesting" "$out_dir/"
fi

if (( sts_status != 0 )); then
    args_exit "assess exited with status $sts_status; see $out_dir/console.log"
fi

if ! grep -q 'Statistical Testing Complete' "$out_dir/console.log"; then
    args_exit "STS did not report completion; inspect $out_dir/console.log"
fi

if [[ ! -s "$out_dir/AlgorithmTesting/finalAnalysisReport.txt" ]]; then
    args_exit "missing or empty finalAnalysisReport.txt; inspect $out_dir/console.log"
fi

report="$out_dir/AlgorithmTesting/finalAnalysisReport.txt"
printf 'NIST STS run completed.\nResults: %s\nLog:     %s/console.log\nInput:   %s/input.txt\nInfo:    %s/run-info.txt\n\n' \
    "$report" "$out_dir" "$out_dir" "$out_dir"

{ grep -n \* "$report" | tee >&2; } | grep . || printf "All tests PASSED\n"
