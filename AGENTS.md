# AGENTS.md

This file guides AI coding agents (Claude Code, Codex, Cursor, Copilot and others) working in this repository.

## What this is

A copy of the NIST Statistical Test Suite (STS) for random number generators, the code that accompanies NIST SP 800-22 Rev 1a (`assets/nistspecialpublication800-22r1a.pdf`). It was taken from the Internet Archive in January 2019 during the US government shutdown. The code is public domain (see `LICENSE.md`).

`sts/` holds the NIST distribution as NIST shipped it, known errors included; don't change it. `sts-fast/` holds `assess-fast`, a faster rewrite that started as a copy of `sts/`; fixes and improvements go there. Everything else (`setup.sh`, `test/`, `README.md`, `assets/`) was added in this repository. New tooling goes at the top level.

The repository is public domain. Contributions must be released into the public domain; don't add files under MIT, GPL or any other license.

Every commit in a pull request needs a `Signed-off-by:` line for its author (`git commit -s`); `.github/workflows/dco.yml` checks it. `CONTRIBUTING.md` says what the sign-off certifies. An agent commits with the sign-off of the person it works for, and only when that person has agreed to it.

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

## sts-fast

```bash
./setup.sh            # also creates sts-fast/obj
make -C sts-fast      # builds sts-fast/assess-fast (-O3 -Wall)
```

Run it from `sts/`, like `assess`: `../sts-fast/assess-fast [-nist] <stream length>`. It asks the same questions. `sts-fast/README.md` lists what changed and every way its behavior differs from `sts/assess`; update that list with any change to behavior.

The code follows the layout of `sts/` (same file names, same globals, same flow), plus `src/patterns.c`. Files that did not need to change are identical to the NIST ones, so `diff -r sts/src sts-fast/src` shows every change. The main structural difference: tests read the bitstream from `epsilonWords`, packed 64 bits per word, not from `epsilon`; `include/externs.h` describes the layout.

`-nist` sets the global `nistMode` and reproduces the NIST code where `sts-fast` corrects it. Without it, OverlappingTemplate uses exact probabilities (SP 800-22 Rev 1a section 3.8) instead of NIST's `Pr()` approximation.

Exit status: 0 after a good run; 1 for usage, an answer file that ends early, or an answer that can't be read; 255 when a file can't be opened. `sts/assess` returns 1 on success and 0 for usage, so a script that runs it must not use `set -e` or `&&` after it.

### Comparing sts-fast with sts

With `-nist` and valid input, `assess-fast` must write the same files under `experiments/`, byte for byte, as `assess`. Every change to `sts-fast` keeps that true. `test/compare.sh` checks it case by case, after both programs are built; CI (`.github/workflows/ci.yml`) runs it on every push to master and every pull request, and `test/compare.sh --full` weekly:

```bash
test/compare.sh          # short cases, about 20 s
test/compare.sh --full   # all cases, including generated inputs (test/make-inputs.py)
```

A new behavior of `assess-fast` that NIST's program lacks belongs in `sts-fast/README.md`, and, if `sts/assess` can't run the case, in the `assess-fast`-only part of `test/compare.sh`. To compare one case by hand:

```bash
cd sts
find experiments -mindepth 2 -type f -delete      # not plain -type f: that deletes the tracked create-dir-script
./assess 100000 <../test/data-pi-all-10-streams.txt >/dev/null
rm -rf /tmp/nist-results && cp -R experiments/AlgorithmTesting /tmp/nist-results
find experiments -mindepth 2 -type f -delete
../sts-fast/assess-fast -nist 100000 <../test/data-pi-all-10-streams.txt >/dev/null
diff -r /tmp/nist-results experiments/AlgorithmTesting
```

Built-in generator k writes to `experiments/<generatorDir[k]>/` instead (answers: `k`, `1`, `0`, `<streams>`). Generators 8 and 9 read uninitialized memory in the NIST build, so their output differs between two runs of `assess`; leave them out of comparisons. n < 1032 crashes `assess` in `computeMetrics()`; test that case on `assess-fast` alone.

For memory errors, build with the sanitizers, then `make -C sts-fast clean` before the normal build:

```bash
make -C sts-fast CC="/usr/bin/gcc -fsanitize=address,undefined -fno-omit-frame-pointer -g"
```

## Code structure

This section describes `sts/`; `sts-fast/` has the same structure.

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

In `sts/`, from the README's "Anomalies" section (`sts-fast` handles the first; `sts-fast/README.md` lists its other fixes):

- Asking for more bits than the input file holds prints "Insufficient data" and then aborts with a double free.
- Generators that fail the tests print `igamc: UNDERFLOW` (from `cephes_igamc()`) many times during a run.
- The SP 800-22 text says the sample data files hold a million bits per stream; they support only 100,000.
