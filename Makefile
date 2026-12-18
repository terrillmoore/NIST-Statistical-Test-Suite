#
# (c) 2026, Roberto A. Foglietta <roberto.foglietta@gmail.com>, MIT license
#

DATASET  = sts/obj sts/experiments/AlgorithmTesting sts/experiments/BBS
DATASET += sts/experiments/CCG sts/experiments/G-SHA1 sts/experiments/LCG
DATASET += sts/experiments/MODEXP sts/experiments/MS sts/experiments/QCG1
DATASET += sts/experiments/QCG2 sts/experiments/XOR

S ?= 100
B ?= 1000000
T ?= 1,2,3,4,5,6,7,8,9,10,11,12,13,14,15
F ?=
D ?= logs

RUNPALL := ./runpall.sh
RUNNER  := ./run-nist-sts.sh
STSDIR  := sts

.PHONY: all clean runpall

all: sts/assess

sts/assess: | $(DATASET)
	make -C sts -j$(shell nproc)
	du -k $@

$(DATASET):
	sh setup.sh

clean:
	make -C sts clean

define check_input_file
	if [ -z "$(1)" ]; then \
		echo "Usage: make runpall F=<file> [S=, B=, T=] [D=]" >&2; \
		exit 2; \
	fi
endef

runpall: sts/assess
	@test -n "$(F)" || { \
    	echo "Usage: make runpall F=<file> [S=, B=, T=] [D=]" >&2; \
    	exit 2; }
	sh "$(RUNPALL)" \
		--sts-dir "$(STSDIR)" \
		--runner "$(RUNNER)" \
		--dir "$(D)" \
		--streams "$(S)" \
		--bits "$(B)" \
		--tests "$(T)" \
		"$(F)"
