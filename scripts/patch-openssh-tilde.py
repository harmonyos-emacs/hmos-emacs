#!/usr/bin/env python3
"""Let OpenSSH expand ~ when the app uid has no /etc/passwd entry."""
import sys

path = sys.argv[1]
s = open(path).read()
old = '''\t} else if ((pw = getpwuid(uid)) == NULL) {
\t\terror_f("No such uid %ld", (long)uid);
\t\tgoto out;
\t}'''
new = '''\t} else if ((pw = getpwuid(uid)) == NULL) {
\t\t/* OHOS_TILDE_FALLBACK: app uids are absent from /etc/passwd. */
\t\tstatic struct passwd ohos_pw;
\t\tif (uid == getuid()) {
\t\t\tohos_pw.pw_dir = getenv("HOME") ? getenv("HOME") : "/";
\t\t\tpw = &ohos_pw;
\t\t} else {
\t\t\terror_f("No such uid %ld", (long)uid);
\t\t\tgoto out;
\t\t}
\t}'''
if old not in s:
    if 'OHOS_TILDE_FALLBACK' in s:
        raise SystemExit(0)
    raise SystemExit('misc.c: expected passwd block not found')
open(path, 'w').write(s.replace(old, new))
