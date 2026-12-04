# sts-fast

`assess-fast` is a faster version of `assess` from `../sts` (sts-2.1.2, the NIST SP 800-22 statistical test suite). For valid input it writes the same files under `experiments/`, byte for byte, as the NIST code, and it needs much less CPU time to do it. On our test runs it used about 1/200 of the CPU time of `../sts/assess` as built by its makefile, which passes no optimization flag, and about 1/90 of the same NIST sources built with `-O2`.

The sources started as a copy of `../sts`. Files that did not need to change are identical to their NIST counterparts, so `diff -r ../sts/src src`, `diff -r ../sts/include include` and `diff ../sts/makefile makefile` show every change.

## Building and running

Run `../setup.sh` once after checkout (it creates `obj/` here), then say `make` in this directory. That builds `assess-fast` here. Like the NIST program, it reads `templates/` and writes to `experiments/` relative to the current directory, so run it from `../sts`:

```console
$ cd ../sts
$ ../sts-fast/assess-fast 100000 <../test/data-pi-all-10-streams.txt
```

The prompts, the answers it accepts and the files it writes are the same as for `../sts/assess`.

## What changed

- Each stream is kept as packed 64-bit words (the layout is described in `include/externs.h`). The binary reader loads a whole stream with one `fread`; the ASCII reader parses a buffer instead of calling `fscanf` once per bit.
- Frequency, BlockFrequency and Runs count with popcounts, and LongestRunOfOnes scans 64 bits at a time. CumulativeSums and both RandomExcursions tests share one computation of the random walk (`walkSummary()` in `src/utilities.c`).
- Rank computes GF(2) ranks on packed rows. The original elimination always returns the true rank (the argument is in a comment in `src/matrix.c`), so the counts are the same.
- Serial and ApproximateEntropy count all m-bit windows of a stream in one pass, and so does NonOverlappingTemplate when m <= 20 and no template can overlap itself (true of every file in `templates/`); otherwise it uses the NIST scan. The template file is read once per run, with the same `fseek` skipping as before.
- LinearComplexity runs Berlekamp-Massey bit-sliced over 64 blocks at a time.
- The FFT keeps the arithmetic of the original routines for every element, so the spectrum is bit-identical. It does each radix-5 stage in one sweep and, when n is made of factors 4 and 5 only with at least one 4 (1,000,000 is, 100,000 is not), handles two groups per pass. Setup (factors, twiddles, buffers) happens once per run.
- The post-processing writes each `data<k>.txt` in one go and keeps the values in memory for the final report. The NIST code reopens every `data<k>.txt` once per sequence to append one line, then reads the files back.
- The makefile builds with `-O3`.
- `generators.c` and `genutils.c` only have fixes for compiler warnings, which don't change what the generators compute.

Every floating-point value that ends up in an output file is computed with the original expressions in the original order, except in two places where a comment in the source shows that a shortcut gives the same double (Serial's sum of squares and the DFT threshold test), so the p-values print the same. The build uses no `-ffast-math`, no `-march` and no threads.

## Behaviour that differs from ../sts

`assess-fast` returns 0 after a good run and 1 for the usage message, where `../sts/assess` returns 1 and 0. It also returns 1 when the input file runs out before the last stream, after writing the output files as described below. Both programs exit with status 255 when they can't open the input file or an output file.

The other differences only show up on input that the NIST code cannot handle:

- An ASCII file shorter than n x N no longer aborts with a double free. It prints the same "insufficient data" message, stops reading, and still writes the output files, as the NIST code already does for a short binary file. The streams that were not read take the last p-value read, so the final report of such a run is meaningless.
- RandomExcursions no longer writes past its cycle array when a stream has too many cycles.
- When a test writes fewer p-values than expected (for example Universal with n < 387,840), the missing values repeat the last one read, as in the NIST code, but no uninitialised value reaches the `data<k>.txt` files or the final report (0 is used when nothing was read).
- Characters other than 0 and 1 in ASCII input are skipped. The NIST reader stores the digits 2-9 as they are (`freq.txt` counts them as ones), and at the first letter it stops consuming input, so every remaining bit repeats the last one read.
- For very large block sizes, Serial and ApproximateEntropy may report "Insufficient memory" for different m than the NIST code: the counts here take less memory, and m > 30 (Serial) and m > 29 (ApproximateEntropy) are refused outright.
- When an answer to one of the questions can't be read (the answers end early or one isn't a number), the program stops with status 1. The NIST program ignores the failure and goes on with whatever value the variable held, which can mean asking the same question forever.
- A template file that is too short is treated like a missing one, so NonOverlappingTemplate is skipped with the same message. The NIST code repeats the last bit it read.
- A nan p-value no longer crashes the final report. OverlappingTemplate gives nan for every stream when n < 1032, and LinearComplexity when n is less than its block length M. Such values are left out of the test's row, the way the RandomExcursions tests leave out the streams they don't apply to, so a test with only nan values shows `----` and `------`.

## How it was checked

Every output file of this build was compared with the NIST build's on more than 1,500 runs: each test alone, in groups and all 15 together, binary and ASCII input (NIST-style lines, one long line, tabs, CRLF), n from a few bits to about 2.1 million, 1 to 20 streams, and parameter values across the usual ranges, on input from `/dev/urandom`, weak generators (LCGs, a 16-bit LFSR, MT19937, a biased source), compressed files, executables and the NIST sample data. All of them were identical. valgrind found no errors on a sample of these runs. Built-in generators 1-7 give the same files as before. Micali-Schnorr and SHA-1 (generators 8 and 9) can't be compared this way, because their output already differs between two runs of the NIST build (both read uninitialised memory). The NIST DFT test reads `X[n]`, one double past the end of its array, when n is even, and that read is gone here. All of this was done on x86-64 with gcc 14.
