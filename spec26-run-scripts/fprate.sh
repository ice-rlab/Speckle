#!/bin/bash

# fprate.sh

copies=1
workload=""
counters=0

function usage
{
    echo "usage: fprate.sh <benchmark-name> [-H | -h | --help] [--copies <int>] [--workload <int>] [--counters]"
    echo "   benchmark-name: the SPEC CPU 2026 run directory with binary and inputs"
    echo "   copies: number of rate instances to run. Default: ${copies}"
    echo "   workload: if set, runs run_workload<idx>.sh instead of run.sh"
    echo "   counters: if set, runs an hpm_counters instance on each hart"
}

if [ $# -eq 0 ] || [ "$1" == "--help" ] || [ "$1" == "-h" ] || [ "$1" == "-H" ]; then
    usage
    exit 3
fi

bmark_name=$1
shift

while test $# -gt 0
do
   case "$1" in
        --copies)
            shift
            copies=$1
            ;;
        --workload)
            shift
            workload=$1
            ;;
        --counters)
            counters=1
            ;;
        -h | -H | --help)
            usage
            exit 0
            ;;
        --*)
            echo "ERROR: bad option $1"
            usage
            exit 1
            ;;
        *)
            echo "ERROR: bad argument $1"
            usage
            exit 2
            ;;
    esac
    shift
done

mkdir -p ~/output
work_dir=$PWD

if [ -n "$workload" ]; then
    runscript="run_workload${workload}.sh"
else
    runscript="run.sh"
fi

if [ ! -d "${work_dir}/${bmark_name}" ]; then
    echo "ERROR: benchmark directory not found: ${work_dir}/${bmark_name}"
    exit 1
fi

if [ ! -x "${work_dir}/${bmark_name}/${runscript}" ]; then
    echo "ERROR: runscript not found or not executable: ${work_dir}/${bmark_name}/${runscript}"
    exit 1
fi

echo "Starting fprate ${bmark_name} run with ${copies} copies using ${runscript}"

echo "Creating run directories"
for i in $(seq 0 $((copies - 1))); do
    rm -rf "${work_dir}/copy-${i}"
    cp -al "${work_dir}/${bmark_name}" "${work_dir}/copy-${i}"
done
echo "Finished creating run directories"

# In some systems we might not support our counter program; so optionally disable it.
if [ -z "$DISABLE_COUNTERS" ] && [ "$counters" -ne 0 ]; then
    start_counters
fi

echo "Starting run on ${bmark_name}..."
for i in $(seq 0 $((copies - 1))); do
    cd "${work_dir}/copy-${i}"

    echo "name,RealTime,UserTime,KernelTime,copy,workload" >> ~/output/${bmark_name}_${i}.csv
    /usr/bin/time -a -o ~/output/${bmark_name}_${i}.csv -f "${bmark_name},%e,%U,%S,${i},${workload:-all}" \
       ./"${runscript}" > ~/output/${bmark_name}_${i}.out 2> ~/output/${bmark_name}_${i}.err &
done

sleep 10
while pgrep -f "${runscript}" > /dev/null; do
    sleep 10
done

if [ -z "$DISABLE_COUNTERS" ] && [ "$counters" -ne 0 ]; then
    stop_counters
fi