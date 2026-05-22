#!/usr/bin/env bash
set -euo pipefail

#############
# TODO
#  * auto-handle output file generation
#  * add optional validation outside the official SPEC reporting flow

if [[ -z "${SPEC_26_DIR:-}" ]]; then
   echo "Please set SPEC_26_DIR to point to your SPEC CPU 2026 installation."
   exit 1
fi

# Default target compiler/config. The config name is expected to match the
# config file basename and the SPEC config label, e.g. riscv_gcc.cfg has:
#   label = riscv_gcc
compiler=gcc
CONFIG=riscv_gcc
CONFIG_EXPLICIT=false

# Host config used for runsetup/input generation.
H_CONFIG=host

# Output redirection to files, matching SPEC-generated commands.
REDIRECT=false

# CLI flags.
compileFlag=false
genCommandsFlag=false

# SPEC CPU 2026 suites.
# Supersets specspeed, specrate, and all are not supported by this packaging
# script because the overlay layout is suite-based.
suite_type=intspeed

# ref, train, test
input_type=ref

# Optional single benchmark, e.g. 801.xz_s or 706.stockfish_r.
benchmark=""

# Predefined SPEC CPU 2026 benchmark lists by suite.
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

function get_suite_benchmarks
{
   local suite="$1"

   case "${suite}" in
      intspeed)
         printf '%s\n' "${INTSPEED_BENCHMARKS[@]}"
         ;;
      intrate)
         printf '%s\n' "${INTRATE_BENCHMARKS[@]}"
         ;;
      fpspeed)
         printf '%s\n' "${FPSPEED_BENCHMARKS[@]}"
         ;;
      fprate)
         printf '%s\n' "${FPRATE_BENCHMARKS[@]}"
         ;;
      *)
         echo "ERROR: unknown suite '${suite}'" >&2
         return 1
         ;;
   esac
}

function benchmark_in_suite
{
   local suite="$1"
   local bmark="$2"

   while IFS= read -r known_bmark; do
      if [[ "${known_bmark}" == "${bmark}" ]]; then
         return 0
      fi
   done < <(get_suite_benchmarks "${suite}")

   return 1
}

