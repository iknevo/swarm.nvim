return {
  {
    id = "bun",
    name = "Bun",
    category = "Languages",
    icon = 0xf06e6,
    color = "#f9f1e1",
    desc = "bun init: scripts, CLIs, React apps",
    requires = { "bun" },
    name_rule = "npm",
    default_name = "my-app",
    variants = {
      { id = "blank", name = "Blank", desc = "TypeScript, index.ts", open = { "index.ts" } },
      { id = "react", name = "React", desc = "bun init --react", icon = 0xe7ba, color = "#61dafb" },
      { id = "tailwind", name = "React + Tailwind", desc = "bun init --react=tailwind", icon = 0xe7ba, color = "#38bdf8" },
      { id = "shadcn", name = "React + shadcn/ui", desc = "bun init --react=shadcn", icon = 0xe7ba },
    },
    cmd = function(p)
      local argv = { "bun", "init", "--yes" }
      if p.variant == "react" then
        argv[#argv + 1] = "--react"
      elseif p.variant ~= "blank" then
        argv[#argv + 1] = "--react=" .. p.variant
      end
      argv[#argv + 1] = p.name
      return argv
    end,
    open = { "src/App.tsx", "src/index.tsx", "src/index.ts", "index.ts" },
  },
  {
    id = "rust",
    name = "Rust",
    category = "Languages",
    icon = 0xf1617,
    color = "#dea584",
    desc = "cargo new",
    requires = { "cargo" },
    name_rule = "cargo",
    default_name = "my-crate",
    variants = {
      { id = "bin", name = "Binary", desc = "cargo new", open = { "src/main.rs" } },
      { id = "lib", name = "Library", desc = "cargo new --lib", open = { "src/lib.rs" } },
    },
    cmd = function(p)
      local argv = { "cargo", "new", p.name }
      if p.variant == "lib" then
        argv[#argv + 1] = "--lib"
      end
      return argv
    end,
  },
  {
    id = "go",
    name = "Go",
    category = "Languages",
    icon = 0xf07d3,
    color = "#00add8",
    desc = "go mod init + main.go",
    requires = { "go" },
    name_rule = "go",
    default_name = "my-app",
    -- Prepended to the name for the module path, e.g. "github.com/you/".
    module_prefix = "",
    creates_dir = false,
    cmd = function(p)
      return { "go", "mod", "init", (p.template.module_prefix or "") .. p.name }
    end,
    files = {
      ["main.go"] = [[
package main

import "fmt"

func main() {
	fmt.Println("Hello from {{name}}")
}
]],
    },
    open = "main.go",
  },
  {
    id = "python",
    name = "Python",
    category = "Languages",
    icon = 0xf0320,
    color = "#ffd43b",
    desc = "uv init",
    requires = { "uv" },
    name_rule = "python",
    default_name = "my-project",
    variants = {
      { id = "app", name = "App", desc = "uv init: a script with main.py", open = { "main.py" } },
      { id = "package", name = "Package", desc = "uv init --package: installable CLI" },
      { id = "lib", name = "Library", desc = "uv init --lib" },
    },
    cmd = function(p)
      local argv = { "uv", "init", p.name }
      if p.variant ~= "app" then
        argv[#argv + 1] = "--" .. p.variant
      end
      return argv
    end,
    open = { "src/{{snake}}/__init__.py", "main.py" },
  },
}
