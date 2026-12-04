#!/bin/bash
#
# (c) 2026, Roberto A. Foglietta <roberto.foglietta@gmail.com>, GPLv2
#
# Run selected NIST STS tests in parallel inside a target directory.
# Each worker gets a lightweight scratch STS directory sharing assess and
# templates so AlgorithmTesting outputs do not collide across parallel jobs.
#
# Example / Benchmark
#
# roberto@x280[7]:~/robang74/nist-sts$
# time sh ./runpall.sh
# ~/robang74/uchaosys/kdev/data.bin.01
# real  0m  3.444s
# user  0m 18.477s
# sys   0m  0.840s
# time sh ./run-nist-sts.sh
# ~/robang74/uchaosys/kdev/data.bin.01
# real	0m2.033s
# user	0m1.984s
# sys	0m0.053s
# du -m ~/robang74/uchaosys/kdev/data.bin.01
# 129	/home/roberto/robang74/uchaosys/kdev/data.bin.01
#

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
  --sha256 HASH     Use this hash for identify the file, otherwise it computes it
  --tests SPEC      Comma-separated test numbers 1..15 (default: 1..15)
  -h, --help        Show this help
USAGE
}

sts_dir=./sts
runner=./run-nist-sts.sh
   # 1000000
bits=$((1024*1024))
  # 100
streams=0
work_root=logs/$(date +%s)
# RAF: this sequence is optimised for time execution
#      because shorter they endure later they starts.
#
# Test run #1:
#     --streams $((4*1024)) --bits $((4*1024*1024))
# tests_spec="7,15,14,11,8,10,6,5,12,13,9,3,4,2,1"
# Note that the test n.7 takes 4m to complete while
# all the others in the same batch complete in 1m5s.
# while serialising the batch (default) thakes 5m15s.
#
# Test run #2:
#     --streams $((4*1024*1024)) --bits $((4*1024))
# tests_spec="8,14,15,7,13,11,5,3,12,6,9,2,4,1,10"
#
# time sh ./$script --streams $((4*1024))
#   ~/robang74/uchaosys/kdev/data.bin
#
# runpall.sh:
#   real  0m 50.382s
#   user  1m 56.821s
#   sys   0m  6.300s
# run-nist-sts.sh:
#   real  1m  7.377s
#   user  1m  6.982s
#   sys   0m  0.348s

tests_spec="7,8,15,14,13,11,5,12,3,6,9,10,4,2,1"
input_sha=none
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
        --sha256)
            (($# >= 2)) || { echo "$prog: --sha256 requires an argument" >&2; exit 2; }
            input_sha=$2; shift 2 ;;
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

test -e setup.sh && sh ./setup.sh

if [ "$streams" == "0" ]; then
  printf "\nSetting streams by file size for $bits bitseq: "
  streams=$(du -b $input_arg | cut -f1)
  streams=$(( (8 * streams) / bits ))
  printf "%d\n\n" $streams
fi

IFS=',' read -r -a test_list <<< "$tests_spec"
(( ${#test_list[@]} > 0 )) || { echo "$prog: empty --tests list" >&2; exit 2; }

for t in "${test_list[@]}"; do
    [[ "$t" =~ ^[0-9]+$ ]] && (( 10#$t >= 1 && 10#$t <= 15 )) || {
        echo "$prog: invalid test number: $t" >&2
        exit 2
    }
done

ulimit -n $((16*1024))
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

test -n "$input_sha" ||\
    input_sha=$(sha256sum -- "$input_path" | awk '{print $1}')

for t in "${test_list[@]}"; do
    test_num=$((10#$t))
    tid=$(printf '%02d' "$test_num")
    work="$work_root/.sts-work-$$-$tid"
    out_dir="$work_root/$tid"


    mkdir -p -- "$work"
    cp -arf "$sts_dir/experiments/" "$work"
    mkdir -p -- "$work/experiments/AlgorithmTesting"
    ln -s -- "$sts_dir/assess" "$work/assess"
    ln -s -- "$sts_dir/templates" "$work/templates"

    (
        sh "$runner" \
            --bits "$bits" \
            --streams "$streams" \
            --tests "$test_num" \
            --sts-dir "$work" \
            --output "$out_dir" \
            --sha256 "$input_sha" \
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

algostrn="AlgorithmTesting"
analfile="finalAnalysisReport.txt"

for tid in "${tids[@]}"; do
    fle="$work_root/$tid/$algostrn/$analfile"
    if [[ ! -f "$fle" ]]; then
        echo "-------------------- REPORT $tid ------------------"
        echo "$work_root/"
        echo "  /$tid/$algostrn/$analfile"
        echo "(missing $analfile for test $tid)"
    else
        valtid="$tid"
    fi
done

{
  reports=$(find $work_root -name $analfile | grep "[0-9]/[0-9]" | grep $algostrn | sort -n)
  validf="$work_root/$valtid/$algostrn/$analfile"
  # file header
  head -n3 $validf
  # test IDs
  for f in $reports; do head -n 4 $f | tail -n1; done
  # column header
  head -n7 $validf | tail -n3
  # results
  for f in $reports; do head -n -10 $f | tac | head -n -7 | tac; done
  for i in $(seq 1 40); do printf "%c " '-'; done; echo
  echo "The minimum pass rate for"
  for f in $reports; do tail -n6 $f | head -n3 | tr '\n' ' '; echo; done |\
    sed -e "s/The minimum pass rate for the //" | sort | uniq
  # footer
  tail -n4 $validf
} | tee "$work_root/$analfile"
echo "Complete results file path:"
echo "$work_root/$analfile"
echo
exit "$rc"
