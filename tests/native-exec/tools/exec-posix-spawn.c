/* Test posix_spawnp through the preload shim. */
#include <spawn.h>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

int
main (void)
{
  char *argv[] = { "hello", "from-posix-spawn", NULL };
  pid_t pid;
  int rc = posix_spawnp (&pid, "hello", NULL, NULL, argv, environ);
  if (rc)
    return rc;
  int status = 0;
  waitpid (pid, &status, 0);
  return WIFEXITED (status) ? WEXITSTATUS (status) : 1;
}
