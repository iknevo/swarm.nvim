return {
  {
    id = "hono",
    name = "Hono",
    category = "Backend",
    icon = 0xf06d,
    color = "#e36002",
    desc = "Web standards API: Bun, Node, Workers…",
    uses_pm = true,
    default_name = "my-api",
    cmd = function(p)
      return p.x("create-hono@latest", p.name, "--pm", p.pm, "--install")
    end,
    open = { "src/index.ts", "src/index.tsx", "index.ts" },
  },
  {
    id = "nest",
    name = "NestJS",
    category = "Backend",
    icon = 0xf1b2,
    color = "#e0234e",
    desc = "Structured Node.js server framework",
    uses_pm = true,
    default_name = "my-api",
    cmd = function(p)
      return p.x("@nestjs/cli@latest", "new", p.name, "--package-manager", p.pm)
    end,
    open = { "src/app.controller.ts", "src/main.ts" },
  },
}
