/* Bundled-ELF stdout/stderr separation test.

   Copyright (C) 2026 Free Software Foundation, Inc.
   GPLv3 or later.  */

#include <unistd.h>

int
main (void)
{
  write (1, "out-line\n", 9);
  write (2, "err-line\n", 9);
  return 0;
}
