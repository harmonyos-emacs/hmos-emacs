/* Small libc compatibility functions absent from the OHOS musl sysroot.
   Used only by the dynamic busybox build; busybox's applets still run
   with the normal libc for everything else.  */
#include <signal.h>
#include <stdint.h>
#include <string.h>

long
gethostid (void)
{
  return 0;
}

int
strverscmp (const char *a, const char *b)
{
  /* Adequate for busybox's sort/ls: compare digit runs numerically.  */
  while (*a && *b)
    {
      if (*a >= '0' && *a <= '9' && *b >= '0' && *b <= '9')
        {
          unsigned long x = 0, y = 0;
          while (*a >= '0' && *a <= '9') x = x * 10 + (*a++ - '0');
          while (*b >= '0' && *b <= '9') y = y * 10 + (*b++ - '0');
          if (x != y)
            return x < y ? -1 : 1;
        }
      else if (*a != *b)
        return (unsigned char) *a < (unsigned char) *b ? -1 : 1;
      else
        a++, b++;
    }
  return (unsigned char) *a - (unsigned char) *b;
}

int
sigisemptyset (const sigset_t *set)
{
  sigset_t empty;
  sigemptyset (&empty);
  return memcmp (set, &empty, sizeof empty) == 0;
}
