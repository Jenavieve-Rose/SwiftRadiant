/* SPDX-License-Identifier: GPL-2.0-or-later
 *
 * Included before every C file of id's tools (Reference/build.py).
 *
 * The tools were written for computers where `long` has 32 bits. Their MD4 digests and image headers depend on
 * it, so on a 64-bit Mac they would give other results. The system's headers come first, so only id's own code
 * sees the change.
 */
#include <sys/stat.h>
#include <sys/time.h>
#include <sys/types.h>
#include <assert.h>
#include <ctype.h>
#include <errno.h>
#include <fcntl.h>
#include <float.h>
#include <limits.h>
#include <math.h>
#include <pthread.h>
#include <setjmp.h>
#include <stdarg.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <time.h>
#include <unistd.h>

#define long int

/* q_shared.h has a section for each system. Its Mac OS X section is for PowerPC, whose byte order is the reverse
 * of this Mac's, so bspc is compiled as its makefile does it for Linux. */
#ifdef LINUX
#define __linux__ 1
#endif