function usage
{
    cat <<USAGE
usage: ./gen_binaries.sh [options]

Actions:
  --compile                  Build target binaries, run host runsetup, and create overlay
  --genCommands              Regenerate commands/<suite>/*.cmd from a fake SPEC run

Suite/input options:
  --suite SUITE              One of: intspeed, intrate, fpspeed, fprate
  --input SIZE               One of: test, train, ref
  --benchmark BENCHMARK      Only process one benchmark, e.g. 801.xz_s

Config/compiler options:
  --compiler COMPILER        One of: gcc, clang. Default: gcc
                             Uses riscv_gcc.cfg or riscv_clang.cfg unless --config is set.
  --config CONFIG            Target SPEC config basename, without .cfg. Default: riscv_gcc
  --host-config CONFIG       Host SPEC config basename, without .cfg. Default: host

Other options:
  --redirect                 Preserve SPEC stdout/stderr redirection in generated commands
  -h, -H, --help             Show this help

Examples:
  ./gen_binaries.sh --compile --suite intspeed --input ref
  ./gen_binaries.sh --compile --benchmark 801.xz_s --suite intspeed --input ref
  ./gen_binaries.sh --compile --compiler clang --suite intrate
  ./gen_binaries.sh --compile --config riscv_my_custom --suite fpspeed
  ./gen_binaries.sh --genCommands --suite intspeed --input ref
  ./gen_binaries.sh --genCommands --benchmark 801.xz_s --suite intspeed --input ref
USAGE
}

function require_arg
{
    local opt="$1"
    local val="${2:-}"
    if [[ -z "${val}" || "${val}" == --* ]]; then
        echo "ERROR: ${opt} requires an argument"
        usage
        exit 1
    fi
}

while [[ $# -gt 0 ]]; do
   case "$1" in
        --compile)
            compileFlag=true
            ;;
        --genCommands)
            genCommandsFlag=true
            ;;
        --suite)
            require_arg "$1" "${2:-}"
            suite_type="$2"
            shift
            ;;
        --input)
            require_arg "$1" "${2:-}"
            input_type="$2"
            shift
            ;;
        --benchmark)
            require_arg "$1" "${2:-}"
            benchmark="$2"
            shift
            ;;
        --compiler)
            require_arg "$1" "${2:-}"
            compiler="$2"
            shift
            ;;
        --config)
            require_arg "$1" "${2:-}"
            CONFIG="$2"
            CONFIG_EXPLICIT=true
            shift
            ;;
        --host-config)
            require_arg "$1" "${2:-}"
            H_CONFIG="$2"
            shift
            ;;
        --redirect)
            REDIRECT=true
            ;;
        -h|-H|--help|-help)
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

case "${suite_type}" in
    intspeed|intrate|fpspeed|fprate) ;;
    *)
        echo "ERROR: bad suite '${suite_type}'"
        usage
        exit 1
        ;;
esac

case "${input_type}" in
    test|train|ref) ;;
    *)
        echo "ERROR: bad input '${input_type}'"
        usage
        exit 1
        ;;
esac

case "${compiler}" in
    gcc|clang) ;;
    *)
        echo "ERROR: bad compiler '${compiler}'. Expected gcc or clang."
        usage
        exit 1
        ;;
esac

if [[ -n "${benchmark}" ]]; then
    if [[ ! "${benchmark}" =~ ^[0-9]+\.[0-9A-Za-z_]+$ ]]; then
        echo "ERROR: bad benchmark '${benchmark}'. Expected something like 801.xz_s."
        exit 1
    fi

    if ! benchmark_in_suite "${suite_type}" "${benchmark}"; then
        echo "ERROR: benchmark '${benchmark}' is not part of suite '${suite_type}'"
        echo "Known benchmarks for ${suite_type}:"
        get_suite_benchmarks "${suite_type}" | sed 's/^/  /'
        exit 1
    fi
fi

if [[ "${CONFIG_EXPLICIT}" == false ]]; then
    CONFIG="riscv_${compiler}"
fi

CONFIGFILE="${CONFIG}.cfg"
H_CONFIGFILE="${H_CONFIG}.cfg"

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
build_dir="${script_dir}/build"
overlay_dir="${build_dir}/overlay"
commands_dir="${script_dir}/commands/${suite_type}"
run_scripts_dir="${script_dir}/spec26-run-scripts"

mkdir -p "${build_dir}" "${overlay_dir}"

if [[ "${suite_type}" == *speed ]]; then
   class="speed"
else
   class="rate"
fi

if [[ ! -f "${script_dir}/${CONFIGFILE}" ]]; then
    echo "ERROR: target config file not found: ${script_dir}/${CONFIGFILE}"
    exit 1
fi

if [[ ! -f "${script_dir}/${H_CONFIGFILE}" ]]; then
    echo "ERROR: host config file not found: ${script_dir}/${H_CONFIGFILE}"
    exit 1
fi

# runcpu accepts either a suite name or a benchmark name.
# Use the single benchmark when requested.
if [[ -n "${benchmark}" ]]; then
    runcpu_target="${benchmark}"
else
    runcpu_target="${suite_type}"
fi

echo "== Speckle SPEC CPU 2026 Options =="
echo "  Target config : ${CONFIG} (${CONFIGFILE})"
echo "  Host config   : ${H_CONFIG} (${H_CONFIGFILE})"
echo "  Compiler      : ${compiler}"
echo "  Suite         : ${suite_type}"
echo "  Benchmark     : ${benchmark:-<all>}"
echo "  Input         : ${input_type}"
echo "  Redirect      : ${REDIRECT}"
echo "  compile       : ${compileFlag}"
echo "  genCommands   : ${genCommandsFlag}"
echo "  SPEC_26_DIR   : ${SPEC_26_DIR}"
echo ""

# Produces the .cmd files for a benchmark suite or one benchmark.
# The benchmark list is predefined above, not discovered from runcpu output.
if [[ "${genCommandsFlag}" == true ]]; then
   if [[ -n "${benchmark}" ]]; then
      log_file="${build_dir}/${benchmark}.${input_type}.fakerun.log"
      bmarks=("${benchmark}")
   else
      log_file="${build_dir}/${suite_type}.${input_type}.fakerun.log"
      mapfile -t bmarks < <(get_suite_benchmarks "${suite_type}")
   fi

   cp "${script_dir}/${H_CONFIGFILE}" "${SPEC_26_DIR}/config/"

   echo "Generating commands from fake SPEC CPU 2026 run..."
   (
      cd "${SPEC_26_DIR}"
      . ./shrc
      time runcpu --config "${H_CONFIG}" --fake --verbose 9 --size "${input_type}" \
         --action onlyrun "${runcpu_target}"
   ) > "${log_file}"

   mkdir -p "${commands_dir}"

   for bmark in "${bmarks[@]}"; do
      echo "Generating command file for ${bmark}"

      start_line=$(grep -nE "Running ${bmark}" "${log_file}" | head -n1 | grep -Eo '^[0-9]+' || true)
      end_line=$(grep -nE "Run ${bmark}" "${log_file}" | tail -n1 | grep -Eo '^[0-9]+' || true)

      if [[ -z "${start_line}" || -z "${end_line}" ]]; then
          echo "WARNING: could not find complete fake-run block for ${bmark}; skipping"
          continue
      fi

      sed "${start_line},${end_line}!d" "${log_file}" \
         | grep '^\.\./run_base' \
         | sed 's/[^ ]* //' \
         > "${commands_dir}/${bmark}.${input_type}.cmd"

      if [[ ! -s "${commands_dir}/${bmark}.${input_type}.cmd" ]]; then
         echo "WARNING: generated empty command file for ${bmark}: ${commands_dir}/${bmark}.${input_type}.cmd"
      fi
   done
fi

if [[ "${compileFlag}" == true ]]; then
   if [[ ! -d "${commands_dir}" ]]; then
      echo "ERROR: missing command directory: ${commands_dir}"
      echo "Run with --genCommands first, or add commands/${suite_type}/*.${input_type}.cmd."
      exit 1
   fi

   if [[ -n "${benchmark}" ]]; then
      benchmarks=("${benchmark}")
   else
      mapfile -t benchmarks < <(get_suite_benchmarks "${suite_type}")
   fi

   if [[ "${#benchmarks[@]}" -eq 0 ]]; then
      echo "ERROR: no benchmarks defined for suite ${suite_type}"
      exit 1
   fi

   for b in "${benchmarks[@]}"; do
      if [[ ! -f "${commands_dir}/${b}.${input_type}.cmd" ]]; then
         echo "ERROR: missing command file: ${commands_dir}/${b}.${input_type}.cmd"
         echo "Run with --genCommands --suite ${suite_type} --input ${input_type} first."
         exit 1
      fi
   done

   echo "Benchmarks: ${benchmarks[*]}"
   echo "Compiling SPEC CPU 2026..."

   cp -f "${script_dir}/${CONFIGFILE}" "${SPEC_26_DIR}/config/"
   cp -f "${script_dir}/${H_CONFIGFILE}" "${SPEC_26_DIR}/config/"

   echo "Compiling target SPEC with config: ${CONFIGFILE}"

   target_runcpu_cmd=(
      runcpu
      --verbose 10
      --config "${CONFIG}"
      --size "${input_type}"
      --action build
      "${runcpu_target}"
   )

   echo "Running:"
   printf '  %q' "${target_runcpu_cmd[@]}"
   echo

   (
      cd "${SPEC_26_DIR}"
      . ./shrc
      time "${target_runcpu_cmd[@]}"
   ) > "${build_dir}/${CONFIG}-${runcpu_target}-build.log"

   echo "Compiling host SPEC and generating inputs with config: ${H_CONFIGFILE}"
   (
      cd "${SPEC_26_DIR}"
      . ./shrc
      time runcpu --verbose 10 --config "${H_CONFIG}" --size "${input_type}" \
         --action runsetup "${runcpu_target}"
   ) > "${build_dir}/${H_CONFIG}-${runcpu_target}-runsetup.log"

   for b in "${benchmarks[@]}"; do
      output_dir="${overlay_dir}/${suite_type}/${input_type}/${b}"
      mkdir -p "${output_dir}"

      bmark_base_dir="${SPEC_26_DIR}/benchspec/CPU/${b}"
      unprefixed="${b:4}"
      b_short_name="${unprefixed/%_[sr]/}"

      if [[ "${input_type}" == "ref" ]]; then
         host_bmk_dir="${bmark_base_dir}/run/run_base_ref${class}_${H_CONFIG}.0000"
      else
         host_bmk_dir="${bmark_base_dir}/run/run_base_${input_type}_${H_CONFIG}.0000"
      fi

      if [[ ! -d "${host_bmk_dir}" ]]; then
         echo "ERROR: host run directory not found: ${host_bmk_dir}"
         echo "Check that the host config label matches ${H_CONFIG} and that runsetup succeeded."
         exit 1
      fi

      echo "Packaging ${b} into ${output_dir}"

      # Copy inputs and non-executable run files from the host run directory.
      while IFS= read -r -d '' input; do
         echo "cp -rf ${input} -T ${output_dir}/$(basename "${input}")"
         cp -rf "${input}" -T "${output_dir}/$(basename "${input}")"
      done < <(
         find "${host_bmk_dir}" \
            -mindepth 1 \
            -maxdepth 1 \
            \( ! -executable -o -type d \) \
            -print0
      )

      # Find the target binary. CPU 2026 executable naming is label-dependent,
      # so prefer the benchmark short name plus config label, and fall back to
      # any executable with the config label.
      mapfile -t target_bins < <(
         find "${bmark_base_dir}/exe" -type f \
            \( -name "*${b_short_name}*${CONFIG}*" -o -name "*${CONFIG}*" \) \
            -perm -111 \
            | sort
      )

      if [[ "${#target_bins[@]}" -eq 0 ]]; then
         echo "ERROR: could not find target binary for ${b} under ${bmark_base_dir}/exe"
         echo "Looked for names containing '${b_short_name}' and '${CONFIG}'."
         exit 1
      elif [[ "${#target_bins[@]}" -gt 1 ]]; then
         echo "WARNING: multiple target binaries found for ${b}; using first: ${target_bins[0]}"
      fi

      target_bin="${target_bins[0]}"

      echo "cp -f ${target_bin} ${output_dir}/"
      cp -f "${target_bin}" "${output_dir}/"

      run_script="${output_dir}/run.sh"
      {
         echo "#!/usr/bin/env bash"
         echo "set -euo pipefail"
         echo "# This script was generated by Speckle gen_binaries.sh"
         echo "cd \"\$(dirname \"\${BASH_SOURCE[0]}\")\""
      } > "${run_script}"

      mapfile -t commands < "${commands_dir}/${b}.${input_type}.cmd"

      workload_idx=0
      for cmd_args in "${commands[@]}"; do
         # Allow comments/blank lines in command files.
         if [[ -z "${cmd_args}" || "${cmd_args:0:1}" == "#" ]]; then
            continue
         fi

         if [[ "${REDIRECT}" == false ]]; then
            cmd_args="${cmd_args% > *}"
         fi

         workload_run_script="${output_dir}/run_workload${workload_idx}.sh"
         exe="./$(basename "${target_bin}")"
         message="echo 'Running: ${exe} ${cmd_args}'"
         cmd="${exe} ${cmd_args}"

         {
            echo "#!/usr/bin/env bash"
            echo "set -euo pipefail"
            echo "cd \"\$(dirname \"\${BASH_SOURCE[0]}\")\""
            echo "${message}"
            echo "${cmd}"
         } > "${workload_run_script}"

         echo "${message}" >> "${run_script}"
         echo "${cmd}" >> "${run_script}"

         chmod +x "${workload_run_script}"
         workload_idx=$((workload_idx + 1))
      done

      chmod +x "${run_script}"
   done

   # Copy the master suite runscript into the overlay directory, if present.
   # Skip this for single-benchmark mode because the suite script may expect all
   # benchmarks to be present.
   if [[ -z "${benchmark}" ]]; then
      if [[ -f "${run_scripts_dir}/${suite_type}.sh" ]]; then
         mkdir -p "${overlay_dir}/${suite_type}/${input_type}"
         echo "cp ${run_scripts_dir}/${suite_type}.sh ${overlay_dir}/${suite_type}/${input_type}/"
         cp "${run_scripts_dir}/${suite_type}.sh" "${overlay_dir}/${suite_type}/${input_type}/"
      else
         echo "WARNING: no master runscript found at ${run_scripts_dir}/${suite_type}.sh"
      fi
   fi
fi

echo ""
echo "Done!"