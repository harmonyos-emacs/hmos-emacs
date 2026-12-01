#!/usr/bin/env python3
"""Make OpenSSH's ssh client work when the app uid is not in /etc/passwd."""
import sys

path = sys.argv[1]
s = open(path).read()
old = '''\tpw = getpwuid(getuid());
\tif (!pw) {
\t\tlogit("No user exists for uid %lu", (u_long)getuid());
\t\texit(255);
\t}'''
if old not in s:
    if 'OHOS_UID_FALLBACK' in s:
        raise SystemExit(0)
    raise SystemExit('ssh.c: expected passwd block not found')
new = '''\t/* OHOS_UID_FALLBACK: app uids are absent from /etc/passwd. */
\tpw = getpwuid(getuid());
\tif (!pw) {
\t\tstatic struct passwd ohos_pw;
\t\tohos_pw.pw_name = getenv("USER") ? getenv("USER") : "song";
\t\tohos_pw.pw_passwd = "*";
\t\tohos_pw.pw_uid = getuid();
\t\tohos_pw.pw_gid = getgid();
\t\tohos_pw.pw_gecos = "";
\t\tohos_pw.pw_dir = getenv("HOME") ? getenv("HOME") : "/";
\t\tohos_pw.pw_shell = "/system/bin/sh";
\t\tpw = &ohos_pw;
\t}'''
open(path, 'w').write(s.replace(old, new))
