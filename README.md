**SPEC CPU 2026 Port**

   This branch is a WIP and changes Speckle's usage model. It removes direct
   run support, and makes copy mode the default.

   Key changes:
   - Host and Target configurations are provided.
   - A target SPEC CPU 2026 build is done to generate target binaries.
   - A host SPEC CPU 2026 runsetup is done to generate working directories
     for each benchmark.
   - The host directory is copied to the overlay directory, and host binaries
     are replaced with target binaries.
   - A run script (`run.sh`) is generated that executes all of the inputs for
     the benchmark.

   All of the following sections of the README may be out of date.

**Purpose**

   The goal of this repository is to help you compile and run SPEC CPU 2026
   benchmarks in a portable way. This does NOT produce official, reportable
   SPEC results, and it does NOT verify benchmark output using the full SPEC
   reporting infrastructure.

**Requirements**

   - You must have your own licensed copy of SPEC CPU 2026.
   - You must have installed SPEC CPU 2026 and built/installed the required
     SPEC tools for your host system.
   - You must have a working host compiler configuration.
   - You must have a working target compiler configuration for the target ISA
     you want to run, for example RISC-V Linux.

**Details**

   We compile the binaries "in vivo", calling into the actual SPEC CPU 2026
   directory. Once completed, the binaries and benchmark run directories are
   copied into a portable output directory.

   The reasoning is that compiling and setting up SPEC benchmarks is complicated
   and difficult, so we reuse SPEC's own build and runsetup machinery. However,
   Speckle takes control over packaging and executing the generated benchmark
   directories. As a result, this flow is useful for architectural simulation
   and target bring-up, but it should not be treated as a substitute for the
   official SPEC result-generation flow.

**Setup**

   - Set the `SPEC_26_DIR` variable in your environment to point to your SPEC CPU
     2026 installation.

         export SPEC_26_DIR=/path/to/cpu2026

   - Modify the host and target config files as desired. For example:

         Speckle/host_clang.cfg
         Speckle/host_gcc.cfg
         Speckle/riscv_clang.cfg
         Speckle/riscv_gcc.cfg

     These config files will be copied into:

         $SPEC_26_DIR/config/

   - Modify the benchmark list as required to choose which SPEC CPU 2026
     benchmarks or suites you would like to build.

   - SPEC CPU 2026 suite names include:

         intspeed
         fpspeed
         intrate
         fprate
         specspeed
         specrate
         all

     `intspeed` and `fpspeed` are speed suites and run one copy of each
     benchmark. `intrate` and `fprate` are throughput suites and can run
     multiple concurrent copies. SPEC CPU 2026 contains 52 benchmarks across
     these four suites. :contentReference[oaicite:1]{index=1}

**To compile binaries**

        ./gen_binaries.sh --compile

   You only need to compile SPEC once for a given config, benchmark set, tuning
   level, and input size.

   Example underlying SPEC command:

        cd $SPEC_26_DIR
        runcpu --config=riscv_clang.cfg --action=build 723.llvm_r

   Or for a full suite:

        cd $SPEC_26_DIR
        runcpu --config=riscv_clang.cfg --action=build intspeed

**To generate portable benchmark directories**

   By default, this SPEC CPU 2026 port uses copy mode. The flow performs a host
   runsetup, copies the generated benchmark directories into the overlay/output
   directory, and replaces host binaries with target binaries.

        ./gen_binaries.sh --compile --copy

   The generated output directory will contain benchmark inputs, target
   binaries, command files, and a generated `run.sh` script.

   Modify the generated `run.sh` script as required to run the benchmarks in
   your target environment.

**To run binaries**

        ./run.sh

   Or, if using a simulator or proxy kernel:

        RUN="qemu-riscv64 -L /path/to/sysroot" ./run.sh

        RUN="spike pk" ./run.sh

   The exact command depends on whether the target binaries are Linux user
   binaries, bare-metal binaries, proxy-kernel binaries, or full-system images.

**To run binaries with metrics**

   In addition to directly running benchmarks, suite-specific helper scripts may
   be generated to collect performance metrics and configure runs.

   Example: run an integer speed benchmark with one thread:

        ./intspeed.sh 723.llvm_r --threads 1

   Example: run an integer rate benchmark with multiple copies:

        ./intrate.sh 721.gcc_r --copies 4

   Outputs will be available in:

         ~/outputs

      Typical outputs:

      - `BENCHNAME.out`: stdout for the benchmark
      - `BENCHNAME.err`: stderr for the benchmark
      - `BENCHNAME.csv`: csv-formatted metrics

   **SPEC CPU 2026 Notes**

   SPEC CPU 2026 uses the `runcpu` command as the primary build/run interface.
   Example official-style commands include building a benchmark with
   `--action=build`, running speed benchmarks with `--threads`, and running rate
   benchmarks with `--copies`. :contentReference[oaicite:2]{index=2}

   SPEC CPU 2026 has higher system requirements than older SPEC suites. The
   official requirements list 64 GB physical memory for SPECspeed, 2 GB per copy
   for SPECrate, and a recommended 1 TB of disk space for a full installation and
   runs, though smaller minimized flows are possible. :contentReference[oaicite:3]{index=3}

**TODO**

   - Add training input set support.
   - Add command-line input controls for benchmark suite selection:
       - `intspeed`
       - `fpspeed`
       - `intrate`
       - `fprate`
       - individual benchmark names
   - Add explicit support for SPEC CPU 2026 rate copies.
   - Store generated benchmark output into a separate `/output` directory.
   - Add better support for simulator-specific launch commands.
   - Add optional validation hooks for checking benchmark output outside the
     official SPEC reporting flow.

**Known Issues**

   - This flow does not generate official reportable SPEC CPU 2026 results.
   - Some SPEC CPU 2026 workloads may be too large for practical RTL simulation.
   - Some benchmarks may require Linux system-call support and may not work under
     simple proxy-kernel or bare-metal environments.
   - Rate benchmarks may require substantial disk and memory when running
     multiple copies.
   - Target binaries and host run directories must match the same benchmark,
     input set, tuning level, and config assumptions.

**Building SPEC Tools**

   These are the general steps for installing SPEC CPU 2026 tools on the host
   machine. Refer to the official SPEC CPU 2026 documentation for the exact
   supported host/toolchain requirements.

   First, try:

        cd $SPEC_26_DIR
        ./install.sh

   After installation, verify that `runcpu` works:

        cd $SPEC_26_DIR
        source shrc
        runcpu --help

   Then test a small build:

        runcpu --config=host_clang.cfg --action=build 801.xz_s