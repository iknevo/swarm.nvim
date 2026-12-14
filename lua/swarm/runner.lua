-- Runs the project's commands in a terminal inside a float, so their own
-- interactive prompts work as usual.
local config = require("swarm.config")
local hl = require("swarm.hl")
local picker = require("swarm.picker")

local M = {}

local api = vim.api

local function size(v, total)
  return v <= 1 and math.floor(total * v) or v
end

---@param p SwarmProject
---@param script string
---@param on_done fun(ok: boolean)
function M.run(p, script, on_done)
  hl.setup()
  local opts = config.options.runner
  local cols, lines = vim.o.columns, vim.o.lines
  local width = math.max(40, math.min(size(opts.width, cols), cols - 4))
  local height = math.max(8, math.min(size(opts.height, lines), lines - 4))

  local border = picker.border()
  local framed = border ~= "none"
  local icon = picker.glyph(0xf120, "")
  local title = ("%s Creating %s · %s"):format(icon, p.name, p.template.name):gsub("^ ", "")

  local buf = api.nvim_create_buf(false, true)
  local win_cfg = {
    relative = "editor",
    width = width,
    height = height,
    row = math.floor((lines - height) / 2) - 1,
    col = math.floor((cols - width) / 2),
    style = "minimal",
    border = border,
  }
  if framed then
    win_cfg.title = { { " " .. title .. " ", "SwarmTitle" } }
    win_cfg.title_pos = "center"
    win_cfg.footer = { { " <C-q> cancel ", "SwarmFooter" } }
    win_cfg.footer_pos = "center"
  end
  local win = api.nvim_open_win(buf, true, win_cfg)
  vim.wo[win].winhighlight = "NormalFloat:SwarmNormal,FloatBorder:SwarmBorder,FloatTitle:SwarmTitle,FloatFooter:SwarmFooter"

  local running, finished = true, false

  local function set_footer(text, group)
    if framed and api.nvim_win_is_valid(win) then
      api.nvim_win_set_config(win, { footer = { { " " .. text .. " ", group } }, footer_pos = "center" })
    end
  end

  local function close()
    if api.nvim_win_is_valid(win) then
      pcall(api.nvim_win_close, win, true)
    end
    if api.nvim_buf_is_valid(buf) then
      pcall(api.nvim_buf_delete, buf, { force = true })
    end
  end

  local job
  local function finish(code)
    if finished then
      return
    end
    running = false
    if code == 0 then
      finished = true
      close()
      on_done(true)
      return
    end
    if api.nvim_get_current_win() == win then
      vim.cmd("stopinsert")
    end
    set_footer(("%s exited with %d · q close"):format(picker.glyph(0xf00d, "✗"), code), "SwarmError")
  end

  local job_opts = {
    cwd = p.location,
    on_exit = function(_, code)
      vim.schedule(function()
        finish(code)
      end)
    end,
  }
  local cmd = { "sh", "-c", script }
  if vim.fn.has("nvim-0.11") == 1 then
    job_opts.term = true
    job = vim.fn.jobstart(cmd, job_opts)
  else
    job = vim.fn.termopen(cmd, job_opts)
  end
  if job <= 0 then
    close()
    vim.notify("swarm: couldn't start the shell", vim.log.levels.ERROR)
    on_done(false)
    return
  end

  -- Closing the window: stop the job and offer to remove a half-made project.
  local function cancel()
    close()
  end
  api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(win),
    once = true,
    callback = function()
      vim.schedule(function()
        if finished then
          return
        end
        finished = true
        if running then
          pcall(vim.fn.jobstop, job)
        end
        if api.nvim_buf_is_valid(buf) then
          pcall(api.nvim_buf_delete, buf, { force = true })
        end
        require("swarm.project").cleanup(p)
        on_done(false)
      end)
    end,
  })
  vim.keymap.set("t", "<C-q>", cancel, { buffer = buf, nowait = true })
  vim.keymap.set("n", "<C-q>", cancel, { buffer = buf, nowait = true })
  vim.keymap.set("n", "q", cancel, { buffer = buf, nowait = true })
  -- Deferred: the picker's :stopinsert from closing would otherwise win.
  vim.schedule(function()
    if running and api.nvim_get_current_win() == win then
      vim.cmd("startinsert")
    end
  end)
end

return M
