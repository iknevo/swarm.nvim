# swarm.nvim

Start a new project without leaving Neovim. Pick a template, a location and a name in a floating window. Swarm runs the template's own scaffolding tool (`create-next-app`, `sv create`, `cargo new`…) in a terminal inside the float and then restarts Neovim inside the new project, with its main file open.

![swarm.nvim demo](assets/demo.gif)

## Requirements

- Neovim 0.10+. Neovim 0.12+ is needed for the default `open = "restart"` (it uses `:restart`); older versions fall back to `:cd`.
- A [Nerd Font](https://www.nerdfonts.com/) for icons (or set `icons = false`)
- The tools for the templates you use: `bun`/`pnpm`/`npm`/`yarn` for JavaScript, `cargo`, `go`, `uv`, `flutter`. Templates whose tools are missing are shown dimmed.
- Optional: `git` (initializes the repository), `zoxide` (more locations to pick from), `gh` (create a GitHub repository)

Developed and tested on Linux. Nothing in it needs a Unix shell, so it should work on macOS and Windows, but Windows is untested.

## Install

lazy.nvim:

```lua
{
  "iknevo/swarm.nvim",
  cmd = "Swarm",
  opts = {},
  keys = {
    { "<leader>fn", "<cmd>Swarm<cr>", desc = "New Project" },
  },
}
```

You don't have to call `setup()`. The `:Swarm` command is always available. Swarm sets no keymaps of its own.

## Usage

| Command | |
| --- | --- |
| `:Swarm` | Open the picker |
| `:Swarm {template}` | Start with a template already chosen, e.g. `:Swarm next` |

The steps are **template → variant → the template's questions → package manager → location → name**. Steps that don't apply are skipped: most templates have no variants or questions, and the package manager is only asked for JavaScript templates when more than one is installed.

### Template

Type to filter. Before you type, the templates you used most recently are listed first.

### Location

The location step starts with the current directory, locations you used recently, your `project_dirs` and zoxide's top directories. Typing searches all of those, plus every zoxide directory and the folders inside your `project_dirs`.

To go anywhere else, type a path starting with `~/`, `/` or `./` and browse it like path completion. `~/code/` lists the folders in `~/code`, and anything after the last `/` filters them. `<Tab>` goes into the highlighted folder (from any row, not just typed paths) and `<S-Tab>` goes up. A path that doesn't exist yet is offered as "will be created". Dot folders are hidden unless you type a `.` or set `show_hidden = true`.

### Name

The name step shows the full path and the exact commands that will run. Names are checked against the template's ecosystem before anything runs: npm, Cargo, Python and Go each have their own rules.

If `gh` is installed, `<C-g>` cycles **GitHub repository: off → private → public** for this project. When it's on, Swarm makes an initial commit if there isn't one and runs `gh repo create <name> --private --source . --push` after the project is created.

### Keys in the picker

| Key | Action |
| --- | --- |
| type | Fuzzy filter |
| `<CR>` | Select |
| `<Down>` `<Up>` / `<C-n>` `<C-p>` / `<C-j>` `<C-k>` | Move |
| `<Tab>` / `<S-Tab>` | Jump to the next / previous group. In the location step: into the highlighted folder / up a folder |
| `<C-g>` | In the name step: GitHub repository off / private / public |
| `<BS>` on an empty input | Back a step |
| `<Esc>` / `<C-c>` | Close |

### While it runs

The commands run in a terminal inside the float, so the scaffolder's own prompts work as usual.

| Key | Action |
| --- | --- |
| `<C-q>` | Cancel. Swarm offers to remove the half-made folder |
| `b` / `<BS>` | After a failed command: back to the name step, with your choices kept |
| `q` | After a failed command: close |
| `<CR>` | With `runner.hold = true`: continue after reading the output |

If you have unsaved buffers, Swarm asks what to do with them before anything is created, so cancelling there leaves nothing behind.

When the commands finish, Swarm writes any template files, runs `git init` if the tool didn't (and the project isn't inside another repository), adds the project to zoxide, and opens it.

## Templates

