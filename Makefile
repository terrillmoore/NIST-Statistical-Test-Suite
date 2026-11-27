#
# (c) 2026, Roberto A. Foglietta <roberto.foglietta@gmail.com>, MIT license
#

DATASET  = sts/obj sts/experiments/AlgorithmTesting sts/experiments/BBS
DATASET += sts/experiments/CCG sts/experiments/G-SHA1 sts/experiments/LCG
DATASET += sts/experiments/MODEXP sts/experiments/MS sts/experiments/QCG1
DATASET += sts/experiments/QCG2 sts/experiments/XOR

.PHONY: all clean

all: sts/assess 

sts/assess: | $(DATASET)
	make -C sts -j$(nproc)
	du -k $@

$(DATASET):
	sh setup.sh

clean:
	make -C sts clean
