/* LD_PRELOAD exec interposer for bundled HAP tools.
 *
 * The HarmonyOS app sandbox rejects execve of app-private files.  The
 * loader in ohos_exec.c maps a signed HAP library and jumps to its entry
 * in the current (forked) child.  This shim makes that loader the libc
 * exec boundary for every dynamic bundled process, so a tool's children
 * (shell, git helpers, editors, scripts) resolve the runtime/libexec
 * repository instead of the kernel's execve.
 */
#define _GNU_SOURCE 1

#include <dlfcn.h>
#include <spawn.h>
#include <errno.h>
#include <fcntl.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <signal.h>
#include <stdarg.h>
#include <unistd.h>

#define OHOS_MAX 512
#define OHOS_PRELOAD_LIB \
  "/data/storage/el1/bundle/libs/arm64/libohos_exec_preload.so"

extern char **environ;
extern int ohos_exec_read_stub (const char *, char *, size_t);
extern int ohos_exec_run_lib (const char *, char *const[], char *const[]);

typedef int (*execve_fn) (const char *, char *const[], char *const[]);
typedef int (*fexecve_fn) (int, char *const[], char *const[]);
typedef pid_t (*vfork_fn) (void);
typedef int (*posix_spawn_fn) (pid_t *, const char *,
			       const posix_spawn_file_actions_t *,
			       const posix_spawnattr_t *,
			       char *const[], char *const[]);

static execve_fn real_execve;
static long (*real_syscall)(long, ...);
static fexecve_fn real_fexecve;
static vfork_fn real_vfork;
static posix_spawn_fn real_posix_spawn;
static posix_spawn_fn real_posix_spawnp;

__attribute__ ((constructor)) static void
ohos_preload_init (void)
{
  real_execve = (execve_fn) dlsym (RTLD_NEXT, "execve");
  real_fexecve = (fexecve_fn) dlsym (RTLD_NEXT, "fexecve");
  real_vfork = (vfork_fn) dlsym (RTLD_NEXT, "vfork");
  real_posix_spawn = (posix_spawn_fn) dlsym (RTLD_NEXT, "posix_spawn");
  real_posix_spawnp = (posix_spawn_fn) dlsym (RTLD_NEXT, "posix_spawnp");
  real_syscall = (long (*)(long, ...)) dlsym (RTLD_NEXT, "syscall");
}

static size_t
copy_string (char *dst, size_t cap, const char *s)
{
  size_t n = 0;
  if (s)
    while (s[n] && n + 1 < cap)
      {
        dst[n] = s[n];
        n++;
      }
  dst[n] = '\0';
  return n;
}

static int
search_path (const char *file, char *out, size_t cap)
{
  const char *lists[2] = { getenv ("PATH"), getenv ("EMACSPATH") };
  for (int l = 0; l < 2; l++)
    {
      const char *p = lists[l];
      while (p && *p)
        {
          const char *end = strchr (p, ':');
          size_t n = end ? (size_t) (end - p) : strlen (p);
          if (n + strlen (file) + 2 > cap)
            return 0;
          if (n)
            {
              memcpy (out, p, n);
              out[n] = '/';
              copy_string (out + n + 1, cap - n - 1, file);
            }
          else
            {
              char cwd[OHOS_MAX];
              if (!getcwd (cwd, sizeof cwd))
                return 0;
              copy_string (out, cap, cwd);
              size_t cl = strlen (out);
              if (cl + strlen (file) + 2 > cap)
                return 0;
              out[cl] = '/';
              copy_string (out + cl + 1, cap - cl - 1, file);
            }
          if (access (out, X_OK) == 0)
            return 1;
          if (!end)
            break;
          p = end + 1;
        }
    }
  return 0;
}

/* Resolve PATH the way execvp would, and redirect /bin/sh to the closed
   ash implementation when it exists.  */
static int
ohos_resolve (const char *path, char *out, size_t cap)
{
  if (!path || !path[0])
    return 0;
  if (!strcmp (path, "/bin/sh") || !strcmp (path, "/system/bin/sh"))
    {
      const char *home = getenv ("HOME");
      if (home)
        {
          const char *slash = strrchr (home, '/');
          if (slash)
            {
              size_t n = (size_t) (slash - home);
              if (n + sizeof "/libexec/ash" <= cap)
                {
                  memcpy (out, home, n);
                  copy_string (out + n, cap - n, "/libexec/ash");
                  if (access (out, X_OK) == 0)
                    return 1;
                }
            }
        }
    }
  if (path[0] == '/')
    {
      copy_string (out, cap, path);
      return 1;
    }
  if (strchr (path, '/'))
    {
      char cwd[OHOS_MAX];
      if (!getcwd (cwd, sizeof cwd))
        return 0;
      size_t cl = strlen (cwd);
      if (cl + strlen (path) + 2 > cap)
        return 0;
      copy_string (out, cap, cwd);
      out[cl] = '/';
      copy_string (out + cl + 1, cap - cl - 1, path);
      return 1;
    }
  return search_path (path, out, cap);
}

