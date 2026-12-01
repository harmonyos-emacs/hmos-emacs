/* Host-side acceptance test for the bundled ELF loader.

   The HarmonyOS app sandbox refuses execve(2) of app-private files, so
   emacs/src/ohosproc.c maps the program from a signed file and jumps
   to its entry.  That code is ordinary machine independent C, so the
   same path can be exercised on an ordinary Linux host: the stub file
   is a text file, execve(2) rejects it with ENOEXEC just like the app
   sandbox rejects it with EACCES, and the loader takes over.

   The test compiles emacs/src/ohosproc.c unchanged and drives
   ohos_exec_bundled() in a forked child, the same way Emacs does it
   from child_setup().  It therefore checks the real loader, not a
   copy of it.

   Usage: loader-host-test BUNDLE-DIR
   The bundle directory must contain the test libraries and the exec
   interposer; the test writes its stubs there.  */

#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

#include "ohosproc.h"

extern char **environ;

#define MAX_CASES 24

struct test_case
{
  const char *name;
  const char *lib;		/* library named by the stub */
  const char *arg;		/* optional argv[1] */
  const char *expect_out;	/* substring expected on stdout */
  int expect_status;		/* expected exit status of the program */
  int audit;			/* run with the mapping audit enabled */
  int script;			/* run through a #! script, not a stub */
  int dynamic;			/* needs a dynamic interpreter */
  int host_only;		/* meaningless under emulation */
};

static const struct test_case cases[] = {
  { "dynamic-pie",	"libohos_exec_hello.so",		NULL,
    "hello pid=",	0, 0, 0, 1, 0 },
  { "dynamic-pie-args",	"libohos_exec_hello.so",		"one two",
    "argv[1]=one",	0, 0, 0, 1, 0 },
  { "dynamic-pie-env",	"libohos_exec_hello.so",		NULL,
    "env=host-value",	0, 0, 0, 1, 0 },
  { "static",		"libohos_exec_hello_static.so",	NULL,
    "hello pid=",	0, 0, 0, 0, 0 },
  { "static-pie",	"libohos_exec_hello_pie.so",	NULL,
    "hello pid=",	0, 0, 0, 0, 0 },
  { "dynamic-nopie",	"libohos_exec_hello_nopie.so",	NULL,
    "hello pid=",	0, 0, 0, 1, 0 },
  { "exit-code",	"libohos_exec_exit.so",		"7",
    NULL,		7, 0, 0, 0, 0 },
  { "shebang",		"libohos_exec_interp.so",	NULL,
    "interp-ok",	0, 0, 1, 0, 0 },
  { "audit",		"libohos_exec_hello.so",		NULL,
    "hello pid=",	0, 1, 0, 0, 1 },
  /* Failures: the loader must refuse these with a clear errno.  */
  { "not-an-elf",	"notanelf.so",			NULL,
    NULL,		127 + ENOEXEC, 0, 0, 0, 0 },
  { "bad-lib-name",	"libnotallowed.so",		NULL,
    NULL,		127 + ENOEXEC, 0, 0, 0, 0 },
  { "lib-missing",	"libohos_exec_absent.so",	NULL,
    NULL,		127 + ENOENT, 0, 0, 0, 0 },
  { "rwx-segment",	"libohos_exec_rwx.so",		NULL,
    NULL,		127 + ENOEXEC, 0, 0, 0, 0 },
};

static int failures;

static void
write_stub (const char *dir, const char *lib, char *path, size_t size)
{
  snprintf (path, size, "%s/stub-%s", dir, lib);
  FILE *f = fopen (path, "w");
  if (!f)
    {
      fprintf (stderr, "cannot write stub %s: %s\n", path, strerror (errno));
      exit (2);
    }
  fprintf (f, "OHOS-BUNDLE/1\n%s\n", lib);
  fclose (f);
}

/* Write a #! script whose interpreter is a bundle stub.  The kernel
   cannot run it (the interpreter is not a binary), so the loader has to
   resolve the shebang itself and start the stubbed interpreter.  */
