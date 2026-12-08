<h1 align="center">kme</h1>

<p align="center">
  A WYSIWYG Markdown editor for the terminal. AI-assisted, 100% Swift, zero dependencies. macOS, Linux &amp; Windows.
</p>

It renders Markdown live as you type: headings, lists, tables, and code are
styled in place, not in a split preview. You can hand a whole section to an LLM
and review its change as an inline diff before it lands. It's a native Swift
binary with no dependencies, so it opens instantly and stays fast on large files.

```
test.md — My document

# Title

This is a **test** with *markdown*.

• Item 1
• Item 2
```

## Demo

![kme](demo/demo.png)

**Renders as you type.** Markdown is styled in place; the line you're on stays raw.

![Live Markdown rendering](demo/render.gif)

**AI section editing.** Describe a change and review it as an inline diff.

![AI section editing](demo/ai.gif)

**Linked, like Obsidian.** Follow `[[wikilinks]]` and `[](file.md)` across notes — `Ctrl+]` to open, `Ctrl+[` to go back, `Ctrl+O` to jump to any file.

![Navigable links](demo/links.gif)

**Themes.** Light or dark, from the command palette.

![Themes](demo/themes.gif)

**Focus mode.** Dim everything but the line — or word — you're on. `Ctrl+B`.

![Focus mode](demo/focus-mode.gif)

**Rendered or raw.** Flip the view with `Ctrl+R`.

![Rendered and raw](demo/raw.gif)

**Incremental find.** `Ctrl+F` to search, `Ctrl+G` to step through matches.

![Incremental find](demo/find.gif)

**Opens instantly.** Even on large files.

![Opens instantly](demo/open.gif)

## Features

- **Live Markdown rendering.** Headings, emphasis, lists, task lists, tables,
  blockquotes, code blocks, and YAML frontmatter are styled in place, while the
  line you're editing stays plain text.
- **Multi-file workspace.** Open files in tabs (`kme a.md b.md`, or `Ctrl+O`
  to fuzzy-find any file in the folder tree). `Ctrl+N` cycles tabs, `Ctrl+[`
  goes back to the previous file, `Ctrl+J` closes the tab. **New file…** in the
  command palette (`Ctrl+P`) creates a note — vault-relative, `.md` by default,
  missing folders included — and opens it in a tab.
- **Navigable links.** `[text](file.md)` and Obsidian-style `[[wikilinks]]`
  render collapsed to their underlined title and open on `Ctrl+]` or a click —
  local files in a tab, `http(s)`/`mailto` in the browser. The raw form reveals
  when the cursor lands on the link, so it stays editable.
- **Mouse-friendly selection.** Click to place the cursor or follow a link,
  drag to select, double-click a word, triple-click a line (and keep clicking
  to alternate between the two).
- **Tabs and indentation.** `Tab` indents the selection (or inserts a literal
  tab) and `Shift+Tab` outdents. Without a selection, `Tab` cycles a task's
  state (`[ ]` → `[*]` → `[x]` → `[ ]`); on a heading they promote / demote instead.
  The tab width is configurable (default 8) and tabs are measured into the wrap
  math, so the layout and the caret stay in sync. Pasted text with CR/CRLF line
  endings is normalized on the way in, so it can't shear the screen.
- **AI section editing.** Rewrite the selection or current block with an LLM and
  review it as a red/green inline diff: `y` to accept, `n` to reject. Prompt
  history recalls with ↑/↓.
- **Bring your own model.** LM Studio (local), OpenAI, OpenRouter, or an offline
  mock that needs no backend.
- **12 themes, light or dark.** Clay, One Dark Pro, Dracula, GitHub, Monokai,
  Solarized, Nord, Gruvbox, Tokyo Night, Catppuccin, Mono, and System, chosen
  from a rounded command palette (`Auto` follows your terminal background).
- **Incremental find.** `Ctrl+F` searches as you type; `Ctrl+G` steps through
  matches and wraps.
- **HTML export.** Render the document to a styled `.html` and open it (`Ctrl+E`).
- **Syntax highlighting.** Code files (Python, JSON, Swift, JS/TS, C-family, …) open
  token-coloured. Markdown fences tagged with a supported language get the same
  colours.
