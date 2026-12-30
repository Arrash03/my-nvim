# nvim-forge offline test report

- Package: `nvim-forge_1.0.8_amd64.deb` (289M, installed 1208892 KiB)
- Built: 2026-12-30 10:51:45 UTC
- Target: Ubuntu 22.04 (amd64), glibc baseline 2.35 (Ubuntu 22.04)
- Environment: proot 5.4.0 sandbox on a pristine ubuntu-base-22.04.5
  rootfs (used instead of Docker/Podman: neither is available on the
  build host and unprivileged user namespaces are blocked by AppArmor).
- Result: **28 passed, 0 failed**

| ID | Check | Result |
|----|-------|--------|
| T01 | SHA256SUMS verified; metadata ok (sha256=a4b2ce63b728da38…) | PASS |
| T02 | clean dpkg -i install; system /usr/bin/nvim untouched | PASS |
| T03 | nvim-forge --version -> NVIM v0.12.6 | PASS |
| T04 | headless startup: theme, options, plugins, LSP config, exes | PASS |
| T05 | Tree-sitter parses python/c/cpp/rust/markdown; highlighter attaches | PASS |
| T06 | LSP attach: basedpyright (test.py) | PASS |
| T07 | LSP attach: clangd (test.c) | PASS |
| T08 | LSP attach: clangd (test.cpp) | PASS |
| T09 | LSP attach: rust_analyzer (test.rs) | PASS |
| T10 | ldd over installed bundle: ELF-scanned=43, all resolve | PASS |
| T11 | non-root (uid 1000) startup OK; 2 XDG state dir(s) created | PASS |
| T12 | bundle read-only (write probe refused) and editor still starts | PASS |
| T13 | offline: startup + 3 LSP servers with sockets blocked; strace saw 0 AF_INET* syscalls in 9 net syscalls | PASS |
| T14 | no hardcoded /home paths in config or launcher | PASS |
| T15 | icons: Symbols Nerd Font (2 faces) + fontconfig fallback; explorer uses nerd glyphs | PASS |
| T16 | batch tabs from explorer: mark+<leader>tm and visual+<C-t> | PASS |
| T17 | Git Lens: auto cursor-line blame, signs, changes, line jumps | PASS |
| T18 | insert-mode suggestions: sources registered, auto menu, word accept, snippet expand | PASS |
| T19 | search: <leader>ff Enter current tab, <C-t>/<leader>fF new tab, quickfix <C-t> new tab | PASS |
| T20 | grep filters + <leader>fg grep picker (Enter current tab, <C-t> new tab) | PASS |
| T21 | indent: literal tabs by default; Python/Lua/Markdown keep spaces | PASS |
| T22 | command mode: suggestions pop up while typing; NVF commands/files offered | PASS |
| T23 | final newline preserved (no EOL added to files without one) | PASS |
| T24 | spell: bundled en dictionary, prose filetypes auto-on, <leader>sp toggle | PASS |
| T25 | Markdown viewer: rendered preview split, live refresh, source jump, close | PASS |
| T26 | search in specific path: <leader>fp / :NVFSearchPath scope dir/file/spaces, filters+path | PASS |
| T27 | replace in specific path: <leader>fR / :NVFReplace dir/file/spaces/filters | PASS |
| T28 | dpkg -r removes bundle + launcher; system nvim and user state kept | PASS |

- Package SHA-256: `a4b2ce63b728da382d4047c0d8561aebcbcd5ff03be696357d88694c11c1eeab`

## Versions under test

| Component | Version |
|-----------|---------|
| Neovim | 0.12.6 |
| BasedPyright | 1.40.2 |
| Node.js | 24.22.0 |
| clangd | 23.1.0 |
| Rust toolchain (rustc/cargo/rust-analyzer) | 1.99.1 |
| Tree-sitter parsers | python v0.25.0, c b780e47f, cpp c0092228, rust 77a37472 |
| Plugins | commit-pinned, see /opt/nvim-forge/manifest/pins.json |

## Limitations

- amd64 only; requires glibc >= 2.35 (Ubuntu 22.04+).
- Tree-sitter parsers ship for python, c, cpp, rust and markdown only.
- Validation ran inside a proot-based Ubuntu 22.04 rootfs rather than
  Docker/Podman (unavailable on the build host; AppArmor blocks
  unprivileged user namespaces), so kernel-level container isolation
  was not exercised - package installation, file layout, offline
  behaviour and removal were.
- Network independence was enforced with an LD_PRELOAD socket blocker
  and an independent strace audit, not with a network namespace.
