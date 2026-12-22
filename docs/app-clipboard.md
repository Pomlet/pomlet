# Private desktop clipboard

Clipboard forwarding is currently disabled after host applications crashed when
images were copied. Keep `~/.local/state/pomlet-dev/app/clipboard.disabled` present;
the wrapper then waits for the application to exit without starting a clipboard helper.
The private-desktop launcher also defaults to no clipboard bridge.

The previous checks below covered text only. A prepared text-only clipferry patch
has not completed isolated image/ownership verification. Do not enable the host
bridge on the strength of those earlier text results.

`just app-clipboard` attaches CLIPBOARD to the running application's private desktop
without restarting it or changing window focus. It exits with the identified
application process. The nested desktop driver starts it for future sessions too. PRIMARY
and clipboard history are not enabled. Run only one bridge at a time.

On a Wayland host, the backend is [clipferry](https://github.com/jmylchreest/clipferry),
connecting the host Wayland socket directly to the profile's private X display.
Going through the host Xwayland clipboard failed the live no-focus-change test.
On an X11 host, the backend is
[xclipglue](https://www.chiark.greenend.org.uk/~sgtatham/utils/xclipglue.html).
The wrapper passes no verbose flags, discards helper output, and joins the application's
existing CPU/memory cgroup before starting either backend. Its process group and
the application's pidfd bound cleanup to the current session. It changes no host configuration.

The tested clipferry source is revision
`7faf1cf29ce426933d4a047f8908e7300dfd6a25`, version
0.0.3, with a locked Cargo build. Upstream's latest commit was dated 2026-09-23
when checked on 2026-11-02. It is a young dependency; the actual workflow tests
below are the evidence for this setup. The X11 fallback is Simon Tatham's
`xclipglue` revision `89ac047a840faa3beb5588b838eea28b1c94657b`, last changed in
2020. It passes the owned two-display fixture but does not solve the host Wayland
boundary by itself.

Build clipferry in a task-owned checkout with `cargo build --release --locked -j 2`.
Use the existing build resource limits. No system installation or user service
is required. Then, in Nushell:

```nu
with-env { POMLET_CLIPBOARD_HELPER: /path/to/clipferry/target/release/clipferry } { just app-clipboard }
```

`--backend xclipglue` can be passed directly to `python3 tools/app-clipboard`
when using the fallback. The helper path can also be supplied with `--helper`.
Without either, the tool uses a `clipferry-text-only` build in the profile's
state directory if present, otherwise the backend found on `PATH`. clipferry
runs with `--text-only`.

Despite the `lazy` option, clipferry captures Wayland payloads in memory before
claiming X11 ownership, to survive compositor cancellation of the source. X11
payloads are fetched on paste. No clipboard values are inspected by diagnostics
or written to files; this is a clipboard relay, not a history manager. Preserve
that distinction when describing its behavior.

Verification:

- `tests/native/clipboard.py DISPLAY_A DISPLAY_B` tests two disposable X servers
  with an already-running xclipglue bridge: bidirectional Unicode, alternating
  owners, no payload fetch before paste, and 66 KB INCR transfers. Without a
  bridge it fails with a refused conversion.
- `python3 tests/native/clipboard-wayland.py --private-display :200` explicitly
  replaces the host clipboard with synthetic text. It tests both directions
  through the actual host Wayland compositor, including 74 KB transfers, without
  entering text or focusing an application. Never use it to inspect existing
  clipboard contents. It requires an already-running bridge and `wl-copy`/`wl-paste`.

The live boundary test passed on 2026-11-02 while a real application kept running.
This proves the display boundary; document and sign-in controls still need their
own copy/paste verification.
