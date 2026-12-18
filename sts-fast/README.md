# sts-fast

`assess-fast` is a faster version of `assess` from `../sts` (sts-2.1.2, the NIST SP 800-22 statistical test suite). It needs much less CPU time. By default it corrects the probabilities that the OverlappingTemplate test uses (see below). With `-nist` it uses the NIST code's probabilities, and for valid input it then writes the same files under `experiments/`, byte for byte, as the NIST code. On our test runs it used about 1/200 of the CPU time of `../sts/assess` as built by its makefile, which passes no optimization flag, and about 1/90 of the same NIST sources built with `-O2`.

The sources started as a copy of `../sts`. Files that did not need to change are identical to their NIST counterparts, so `diff -r ../sts/src src`, `diff -r ../sts/include include` and `diff ../sts/makefile makefile` show every change.

## Building and running

Run `../setup.sh` once after checkout (it creates `obj/` here), then say `make` in this directory. That builds `assess-fast` here. Like the NIST program, it reads `templates/` and writes to `experiments/` relative to the current directory, so run it from `../sts`:

```console
$ cd ../sts
$ ../sts-fast/assess-fast 100000 <../test/data-pi-all-10-streams.txt
```

To reproduce the NIST code's output, give `-nist` before the stream length:

```console
$ ../sts-fast/assess-fast -nist 100000 <../test/data-pi-all-10-streams.txt
```

The prompts are the same as for `../sts/assess`. The answers are read without `scanf`, in this format:

- An answer is a token: a run of bytes other than white space (space, tab, newline, CR, vertical tab, form feed). Any amount of white space, blank lines included, separates answers, so the answers may be one per line, all on one line, or in a file with CRLF line ends.
- A number is an optional sign and one or more decimal digits, the whole token, and must fit in an `int`. `12` is the number 12; the NIST program reads the one-digit menus (the parameter menu and the input format) with `%1d`, which takes `12` as 1 followed by 2.
- The input file name is one token, of any length. Any byte other than white space and NUL may appear in it. The NIST program copies it into a 200-byte buffer without a length check.
- The test mask is 15 digits, each 0 or 1. White space other than a newline may appear between the digits (`1 0 1 ...`), but the mask must be on one line, and white space or the end of the input must follow it.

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

Apart from the OverlappingTemplate probabilities described below, every floating-point value that ends up in an output file is computed with the original expressions in the original order, except in two places where a comment in the source shows that a shortcut gives the same double (Serial's sum of squares and the DFT threshold test), so the p-values print the same. The build uses no `-ffast-math`, no `-march` and no threads.

## Behaviour that differs from ../sts

Without `-nist`, the OverlappingTemplate test uses the exact probabilities of 0, 1, 2, 3, 4 and 5 or more matches of m ones in a block of 1032 random bits. SP 800-22 Rev 1a (section 3.8) gives these for m = 9: 0.364091, 0.185659, 0.139381, 0.100571, 0.070432 and 0.139865, from K. Hamano and T. Kaneko, "The Correction of the Overlapping Template Matching Test Included in NIST Randomness Test Suite", IEICE Trans. Fundamentals E90-A(9), 2007, pp. 1788-1792. The NIST code still computes them with `Pr()`, a compound Poisson approximation that ignores the ends of the block and the 0 that must separate two runs of ones; it gives 0.367879, 0.183940, 0.137955, 0.099634, 0.069935 and 0.140657. Because the error is the same for every block, it grows with the number of blocks, and long streams from a good generator fail the test too often. `exactProbabilities()` in `src/overlappingTemplateMatchings.c` computes the exact values for any m from 1 to 1032 by following the trailing run of ones and the match count bit by bit; for m = 9 it gives the Rev 1a values. It uses only additions and halvings, so the values don't depend on libm. For m outside that range the test falls back to `Pr()`, as with `-nist`. Roberto A. Foglietta (@robang74) pointed out the error in [#19](https://github.com/terrillmoore/NIST-Statistical-Test-Suite/pull/19).

`assess-fast` returns 0 after a good run and 1 for the usage message, where `../sts/assess` returns 1 and 0. It also returns 1 when the input file runs out before the last stream, after writing the output files as described below. Both programs exit with status 255 when they can't open the input file or an output file.

The other differences only show up on input that the NIST code cannot handle:

- An ASCII file shorter than n x N no longer aborts with a double free. It prints the same "insufficient data" message, stops reading, and still writes the output files, as the NIST code already does for a short binary file. The streams that were not read take the last p-value read, so the final report of such a run is meaningless.
- RandomExcursions no longer writes past its cycle array when a stream has too many cycles.
- When a test writes fewer p-values than expected (for example Universal with n < 387,840), the missing values repeat the last one read, as in the NIST code, but no uninitialised value reaches the `data<k>.txt` files or the final report (0 is used when nothing was read).
- Characters other than 0 and 1 in ASCII input are skipped. The NIST reader stores the digits 2-9 as they are (`freq.txt` counts them as ones), and at the first letter it stops consuming input, so every remaining bit repeats the last one read.
- For very large block sizes, Serial and ApproximateEntropy may report "Insufficient memory" for different m than the NIST code: the counts here take less memory, and m > 30 (Serial) and m > 29 (ApproximateEntropy) are refused outright.
- When an answer doesn't follow the format above, or the answers end early, the program says why and stops with status 1. The NIST program ignores a failed read and goes on with whatever value the variable held, which can mean asking the same question forever.
- The answer to "apply all of the statistical tests" and the input format must each be 0 or 1. The NIST program treats any other answer to the first as 0, and given any other input format it reads no data. An out-of-range number for any menu (the generator, "all tests", the parameter menu or the input format) is an error when the answers come from a file or a pipe. When stdin is a terminal, the program says the number is out of range and asks again, as the NIST program does for the generator and parameter menus.
- A template file that is too short is treated like a missing one, so NonOverlappingTemplate is skipped with the same message. The NIST code repeats the last bit it read.
- A nan p-value no longer crashes the final report. OverlappingTemplate gives nan for every stream when n < 1032, and LinearComplexity when n is less than its block length M. Such values are left out of the test's row, the way the RandomExcursions tests leave out the streams they don't apply to, so a test with only nan values shows `----` and `------`.

## How it was checked

Every output file of this build, using the NIST probabilities (`-nist`), was compared with the NIST build's on more than 1,500 runs: each test alone, in groups and all 15 together, binary and ASCII input (NIST-style lines, one long line, tabs, CRLF), n from a few bits to about 2.1 million, 1 to 20 streams, and parameter values across the usual ranges, on input from `/dev/urandom`, weak generators (LCGs, a 16-bit LFSR, MT19937, a biased source), compressed files, executables and the NIST sample data. All of them were identical. valgrind found no errors on a sample of these runs. Built-in generators 1-7 give the same files as before. Micali-Schnorr and SHA-1 (generators 8 and 9) can't be compared this way, because their output already differs between two runs of the NIST build (both read uninitialised memory). The NIST DFT test reads `X[n]`, one double past the end of its array, when n is even, and that read is gone here. All of this was done on x86-64 with gcc 14.
