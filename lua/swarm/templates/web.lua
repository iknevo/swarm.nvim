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
  {
    id = "next-shadcn",
    name = "Next.js + shadcn/ui",
    category = "Web",
    icon = 0xe7ba,
    desc = "Next.js with shadcn/ui set up (shadcn create)",
    uses_pm = true,
    default_name = "my-app",
    cmd = function(p)
      return p.x("shadcn@latest", "create", "--template", "next", "--name", p.name, "--no-monorepo")
    end,
    open = { "app/page.tsx", "src/app/page.tsx" },
  },
  {
    id = "turborepo",
    name = "Turborepo",
    category = "Web",
    icon = 0xf1b3,
    color = "#ff1e56",
    desc = "Monorepo: apps/ and packages/ with workspaces",
    uses_pm = true,
    default_name = "my-monorepo",
    cmd = function(p)
      return p.x("create-turbo@latest", p.name, "--package-manager", p.pm)
    end,
    open = { "apps/web/app/page.tsx", "apps/web/src/app/page.tsx", "turbo.json" },
  },
  {
    id = "three-gsap",
    name = "Three.js + GSAP",
    category = "Web",
    icon = 0xf1b2,
    color = "#88ce02",
    desc = "Vite, a Three.js scene and GSAP, for creative sites",
    uses_pm = true,
    default_name = "my-scene",
    cmd = function(p)
      return {
        p.x("create-vite@latest", p.name, "--template", "vanilla-ts", "--no-immediate"),
        p.add({ "three", "gsap" }),
        p.add({ "@types/three" }, true),
      }
    end,
    -- Replace the counter demo create-vite writes.
    files = {
      ["src/main.ts"] = [[
import "./style.css";
import * as THREE from "three";
import { gsap } from "gsap";
import { ScrollTrigger } from "gsap/ScrollTrigger";

gsap.registerPlugin(ScrollTrigger);

const canvas = document.querySelector<HTMLCanvasElement>("#scene")!;
const renderer = new THREE.WebGLRenderer({ canvas, antialias: true, alpha: true });
renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));

const scene = new THREE.Scene();
const camera = new THREE.PerspectiveCamera(45, 1, 0.1, 100);
camera.position.set(0, 0, 6);

const mesh = new THREE.Mesh(
  new THREE.TorusKnotGeometry(1, 0.32, 200, 32),
  new THREE.MeshStandardMaterial({ color: 0x88ce02, roughness: 0.35, metalness: 0.4 }),
);
scene.add(mesh);
scene.add(new THREE.AmbientLight(0xffffff, 0.4));
const light = new THREE.DirectionalLight(0xffffff, 2);
light.position.set(3, 4, 5);
scene.add(light);

function resize() {
  const { innerWidth: w, innerHeight: h } = window;
  renderer.setSize(w, h, false);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
window.addEventListener("resize", resize);
resize();

// Intro, then the knot turns as you scroll.
gsap.from(mesh.scale, { x: 0, y: 0, z: 0, duration: 1.4, ease: "expo.out" });
gsap.from("h1", { y: 40, opacity: 0, duration: 1, delay: 0.3, ease: "power3.out" });
gsap.to(mesh.rotation, {
  y: Math.PI * 2,
  ease: "none",
  scrollTrigger: { trigger: "main", start: "top top", end: "bottom bottom", scrub: 1 },
});

renderer.setAnimationLoop((time) => {
  mesh.rotation.x = time / 4000;
  renderer.render(scene, camera);
});
]],
      ["src/style.css"] = [[
* {
  margin: 0;
  box-sizing: border-box;
}

body {
  background: #0b0b0f;
  color: #f4f4f5;
  font-family: system-ui, sans-serif;
}

#scene {
  position: fixed;
  inset: 0;
  width: 100%;
  height: 100%;
}

main {
  position: relative;
  height: 300vh;
}

h1 {
  position: sticky;
  top: 40vh;
  text-align: center;
  font-size: clamp(2.5rem, 8vw, 6rem);
  letter-spacing: -0.04em;
  mix-blend-mode: difference;
}
]],
      ["index.html"] = [[
<!doctype html>
<html lang="en">
  <head>
    <meta charset="UTF-8" />
    <meta name="viewport" content="width=device-width, initial-scale=1.0" />
    <title>{{name}}</title>
  </head>
  <body>
    <canvas id="scene"></canvas>
    <main>
      <h1>{{name}}</h1>
    </main>
    <script type="module" src="/src/main.ts"></script>
  </body>
</html>
]],
    },
    -- Drop the leftovers of create-vite's counter demo.
    post = function(p)
      vim.fn.delete(p.path .. "/src/counter.ts")
      vim.fn.delete(p.path .. "/src/typescript.svg")
      vim.fn.delete(p.path .. "/src/assets", "rf")
    end,
    open = "src/main.ts",
  },
}
