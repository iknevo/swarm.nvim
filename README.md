# swarm.nvim

Start a new project without leaving Neovim. Pick a template, a location and a name in a floating window. Swarm runs the template's own scaffolding tool (`create-next-app`, `sv create`, `cargo new`…) in a terminal inside the float and then restarts Neovim inside the new project, with its main file open.

## Requirements

- Neovim 0.10+. Neovim 0.12+ is needed for the default `open = "restart"` (it uses `:restart`); older versions fall back to `:cd`.
- A [Nerd Font](https://www.nerdfonts.com/) for icons (or set `icons = false`)
- The tools for the templates you use: `bun`/`pnpm`/`npm`/`yarn` for JavaScript, `cargo`, `go`, `uv`. Templates whose tools are missing are shown dimmed.
- Optional: `git` (initializes the repository), `zoxide` (more locations to pick from)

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

The steps are: **template → variant** (if the template has variants) **→ package manager** (JavaScript templates, when more than one is installed) **→ location → name**. The name step shows the full path and the exact commands that will run.

The location step starts with the current directory, locations you used recently, your `project_dirs` and zoxide's top directories. Typing searches all of those, plus every zoxide directory and the folders inside your `project_dirs`.

To go anywhere else, type a path starting with `~/`, `/` or `./` and browse it like path completion. `~/code/` lists the folders in `~/code`, and anything after the last `/` filters them. `<Tab>` goes into the highlighted folder (from any row, not just typed paths) and `<S-Tab>` goes up. A path that doesn't exist yet is offered as "will be created". Dot folders are hidden unless you type a `.` or set `show_hidden = true`.

Keys in the picker:

| Key | Action |
| --- | --- |
| type | Fuzzy filter |
| `<CR>` | Select |
| `<Down>` `<Up>` / `<C-n>` `<C-p>` / `<C-j>` `<C-k>` | Move |
| `<Tab>` / `<S-Tab>` | Jump to the next / previous group. In the location step: into the highlighted folder / up a folder |
| `<BS>` on an empty input | Back a step |
| `<Esc>` / `<C-c>` | Close |

While the project is created, the scaffolder's own prompts work as usual in the terminal. `<C-q>` cancels, and Swarm offers to remove the half-made folder. If a command fails, the window stays open so you can read why (`q` to close).

When it finishes, Swarm writes any template files, runs `git init` if the tool didn't, asks what to do with any unsaved buffers, and opens the project.

## Templates

| Template | Id | Runs |
| --- | --- | --- |
| Next.js | `next` | `create-next-app@latest <name> --use-<pm>` |
| Vite | `vite` | `create-vite@latest <name> --template <variant>`, then `<pm> install`. Variants: React, Vue, Svelte, Solid, Preact, Lit, Qwik, Vanilla |
| SvelteKit | `sveltekit` | `sv create <name> --install <pm>` |
| Astro | `astro` | `create-astro@latest <name>` |
| Hono | `hono` | `create-hono@latest <name> --pm <pm> --install` |
| NestJS | `nest` | `@nestjs/cli new <name> --package-manager <pm>` |
| Rust | `rust` | `cargo new <name> [--lib]` |
| Go | `go` | `go mod init <name>` and a `main.go` |
| Python | `python` | `uv init <name> [--package \| --lib]` |
| Neovim plugin | `nvim-plugin` | Writes `plugin/`, `lua/<name>/{init,config,health}.lua`, `tests/run.lua` and a README |
| Empty | `empty` | A folder with a README |

JavaScript tools run through your package manager's runner (`bunx`, `pnpm dlx`, `npx -y`), so nothing needs to be installed globally.

## Configuration

These are the defaults:

```lua
require("swarm").setup({
  -- Offered as locations (only the ones that exist).
  project_dirs = { "~/code", "~/projects", "~/dev", "~/src" },
  -- Zoxide directories listed before you type; all are searched once you do
  -- (0 or false to leave zoxide out).
  zoxide = 8,
  -- Include dot folders (~/.config/…) from zoxide and when browsing.
  show_hidden = false,
  -- How many recently used locations to remember.
  history = 5,
  -- "ask", or always use one of "bun", "pnpm", "npm", "yarn".
  package_manager = "ask",
  -- "restart" (fresh Neovim, 0.12+), "cd", "tab", or function(project) ... end
  open = "restart",
  -- git init when the template didn't create a repository.
  git = true,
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
  runner = { width = 0.8, height = 0.75 },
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
  -- p.variant, p.x(pkg, ...) builds the runner command for the package manager.
  {
    id = "t3",
    name = "T3 App",
    category = "Web",
    icon = 0xf135, -- a Nerd Font codepoint, or a string
    color = "#7c3aed", -- brand color for the icon
    desc = "Next.js, tRPC, Drizzle, Tailwind",
    uses_pm = true,
    cmd = function(p)
      return p.x("create-t3-app@latest", p.name)
    end,
    open = { "src/app/page.tsx" },
  },

  -- Several commands: later ones can run inside the project with `cwd`.
  {
    id = "tauri",
    name = "Tauri",
    category = "Desktop",
    uses_pm = true,
    cmd = function(p)
      return {
        p.x("create-tauri-app@latest", p.name),
        { p.pm, "install", cwd = p.path },
      }
    end,
  },

  -- Copy a local folder. {{name}}, {{module}}, {{snake}} and {{pascal}} are
  -- replaced in file names and contents.
  { id = "slides", name = "Slides", source = "~/templates/slides", open = "slides.md" },

  -- Clone a repository (its history is dropped and a fresh repo is created).
  { id = "starter", name = "My starter", repo = "you/starter", open = "src/index.ts" },

  -- Write files.
  {
    id = "scratch",
    name = "Scratch",
    files = { ["main.lua"] = "print('{{name}}')\n" },
    open = "main.lua",
  },
},
```

The template fields are:

| Field | |
| --- | --- |
| `id`, `name` | Required |
| `category` | Group in the picker (default `"Other"`) |
| `icon`, `color`, `desc` | How it looks in the picker |
| `cmd` | argv list, a list of argv lists, a shell string, or `function(p)` returning one. Placeholders work in static commands |
| `files` | `{ [path] = text }`, or `function(p)` returning that. Written after the commands |
| `source` | Local folder to copy |
| `repo` | `"user/repo"` (GitHub) or any git URL to clone |
| `variants` | `{ { id, name, desc?, icon?, color?, open?, args?, files? }, … }`, a choice before the location. The id is `p.variant` |
| `uses_pm` | Ask for a package manager and set `p.pm` |
| `requires` | Executables the template needs, e.g. `{ "cargo" }` |
| `creates_dir` | Whether the command creates the project folder itself. Defaults to true when there's a `cmd` or `repo`, false otherwise. When false, the folder is made first and commands run inside it |
| `default_name` | Suggested name |
| `open` | File, or list of candidate files, to open afterwards (the first that exists) |
| `args` | Extra arguments for the first command |
| `post` | `function(p)` run after the commands and files |
| `git` | `false` to skip `git init` |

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

## Health

`:checkhealth swarm` shows which templates are available and which tools are missing.

## Tests

```sh
nvim -l tests/run.lua
```

The Go, Rust and Python tests run only if `go`, `cargo` and `uv` are installed. None of the tests need the network.
