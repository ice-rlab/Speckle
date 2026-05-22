#!/usr/bin/env bash

TARGET_RUN="spike pk -c"
INPUT_TYPE=test # THIS MUST BE ON LINE 4 for an external sed command to work!
                # this allows us to externally set the INPUT_TYPE this script will execute

# One of:
#   intspeed, intrate, fpspeed, fprate
SUITE_TYPE=intspeed

INTSPEED_BENCHMARKS=(
  801.xz_s
  807.ntest_s
  817.flac_s
  821.gcc_s
  823.llvm_s
  827.cppcheck_s
  829.abc_s
  834.vpr_s
  835.gem5_s
  838.diamond_s
  846.minizinc_s
  853.ns3_s
  854.graph500_s
)

INTRATE_BENCHMARKS=(
  706.stockfish_r
  707.ntest_r
  708.sqlite_r
  710.omnetpp_r
  714.cpython_r
  721.gcc_r
  723.llvm_r
  727.cppcheck_r
  729.abc_r
  734.vpr_r
  735.gem5_r
  750.sealcrypto_r
  753.ns3_r
  777.zstd_r
)

FPSPEED_BENCHMARKS=(
  800.pot3d_s
  803.sph_exa_s
  809.cactus_s
  811.tealeaf_s
  816.nab_s
  820.cloverleaf_s
  822.palm_s
  849.fotonik3d_s
  857.namd_s
  865.roms_s
  867.nest_s
  872.marian_s
  881.neutron_s
)

FPRATE_BENCHMARKS=(
  709.cactus_r
  722.palm_r
  731.astcenc_r
  736.ocio_r
  737.gmsh_r
  748.flightdm_r
  749.fotonik3d_r
  765.roms_r
  766.femflow_r
  767.nest_r
  772.marian_r
  782.lbm_r
)

case "${SUITE_TYPE}" in
  intspeed)
    BENCHMARKS=("${INTSPEED_BENCHMARKS[@]}")
    ;;
  intrate)
    BENCHMARKS=("${INTRATE_BENCHMARKS[@]}")
    ;;
  fpspeed)
    BENCHMARKS=("${FPSPEED_BENCHMARKS[@]}")
    ;;
  fprate)
    BENCHMARKS=("${FPRATE_BENCHMARKS[@]}")
    ;;
  *)
    echo "ERROR: Unknown SUITE_TYPE=${SUITE_TYPE}"
    echo "Expected one of: intspeed, intrate, fpspeed, fprate"
    exit 1
    ;;
esac

base_dir=$PWD

mkdir -p "${base_dir}/output"

for b in "${BENCHMARKS[@]}"; do
   echo " -== ${b} ==-"

   cd "${base_dir}/${b}"

   # SPEC CPU 2026 benchmark names look like:
   #   801.xz_s
   #   721.gcc_r
   #
   # This gets:
   #   xz_s
   #   gcc_r
   short_name="${b##*.}"

   # This strips the SPEC speed/rate suffix:
   #   xz_s  -> xz
   #   gcc_r -> gcc
   SHORT_EXE="${short_name%_[sr]}"

   cmd_file="${base_dir}/commands/${b}.${INPUT_TYPE}.cmd"

   if [[ ! -f "${cmd_file}" ]]; then
      echo "ERROR: Missing command file: ${cmd_file}"
      exit 1
   fi

   # Read the command file.
   IFS=$'\n' read -d '' -r -a commands < "${cmd_file}" || true

   # Run each workload.
   count=0
   for input in "${commands[@]}"; do
      if [[ -z "${input}" ]]; then
         continue
      fi

      if [[ "${input:0:1}" == "#" ]]; then
         continue
      fi

      out_file="${base_dir}/output/${b}.${count}.out"
      cmd="${TARGET_RUN} ./${SHORT_EXE} ${input} > ${out_file}"

      echo "workload=[${cmd}]"
      eval "${cmd}"

      count=$((count + 1))
   done

   echo ""
done

echo ""
echo "Done!"