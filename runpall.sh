#!/bin/bash
#
# (c) 2026, Roberto A. Foglietta <roberto.foglietta@gmail.com>, GPLv2
#
# Run selected NIST STS tests in parallel inside a target directory.
# Each worker gets a lightweight scratch STS directory sharing assess and
# templates so AlgorithmTesting outputs do not collide across parallel jobs.

set -Eeuo pipefail

prog=${0##*/}

usage() {
    cat <<USAGE
Usage:
  $prog --sts-dir DIR --runner SCRIPT [OPTIONS] INPUT

Options:
  --sts-dir DIR     Base STS directory containing ./assess and ./templates (required)
  --runner SCRIPT   Path to run-nist-sts.sh (required)
  --dir DIR         Working/output directory (default: logs)
  --streams N       Number of bitstreams per test (default: 100)
  --bits N          Bits per bitstream (default: 1000000)
  --tests SPEC      Comma-separated test numbers 1..15 (default: 1..15)
  -h, --help        Show this help
USAGE
}

sts_dir=
runner=
work_root=logs
streams=100
bits=1000000
tests_spec="1,2,3,4,5,6,7,8,9,10,11,12,13,14,15"
input_arg=

while (($#)); do
    case "$1" in
        --sts-dir)
            (($# >= 2)) || { echo "$prog: --sts-dir requires an argument" >&2; exit 2; }
            sts_dir=$2; shift 2 ;;
        --runner)
            (($# >= 2)) || { echo "$prog: --runner requires an argument" >&2; exit 2; }
            runner=$2; shift 2 ;;
        --dir)
            (($# >= 2)) || { echo "$prog: --dir requires an argument" >&2; exit 2; }
            work_root=$2; shift 2 ;;
        --streams)
            (($# >= 2)) || { echo "$prog: --streams requires an argument" >&2; exit 2; }
            streams=$2; shift 2 ;;
        --bits)
            (($# >= 2)) || { echo "$prog: --bits requires an argument" >&2; exit 2; }
            bits=$2; shift 2 ;;
        --tests)
            (($# >= 2)) || { echo "$prog: --tests requires an argument" >&2; exit 2; }
            tests_spec=$2; shift 2 ;;
        -h|--help)
            usage; exit 0 ;;
        --)
            shift
            (($# == 1)) || { usage >&2; exit 2; }
            input_arg=$1; shift; break ;;
        -*)
            echo "$prog: unknown option: $1" >&2; usage >&2; exit 2 ;;
        *)
            [[ -z "$input_arg" ]] || { echo "$prog: only one input file is allowed" >&2; exit 2; }
            input_arg=$1; shift ;;
    esac
done

[[ -n "$sts_dir" ]] || { echo "$prog: --sts-dir is required" >&2; usage >&2; exit 2; }
[[ -n "$runner" ]] || { echo "$prog: --runner is required" >&2; usage >&2; exit 2; }
[[ -n "$input_arg" ]] || { echo "$prog: INPUT is required" >&2; usage >&2; exit 2; }

sts_dir=$(realpath -- "$sts_dir")
runner=$(realpath -- "$runner")
input_path=$(realpath -- "$input_arg")

[[ -x "$sts_dir/assess" ]] || { echo "$prog: missing executable: $sts_dir/assess" >&2; exit 1; }
[[ -d "$sts_dir/templates" ]] || { echo "$prog: missing templates dir: $sts_dir/templates" >&2; exit 1; }
[[ -f "$runner" ]] || { echo "$prog: runner script not found: $runner" >&2; exit 1; }
[[ -f "$input_path" && -r "$input_path" ]] || { echo "$prog: unreadable input file: $input_arg" >&2; exit 1; }

IFS=',' read -r -a test_list <<< "$tests_spec"
(( ${#test_list[@]} > 0 )) || { echo "$prog: empty --tests list" >&2; exit 2; }

for t in "${test_list[@]}"; do
    [[ "$t" =~ ^[0-9]+$ ]] && (( 10#$t >= 1 && 10#$t <= 15 )) || {
        echo "$prog: invalid test number: $t" >&2
        exit 2
    }
done

mkdir -p -- "$work_root"
work_root=$(realpath -- "$work_root")

pids=()
tids=()
rc=0

cleanup_all() {
    local tid work
    for tid in "${tids[@]:-}"; do
        work="$work_root/.sts-work-$$-$tid"
        rm -rf -- "$work"
    done
}
trap cleanup_all EXIT

for t in "${test_list[@]}"; do
    test_num=$((10#$t))
    tid=$(printf '%02d' "$test_num")
    work="$work_root/.sts-work-$$-$tid"
    out_dir="$work_root/test-$tid"

    mkdir -p -- "$work/experiments/AlgorithmTesting"
    ln -s -- "$sts_dir/assess" "$work/assess"
    ln -s -- "$sts_dir/templates" "$work/templates"

    (
        sh "$runner" \
            --sts-dir "$work" \
            --streams "$streams" \
            --bits "$bits" \
            --tests "$test_num" \
            --output "$out_dir" \
            "$input_path"
    ) &
    pids+=("$!")
    tids+=("$tid")
done

for idx in "${!pids[@]}"; do
    if ! wait "${pids[$idx]}"; then
        echo "$prog: test ${tids[$idx]} failed" >&2
        rc=1
    fi
done

for tid in "${tids[@]}"; do
    out_dir="$work_root/test-$tid"
    echo "==================== TEST $tid ===================="
    if [[ -f "$out_dir/console.log" ]]; then
        cat -- "$out_dir/console.log"
    else
        echo "(missing console.log)"
    fi
    echo "-------------------- REPORT $tid ------------------"
    if [[ -f "$out_dir/AlgorithmTesting/finalAnalysisReport.txt" ]]; then
        cat -- "$out_dir/AlgorithmTesting/finalAnalysisReport.txt"
    else
        echo "(missing finalAnalysisReport.txt)"
    fi
done

exit "$rc"
