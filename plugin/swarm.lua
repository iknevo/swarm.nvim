if vim.g.loaded_swarm then
  return
end
vim.g.loaded_swarm = 1

vim.api.nvim_create_user_command("Swarm", function(o)
  require("swarm").open(o.args ~= "" and o.args or nil)
end, {
  nargs = "?",
  complete = function(lead)
    local ids = {}
    for _, t in ipairs(require("swarm.templates").list()) do
      if t.id:find(lead, 1, true) == 1 then
        ids[#ids + 1] = t.id
      end
    end
    return ids
  end,
  desc = "Create a new project from a template",
})
