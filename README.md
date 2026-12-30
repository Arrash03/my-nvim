# nvim-forge

A complete, self-contained, **offline** Neovim distribution for Ubuntu 22.04+
(amd64), packaged as a single `.deb`. It installs under `/opt/nvim-forge/`
with a launcher at `/usr/bin/nvim-forge` and **never touches** your existing
Neovim installation (`/usr/bin/nvim` is left alone).

Everything is bundled: editor, plugins, Tree-sitter parsers, language
servers, language toolchains, theme and configuration. After `dpkg -i` the
whole stack works with **no network access at all** — no plugin manager
downloads, no Mason, no npm/rustup/git/compiler needed on the target machine.

## Contents

| Component            | Version    | Notes                                        |
|----------------------|------------|----------------------------------------------|
| Neovim               | 0.12.6     | official x86_64 release build                |
| Node.js runtime      | 24.22.0    | bundled `node` only (no npm/npx/corepack)    |
| BasedPyright         | 1.40.2     | Python type checker (pyright fork)           |
| clangd               | 23.1.0     | C/C++ LSP server                             |
| Rust toolchain       | 1.99.1     | rustc, cargo, rust-std, rust-src             |
| rust-analyzer        | 1.99.1     | Rust LSP server + proc-macro server          |
| Tree-sitter parsers  | pinned     | python, c, cpp, rust, markdown (prebuilt `.so`) |
| Plugins              | commit-pin | see `manifest/pins.json`                     |
| Icons (font)         | 3.5.1      | Symbols Nerd Font + fontconfig fallback rule |
| Theme                | —          | Kanagawa Dragon-derived "forge" dark theme   |

Plugins: `nvim-treesitter`, `nvim-lspconfig`, `nvim-cmp`, `cmp-nvim-lsp`,
`cmp-buffer`, `LuaSnip`, `friendly-snippets`, `lualine.nvim`,
`nvim-autopairs`, `telescope.nvim`, `plenary.nvim`, `nvim-tree.lua`
(+ `nvim-web-devicons`) — all pinned to exact
commits listed in `manifest/pins.json` / `manifest/pins-locked.json`.

## Install

```sh
sudo dpkg -i nvim-forge_1.0.8_amd64.deb
nvim-forge            # start the editor
```

Requirements on the target: Ubuntu 22.04+ amd64 (`libc6 >= 2.35`,
`libstdc++6`, `libgcc-s1` — declared in the package `Depends`). Nothing else:
no compiler, no node, no rustup, no git, no internet.

## Usage

```sh
nvim-forge                 # normal start
nvim-forge file.py         # open a file
nvim-forge --version       # bundled Neovim version
```

