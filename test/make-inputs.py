#!/usr/bin/env python3
#
# Module: make-inputs.py
#
# Function:
#	Write the generated input files that test/compare.sh --full uses.
#
# Copyright and license info:
#	See accompanying LICENSE.md file.
#
# Description:
#	make-inputs.py DIR writes these files into DIR. Each comes from a
#	fixed seed or a fixed register state, so every run gets the same
#	bits.
#
#	random.bin	1,250,000 bytes from Python's Mersenne Twister, seed 1
#	biased.bin	1,250,000 bytes in which each bit is 1 with
#			probability 0.52 (seed 2)
#	lfsr16.txt	1,000,000 ASCII digits from a 16-bit Fibonacci LFSR
#			(taps 16, 14, 13, 11; start 0xACE1), with CRLF after
#			every 100 digits
#

import os
import random
import sys


def write_random(path):
    rng = random.Random(1)
    with open(path, "wb") as f:
        f.write(rng.getrandbits(8 * 1_250_000).to_bytes(1_250_000, "little"))


def write_biased(path):
    rng = random.Random(2)
    out = bytearray(1_250_000)
    for i in range(len(out)):
        byte = 0
        for _ in range(8):
            byte = (byte << 1) | (rng.random() < 0.52)
        out[i] = byte
    with open(path, "wb") as f:
        f.write(out)


def write_lfsr16(path):
    state = 0xACE1
    digits = []
    for _ in range(1_000_000):
        bit = ((state >> 0) ^ (state >> 2) ^ (state >> 3) ^ (state >> 5)) & 1
        state = (state >> 1) | (bit << 15)
        digits.append("1" if state & 1 else "0")
    text = "".join(digits)
    with open(path, "wb") as f:
        for i in range(0, len(text), 100):
            f.write(text[i:i + 100].encode("ascii") + b"\r\n")


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: make-inputs.py DIR")
    directory = sys.argv[1]
    os.makedirs(directory, exist_ok=True)
    write_random(os.path.join(directory, "random.bin"))
    write_biased(os.path.join(directory, "biased.bin"))
    write_lfsr16(os.path.join(directory, "lfsr16.txt"))


if __name__ == "__main__":
    main()
