return {
  {
    id = "opentui",
    name = "OpenTUI",
    category = "Apps",
    icon = 0xf120,
    color = "#f9f1a5",
    desc = "Terminal UI in TypeScript (Bun)",
    requires = { "bun" },
    name_rule = "npm",
    default_name = "my-tui",
    variants = {
      { id = "core", name = "Core", desc = "The imperative API", icon = 0xf06e6, color = "#3178c6" },
      { id = "react", name = "React", desc = "@opentui/react", icon = 0xe7ba, color = "#61dafb" },
      { id = "solid", name = "Solid", desc = "@opentui/solid", color = "#4f88c6" },
    },
    cmd = function(p)
      return { "bunx", "create-tui@latest", p.name, "--template", p.variant }
    end,
    open = { "src/index.tsx", "src/index.ts", "index.tsx", "index.ts" },
  },
  {
    id = "flutter",
    name = "Flutter",
    category = "Apps",
    icon = 0xe798,
    color = "#02569b",
    desc = "flutter create: mobile, desktop and web",
    requires = { "flutter" },
    name_rule = "dart",
    default_name = "my_app",
    cmd = function(p)
      return { "flutter", "create", p.name }
    end,
    open = "lib/main.dart",
  },
  {
    id = "expo",
    name = "Expo",
    category = "Apps",
    icon = 0xf10b,
    color = "#4630eb",
    desc = "React Native for iOS, Android and web",
    uses_pm = true,
    default_name = "my-app",
    cmd = function(p)
      return p.x("create-expo-app@latest", p.name)
    end,
    open = { "src/app/index.tsx", "app/index.tsx", "app/(tabs)/index.tsx", "src/app/(tabs)/index.tsx", "App.tsx" },
  },
  {
    id = "tauri",
    name = "Tauri",
    category = "Apps",
    icon = 0xf108,
    color = "#24c8db",
    desc = "Desktop app: web frontend, Rust backend",
    uses_pm = true,
    requires = { "cargo" },
    default_name = "my-app",
    cmd = function(p)
      return {
        p.x("create-tauri-app@latest", p.name, "--manager", p.pm),
        { p.pm, "install", cwd = p.path },
      }
    end,
    open = { "src/App.tsx", "src/App.vue", "src/App.svelte", "src/routes/+page.svelte", "src/main.ts", "src-tauri/src/lib.rs" },
  },
  {
    id = "ratatui",
    name = "Ratatui",
    category = "Apps",
    icon = 0xf120,
    color = "#dea584",
    desc = "Terminal UI in Rust",
    requires = { "cargo" },
    name_rule = "cargo",
    default_name = "my-tui",
    cmd = function(p)
      return {
        { "cargo", "new", p.name },
        { "cargo", "add", "ratatui", cwd = p.path },
      }
    end,
    -- Replaces the main.rs that `cargo new` writes.
    files = {
      ["src/main.rs"] = [[
use ratatui::{
    crossterm::event::{self, Event, KeyCode},
    widgets::{Block, Paragraph},
    DefaultTerminal, Frame,
};

fn main() -> std::io::Result<()> {
    let mut terminal = ratatui::init();
    let result = run(&mut terminal);
    ratatui::restore();
    result
}

fn run(terminal: &mut DefaultTerminal) -> std::io::Result<()> {
    loop {
        terminal.draw(draw)?;
        if let Event::Key(key) = event::read()? {
            if key.code == KeyCode::Char('q') {
                return Ok(());
            }
        }
    }
}

fn draw(frame: &mut Frame) {
    let text = Paragraph::new("Hello from {{name}}! Press q to quit.")
        .block(Block::bordered().title(" {{name}} "));
    frame.render_widget(text, frame.area());
}
]],
    },
    open = "src/main.rs",
  },
}
