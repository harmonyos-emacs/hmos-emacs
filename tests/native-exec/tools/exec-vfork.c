/* Test vfork + execvp through the preload interposer.  The shim replaces
   vfork with fork so the child does not share the parent's address space. */
#include <sys/wait.h>
#include <unistd.h>

int
main (void)
{
  pid_t pid = vfork ();
  if (pid == 0)
    {
      char *argv[] = { "hello", "from-vfork", NULL };
      execvp ("hello", argv);
      _exit (127);
    }
  if (pid < 0)
    return 1;
  int status = 0;
  waitpid (pid, &status, 0);
  return WIFEXITED (status) ? WEXITSTATUS (status) : 1;
}