Everything user-specific (sessions, shada, plugins' state, LSP logs) is
written to standard XDG directories under
`~/.local/state/nvim-forge` and `~/.cache/nvim-forge`; the bundle under
`/opt/nvim-forge` is read-only at runtime. Nothing is hardcoded to a
particular home directory, and no root privileges are required to run it.

### Keymaps (leader = Space)

| Keys            | Action                                       |
|-----------------|----------------------------------------------|
| `gd`            | goto definition                              |
| `gr`            | references                                   |
| `K`             | hover documentation                          |
| `<leader>rn`    | rename symbol                                |
| `<leader>ca`    | code action (choose from all available)      |
| `<leader>cf`    | apply first clangd quick fix (or choose)      |
| `<leader>lf`    | list/choose quick fixes only                 |
| `<leader>fn`    | toggle "fix available" notices (C/C++ buffers)|
| `<leader>lr` / `<leader>lc` | restart all LSP clients / clangd only |
| `<leader>cd`    | set clangd `compile_commands.json` dir + restart |
| `<leader>fi`    | toggle live diagnostics while typing         |
| `[d` / `]d`     | prev / next diagnostic                       |
| `<leader>t`     | open a new tab                               |
| `gt` / `gT`     | next / previous tab (`2gt` = go to tab 2)    |
| `<leader>tc` / `<leader>to` | close tab / keep only this tab    |
| `<leader>tf` / `<leader>tl` | first / last tab                 |
| `<leader>gt`    | LSP: go to type definition (`gt` stays "next tab") |
| `<leader>e`     | toggle file explorer sidebar (nvim-tree)     |
| `<leader>E`     | reveal current file in the explorer          |
| `<leader>d`     | show diagnostic details as a float           |
| `<leader>ff`    | find files, Enter opens in the current tab (`<C-t>` new tab) |
| `<leader>fF`    | find files, Enter opens in a new tab         |
| `<leader>fg`    | live grep picker (ripgrep or grep fallback)  |
| `<leader>fp`    | live grep scoped to a chosen directory/file  |
| `<leader>fR`    | replace a pattern across files in a path     |
| `<leader>sp`    | toggle English spell checker in this window  |
| `<leader>mp`    | toggle rendered Markdown preview split       |
| `<leader>fG`    | grep with include/exclude file filters       |
| `<leader>gc`    | Git: list changed/untracked files            |
| `<leader>gb`    | Git: toggle inline blame                     |
| `<leader>gR`    | Git: refresh change marks and blame          |
| `[g` / `]g`     | prev / next changed line in current buffer   |

### Search only selected files

`<leader>fG` asks for three things:

1. the search pattern,
2. **include** globs — comma-separated, for example `*.py,src/*.c`; leave blank for all files,
3. **exclude** globs — comma-separated, for example `test_*.py,*.min.js,vendor/`; leave blank for none.

A glob ending in `/` excludes that directory (e.g. `vendor/`). With ripgrep
available this opens Telescope’s live grep with `rg --glob` filters; on the
offline target it runs `grep -rn` with `--include`/`--exclude`/`--exclude-dir`
and fills the quickfix list. `<C-t>` still opens any result in another tab.

### Search in a specific path

`<leader>fp` (or `:NVFSearchPath [path]`) asks for a directory or file path
and then opens the live grep picker scoped to that path. The prompt starts at
the current buffer’s directory (or the working directory); relative paths,
`~`, and paths containing spaces are accepted. With ripgrep it passes
`search_dirs` to Telescope’s live grep; without `rg` the grep-backed picker
runs inside the chosen directory (or searches just the chosen file). `Enter`
and `<C-t>` keep their usual current-tab/new-tab behavior. Invalid paths warn
without opening a picker, and `:NVFSearchPath "my dir"` accepts a quoted path.

### Replace in a specific path

`<leader>fR` (or `:NVFReplace [path]`) replaces a pattern across matching files
under a chosen directory or file. It prompts for the path (same defaults and
space handling as `<leader>fp`), the search pattern (Vim regex, like
`:substitute`), and the replacement text. Matching files are found with
`grep -rl` using the same ignored directories (`.git`, `node_modules`,
`target`, `__pycache__`, binary files skipped); include/exclude globs are
supported through the Lua API. Before writing anything it asks for
confirmation, then edits each matching file's buffer with `:substitute` and
writes only files that changed. Empty replacement text deletes matches;
invalid paths warn and do nothing.

### Indentation

Pressing `Tab` inserts a **real tab by default** in every file — including
files with no detected filetype — displayed 4 columns wide. This covers
C, C++, Rust, and CMake without any extra setup. Only explicit exceptions opt
into spaces: Python uses **4 spaces**, Lua uses **2 spaces**, and Markdown uses
2 spaces with prose-friendly wrapping.

### File endings

nvim-forge does **not** add a final newline to a file that did not have one.
`fixendofline` is disabled, so editing and saving a no-newline file preserves
that exact state. Files that already end with a newline keep it as usual.

### Markdown viewer

Markdown files get both readable raw editing and a rendered preview:

- Opening a `.md` file enables wrapping, prose indentation, spell checking
  and concealed markup (`:set conceallevel=0 nowrap` shows the raw syntax).
- `<leader>mp` (or `:NVFMarkdownPreview [open|close|refresh]`) opens a
  read-only preview split beside the source. Headings, emphasis, inline and
  fenced code, bullet/numbered/task lists, block quotes, links/images, tables
  and horizontal rules are rendered with the forge colours. Everything is
  built into the config — no browser, external program or extra plugin is
  involved.
- The preview refreshes live while you edit. In the preview, `<CR>` jumps to
  the corresponding source line, and `q` / `<Esc>` closes the split;
  `<leader>mp` toggles it from the source.

### File explorer

The sidebar opens automatically at startup (like VS Code) showing only the
**first level** of the current directory — even when you open a file in a
nested folder. Open folders on demand with `Enter`/`o`/double-click to reach
any level; `E` expands everything and `W` collapses everything back to the
first level. `<leader>e` toggles the tree (reopens at first level),
`<leader>E` explicitly reveals the current file, expanding its parent
folders. Set `NVF_NO_TREE=1` in the environment to start without it. Inside
the tree: `<CR>` open, `<C-t>` open in a new tab, `<C-v>`/`<C-x>` split, `a`
create, `r` rename, `d` delete, `x`/`c`/`p` cut/copy/paste, `m` mark a file,
`H` toggle hidden files, `g?` full key help, `q`/`<Esc>` close.

To open **many files from the tree, each in its own tab**:
- Mark the files one by one with `m` (or select several with `v`/`V` and press
  `m` to mark them all), then press `<leader>tm`.
- Or select consecutive files with `v`/`V` and press `<C-t>` directly.

The explorer stays open while each file opens in its own tab; `gt`/`gT`
switch between them afterwards.

File and folder icons are Nerd Font glyphs. The package installs **Symbols
Nerd Font** plus a fontconfig rule that adds it as a fallback for common
monospace families (Ubuntu Mono, DejaVu Sans Mono, Liberation Mono, JetBrains
Mono, …), so the icons render without changing your terminal font. Fontconfig
reads its font list when a program starts, so a terminal that was already
running when the package was installed keeps showing boxes until it is
restarted — for GNOME Terminal close **all** its windows (a new tab or window
reuses the old server), then open a new one. On a terminal that does not use
fontconfig, set `NVF_ICONS=ascii` to get plain `▸`/`▾` arrows instead of empty
boxes; `NVF_ICONS=nerd` forces the glyphs.

### Tabs (many files)

Neovim tabs are like VS Code editor groups/tabs. A tab bar appears as soon as
you have two or more tabs.

- Open several files as tabs in one command:
  `nvim-forge -p file1.c file2.c file3.py`
- From the explorer: put the cursor on a file and press `<C-t>` for one file,
  or mark several files with `m` and press `<leader>tm` (or visually select
  them and press `<C-t>`) to open each in a tab in one go.
- `<leader>ff`: type a name, then press `Enter` to open the selected file in
  the current tab, or `<C-t>` to open it in a new tab. `<leader>fF` is the same
  picker with `Enter` opening a new tab. `<C-v>`/`<C-x>` open a split instead.
- `<leader>fg` live grep: type a pattern in the Telescope prompt to see
  matching lines. `Enter` opens the match in the current tab; `<C-t>` opens
  it in a new tab at the matching line; `<C-v>`/`<C-x>` open splits. When
  `rg` is not installed the picker still looks the same and streams results
  from system `grep -rn` instead.
- `<leader>fp` / `:NVFSearchPath [path]`: same live grep picker, but first
  asks for a directory or file path and only searches inside that path.
- `<leader>fR` / `:NVFReplace [path]`: replace a pattern in matching files
  under that path (asks for confirmation before writing).
- From other Telescope pickers (`<leader>fb`, …): select a file or text match
  and press `<C-t>` to open it in a new tab; `<C-v>`/`<C-x>` open splits
  instead.
- The offline `<leader>fG` fallback uses a quickfix list. Put the cursor on a
  match and press `<C-t>` to open that file at the matching line in a new tab.
  The same key works in location lists, Git change lists, diagnostics, and
  LSP reference lists.
- In an editor buffer: `<leader>t` for a new empty tab, `:tabnew file.c` for a
  specific file.
- Switch: `gt` / `gT` (next / previous), `2gt` / `3gt` (go to tab number),
  `<leader>tf` / `<leader>tl` (first / last), or click a tab in the tab bar.
- Close: `<leader>tc` (close current tab), `<leader>to` (keep only this tab),
  `:tabclose 2` (close tab 2). `:tabmove 3` reorders the current tab.
- Each tab keeps its own splits and explorer visibility. Files are buffers —
  the same file can be visible in several tabs; edits stay in sync.

### English spell checker

Spell checking switches on automatically in prose files: Markdown, plain
text, Git commit messages, reStructuredText, LaTeX, mail and AsciiDoc. The
English word list ships with Neovim offline (`en.utf-8.spl`), so no download
is needed. Misspelled words are underlined; use `z=` on a word for
suggestions, `]s` / `[s` to jump between misspellings, and `zg` to add a word
to your personal dictionary.

- `<leader>sp` — toggle spell checking in the current window (works in code
  files too; code filetypes stay off by default).

### Autocomplete and suggestions

Suggestions open automatically as you type in insert mode, using (in order)
**language server suggestions**, **snippet triggers**, and **words already in
the current buffer** (buffer words appear from 2 characters). The menu has a
bordered window with a kind label (`fn`, `var`, `cls`, …) and a source label
(`LSP`, `Snip`, `Buf`); accepting a snippet entry expands it with LuaSnip.

- `<C-Space>` — open the suggestion menu explicitly
- `<Tab>` / `<S-Tab>` — next / previous suggestion, or expand/jump snippets
- `<CR>` — accept the first suggestion; if the menu is closed, insert a newline
- `<C-e>` — dismiss the menu; `<C-d>` / `<C-f>` — scroll the documentation
- `<C-y>` — confirm the highlighted entry (nvim-cmp default)

LSP-backed completion is registered for Python, C, C++, and Rust with snippet
support, so server suggestions (including function signatures and snippets)
appear alongside your own buffer words. Search `/` and `?` also complete from
the current buffer. No network or plugin download is involved.

### Command-line suggestions

In `:` command mode, a suggestion popup appears automatically as you type a
command, file name, option, or help tag. Use `Tab` / `Shift-Tab` to cycle
through the matches, then `Enter` to run the completed command. `Up` / `Down`
still browse command history. Case is ignored, and `.git`, `node_modules`,
`target`, and `__pycache__` paths are skipped.

### Git Lens and blame (optional)

Git is **not bundled** — the editor remains fully offline and works without
it. When `git` is on `PATH`, nvim-forge adds VS Code–style Git Lens helpers:

- `+` / `-` signs in the signcolumn for added and deleted lines in the current
  file, covering both staged and unstaged changes. Modified lines show both a
  `-` on the old line and a `+` on the new one. Marks refresh when you enter a
  file and after `:w`.
- **Current-line blame** appears automatically in normal mode: put the cursor
  on a line and its `short-sha · author · date · commit summary` shows as
  virtual text at the end of that line. No keymap is needed; it updates as you
  move and hides in insert mode.
- Inline blame: `<leader>gb` (or `:NVFGitBlame`) toggles compact
  `author · date · commit summary` text at the end of every line.
- Changed files: `<leader>gc` (or `:NVFGitChanges`) opens a quickfix list of
  every modified, staged, added, deleted, renamed and untracked file in the
  repository. The explorer also highlights changed files when git is present.
- `[g` / `]g` jump between changed lines in the current file.
- `:NVFGitRefresh` rebuilds the marks (also bound to `<leader>gR`).

Without `git`, all of these are safe no-ops with a warning, and the rest of
nvim-forge is unaffected.

### Language servers

* **Python** – BasedPyright; a project virtualenv (`/.venv`, `/venv`,
  `$VIRTUAL_ENV`) is auto-detected and put on the server's path.
* **C/C++** – clangd (with clang-tidy); pick up `compile_commands.json` in any
  of the ways described below.
* **Rust** – rust-analyzer with inlay hints enabled; `RUST_SRC_PATH` points
  at the bundled `rust-src`.

LSP is wired through Neovim's native `vim.lsp.config()` /
`vim.lsp.enable()` API (no legacy setup calls). `:lsp restart [client]`
restarts servers (Neovim 0.12 built-in); `<leader>lr` restarts the clients
attached to the current buffer and `<leader>lc` restarts clangd only.

### C/C++: giving clangd a compile database

clangd needs a compilation database (`compile_commands.json`) to know your
include paths and defines. Any of these work, from most to least convenient:

1. **Project root** — put `compile_commands.json` in your project root (or a
   `build/` subdirectory). clangd searches upward from each source file and
   finds it automatically. Nothing else to configure.
2. **Project `.clangd` file** — if the database lives elsewhere, create a
   `.clangd` file in the project root:

   ```yaml
   CompileFlags:
     CompilationDatabase: /absolute/path/to/build
   ```

   clangd is launched with `--enable-config`, so this is read automatically.
3. **Environment variable** — before starting nvim-forge:

   ```sh
   NVF_CLANGD_COMPILE_COMMANDS_DIR=/path/to/build nvim-forge src/main.c
   ```

4. **At runtime** — press `<leader>cd` (or run `:NVFCompileDB /path/to/build`).
   It accepts a directory or the path to a `compile_commands.json` file,
   updates clangd's `--compile-commands-dir` argument and restarts clangd, so
   a newly generated database is picked up immediately. This also works when
   clangd is not running yet — the new path is used when it next attaches.

### Diagnostics, notifications and applying fixes

While you edit, diagnostics appear as `E W I H` signs, virtual text (`●`) and
underlines. `<leader>fi` toggles *live* updates while still in insert mode;
`<leader>d` opens the full message and `[d` / `]d` jump between problems.

For C/C++ files, press `<leader>fn` once to turn on "fix available" notices:
when you rest the cursor on a diagnostic, nvim-forge tells you how many clangd
quick fixes exist there. Then:

* `<leader>ca` — choose from **all** code actions (refactors, source actions,
  quick fixes, …) in a picker; selecting one applies it.
* `<leader>lf` — same picker, filtered to quick fixes only.
* `<leader>cf` — apply a single available quick fix immediately; if more than
  one exists, the picker opens so you can choose.

Put the cursor on the diagnostic (or select a range in visual mode) before
opening the action menu — LSP code actions are requested for that position.

Fixes are applied as normal LSP workspace edits, so `:undo` reverses them.

## Layout

```
/opt/nvim-forge/
  bin/nvim                 Neovim binary
  config/                  init.lua + lua/forge/* + colors/forge.lua
  plugins/                 commit-pinned plugins (runtimepath-loaded)
  parsers/parser/*.so      prebuilt Tree-sitter parsers
  lib/node/bin/node        Node.js runtime (BasedPyright)
  lib/rust/                rustc, cargo, rust-std, rust-src, rust-analyzer
  servers/basedpyright/    BasedPyright package
  servers/clangd/          clangd binary + libs
  manifest/                pins.json, pins-locked.json, MANIFEST.md
  licenses/                license texts of every bundled component
/usr/bin/nvim-forge        launcher script

/usr/share/fonts/truetype/nvim-forge/SymbolsNerdFont*.ttf   icon glyphs
/etc/fonts/conf.d/10-nerd-font-symbols.conf                 fallback rule
```

A custom static runtimepath loader is used instead of lazy.nvim so that no
git or network access is ever required.

## Uninstall

```sh
sudo dpkg -r nvim-forge
```

Removes `/opt/nvim-forge` and `/usr/bin/nvim-forge`. Your per-user state
directories (`~/.local/state/nvim-forge`, `~/.cache/nvim-forge`) are left
in place; delete them manually if you want a full cleanup.

## Rebuilding from source

```sh
bash scripts/build-all.sh      # everything: fetch -> sandbox -> parsers ->
                               # stage -> ELF audit -> .deb -> test suite
```

or run the individual steps:

```sh
bash scripts/build-proot.sh   # build the proot sandbox tool (once)
bash scripts/fetch.sh        # download + verify all pinned artifacts
bash scripts/sandbox.sh      # prepare Ubuntu 22.04 build/test rootfs (proot)
bash scripts/build-parsers.sh  # compile Tree-sitter parsers in 22.04 sandbox
bash scripts/stage.sh        # assemble /opt/nvim-forge tree
bash scripts/check-elf.sh    # audit shared libs / glibc ceilings
bash scripts/build-deb.sh    # produce dist/nvim-forge_<version>_amd64.deb
bash scripts/verify.sh       # run the offline test suite, write TEST-REPORT.md
```

Builds use a proot-based Ubuntu 22.04 sandbox (no Docker required). To build a
specific version locally, set `NVF_VERSION`:

```sh
NVF_VERSION=1.2.3 bash scripts/build-all.sh
# -> dist/nvim-forge_1.2.3_amd64.deb
```

`NVF_VERSION` overrides the `version` field in
`manifest/pins-locked.json` (currently `1.0.8`); when neither is set, the
version falls back to `1.0.8`.

## Continuous deployment

Every push to `master` triggers `.github/workflows/build-deb.yml`, which on
a clean Ubuntu 24.04 runner:

1. installs host tooling (jq, gcc, libtalloc-dev, ...),
2. resolves the package version (manifest `version`, currently `1.0.8`),
3. builds proot (`scripts/build-proot.sh`, with a vendored-talloc fallback),
4. restores the checksum-pinned download cache (keyed on
   `manifest/pins-locked.json`),
5. runs `scripts/build-all.sh` (fetch + verify pins → 22.04 sandbox →
   Tree-sitter parsers → stage → ELF audit → .deb → 28-check suite),
6. uploads the .deb / SHA256SUMS / TEST-REPORT.md as run artifacts (named with
   the resolved version), and
7. re-publishes them on the rolling **`continuous`** prerelease (the tag and
   release are refreshed in place on every push; the release notes carry the
   version, commit, SHA-256 and test tally).

### Building a specific version in GitHub

There are two ways to choose an explicit Debian version:

- **Push a tag** `v<version>`, e.g. `git tag v1.2.3 && git push origin v1.2.3`.
- **Run the workflow manually** (Actions → *Build & Deploy .deb* → *Run
  workflow*) and enter the `version` input, e.g. `1.2.3`.

Both paths build `nvim-forge_<version>_amd64.deb`, verify it with the full
offline acceptance suite, refresh the `continuous` release, and additionally
publish a `v<version>` release carrying the same artifacts. The version must
be a valid Debian version (start with a digit; letters, digits, `.`, `+`, `~`,
`:` and `-` are allowed).

### Versioning policy

Every change pushed to `master` bumps the patch component and carries a
matching annotated `v<version>` tag. The `master` push refreshes
`continuous`; the tag publishes the permanent release with the same package.
Before a release, update the `version` field in both
`manifest/pins.json` and `manifest/pins-locked.json`, rebuild locally, then:

```sh
git commit -am "Release v1.0.8"
git tag -a v1.0.8 -m "nvim-forge 1.0.8"
git push origin master
git push origin v1.0.8
```

## Known limitations

* amd64 only; requires glibc >= 2.35 (Ubuntu 22.04+).
* Tree-sitter parsers ship for python, c, cpp, rust and markdown (pinned).
* No git, npm, cargo-registry or internet access at runtime by design —
  adding new LSP servers or parsers requires rebuilding the package.
* rust-analyzer and clangd require a writable home for their caches; they
  are configured to store logs under the per-user XDG state dir.