| Template | Id | Runs |
| --- | --- | --- |
| Next.js | `next` | `create-next-app@latest <name> --use-<pm>` |
| Vite | `vite` | `create-vite@latest <name> --template <variant>`, then `<pm> install`. Variants: React, Vue, Svelte, Solid, Preact, Lit, Qwik, Vanilla |
| SvelteKit | `sveltekit` | `sv create <name> --install <pm>` |
| Astro | `astro` | `create-astro@latest <name>` |
| React Router | `react-router` | `create-react-router@latest <name> --package-manager <pm>` |
| TanStack Start | `tanstack-start` | `@tanstack/cli create <name> --package-manager <pm>` |
| Nuxt | `nuxt` | `create-nuxt@latest <name> --packageManager=<pm>` |
| T3 App | `t3` | `create-t3-app@latest <name>` |
| Next.js + shadcn/ui | `next-shadcn` | `shadcn@latest create --template next --name <name> --no-monorepo` |
| Turborepo | `turborepo` | `create-turbo@latest <name> --package-manager <pm>` |
| Three.js + GSAP | `three-gsap` | `create-vite` (vanilla TS), adds `three` and `gsap`, and a scroll-driven scene in `src/main.ts` |
| Hono | `hono` | `create-hono@latest <name> --pm <pm> --install` |
| NestJS | `nest` | `@nestjs/cli new <name> --package-manager <pm>` |
| FastAPI | `fastapi` | `uv init <name>`, `uv add "fastapi[standard]"` and a `main.py` |
| OpenTUI | `opentui` | `bunx create-tui@latest <name> --template <variant>`. Variants: Core, React, Solid |
| Flutter | `flutter` | `flutter create <name>` |
| Expo | `expo` | `create-expo-app@latest <name>` |
| Tauri | `tauri` | `create-tauri-app@latest <name> --manager <pm>`, then `<pm> install` |
| Ratatui | `ratatui` | `cargo new <name>`, `cargo add ratatui` and a `main.rs` that draws a window |
| Bun | `bun` | `bun init --yes <name>`. Variants: Blank, React, React + Tailwind, React + shadcn/ui |
| Rust | `rust` | `cargo new <name> [--lib]` |
| Go | `go` | `go mod init <name>` and a `main.go` |
| Python | `python` | `uv init <name> [--package \| --lib]` |
| Neovim plugin | `nvim-plugin` | Writes `plugin/`, `lua/<name>/{init,config,health}.lua`, `tests/run.lua` and a README |
| Slidev | `slidev` | Writes `package.json` and `slides.md`, then `<pm> install` |
| From GitHub | `github` | Asks for `user/repo` or a git URL, clones it without its history and starts a fresh repository |
| Empty | `empty` | A folder with a README |

JavaScript tools run through your package manager's runner (`bunx`, `pnpm dlx`, `npx -y`), so nothing needs to be installed globally.

## Configuration

These are the defaults:

```lua
require("swarm").setup({
  -- Offered as locations (only the ones that exist).
  project_dirs = { "~/code", "~/projects", "~/dev", "~/src" },
  -- Zoxide directories listed before you type; all are searched once you do
  -- (0 or false to leave zoxide out, which also stops new projects being added to it).
  zoxide = 8,
  -- Include dot folders (~/.config/…) from zoxide and when browsing.
  show_hidden = false,
  -- How many recently used locations to remember.
  history = 5,
  -- How many recently used templates to list first (0 to disable).
  recent_templates = 3,
  -- "ask", or always use one of "bun", "pnpm", "npm", "yarn".
  package_manager = "ask",
  -- "restart" (fresh Neovim, 0.12+), "cd", "tab", or function(project) ... end
  open = "restart",
  -- git init when the template didn't create a repository and the project
  -- isn't inside another one.
  git = true,
  -- Default for creating a GitHub repository with gh: false, "private" or
  -- "public". <C-g> in the name step changes it for one project.
  github = false,
  -- Write the project path here before switching (see "Shell integration").
  cwd_file = nil,
  -- Templates to add, or fields to change on built-in ones (matched by id).
  templates = {},
  -- Built-in template ids to hide.
  disable = {},
  -- Called after the project is created, before switching to it.
  on_created = nil,
  -- width: columns, or a fraction of the editor width if <= 1
  -- height: max list rows, or a fraction if <= 1
  -- border: nil follows 'winborder' (rounded if unset)
  window = { width = 72, height = 16, border = nil },
  -- hold: keep the output on screen after a successful run until <CR>
  runner = { width = 0.8, height = 0.75, hold = false },
  icons = true,
})
```

### Changing a built-in template

Entries in `templates` whose `id` matches a built-in are merged onto it. For example, to answer Next.js's prompts up front:

```lua
templates = {
  { id = "next", args = { "--ts", "--tailwind", "--app", "--src-dir", "--yes" } },
  { id = "go", module_prefix = "github.com/you/" },
},
disable = { "astro" },
```

`args` are appended to the template's first command.

### Your own templates

