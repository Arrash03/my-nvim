# nvim-forge — project report (2026-12-27)

Everything about the finished build in one place: what was produced, how to
use it, how to rebuild it, what was tested, and what the caveats are.

## 1. What was built

A complete, self-contained, **offline** Neovim distribution for Ubuntu
22.04+ (amd64), packaged as a single `.deb`.

- Installs under `/opt/nvim-forge/`, launcher at `/usr/bin/nvim-forge`.
- Never touches the system Neovim (`/usr/bin/nvim` is left alone — verified
  by test T02 with a planted fake system nvim).
- After `sudo dpkg -i` the whole stack works with **no network at all**:
  no plugin downloads, no Mason, no npm/rustup/git/compiler on the target.

## 2. Artifacts

| File | Size | Notes |
|---|---|---|
| `dist/nvim-forge_1.0.8_amd64.deb` | 289 MB | ~1.15 GiB installed |
| `dist/SHA256SUMS` | — | checksum of the .deb |
| `dist/TEST-REPORT.md` | — | offline acceptance results |

SHA-256 of the .deb:
`a4b2ce63b728da382d4047c0d8561aebcbcd5ff03be696357d88694c11c1eeab`

Package metadata: `Depends: libc6 (>= 2.35), libgcc-s1, libstdc++6`,
`Recommends: fontconfig`, `Architecture: amd64`. The only maintainer scripts
are a guarded `fc-cache -f` in `postinst`/`postrm` so the bundled Symbols
Nerd Font (installed under `/usr/share/fonts/truetype/nvim-forge/` with a
fontconfig fallback rule in `/etc/fonts/conf.d/`) is picked up immediately;
installation makes no network access and no other system changes.

## 3. Bundled versions

