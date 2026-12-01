/* Bundled-ELF async test: sleep for the given number of seconds.

   Copyright (C) 2026 Free Software Foundation, Inc.
   GPLv3 or later.  */

#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

int
main (int argc, char **argv)
{
  int secs = argc > 1 ? atoi (argv[1]) : 5;
  printf ("sleep start %d\n", secs);
  fflush (stdout);
  while (secs-- > 0)
    sleep (1);
  printf ("sleep done\n");
  fflush (stdout);
  return 0;
}