- **Experimental LaTeX preview.** Render display equations in terminals with
  Kitty graphics. [Setup](CONFIGURATION.md#experimental-latex-preview)
- **Quiet by design.** Command palette (`Ctrl+P`), word wrap, line numbers,
  undo/redo, and per-file cursor memory, all out of the way until you want them.

## Philosophy

In kme you see the rendered result directly, without a separate preview pane.
The line under your cursor stays raw text you can edit, and everything else is
rendered, so you're always editing the real file. For a full render, press
`Ctrl+E` to open the document as HTML in your browser.

The AI works the same way: it suggests a change and you approve it. You pick a
section, describe what you want, and get a diff to accept or reject. There's no
chat to manage, and nothing is applied behind your back.

It stays local-first: plain Swift, a JSON config you can hand-edit, and an
offline mode, so it runs with no account and no network.

## Install

One-liner (downloads the prebuilt binary for your platform; falls back to
building from source):

```bash
curl -fsSL https://raw.githubusercontent.com/imapotatoes11/kme/main/install.sh | bash
```

Homebrew (via the tap):

```bash
brew install imapotatoes11/tap/kme
```

Prebuilt binaries are attached to every
[release](https://github.com/imapotatoes11/kme/releases):

| Platform | Package |
| --- | --- |
| macOS (Apple Silicon + Intel) | `kme-<version>-macos-universal.zip` — signed & notarised universal binary |
| Linux x86_64 | `kme-<version>-linux-x86_64.tar.gz` — static (musl), no dependencies |
| Linux aarch64 | `kme-<version>-linux-aarch64.tar.gz` — static (musl), no dependencies |
| Windows x64 | `kme-<version>-windows-x64.zip` — self-contained (exe + Swift runtime DLLs) |

The Linux binaries are statically linked against musl, so a single download runs
on any distro (Ubuntu, Debian, Alpine, Fedora, …) with no Swift runtime
installed. To build from source instead, pass `FROM_SOURCE=1` to the installer.

On Windows, unzip and run `kme.exe` (best in Windows Terminal). The x64 build
also runs on Windows on ARM via the OS's built-in x64 emulation. Clipboard, theme
auto-detection and OpenAI OAuth sign-in fall back gracefully there for now.

## Build & run

kme is a Swift Package. On most machines:

```bash
swift build -c release
swift run kme path/to/file.md
```

A `build.sh` wrapper is included for environments where the default Xcode SDK
fails to compile (it uses the Command Line Tools toolchain):

```bash
./build.sh                 # debug build
./build.sh run file.md     # run
./build.sh install         # release build + copy to /usr/local/bin/kme
```

`example-vault/` is a small linked note collection to try the vault features
on — a handful of notes that reference each other, enough for `Ctrl+K` search
and `[[wikilink]]` navigation to have somewhere to go:

```bash
swift run kme --vault example-vault "example-vault/Home.md"
```

Once a vault is configured (via **Settings → Vault** in the palette, or
`--vault <dir>`), `kme --vault` with no path opens that vault directly —
the file-explorer sidebar on its primary file. The same action is available
inside the editor as **Open vault** in the command palette.

Requires macOS 12+ and a Swift 5.9+ toolchain. It also builds and runs on
Linux and Windows (Swift 6+). On both, OpenAI OAuth sign-in is unavailable (the
other LLM providers work as usual); on Windows, clipboard and terminal-theme
auto-detection also fall back for now.

## Keybindings

| Key | Action |
| --- | --- |
| `Ctrl+S` | Save |
| `Ctrl+Q` / `Ctrl+D` | Quit |
| `Ctrl+R` | Toggle rendered / raw view |
| `Ctrl+O` | Open file (fuzzy quick-switcher) |
| `Ctrl+N` | Next tab |
| `Ctrl+J` | Close tab |
| `Ctrl+]` | Follow link under cursor (or click a link) |
| `Ctrl+[` / `Esc` | Back to the previous file |
| `Ctrl+T` | Cycle task state (`[ ]` → `[*]` → `[x]`) |
| `Tab` | Indent selection; otherwise cycle task state, promote heading, or insert tab |
| `Shift+Tab` | Outdent (on a heading: demote) |
| `⌥S` | Focus the sidebar (outline / file tree) |
| `Ctrl+L` | Toggle line numbers |
| `Ctrl+P` | Command palette (→ **Settings** for every option) |
| `Ctrl+Space` | AI assist (edit the section) — only when AI is enabled |
| `Ctrl+E` | Export to HTML (and open it) |
| `Ctrl+F` | Find (incremental) |
| `Ctrl+G` | Find next match |
| `Ctrl+C` / `Ctrl+X` / `Ctrl+V` | Copy / cut / paste (system clipboard) |
| `Ctrl+U` / `Ctrl+Y` | Undo / Redo |
| `Ctrl+W` / `Ctrl+H` / `⌥⌫` | Delete word backward |
| `Ctrl+/` | Keyboard shortcuts (searchable panel) |
| Arrows / Shift+Arrows | Move / select |
| Mouse | Wheel scrolls; click places the cursor (or follows a link); drag selects; double-click selects a word, triple-click a line |
| `Ctrl+←/→` | Move by word |
| `Home` / `End` / `PgUp` / `PgDn` | Navigate |

**In an AI edit:** type an instruction and press `Enter`; `↑`/`↓` recall
previous prompts; `Esc` cancels. While reviewing the diff: `y` / `Tab` accept,
`n` / `Esc` reject.

**While finding:** `Ctrl+F` opens the find bar and matches update as you type
(case-insensitive), jumping to the first match. `Ctrl+G` (or `↓`/`→`) steps to
the next match and wraps; `↑`/`←` steps back. `Enter` keeps the matches so
`Ctrl+G` keeps working after the bar closes; `Esc` cancels.

## Vim mode

An optional modal editing layer on top of the WYSIWYG editor: Normal, Insert,
Replace, Visual and Visual Line modes, operators with motions and text objects
(`dw`, `ciw`, `da(`, `yap`…), counts, registers, `.` repeat, macros, marks,
`/` search and an Ex command line (`:w`, `:q`, `:%s/a/b/g`, `:g/x/d`,
`:sort`, `:normal`, `:set`…). Turn it on in **Settings → Editor → Vim Mode**
(or `"vimMode": true` in config.json). The current mode shows in the status
bar; `:config` opens the settings. See [VIM_MODE.md](VIM_MODE.md) for the full
reference and what isn't supported.

## Settings & configuration

Every setting lives in one keyboard-driven menu: **Settings** in the command
palette (`Ctrl+P`), or `:config` in Vim mode. Arrows or `j`/`k` move, `Enter`
selects or edits, `/` searches, `Esc` goes back. Changes apply immediately and
are saved to `~/.config/kme/config.json` (override the path with
`$KME_CONFIG`).

The JSON file is the source of truth and is meant to be hand-edited: **Settings
→ Configuration → Open Config File** opens it in a tab, and saving it applies
the changes. Edits made while the editor runs are picked up automatically.
Missing keys take their defaults, invalid values are reported (and ignored)
instead of resetting the file, and unknown keys are preserved. See
[CONFIGURATION.md](CONFIGURATION.md) for every key.

### AI

AI features are optional and **off by default** for new installs (configs from
earlier versions keep AI on). Enable them in **Settings → AI**, where you also
pick the provider:

- **LM Studio.** Any OpenAI-compatible endpoint, by default
  `http://localhost:1234` (configurable, with the model name).
- **OpenAI.** Sign in via OAuth (set `OPENAI_OAUTH_CLIENT_ID` in your
  environment first).
- **OpenRouter.** Set your API key and a model
  (e.g. `anthropic/claude-3.5-sonnet`).
- **Mock (offline).** A deterministic local transform for trying the edit/review
  UI with no network.

With AI off, no AI service is started and no request is made; the AI actions
and `Ctrl+Space` are hidden, and your provider settings and keys are kept for
when you turn it back on.

Per-file cursor positions are stored in `~/.config/kme/positions.json`.

## Roadmap

- [ ] **Second-brain / multi-file editing.** Grow kme from a single-document
  editor toward an Obsidian-like workspace, in order of difficulty: (1) tabs for
  multiple open files ✅; (2) recursive directory scan with a fuzzy quick-switcher
  (`Ctrl+O`) ✅; (3) navigable `[text](path)` and `[[wikilinks]]` that open in a
  tab ✅; (4) a sidebar file list (`kme ./folder` opens a folder) ✅, with a
  docked heading outline alongside it; (5) a live backlinks panel (a link graph
  re-indexed on save). Prerequisite for the
  backlinks panel: extract a **render compositor** so regions render into their
  own width and compose horizontally (the ANSI/display-width splicing primitive
  already exists in `spliceVisible`), instead of each renderer assuming it owns
  the full content width.
- [ ] **Page-wise keyboard selection that survives the terminal.** Shift+PageUp/
  PageDown selection is wired, but Terminal.app and iTerm2 bind those to their
  own scrollback by default, so the app never receives them. Add an alternative
  keybinding for page selection that terminals don't intercept.
- [x] **Windows support.** Shipped in 1.4.0: the POSIX primitives (`termios`,
  `ioctl`, signals, `/dev/tty`) live behind a platform layer with a Windows
  console backend (`GetConsoleMode` / VT processing).
  [`PORTING_TO_WINDOWS.md`](PORTING_TO_WINDOWS.md) documents the port and what
  is still open (clipboard tools).
- [x] **Homebrew tap.** `brew install imapotatoes11/tap/kme` works.
- [ ] **Inline image rendering.** Draw Markdown images (`![alt](pic.png)`)
  directly in the editor using terminal graphics protocols (iTerm2 inline
  images / Kitty graphics / Sixel), with a block-character fallback for
  terminals without support. Needs terminal-capability detection, image
  decoding (via the OS image APIs, no extra deps), and reserving / clearing the
  image's cell rectangle as the view scrolls. (Video isn't a terminal protocol;
  it would be frame-by-frame image playback, and animated GIFs already animate
  in iTerm2.)

## License

MIT © 2026 Pixdeo LTD. See [LICENSE](LICENSE).