| Component | Version |
|---|---|
| Neovim | 0.12.6 (official x86_64 build) |
| Node.js runtime | 24.22.0 (binary only; no npm/npx/corepack) |
| BasedPyright | 1.40.2 (Python LSP, runs on bundled node) |
| clangd | 23.1.0 (C/C++) |
| Rust toolchain | 1.99.1 (rustc, cargo, rust-std, rust-src) |
| rust-analyzer | 1.99.1 (+ proc-macro server inside rustc) |
| Tree-sitter parsers | python v0.25.0, c b780e47f, cpp c0092228, rust 77a37472, markdown/markdown_inline a0a00f81 |
| Icons | Symbols Nerd Font 3.5.1 (Nerd Fonts) + fontconfig fallback rule |
| Plugins | 13, commit-pinned (nvim-treesitter, nvim-lspconfig, nvim-cmp, cmp-nvim-lsp, cmp-buffer, LuaSnip, friendly-snippets, lualine.nvim, nvim-autopairs, telescope.nvim, plenary.nvim, nvim-tree.lua + nvim-web-devicons) |
| Theme | custom "forge" (Kanagawa Dragon-derived, bg ≈ #0D0F12) |

All pins live in `manifest/pins.json` + `manifest/pins-locked.json`
(SHA-256 self-pinned; Node/Rust additionally verified against upstream
checksum files at fetch time). License texts of all 22 components ship in
`/opt/nvim-forge/licenses/`.

## 4. Use / uninstall

```sh
sudo dpkg -i nvim-forge_1.0.8_amd64.deb   # install
nvim-forge [file]                          # launch (Space = leader)
sudo dpkg -r nvim-forge                    # remove (user state kept)
```

Keymaps and full usage: `docs/CHEATSHEET.md` (also in the repo).
User state goes to `~/.local/state/nvim-forge`, `~/.cache/nvim-forge`,
`~/.local/share/nvim-forge` — the bundle is read-only at runtime.

Tabs work like editor groups: `nvim-forge -p f1 f2 f3` opens several files as
tabs, `<leader>ff` opens the chosen file in the current tab (`<C-t>` opens a
new tab), and `<leader>fF` opens the find-files picker with Enter opening a
new tab. `<C-t>` opens tabs in the explorer or other Telescope pickers too.
Because `rg` is deliberately
not bundled, `<leader>fg` uses a Telescope live-grep picker backed by system
`grep -rn` when `rg` is absent: the prompt streams matches live, `Enter`
opens the match in the current tab and `<C-t>` opens it in a new tab at the
matching line. `<leader>fG`'s offline fallback still fills the quickfix list;
`<C-t>` is also mapped in quickfix/location-list buffers (including Git
changes, diagnostics and LSP reference lists) so the offline search path has
the same behavior.
To open **many files from the explorer at once**, mark them with `m` and press
`<leader>tm`, or visually select them with `v`/`V` and press `<C-t>`; each
file gets its own tab while the tree stays open. `<leader>t` opens an empty
tab, and `gt`/`gT` (or `2gt`, mouse click) switch
between them. `gt` is reserved for tabs even in LSP buffers — type definition
was moved to `<leader>gt`. `<leader>tc`/`<leader>to` close tabs, and
`<leader>tf`/`<leader>tl` jump to first/last.

Search can be restricted with `<leader>fG`: it prompts for the pattern, then
comma-separated include and exclude globs. With ripgrep present it opens
Telescope live_grep with `rg --glob` filters; on the offline target it uses
`grep(1)` with `--include`/`--exclude`/`--exclude-dir` and fills quickfix. A
trailing slash excludes a directory (e.g. `vendor/`). Acceptance T20 checks the
generated command and runs a real filtered search.

Pattern search can be scoped to a specific directory or file with `<leader>fp`
(or `:NVFSearchPath [path]`). The prompt defaults to the current buffer's
directory, accepts relative paths, `~`, and paths with spaces, and then opens
the live grep picker restricted to that path (ripgrep `search_dirs` when `rg`
is available; grep-backed picker rooted at the chosen directory or the single
file otherwise). `<CR>`/`<C-t>` keep their current-tab/new-tab behavior, and
`grep_with_filters` also accepts an optional `path`. Invalid paths warn without
opening a picker. Acceptance T26 verifies directory scoping (including
trailing slashes), single-file search, paths with spaces, `:NVFSearchPath`
quoting, and filtered grep with a path.

Bulk replacement is scoped the same way with `<leader>fR` (or `:NVFReplace
[path]`): after prompting for path, pattern (Vim regex), and replacement, it
discovers matching files with `grep -rlIH` (skipping `.git`, `node_modules`,
`target`, `__pycache__` and binary files; optional include/exclude globs are
supported through the Lua API), asks for confirmation, then edits each file's
buffer with `:substitute` and writes only files that changed. Delimiters are
chosen automatically, empty replacement deletes matches, and invalid paths
warn without writing. Acceptance T27 verifies multi-file/directory replacement,
single-file scope, nested files, space-containing paths, include/exclude
globs, regex/replacement containing `/`, empty replacement, no-match and
invalid-path cases.

Indentation defaults to literal tab characters everywhere: a catch-all
`FileType *` autocmd sets `noexpandtab`, `tabstop=4`, `shiftwidth=4` and
`softtabstop=0`, so C, C++, Rust, CMake and unclassified files all get a real
tab. Only explicit exceptions opt into spaces: Python
(`expandtab`, `tabstop/shiftwidth/softtabstop=4`), Lua (2 spaces) and Markdown
(2 spaces, plus prose wrapping). Acceptance T21 presses Tab in the default
case and in every exception and checks the resulting character.

`fixendofline` is disabled globally, so writing a file that lacked a final
newline does not silently add one; files that already end with a newline keep
it. Acceptance T23 edits both kinds of file and checks the exact bytes written.

Markdown has a native rendered viewer (`forge.markdown`, no browser or extra
plugin): `<leader>mp` / `:NVFMarkdownPreview` opens a read-only preview split
with headings, emphasis, inline and fenced code, lists/tasks, block quotes,
links/images, tables and rules styled with the forge theme; front matter and
reference-link definitions are hidden. The preview refreshes live after edits,
`<CR>` jumps back to the source line, and `q`/`<Esc>` closes it. Raw Markdown
windows keep wrapping, concealed markup and prose spell checking. Acceptance
T25 verifies rendering, highlights, live refresh, source jump and close.

Optional Git Lens works without bundling git: when a `git` executable is on
`PATH`, added/deleted lines get signcolumn marks (staged + unstaged), the
cursor line automatically gets a debounced `short-sha · author · date · commit
summary` virtual-text suffix in normal mode (cached per line, hidden in insert
mode and while full blame is active), and `:NVFGitBlame` (`<leader>gb`) overlays
compact author/date/summary blame text on every line.
`:NVFGitChanges` (`<leader>gc`) lists every changed/untracked file in the
quickfix list, and `[g`/`]g` jump between changed lines. The explorer also
highlights changed files. Without git these commands are safe no-ops, so the
"no git required on target" guarantee is preserved.

Completion is nvim-cmp with LSP, LuaSnip/friendly-snippets and current-buffer
sources (`completion.autocomplete = { TextChanged }`), plus vendor `after/`
directories on `runtimepath` so cmp-nvim-lsp and cmp-buffer actually register
their sources. A small built-in LuaSnip source completes snippet triggers and
expands them on confirm. Suggestions open automatically while typing in
insert mode and are shown in a bordered menu with kind/source labels;
`<C-Space>` opens it explicitly, `<Tab>`/`<S-Tab>` navigate, and `<CR>` accepts
the first item even with `completeopt=noselect`. `cmp_nvim_lsp` registers
snippet-capable completion capabilities with every server. Acceptance T18
verifies source registration, simulates real insert-mode typing, asserts that
the menu opens with the full identifier, accepts it, and expands a snippet.

English spell checking uses Neovim's bundled dictionary (`runtime/spell/
en.utf-8.spl`, `spelllang=en_us`) so it works fully offline. It is enabled
automatically for prose filetypes (Markdown, text, Git commit messages,
reStructuredText, LaTeX, mail and AsciiDoc) and switched back off when a code
file is shown in the same window; `<leader>sp` toggles it manually in any
window. Acceptance T24 verifies the dictionary, spell detection, the
filetype rule and the toggle.

Command mode (`:`) has its own suggestion popup, powered by Neovim's wildmenu:
the `CmdlineChanged` autocmd calls `wildtrigger()` so suggestions appear
automatically while typing, with `wildmode=noselect:lastused,full` keeping the
typed line unchanged until a match is chosen. `wildoptions=pum` and
`wildignorecase` are enabled, and `<Up>`/`<Down>` still browse command history
while the popup is open. It covers Ex commands (including all `:NVF...`
commands), options, help tags and file names, while skipping `.git`,
`node_modules`, `target` and `__pycache__`. Acceptance T22 checks the wildmenu
settings, the auto-popup autocmd and verifies real command/file candidates are
returned.

C/C++ compile database and fixes can be handled entirely from the editor:
`compile_commands.json` in the project root (or `build/`) is found
automatically; a project `.clangd` file with
`CompileFlags.CompilationDatabase` is honoured because clangd is launched
with `--enable-config`; `NVF_CLANGD_COMPILE_COMMANDS_DIR=...` sets the path at
launch; and `<leader>cd` / `:NVFCompileDB <dir>` changes it live and restarts
clangd via Neovim 0.12's built-in `:lsp restart clangd`. `<leader>fn` opts in
to "N fixes available" notices while the cursor rests on a diagnostic;
`<leader>ca` (all actions), `<leader>lf` (quick fixes only) and `<leader>cf`
(apply the first one) use the native LSP code-action picker and apply the
result as a workspace edit, so `:undo` reverses it. `<leader>lr` restarts all
LSP clients attached to the current buffer.

## 5. Rebuild from source

```sh
bash scripts/build-all.sh    # one shot: fetch → sandbox → parsers →
                             # stage → ELF audit → .deb → test suite
```

Individual steps: `fetch.sh` (download+verify pins) → `sandbox.sh`
(prepare Ubuntu 22.04 proot rootfses) → `build-parsers.sh` (compile
grammars inside the 22.04 sandbox) → `stage.sh` (assemble /opt tree) →
`check-elf.sh` (ldd + glibc ceilings) → `build-deb.sh` → `verify.sh`
(28-check offline acceptance suite, writes `dist/TEST-REPORT.md`).

The version is read from `manifest/pins-locked.json` (`version`, currently
`1.0.8`) and can be overridden with `NVF_VERSION`, e.g.
`NVF_VERSION=1.2.3 bash scripts/build-all.sh`. The same override is used by
GitHub Actions: `.github/workflows/build-deb.yml` accepts a manual `version`
input and also triggers on `v<version>` tags. Explicit versions publish both
the rolling `continuous` release and a `v<version>` release; ordinary master
pushes only refresh `continuous`.

Every pushed change bumps the patch component and gets a matching annotated
`v<version>` tag. The first baseline release is `v1.0.0`; the versioning policy
has been in force since `v1.0.1`; the current release is `v1.0.8`. Both
manifest files carry the authoritative version.

## 6. Test results — 28/28 PASS

Run in a pristine ubuntu-base-22.04.5 rootfs (see §8 for why proot):

| ID | Check |
|---|---|
| T01 | SHA256SUMS + package metadata |
| T02 | clean `dpkg -i`; system `/usr/bin/nvim` untouched |
| T03 | `nvim-forge --version` → NVIM v0.12.6 |
| T04 | headless startup: theme, options, plugins, LSP config (incl. `:lsp restart`, `:NVFCompileDB`, clangd `--enable-config`), exes |
| T05 | Tree-sitter parses python/c/cpp/rust/markdown; highlighter attaches |
| T06–T09 | LSP attach: basedpyright, clangd (c), clangd (cpp), rust_analyzer |
| T10 | ldd over all 43 installed ELF files — nothing unresolved |
| T11 | runs as non-root uid 1000, XDG state created |
| T12 | bundle read-only (write probe refused), editor still starts |
| T13 | fully offline: startup + all 3 servers with sockets blocked; strace saw 0 AF_INET syscalls |
| T14 | no hardcoded `/home` paths in config/launcher |
| T15 | icons: Symbols Nerd Font + fontconfig fallback installed; explorer uses nerd glyphs |
| T16 | batch-open many files from explorer in tabs (mark+`<leader>tm`, visual+`<C-t>`) |
| T17 | Git Lens: auto cursor-line blame, blame text, signs, quickfix, `[g`/`]g` (fake-git stub) |
| T18 | insert-mode suggestions: sources registered, auto menu while typing, word accept, snippet expand |
| T19 | search results: `<leader>ff` Enter current tab, `<C-t>`/`<leader>fF` new tab, quickfix/location `<C-t>` |
| T20 | grep filters + `<leader>fg` grep-backed Telescope picker (Enter current tab, `<C-t>` new tab) |
| T21 | indentation: literal tabs by default; Python/Lua/Markdown keep spaces |
| T22 | command mode: auto-popup suggestions while typing commands/files |
| T23 | final newline preserved (no newline added to files that lacked one) |
| T24 | English spell checker: bundled `en` dictionary, prose filetypes auto-on, `<leader>sp` toggle |
| T25 | Markdown viewer: rendered preview split, live refresh, `<CR>` source jump, `q` close |
| T26 | path-scoped pattern search: `<leader>fp` / `:NVFSearchPath` directory, file, spaces, filters+path |
| T27 | path-scoped replace: `<leader>fR` / `:NVFReplace` directory, file, spaces, filters, regex delimiters |
| T28 | `dpkg -r` removes bundle+launcher; system nvim and user state kept |

ELF audit ceilings: max `GLIBC_2.34`, max `GLIBCXX_3.4.21` — inside the
Ubuntu 22.04 baseline (2.35 / 3.4.30). glibc/libstdc++ are never bundled;
they come from the declared `Depends`.

## 7. Known gaps / follow-ups

- **Python venv auto-detection is NOT implemented yet** (README claims it):
  BasedPyright runs with default sys.path. A small addition to
  `config/lua/forge/lsp.lua` (look for `.venv`/`venv` under the project
  root, put its `bin` on the server's `cmd_env.PATH`) would fix it —
  then re-run `scripts/build-all.sh` (~10 min).
- amd64 only; glibc ≥ 2.35 (Ubuntu 22.04+).
- Markdown preview renders to Unicode text in a split (no HTML/browser or
  inline image rendering).
- Tree-sitter parsers ship for python/c/cpp/rust/markdown only.
- No new LSP servers/parsers at runtime by design (offline): rebuild needed.

## 8. Environment notes (useful if repeating this work)

- Build host: Ubuntu 24.04, **no Docker/Podman**, and AppArmor blocks
  unprivileged user namespaces (`kernel.apparmor_restrict_unprivileged_userns=1`)
  → used **proot 5.4.0** (built from source) with ubuntu-base-22.04.5 rootfs.
- proot gotchas learned:
  - use `--root-id` (not `-0`, which breaks argument parsing); never `-R`
    (binds host `/etc/passwd`, breaking useradd/dpkg);
  - **`--root-id` bypasses DAC checks** for the tracee — writes into
    mode-555 dirs succeed, so permission tests must run with the plain
    (non-root) runner;
  - orphaned child processes (e.g. an LSP server outliving nvim) get reaped
    by proot and their exit status replaces the real one — stop LSP clients
    before `:qa` in headless tests and assert on output markers, not rc.
- Neovim 0.12 deprecations that make `--headless` exit 7:
  `vim.lsp.with()`, `vim.lsp.handlers[...]`, and the dot-form
  `client.supports_method(...)` (use `client:supports_method(...)`).
  Borders now go per-call: `vim.lsp.buf.hover({ border = 'rounded', title = 'hover' })`.
- `nvim-autopairs.completion.cmp` has **no** `setup()`; only the main
  `nvim-autopairs` module does. Calling it aborts the whole init.
- rust-analyzer at `lib/rust/bin/rust-analyzer` (RUNPATH `$ORIGIN/../lib`
  finds `librustc_driver`); `rust-objcopy` needed a relative
  `libLLVM.so…` symlink into `rustlib/…/lib` to satisfy its RUNPATH.
- Tree-sitter grammars must be pinned to the revisions declared by
  nvim-treesitter `main`'s `parsers.lua`, and compiled with gcc **inside**
  the 22.04 sandbox (host gcc would target a newer glibc).

## 9. File map

```
nvim-forge/
  config/            init.lua, colors/forge.lua, lua/forge/*.lua
  dist/              .deb, SHA256SUMS, TEST-REPORT.md
  docs/CHEATSHEET.md user keymap/command reference
  manifest/          pins.json, pins-locked.json, MANIFEST.md
  packaging/         control.in, changelog, copyright, launcher, postinst,
                     postrm (fontcache refresh only)
  scripts/           build-all.sh + individual pipeline steps
  sandbox/           proot rootfses (build + test)
  tests/             netguard.c, startup.lua, treesitter.lua,
                     lsp_attach.lua, samples/
  cache/             downloaded, checksum-verified artifacts
```
