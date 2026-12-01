/* Bundled-ELF child-process test: fork/exec a system binary and
   fork another bundled ELF through the shell.

   Copyright (C) 2026 Free Software Foundation, Inc.
   GPLv3 or later.  */

#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>
#include <sys/wait.h>
#include <errno.h>

static int
run (char *const argv[])
{
  pid_t pid = fork ();
  if (pid == 0)
    {
      execv (argv[0], argv);
      _exit (127);
    }
  if (pid < 0)
    return -1;
  int st = 0;
  if (waitpid (pid, &st, 0) != pid)
    return -2;
  return WIFEXITED (st) ? WEXITSTATUS (st) : -WTERMSIG (st);
}

int
main (void)
{
  char *echo[] = { "/system/bin/echo", "child-exec-ok", NULL };
  char *sh[] = { "/system/bin/sh", "-c", "echo shell-child-ok", NULL };
  printf ("spawn echo rc=%d\n", run (echo));
  printf ("spawn sh rc=%d\n", run (sh));
  fflush (stdout);
  return 0;
}
