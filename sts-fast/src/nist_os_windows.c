/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
              O P E R A T I N G  S Y S T E M  I N T E R F A C E :  W I N D O W S
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

#ifndef _WIN32
#error "nist_os_windows.c is for Windows; build nist_os_posix.c on POSIX systems"
#endif

#include <stdio.h>
#include <io.h>
#include "../include/nist_os.h"

int
nist_fileno(FILE *fp)
{
	return _fileno(fp);
}

int
nist_isatty(int fd)
{
	return _isatty(fd);
}