static char **
clean_env (char *const envp[], char *clean[], size_t cap)
{
  size_t n = 0;
  for (size_t i = 0; envp && envp[i] && n + 2 < cap; i++)
    {
      if (strncmp (envp[i], "LD_PRELOAD=", 11) == 0
          || strncmp (envp[i], "LD_LIBRARY_PATH=", 16) == 0)
        continue;
      clean[n++] = envp[i];
    }
  clean[n] = NULL;
  return clean;
}

static int
run_bundle (const char *path, char *const argv[], char *const envp[])
{
  char lib[128];
  if (!ohos_exec_read_stub (path, lib, sizeof lib))
    return 0;

  /* Keep the shim in the target's environment: its children need the
     same exec interposer.  */
  char *env[256];
  size_t n = 0;
  for (size_t i = 0; envp && envp[i] && n + 3 < 256; i++)
    {
      if (strncmp (envp[i], "LD_PRELOAD=", 11) == 0)
        continue;
      env[n++] = envp[i];
    }
  env[n++] = "LD_PRELOAD=" OHOS_PRELOAD_LIB;
  env[n] = NULL;
  int err = ohos_exec_run_lib (lib, argv, env);
  errno = err;
  return -1;
}

static int
exec_system (const char *path, char *const argv[], char *const envp[])
{
  char *clean[256];
  return real_execve (path, argv, clean_env (envp, clean, 256));
}

/* OHOS seccomp kills io_uring_setup instead of returning ENOSYS.
   Return ENOSYS so libuv falls back to its epoll/threadpool path. */
long
syscall (long number, ...)
{
  if (number == 425)
    {
      errno = ENOSYS;
      return -1;
    }
  va_list ap;
  va_start (ap, number);
  unsigned long a1 = va_arg (ap, unsigned long);
  unsigned long a2 = va_arg (ap, unsigned long);
  unsigned long a3 = va_arg (ap, unsigned long);
  unsigned long a4 = va_arg (ap, unsigned long);
  unsigned long a5 = va_arg (ap, unsigned long);
  unsigned long a6 = va_arg (ap, unsigned long);
  va_end (ap);
  if (real_syscall)
    return real_syscall (number, a1, a2, a3, a4, a5, a6);
  errno = ENOSYS;
  return -1;
}

int
execve (const char *path, char *const argv[], char *const envp[])
{
  char resolved[OHOS_MAX];
  const char *target = ohos_resolve (path, resolved, sizeof resolved)
    ? resolved : path;
  int rc = run_bundle (target, argv, envp);
  if (rc)
    return rc;
  return exec_system (target, argv, envp);
}

int
execv (const char *path, char *const argv[])
{
  return execve (path, argv, environ);
}

int
execvp (const char *file, char *const argv[])
{
  return execve (file, argv, environ);
}

int
execvpe (const char *file, char *const argv[], char *const envp[])
{
  return execve (file, argv, envp);
}

int
fexecve (int fd, char *const argv[], char *const envp[])
{
  if (real_fexecve)
    return real_fexecve (fd, argv, envp);
  return ENOSYS;
}

/* posix_spawn may use clone/vfork internally and bypass execve(2)
   interposition.  Implement the common NULL-actions/NULL-attr case on
   fork + our execve wrapper; fall back for the rare non-NULL case.  */
static int
spawn_common (pid_t *pid, const char *file, char *const argv[],
	      char *const envp[], int search)
{
  (void) search;
  pid_t child = fork ();
  if (child < 0)
    return errno;
  if (child == 0)
    {
      if (search)
	execvpe (file, argv, envp);
      else
	execve (file, argv, envp);
      _exit (127);
    }
  if (pid)
    *pid = child;
  return 0;
}

int
posix_spawn (pid_t *pid, const char *path,
	     const posix_spawn_file_actions_t *fa,
	     const posix_spawnattr_t *attr,
	     char *const argv[], char *const envp[])
{
  if ((fa || attr) && real_posix_spawn)
    return real_posix_spawn (pid, path, fa, attr, argv, envp);
  return spawn_common (pid, path, argv, envp, 0);
}

int
posix_spawnp (pid_t *pid, const char *file,
	      const posix_spawn_file_actions_t *fa,
	      const posix_spawnattr_t *attr,
	      char *const argv[], char *const envp[])
{
  if ((fa || attr) && real_posix_spawnp)
    return real_posix_spawnp (pid, file, fa, attr, argv, envp);
  return spawn_common (pid, file, argv, envp, 1);
}

/* A vfork child shares the parent's address space; mapping a new image
   there would corrupt the parent.  Use fork for the interposed layer.  */
pid_t
vfork (void)
{
  if (real_vfork)
    return fork ();
  return fork ();
}
