# Homacs v1.0.5

Homacs v1.0.5 is a version bump of the v1.0.4 feature set.  The features
implemented since `cbfc1a6` are:

- Native GNU Emacs 31.1 running in-process with the OHOS GUI backend.
- OHOS surface rendering with CJK text, cursor, menus, touch/mouse, IME,
  clipboard, drag-and-drop, and PNG/SVG images.
- A bundled-ELF runtime: tools are signed HAP libraries, reached through
  `runtime/libexec` stubs via the exec shim.
- BusyBox 1.37.0 with ash and common shell utilities.
- Git 2.47.1 with HTTPS and SSH transports.
- SQLite 3.54.1, GNU make 4.4.1, file 5.45, zip 3.0, zstd 1.5.6.
- Emacs etags and ebrowse, packaged as bundled tools.
- Emacs Info manuals under `runtime/share/info`.
- Shell, Term, Dired and local VC defaults wired to the bundled tools.
- Toolset manifest/verification and the on-device bundled-ELF selftest.
