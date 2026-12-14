-- Runs commands one after another in a terminal inside a float, so their
-- own interactive prompts work as usual.
--
-- There is no shell in between: each command is its own pty job, and its
-- output is piped into one terminal buffer. That keeps quoting out of the
-- picture and works the same on every platform.
local config = require("swarm.config")
local hl = require("swarm.hl")
local picker = require("swarm.picker")
local project = require("swarm.project")

local M = {}

local api = vim.api

local function size(v, total)
  return v <= 1 and math.floor(total * v) or v
end

-- argv with the program resolved to its full path. On Windows that finds
-- "npx.cmd" for "npx".
local function resolve(argv)
  local exe = vim.fn.exepath(argv[1])
  if exe == "" then
    return nil
  end
  local out = { exe }
  for i = 2, #argv do
    out[i] = argv[i]
  end
  return out
end

---@class SwarmRunOpts
---@field project SwarmProject
---@field commands table[] argv lists, each with an optional `cwd`
---@field title string|nil
---@field on_done fun(result: "ok"|"back"|"closed")
---@field can_back boolean|nil offer "back" when a command fails
---@field cleanup boolean|nil offer to remove the project folder on failure/cancel (default true)
---@field hold boolean|nil keep the window open after success until a key is pressed

---@param o SwarmRunOpts
function M.run(o)
  hl.setup()
  local p = o.project
  local opts = config.options.runner
  local cols, lines = vim.o.columns, vim.o.lines
  local width = math.max(40, math.min(size(opts.width, cols), cols - 4))
  local height = math.max(8, math.min(size(opts.height, lines), lines - 4))

  local border = picker.border()
  local framed = border ~= "none"
  local icon = picker.glyph(0xf120, "")
  local title = (icon .. " " .. (o.title or ("Creating %s · %s"):format(p.name, p.template.name))):gsub("^ ", "")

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

  -- running: a job is alive. state: nil while running, then "ok" / "failed".
  local job, state, done = nil, nil, false

  -- Keys typed into the terminal go to the current job.
  local term = api.nvim_open_term(buf, {
    on_input = function(_, _, _, data)
      if job then
        pcall(vim.fn.chansend, job, data)
      end
    end,
  })

  local function say(text)
    pcall(api.nvim_chan_send, term, text)
  end

  local function set_footer(text, group)
    if framed and api.nvim_win_is_valid(win) then
      api.nvim_win_set_config(win, { footer = { { " " .. text .. " ", group } }, footer_pos = "center" })
    end
  end

  local function close_window()
    if api.nvim_win_is_valid(win) then
      pcall(api.nvim_win_close, win, true)
    end
    if api.nvim_buf_is_valid(buf) then
      pcall(api.nvim_buf_delete, buf, { force = true })
    end
  end

  -- Ends the run, once: close the window, clean up if it didn't work, report.
  local function finish(result)
    if done then
      return
    end
    done = true
    if job then
      pcall(vim.fn.jobstop, job)
      job = nil
    end
    close_window()
    if result ~= "ok" and o.cleanup ~= false then
      project.cleanup(p)
    end
    o.on_done(result)
  end

  local function leave_terminal_mode()
    if api.nvim_get_current_win() == win then
      vim.cmd("stopinsert")
    end
  end

  local function succeeded()
    state = "ok"
    if not o.hold then
      return finish("ok")
    end
    leave_terminal_mode()
    set_footer(("%s done · <CR> continue"):format(picker.glyph(0xf00c, "✓")), "SwarmOk")
  end

  local function failed(code, why)
    state = "failed"
    say(("\r\n\27[31m%s\27[0m\r\n"):format(why or ("exited with " .. code)))
    leave_terminal_mode()
    local keys = o.can_back and "b back · q close" or "q close"
    set_footer(("%s %s · %s"):format(picker.glyph(0xf00d, "✗"), why or ("exited with " .. code), keys), "SwarmError")
  end

  local index = 0
  local function next_command()
    index = index + 1
    local argv = o.commands[index]
    if not argv then
      return succeeded()
    end
    say(("%s\27[2m$ %s\27[0m\r\n\r\n"):format(index > 1 and "\r\n" or "", project.display(argv)))
    local resolved = resolve(argv)
    if not resolved then
      return failed(127, argv[1] .. " not found")
    end
    local ok, id = pcall(vim.fn.jobstart, resolved, {
      pty = true,
      cwd = argv.cwd or p.cwd,
      width = width,
      height = height,
      env = { TERM = "xterm-256color", COLORTERM = "truecolor" },
      on_stdout = function(_, data)
        say(table.concat(data, "\n"))
      end,
      on_exit = function(_, code)
        vim.schedule(function()
          job = nil
          if done then
            return
          end
          if code == 0 then
            next_command()
          else
            failed(code)
          end
        end)
      end,
    })
    if not ok or id <= 0 then
      return failed(126, "couldn't start " .. argv[1])
    end
    job = id
  end

  local function map(modes, lhs, fn)
    vim.keymap.set(modes, lhs, fn, { buffer = buf, nowait = true, silent = true })
  end
  map({ "t", "n" }, "<C-q>", function()
    finish(state == "ok" and "ok" or "closed")
  end)
  map("n", "q", function()
    finish(state == "ok" and "ok" or "closed")
  end)
  map("n", "<CR>", function()
    if state == "ok" then
      finish("ok")
    end
  end)
  map("n", "b", function()
    if state == "failed" and o.can_back then
      finish("back")
    end
  end)
  map("n", "<BS>", function()
    if state == "failed" and o.can_back then
      finish("back")
    end
  end)
  -- The window closed some other way (:q, <C-w>c).
  api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(win),
    once = true,
    callback = function()
      vim.schedule(function()
        finish(state == "ok" and "ok" or "closed")
      end)
    end,
  })

  next_command()
  -- Deferred: the picker's :stopinsert from closing would otherwise win.
  vim.schedule(function()
    if not done and state == nil and api.nvim_get_current_win() == win then
      vim.cmd("startinsert")
    end
  end)
end

return M
