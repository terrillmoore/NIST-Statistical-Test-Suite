#!/bin/bash
#
# (c) 2026, Roberto A. Foglietta <roberto.foglietta@gmail.com>, GPLv2
#
# Run the terrillmoore/NIST-Statistical-Test-Suite against a raw binary file.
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
    cat <<USAGE
Usage:
  $prog --sts-dir DIR [--streams N] [--bits N] [--tests SPEC] [--output DIR] INPUT

DIR must be the repository's sts/ directory (the one containing ./assess
and ./experiments). INPUT is a raw binary file, or '-' to capture stdin.

Defaults:
  --streams 100
  --bits    1000000 bits per stream
  --tests   all       (or comma-separated test numbers 1..15, e.g. 7,10)
  --output  ./nist-sts-YYYYmmdd-HHMMSS

The script selects the input-file generator, enables requested test families
(all 15 by default), keeps the suite's default test parameters, and selects
binary input mode.

The binary reader in this STS version consumes input in 32-bit chunks, so
BITS must be a positive multiple of 32. For example, 1,000,000 is valid.

Example:
  $prog --sts-dir ~/src/NIST-Statistical-Test-Suite/sts capture.bin
  $prog --sts-dir ~/src/NIST-Statistical-Test-Suite/sts --tests 7,10 capture.bin
  ./uchaos-generator | $prog --sts-dir ~/src/NIST-Statistical-Test-Suite/sts -
USAGE
}

sts_dir=
streams=100
bits=1000000
tests=all
out_dir=
input_arg=

