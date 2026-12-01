/* Test the /bin/sh redirect in the preload shim: the child is a bundled
   dynamic program, so execve("/bin/sh") is rewritten to the closed ash. */
#include <unistd.h>

extern char **environ;

int
main (void)
{
  char *argv[] = { "sh", "-c", "echo shim-sh-ok", NULL };
  execve ("/bin/sh", argv, environ);
  return 127;
}
