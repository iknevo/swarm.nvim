-- Icons are Nerd Font codepoints; colors are brand colors (override the
-- SwarmIcon_<id> highlight groups to change them).
return {
  {
    id = "next",
    name = "Next.js",
    category = "Web",
    icon = 0xe7ba,
    desc = "React framework, App Router",
    uses_pm = true,
    default_name = "my-app",
    cmd = function(p)
      return p.x("create-next-app@latest", p.name, "--use-" .. p.pm)
    end,
    open = { "app/page.tsx", "src/app/page.tsx", "app/page.js", "src/app/page.js", "pages/index.tsx" },
  },
  {
    id = "vite",
    name = "Vite",
    category = "Web",
    icon = 0xf0e7,
    color = "#bd34fe",
    desc = "React, Vue, Svelte, Solid… SPA",
    uses_pm = true,
    default_name = "my-app",
    variants = {
      { id = "react-ts", name = "React", icon = 0xe7ba, color = "#61dafb" },
      { id = "vue-ts", name = "Vue", icon = 0xf0844, color = "#42b883" },
      { id = "svelte-ts", name = "Svelte", icon = 0xe697, color = "#ff3e00" },
      { id = "solid-ts", name = "Solid", color = "#4f88c6" },
      { id = "preact-ts", name = "Preact", color = "#673ab8" },
      { id = "lit-ts", name = "Lit", color = "#324fff" },
      { id = "qwik-ts", name = "Qwik", color = "#ac7ef4" },
      { id = "vanilla-ts", name = "Vanilla", desc = "TypeScript, no framework", icon = 0xf06e6, color = "#3178c6" },
    },
    cmd = function(p)
      return {
        -- --no-immediate: don't install and start the dev server inside the window.
        p.x("create-vite@latest", p.name, "--template", p.variant, "--no-immediate"),
        { p.pm, "install", cwd = p.path },
      }
    end,
    open = { "src/App.tsx", "src/App.vue", "src/App.svelte", "src/app.tsx", "src/main.tsx", "src/main.ts" },
  },
  {
    id = "sveltekit",
    name = "SvelteKit",
    category = "Web",
    icon = 0xe697,
    color = "#ff3e00",
    desc = "sv create, add-ons picked in the prompts",
    uses_pm = true,
    default_name = "my-app",
    cmd = function(p)
      return p.x("sv@latest", "create", p.name, "--install", p.pm)
    end,
    open = { "src/routes/+page.svelte", "src/lib/index.ts", "src/lib/index.js" },
  },
  {
    id = "astro",
    name = "Astro",
    category = "Web",
    icon = 0xe6b3,
    color = "#ff5d01",
    desc = "Content sites, blogs, docs",
    uses_pm = true,
    default_name = "my-site",
    cmd = function(p)
      return p.x("create-astro@latest", p.name, "--skip-houston")
    end,
    open = { "src/pages/index.astro" },
  },
  {
    id = "react-router",
    name = "React Router",
    category = "Web",
    icon = 0xf126,
    color = "#f44250",
    desc = "Framework mode (formerly Remix)",
    uses_pm = true,
    default_name = "my-app",
    cmd = function(p)
      return p.x("create-react-router@latest", p.name, "--package-manager", p.pm)
    end,
    open = { "app/routes/home.tsx", "app/root.tsx" },
  },
  {
    id = "tanstack-start",
    name = "TanStack Start",
    category = "Web",
    icon = 0xf005,
    color = "#eab308",
    desc = "Full-stack React or Solid on TanStack Router",
    uses_pm = true,
    default_name = "my-app",
    cmd = function(p)
      return p.x("@tanstack/cli@latest", "create", p.name, "--package-manager", p.pm)
    end,
    open = { "src/routes/index.tsx", "src/routes/__root.tsx" },
  },
  {
    id = "nuxt",
    name = "Nuxt",
    category = "Web",
    icon = 0xf0844,
    color = "#00dc82",
    desc = "Vue framework",
    uses_pm = true,
    default_name = "my-app",
    cmd = function(p)
      return p.x("create-nuxt@latest", p.name, "--packageManager=" .. p.pm)
    end,
    open = { "app/app.vue", "app.vue" },
  },
  {
    id = "t3",
    name = "T3 App",
    category = "Web",
    icon = 0xf1b3,
    color = "#a855f7",
    desc = "Next.js with tRPC, Drizzle or Prisma, auth",
    uses_pm = true,
    default_name = "my-app",
    cmd = function(p)
      return p.x("create-t3-app@latest", p.name)
    end,
    open = { "src/app/page.tsx", "src/pages/index.tsx" },
  },
}