```lua
templates = {
  -- Run a command. `p` is the project: p.name, p.path, p.location, p.pm,
  -- p.variant, p.answers. p.x(pkg, ...) builds the runner command for the
  -- package manager, and p.add({ "pkg" }, dev) the command that adds
  -- dependencies inside the project.
  {
    id = "elysia",
    name = "Elysia",
    category = "Backend",
    icon = 0xf135, -- a Nerd Font codepoint, or a string
    color = "#7c3aed", -- brand color for the icon
    desc = "Bun web framework",
    uses_pm = true,
    cmd = function(p)
      return p.x("create-elysia@latest", p.name)
    end,
    open = { "src/index.ts" },
  },

  -- Several commands: later ones can run inside the project with `cwd`.
  {
    id = "bubbletea",
    name = "Bubble Tea",
    category = "Apps",
    requires = { "go" },
    name_rule = "go",
    creates_dir = false, -- run inside the new folder
    files = { ["main.go"] = "package main\n\nfunc main() {}\n" },
    cmd = function(p)
      return {
        { "go", "mod", "init", p.name },
        { "go", "get", "github.com/charmbracelet/bubbletea" },
      }
    end,
    open = "main.go",
  },

  -- Ask a question first; the answer is p.answers.<key>.
  {
    id = "worker",
    name = "Worker",
    ask = { { key = "route", placeholder = "Route, e.g. api.example.com/*" } },
    files = function(p)
      return { ["wrangler.toml"] = ('name = "%s"\nroute = "%s"\n'):format(p.name, p.answers.route) }
    end,
    open = "wrangler.toml",
  },

  -- Copy a local folder. {{name}}, {{module}}, {{snake}} and {{pascal}} are
  -- replaced in file names and contents.
  { id = "notes", name = "Notes", source = "~/templates/notes", open = "index.md" },

  -- Clone a repository (its history is dropped and a fresh repo is created).
  { id = "starter", name = "My starter", repo = "you/starter", open = "src/index.ts" },

  -- Always in the same folder: no location step.
  {
    id = "note",
    name = "Note",
    location = "~/notes",
    git = false,
    files = { ["{{name}}.md"] = "# {{name}}\n" },
    open = "{{name}}.md",
  },
},
```

The template fields are:

| Field | |
| --- | --- |
| `id`, `name` | Required |
| `category` | Group in the picker (default `"Other"`) |
| `icon`, `color`, `desc` | How it looks in the picker |
| `cmd` | argv list, a list of argv lists, a shell string, or `function(p)` returning one. Each argv may have a `cwd`. Placeholders work in static commands |
| `files` | `{ [path] = text }`, or `function(p)` returning that |
| `source` | Local folder to copy |
| `repo` | `"user/repo"` (GitHub), any git URL, or `function(p)` returning one |
| `variants` | `{ { id, name, desc?, icon?, color?, open?, args?, files? }, … }`, a choice after the template. The id is `p.variant` |
| `ask` | `{ { key, placeholder?, hint?, default?, validate? }, … }`: questions to answer. `validate(value)` returns an error message or nil |
| `uses_pm` | Ask for a package manager and set `p.pm` |
| `requires` | Executables the template needs, e.g. `{ "cargo" }` |
| `creates_dir` | Whether the command creates the project folder itself. Defaults to true when there's a `cmd` or `repo`, false otherwise |
| `name_rule` | `"npm"`, `"cargo"`, `"python"`, `"go"`, `"dart"`, or `function(name)` returning an error message or nil. Defaults to `"npm"` when `uses_pm` is set |
| `location` | A fixed folder for this template's projects, e.g. `"~/.config/omarchy/themes"`, or `function(answers)` returning one. Skips the location step |
| `default_name` | Suggested name, or `function(answers)` returning one |
| `open` | File, or list of candidate files, to open afterwards (the first that exists) |
| `args` | Extra arguments for the first command |
| `post` | `function(p)` run after the commands and files |
| `git` | `false` to skip `git init` |

`creates_dir` also decides when `files` and `source` are written. When the command creates the folder (`cargo new`), they are written afterwards, on top of what it generated. When it doesn't, Swarm makes the folder and writes them first, so a command like `bun install` finds its `package.json`.

## Shell integration

Neovim can't change the directory of the shell it was started from. After a restart you are in the new project inside Neovim, but quitting puts you back where you started. To follow Neovim's directory when it exits, set `cwd_file` and wrap `nvim` in your shell:

```lua
cwd_file = "~/.cache/nvim/swarm-cwd",
```

```sh
# ~/.bashrc or ~/.zshrc
nv() {
  nvim "$@"
  local f=~/.cache/nvim/swarm-cwd
  if [ -f "$f" ]; then
    cd "$(cat "$f")" && rm -f "$f"
  fi
}
```

New projects are also added to zoxide, so `z my-app` works from any shell.

## Lua API

```lua
-- Open the picker, optionally with a template chosen.
require("swarm").open()
require("swarm").open("vite")

-- Create a project without the picker. Commands still run in the float.
require("swarm").create({
  template = "vite",
  variant = "react-ts",
  pm = "bun",
  location = "~/code",
  name = "my-app",
  github = "private", -- optional
})
```

## Health

`:checkhealth swarm` shows which templates are available and which tools are missing. `:help swarm` is the in-editor reference.

## Tests

```sh
nvim -l tests/run.lua   # templates, commands, project creation
nvim -l tests/ui.lua    # the picker and the terminal runner, headless
```

The Go, Rust and Python tests run only if `go`, `cargo` and `uv` are installed. None of the tests need the network.