while (($#)); do
    case "$1" in
        --sts-dir)
            (($# >= 2)) || { echo "$prog: --sts-dir requires a directory" >&2; exit 2; }
            sts_dir=$2; shift 2 ;;
        --streams)
            (($# >= 2)) || { echo "$prog: --streams requires a number" >&2; exit 2; }
            streams=$2; shift 2 ;;
        --bits)
            (($# >= 2)) || { echo "$prog: --bits requires a number" >&2; exit 2; }
            bits=$2; shift 2 ;;
        --tests)
            (($# >= 2)) || { echo "$prog: --tests requires a value" >&2; exit 2; }
            tests=$2; shift 2 ;;
        --output)
            (($# >= 2)) || { echo "$prog: --output requires a directory" >&2; exit 2; }
            out_dir=$2; shift 2 ;;
        -h|--help)
            usage; exit 0 ;;
        --)
            shift
            (($# == 1)) || { usage >&2; exit 2; }
            input_arg=$1; shift; break ;;
        -* )
            if [[ "$1" == "-" ]]; then
                [[ -z "$input_arg" ]] || { echo "$prog: only one input is allowed" >&2; exit 2; }
                input_arg=-; shift
            else
                echo "$prog: unknown option: $1" >&2; usage >&2; exit 2
            fi ;;
        *)
            [[ -z "$input_arg" ]] || { echo "$prog: only one input is allowed" >&2; exit 2; }
            input_arg=$1; shift ;;
    esac
done

[[ -n "$sts_dir" ]] || { echo "$prog: --sts-dir is required" >&2; usage >&2; exit 2; }
[[ -n "$input_arg" ]] || { echo "$prog: INPUT is required" >&2; usage >&2; exit 2; }

is_uint() { [[ "$1" =~ ^[0-9]+$ ]]; }
is_uint "$streams" && (( 10#$streams > 0 && 10#$streams <= 2147483647 )) || { echo "$prog: --streams must be in the range 1..2147483647" >&2; exit 2; }
is_uint "$bits" && (( 10#$bits > 0 && 10#$bits <= 2147483647 )) || {
    echo "$prog: --bits must be in the range 1..2147483647" >&2; exit 2;
}
streams=$((10#$streams))
bits=$((10#$bits))
(( bits % 32 == 0 )) || {
    echo "$prog: --bits must be a multiple of 32 for this STS binary reader" >&2; exit 2;
}

test_select_prompt=
if [[ "$tests" == "all" ]]; then
    test_select_prompt=$'1\n'
else
    declare -A enabled_tests=()
    IFS=',' read -ra raw_list <<< "$tests"
    (( ${#raw_list[@]} > 0 )) || { echo "$prog: --tests cannot be empty" >&2; exit 2; }
    for item in "${raw_list[@]}"; do
        is_uint "$item" && (( 10#$item >= 1 && 10#$item <= 15 )) || {
            echo "$prog: invalid test number in --tests: $item (expected 1..15 or all)" >&2; exit 2;
        }
        enabled_tests[$((10#$item))]=1
    done
    test_select_prompt=$'0\n'
    for t in {1..15}; do
        if [[ -n "${enabled_tests[$t]:-}" ]]; then
            test_select_prompt+=$'1\n'
        else
            test_select_prompt+=$'0\n'
        fi
    done
fi

command -v realpath >/dev/null 2>&1 || { echo "$prog: realpath is required (coreutils)" >&2; exit 1; }
command -v sha256sum >/dev/null 2>&1 || { echo "$prog: sha256sum is required (coreutils)" >&2; exit 1; }

sts_dir=$(realpath -- "$sts_dir")
[[ -x "$sts_dir/assess" ]] || { echo "$prog: executable not found: $sts_dir/assess (run setup.sh and make first)" >&2; exit 1; }
[[ -d "$sts_dir/experiments/AlgorithmTesting" ]] || {
    echo "$prog: missing experiments/AlgorithmTesting; run the repository's ../setup.sh first" >&2; exit 1;
}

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

if [[ "$input_arg" == "-" ]]; then
    stdin_tmp=$(mktemp "${TMPDIR:-/tmp}/nist-sts-stdin.XXXXXX")
    cat > "$stdin_tmp"
    input_path=$stdin_tmp
else
    input_path=$(realpath -- "$input_arg")
    [[ -f "$input_path" && -r "$input_path" ]] || {
        echo "$prog: input is not a readable regular file: $input_arg" >&2; exit 1;
    }
fi

input_bytes=$(wc -c < "$input_path")
required_bits=$(awk -v s="$streams" -v b="$bits" 'BEGIN { printf "%.0f", s * b }')
required_bytes=$(awk -v rb="$required_bits" 'BEGIN { printf "%.0f", (rb + 7) / 8 }')

if (( input_bytes < required_bytes )); then
    printf '%s: insufficient data before run: have %s bytes (%s bits), need at least %s bytes (%s streams x %s bits = %s bits)\n' \
        "$prog" "$input_bytes" "$((input_bytes * 8))" "$required_bytes" "$streams" "$bits" "$required_bits" >&2
    exit 1
fi

if [[ -e "$link_path" || -L "$link_path" ]]; then
    echo "$prog: temporary input path already exists: $link_path" >&2
    exit 1
fi
ln -s -- "$input_path" "$link_path"
link_name=${link_path##*/}

if [[ -z "$out_dir" ]]; then
    out_dir="$PWD/nist-sts-$(date +%Y%m%d-%H%M%S)"
fi
mkdir -p -- "$(dirname -- "$out_dir")"
if [[ -e "$out_dir" ]]; then
    echo "$prog: output directory already exists: $out_dir" >&2
    exit 1
fi
mkdir -- "$out_dir"
out_dir=$(realpath -- "$out_dir")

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
Total bits required: $required_bits
Total bytes required: $required_bytes
Tests: $tests
Parameters: STS defaults
INFO

assess_input=$(
    printf '0\n%s\n' "$link_name"
    printf '%s' "$test_select_prompt"
    printf '0\n%s\n1\n' "$streams"
)
printf '%s' "$assess_input" > "$out_dir/input.txt"

set +e
(cd "$sts_dir" && ./assess "$bits") < "$out_dir/input.txt" > "$out_dir/console.log" 2>&1
sts_status=$?
set -e

# Preserve the complete set of result files before the next run overwrites them.
if [[ -d "$sts_dir/experiments/AlgorithmTesting" ]]; then
    cp -a -- "$sts_dir/experiments/AlgorithmTesting" "$out_dir/"
fi

if grep -q 'READ ERROR:  Insufficient data in file\.' "$out_dir/console.log"; then
    echo "$prog: STS reported insufficient data in file; see $out_dir/console.log" >&2
    exit 1
fi

if (( sts_status != 0 )); then
    echo "$prog: assess exited with status $sts_status; see $out_dir/console.log" >&2
    exit "$sts_status"
fi

if ! grep -q 'Statistical Testing Complete' "$out_dir/console.log"; then
    echo "$prog: STS did not report completion; inspect $out_dir/console.log" >&2
    exit 1
fi

printf 'NIST STS run completed.\nResults: %s/AlgorithmTesting/finalAnalysisReport.txt\nLog:     %s/console.log\nInput:   %s/input.txt\nInfo:    %s/run-info.txt\n' \
    "$out_dir" "$out_dir" "$out_dir" "$out_dir"