static void
write_script (const char *dir, const char *lib, char *path, size_t size)
{
  char stub[1024];
  write_stub (dir, lib, stub, sizeof stub);
  snprintf (path, size, "%s/script-%s", dir, lib);
  FILE *f = fopen (path, "w");
  if (!f)
    {
      fprintf (stderr, "cannot write script %s: %s\n", path, strerror (errno));
      exit (2);
    }
  fprintf (f, "#!%s\n", stub);
  fclose (f);
}

/* Run one case in a forked child and compare the result.  */
static void
run_case (const char *dir, const struct test_case *tc)
{
  char stub[1024];
  char outfile[1024];
  snprintf (outfile, sizeof outfile, "%s/out-%s", dir, tc->name);
  if (tc->script)
    write_script (dir, tc->lib, stub, sizeof stub);
  else
    write_stub (dir, tc->lib, stub, sizeof stub);

  char *argv[3];
  int argc = 0;
  argv[argc++] = stub;
  if (tc->arg)
    argv[argc++] = (char *) tc->arg;
  argv[argc] = NULL;

  char env0[] = "OHOS_BUNDLED_TEST=host-value";
  char env1[1024];
  snprintf (env1, sizeof env1, "EMACS_OHOS_BUNDLE_LIBS=%s", dir);
  char env2[] = "EMACS_OHOS_LOADER_AUDIT=1";
  char *envp[8];
  int envc = 0;
  envp[envc++] = env0;
  envp[envc++] = env1;
  if (tc->audit)
    envp[envc++] = env2;
  envp[envc] = NULL;

  fflush (stdout);
  fflush (stderr);
  pid_t pid = fork ();
  if (pid < 0)
    {
      fprintf (stderr, "fork failed: %s\n", strerror (errno));
      exit (2);
    }
  if (pid == 0)
    {
      int fd = open (outfile, O_WRONLY | O_CREAT | O_TRUNC, 0600);
      if (fd >= 0)
	{
	  dup2 (fd, 1);
	  close (fd);
	}
      int err = ohos_exec_bundled (argv, envp);
      /* Only reached when the loader could not start the program.  */
      _exit (127 + err);
    }

  int status = 0;
  waitpid (pid, &status, 0);
  int code = WIFEXITED (status) ? WEXITSTATUS (status) : -1;

  char out[8192];
  out[0] = '\0';
  int fd = open (outfile, O_RDONLY);
  if (fd >= 0)
    {
      ssize_t n = read (fd, out, sizeof out - 1);
      if (n > 0)
	out[n] = '\0';
      close (fd);
    }

  int ok = (code == tc->expect_status);
  if (ok && tc->expect_out && !strstr (out, tc->expect_out))
    ok = 0;
  if (!ok)
    {
      failures++;
      printf ("FAIL %-18s status=%d expected=%d out=%.120s\n",
	      tc->name, code, tc->expect_status, out);
    }
  else
    printf ("PASS %-18s status=%d\n", tc->name, code);
}

int
main (int argc, char **argv)
{
  int static_only = 0;
  const char *dir = NULL;
  for (int i = 1; i < argc; i++)
    {
      if (strcmp (argv[i], "--static-only") == 0)
	static_only = 1;
      else
	dir = argv[i];
    }
  if (!dir)
    {
      fprintf (stderr, "usage: %s [--static-only] BUNDLE-DIR\n", argv[0]);
      return 2;
    }

  /* The loader looks the bundle libraries up in this directory.  */
  setenv ("EMACS_OHOS_BUNDLE_LIBS", dir, 1);

  unsigned total = 0;
  for (unsigned i = 0; i < sizeof cases / sizeof cases[0]; i++)
    {
      if (static_only && (cases[i].dynamic || cases[i].host_only))
	continue;
      total++;
      run_case (dir, &cases[i]);
    }

  printf ("SUMMARY host-loader pass=%u fail=%d\n", total - failures, failures);
  return failures ? 1 : 0;
}
