/* Minimal GIT_ASKPASS helper for token/basic auth.  It does not prompt;
   credentials come from OHOS_GIT_ASKPASS_USERNAME/PASSWORD. */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int
main (int argc, char **argv)
{
  const char *prompt = argc > 1 ? argv[1] : "";
  const char *value = NULL;
  if (strstr (prompt, "Username") || strstr (prompt, "username"))
    value = getenv ("OHOS_GIT_ASKPASS_USERNAME");
  else
    value = getenv ("OHOS_GIT_ASKPASS_PASSWORD");
  if (!value)
    value = "";
  puts (value);
  return 0;
}
