/* Test tool for the LD_PRELOAD exec layer: this dynamic bundled program
   calls execvp("hello"), which must be mapped by libohos_exec_preload.so
   rather than rejected by the app sandbox.  */
#include <stdio.h>
#include <unistd.h>

int
main (void)
{
  char *argv[] = { "hello", "from-parent", NULL };
  execvp ("hello", argv);
  perror ("execvp");
  return 127;
}
