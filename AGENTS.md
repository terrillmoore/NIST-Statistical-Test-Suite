# AGENTS.md

This file guides AI coding agents (Claude Code, Codex, Cursor, Copilot and others) working in this repository.

## What this is

A copy of the NIST Statistical Test Suite (STS) for random number generators, the code that accompanies NIST SP 800-22 Rev 1a (`assets/nistspecialpublication800-22r1a.pdf`). It was taken from the Internet Archive in January 2019 during the US government shutdown. The code is public domain (see `LICENSE.md`).

`sts/` holds the NIST distribution, kept as close to the original as possible. Everything outside `sts/` (`setup.sh`, `test/`, `README.md`, `assets/`) was added in this repository. Keep that split: put new tooling at the top level rather than changing the NIST files, unless the task is a fix to the NIST code itself.

## Build and run

Git doesn't store empty directories, and neither `make` nor `assess` creates the object and output directories, so run `setup.sh` once after checkout (rerunning it is harmless):

```bash
./setup.sh          # creates sts/obj and sts/experiments/<generator>/<test>/
./setup.sh --clean  # removes those directories
cd sts && make      # builds sts/assess; also: make clean, make rebuild
```

`sts/makefile` lists every object file and its header dependencies by hand, and hard-codes `CC = /usr/bin/gcc`. A new source file must be added to `OBJ` and given a rule. `assess.o` is compiled without `-Wall`; the other objects use it.

`assess` must run from `sts/`: it opens `data/...`, `templates/templateN` and `experiments/...` by relative path.

## Regression check

There is no test framework. The one check is the scripted pi run, whose expected output appears in the README under "Sample test results":

```bash
cd sts
./assess 100000 <../test/data-pi-all-10-streams.txt
cat experiments/AlgorithmTesting/finalAnalysisReport.txt
```

The script in `test/` answers the interactive prompts in order: generator 0 (input file), path `data/data.pi`, run all tests, accept default parameters, 10 bitstreams, ASCII format. Any change to the menus or prompts in `utilities.c` breaks these scripts.

The argument to `assess` is the length of each bitstream in bits. A data file must hold at least `nBitStreams * length` bits; `data/data.pi` holds 1,004,882, so 10 x 100000 is the largest standard run.

## Code structure

All state lives in globals defined in `include/decls.h` and declared in `include/externs.h`: the bit buffer `epsilon`, the parameter block `tp` (`TP` in `defs.h`), the per-test `stats[]`/`results[]` file handles, `testVector[]` (which tests run), and the name tables `generatorDir[]` and `testNames[]`, which also name the output directories.

Flow of one run:

1. `main()` in `src/assess.c` reads the bitstream length from `argv[1]`, then calls the interactive menus in `src/utilities.c`: `generatorOptions()`, `chooseTests()`, `fixParameters()`.
2. `openOutputStreams()` opens `experiments/<generatorDir>/<testName>/{stats,results}.txt` and `finalAnalysisReport.txt`.
3. `invokeTestSuite()` switches on the generator: choice 0 reads a file (`fileBasedBitStreams()`, ASCII or binary); choices 1 to 9 are the built-in PRNGs in `src/generators.c` (`lcg`, `quadRes1`, `bbs`, `SHA1`, ...). Each fills `epsilon` with one bitstream and calls `nist_test_suite()` once per stream.
4. `nist_test_suite()` calls each enabled test. Each test lives in its own file in `src/` (`frequency.c`, `rank.c`, `universal.c`, ...), is declared in `include/stat_fncs.h`, and writes its p-values to `results[TEST_x]` and details to `stats[TEST_x]`.
5. `postProcessResults()` in `assess.c` reads each `results.txt` back, splits multi-p-value tests (NonOverlappingTemplate, RandomExcursions, Serial, CumulativeSums) into `dataN.txt` files, and `computeMetrics()` writes the p-value histogram, uniformity p-value and pass proportion to `finalAnalysisReport.txt`.

Support code: `cephes.c` (`cephes_igamc`, `cephes_normal`, ... for p-values), `dfft.c` (FFT for the spectral test), `matrix.c` (binary rank), `genutils.c` (big-number and SHA-1 helpers for the generators). `templates/` holds the aperiodic templates for the NonOverlappingTemplate test; `template17` to `template21` are compressed (`.Z`).

Adding a test touches `NUMOFTESTS` and a `TEST_*` index in `defs.h`, `testNames[]` in `decls.h`, `stat_fncs.h`, `nist_test_suite()`, `chooseTests()`/`fixParameters()` if it takes a parameter, the output-directory list in `sts/experiments/create-dir-script`, and the makefile. Adding a generator touches `NUMOFGENERATORS`, `generatorDir[]`, `generatorOptions()`, `invokeTestSuite()`, and the directory lists in both `create-dir-script` and `setup.sh`.

## Known defects

From the README's "Anomalies" section:

- Asking for more bits than the input file holds prints "Insufficient data" and then aborts with a double free.
- Generators that fail the tests print `igamc: UNDERFLOW` (from `cephes_igamc()`) many times during a run.
- The SP 800-22 text says the sample data files hold a million bits per stream; they support only 100,000.
