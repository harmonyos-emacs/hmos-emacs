/* Interpreter stand-in for the host-side loader test.

   A #! script names its interpreter on the first line.  When that
   interpreter is a bundle stub, the loader has to resolve the shebang
   itself and start the stubbed program; this program plays that role.
   It prints a marker and exits successfully.

   Copyright (C) 2026 Free Software Foundation, Inc.
   GPLv3 or later.  */

#include <stdio.h>

int
main (int argc, char **argv)
{
  printf ("interp-ok argc=%d\n", argc);
  fflush (stdout);
  return 0;
}
