
#include "../include/defs.h"

/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
                   G L O B A L   D A T A  S T R U C T U R E S 
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

extern BitSequence	*epsilon;				// BIT STREAM

/*
 * epsilonWords holds the current bitstream, packed 64 bits per word in
 * big-endian bit order: the first bit of the stream is the most
 * significant bit of word 0. Stream bit i is
 *
 *	(epsilonWords[i / 64] >> (63 - i % 64)) & 1
 *
 * The array has at least (tp.n + 63) / 64 + 1 words. Bits tp.n and above
 * in the last data word are zero, and so is the one word after it. That
 * word is read by the code that combines each word with the next one:
 * bitWindow() (used by LongestRun, NonOverlappingTemplate,
 * ApproximateEntropy, Serial and LinearComplexity), the transition
 * count in Runs, and andShifted() in OverlappingTemplate. No code reads
 * past it.
 *
 * No test reads epsilon. They all work from epsilonWords, some through
 * helpers such as sequenceOnes(), walkSummary() and the window counts
 * in patterns.c. The file readers fill epsilonWords directly. The
 * built-in generators fill epsilon, and nist_test_suite() packs it into
 * epsilonWords. For file input epsilon is never allocated (it stays
 * NULL), so a test that read epsilon would only work with the
 * generators.
 */
extern uint64_t		*epsilonWords;

extern TP			tp;						// TEST PARAMETER STRUCTURE
extern FILE			*stats[NUMOFTESTS+1];	// FILE OUTPUT STREAM
extern FILE			*results[NUMOFTESTS+1];	// FILE OUTPUT STREAM
extern FILE			*freqfp;				// FILE OUTPUT STREAM
extern FILE			*summary;				// FILE OUTPUT STREAM
extern int			testVector[NUMOFTESTS+1];

/* Nonzero after -nist: reproduce the NIST code where sts-fast corrects it
   (OverlappingTemplate uses NIST's approximate Pr() probabilities) */
extern int			nistMode;

extern char	generatorDir[NUMOFGENERATORS][20];
extern char	testNames[NUMOFTESTS+1][32];
