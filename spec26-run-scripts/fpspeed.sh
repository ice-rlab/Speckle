#!/bin/bash

# fpspeed.sh

workload=""
counters=0

function usage
{
    echo "usage: fpspeed.sh <benchmark-name> [-H | -h | --help] [--workload <int>] [--counters]"
    echo "   benchmark-name: the SPEC CPU 2026 run directory with binary and inputs"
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

echo "Starting fpspeed ${bmark_name} run using ${runscript}"

# In some systems we might not support our counter program; so optionally disable it.
if [ -z "$DISABLE_COUNTERS" ] && [ "$counters" -ne 0 ]; then
    start_counters
fi

cd "${work_dir}/${bmark_name}"

echo "name,RealTime,UserTime,KernelTime,workload" >> ~/output/${bmark_name}.csv
/usr/bin/time -a -o ~/output/${bmark_name}.csv -f "${bmark_name},%e,%U,%S,${workload:-all}" \
   ./"${runscript}" > ~/output/${bmark_name}.out 2> ~/output/${bmark_name}.err

if [ -z "$DISABLE_COUNTERS" ] && [ "$counters" -ne 0 ]; then
    stop_counters
fi