/* Bundled-ELF exit status test: exit with the status given as argv[1].

   Copyright (C) 2026 Free Software Foundation, Inc.
   GPLv3 or later.  */

#include <stdlib.h>

int
main (int argc, char **argv)
{
  return argc > 1 ? atoi (argv[1]) : 0;
}
