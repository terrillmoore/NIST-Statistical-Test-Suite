/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
              O P E R A T I N G  S Y S T E M  I N T E R F A C E
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

/* Each function has one implementation per system: src/nist_os_posix.c for POSIX systems,
   src/nist_os_windows.c for Windows. Build exactly one of them. */

#include <stdio.h>

/* The file descriptor of a stdio stream */
int		nist_fileno(FILE *fp);

/* Nonzero when file descriptor fd is a terminal */
int		nist_isatty(int fd);
