/* Bundled-ELF signal test: stay alive until killed.

   Copyright (C) 2026 Free Software Foundation, Inc.
   GPLv3 or later.  */

#include <stdio.h>
#include <unistd.h>

int
main (void)
{
  printf ("term ready\n");
  fflush (stdout);
  for (;;)
    pause ();
  return 0;
}
