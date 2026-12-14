return {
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
