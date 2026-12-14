return {
  {
    id = "slidev",
    name = "Slidev",
    category = "Other",
    icon = 0xf1c4,
    color = "#2b90b6",
    desc = "Slides written in Markdown",
    uses_pm = true,
    default_name = "my-talk",
    -- Written by hand instead of create-slidev, which starts a dev server
    -- when it finishes. The files go in first, then the install runs.
    creates_dir = false,
    files = {
      ["package.json"] = [[
{
  "name": "{{name}}",
  "type": "module",
  "private": true,
  "scripts": {
    "dev": "slidev --open",
    "build": "slidev build",
    "export": "slidev export"
  },
  "dependencies": {
    "@slidev/cli": "latest",
    "@slidev/theme-default": "latest",
    "@slidev/theme-seriph": "latest",
    "vue": "latest"
  }
}
]],
      ["slides.md"] = [[
---
theme: seriph
title: {{name}}
---

# {{name}}

Press <kbd>space</kbd> for the next slide

---

# A slide

- Written in Markdown
- With code, diagrams and Vue components

```ts
console.log("Hello from {{name}}")
```
]],
      [".gitignore"] = "node_modules\ndist\n.DS_Store\n*.local\n",
    },
    cmd = function(p)
      return { p.pm, "install" }
    end,
    open = "slides.md",
  },
  {
    id = "github",
    name = "From GitHub",
    category = "Other",
    icon = 0xf09b,
    desc = "Clone a repository as a fresh project",
    ask = {
      {
        key = "repo",
        placeholder = "user/repo or a git URL",
        hint = "Cloned without its history; a new repository is created.",
        validate = function(v)
          if v:find("%s") then
            return "That doesn't look like a repository"
          end
          if not (v:find("^[%w%._%-]+/[%w%._%-]+$") or v:find("://") or v:find("^git@") or v:find("^[~/%.]")) then
            return "Use user/repo or a git URL"
          end
        end,
      },
    },
    repo = function(p)
      return p.answers.repo
    end,
    -- The repository's own name.
    default_name = function(answers)
      local name = (answers.repo or ""):gsub("/+$", ""):gsub("%.git$", ""):match("([^/:]+)$")
      return name or "my-project"
    end,
    open = { "README.md", "readme.md", "Readme.md" },
  },
  {
    id = "empty",
    name = "Empty",
    category = "Other",
    icon = 0xf024b,
    desc = "A folder with a README and git",
    default_name = "my-project",
    files = {
      ["README.md"] = "# {{name}}\n",
    },
    open = "README.md",
  },
}
