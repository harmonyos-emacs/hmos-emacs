/* Bundled-ELF smoke test: arguments, environment and working directory.

   Copyright (C) 2026 Free Software Foundation, Inc.
   GPLv3 or later.  */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int
main (int argc, char **argv)
{
  printf ("hello pid=%d argc=%d\n", (int) getpid (), argc);
  for (int i = 0; i < argc; i++)
    printf ("argv[%d]=%s\n", i, argv[i]);
  const char *env = getenv ("OHOS_BUNDLED_TEST");
  printf ("env=%s\n", env ? env : "(unset)");
  char cwd[512];
  if (getcwd (cwd, sizeof cwd))
    printf ("cwd=%s\n", cwd);
  fflush (stdout);
  return 0;
}
