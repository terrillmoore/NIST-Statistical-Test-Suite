/* * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * *
              O P E R A T I N G  S Y S T E M  I N T E R F A C E :  P O S I X
 * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * * */

#ifdef _WIN32
#error "nist_os_posix.c is for POSIX systems; build nist_os_windows.c on Windows"
#endif

#include <stdio.h>
#include <unistd.h>
#include "../include/nist_os.h"

int
nist_fileno(FILE *fp)
{
	return fileno(fp);
}

int
nist_isatty(int fd)
{
	return isatty(fd);
}
