-- A small picker: a one-line input on top of a list, drawn as one box.
-- The same windows are reused from step to step of the wizard.
local config = require("swarm.config")
local hl = require("swarm.hl")

local M = {}

local api = vim.api
local ns = api.nvim_create_namespace("swarm.list")
local ns_input = api.nvim_create_namespace("swarm.input")
local augroup = api.nvim_create_augroup("swarm.picker", { clear = true })
local dw = vim.fn.strdisplaywidth

---@class SwarmPickerSpec
---@field title string
---@field placeholder string|nil
---@field crumbs string|nil shown on the right of the input
---@field query string|nil initial input
---@field footer string|nil
---@field source fun(query: string): table[] rows
---@field on_submit fun(row: table|nil, query: string)
---@field on_back fun()|nil
---@field keys table<string, fun(query: string)>|nil extra keys for this step
---@field on_tab fun(row: table|nil, query: string, delta: integer): boolean|nil return true if handled

local S = {} -- { input_buf, input_win, list_buf, list_win, spec, rows, sel, prev_win }

local function valid(win)
  return win ~= nil and api.nvim_win_is_valid(win)
end

function M.is_open()
  return valid(S.input_win)
end

function M.icons()
  return config.options.icons ~= false
end

--- A Nerd Font glyph from a codepoint, or `fallback` when icons are off.
function M.glyph(code, fallback)
  if not M.icons() or not code then
    return fallback or ""
  end
  if type(code) == "string" then
    return code
  end
  return vim.fn.nr2char(code)
end

---------------------------------------------------------------------------
-- Layout
---------------------------------------------------------------------------

-- Borders for the input (top) and list (bottom) so they join into one box.
local JOINED = {
  rounded = {
    top = { "╭", "─", "╮", "│", "┤", "─", "├", "│" },
    bottom = { "", "", "", "│", "╯", "─", "╰", "│" },
  },
  single = {
    top = { "┌", "─", "┐", "│", "┤", "─", "├", "│" },
    bottom = { "", "", "", "│", "┘", "─", "└", "│" },
  },
  double = {
    top = { "╔", "═", "╗", "║", "╣", "═", "╠", "║" },
    bottom = { "", "", "", "║", "╝", "═", "╚", "║" },
  },
  bold = {
    top = { "┏", "━", "┓", "┃", "┫", "━", "┣", "┃" },
    bottom = { "", "", "", "┃", "┛", "━", "┗", "┃" },
  },
}

function M.border()
  local b = config.options.window.border
  if b == nil or b == "" then
    local ok, wb = pcall(function()
      return vim.o.winborder
    end)
    b = (ok and wb and wb ~= "") and wb or "rounded"
  end
  return b
end

local function layout(nrows)
  local opts = config.options.window
  local cols, lines = vim.o.columns, vim.o.lines
  local width = opts.width <= 1 and math.floor(cols * opts.width) or opts.width
  width = math.max(30, math.min(width, cols - 4))
  local maxh = opts.height <= 1 and math.floor(lines * opts.height) or opts.height
  maxh = math.max(3, math.min(maxh, lines - 8))
  local height = math.max(1, math.min(nrows, maxh))

  local style = M.border()
  local joined = type(style) == "string" and JOINED[style]
  local none = style == "none"
  local offset = none and 1 or 3
  -- Anchored to the tallest list so the box doesn't jump while filtering.
  local row = math.max(0, math.floor((lines - (offset + maxh + 1)) / 2) - 1)
  local col = math.max(0, math.floor((cols - width - 2) / 2))
  return {
    width = width,
    none = none,
    input = { row = row, col = col, width = width, height = 1, border = joined and joined.top or style },
    list = { row = row + offset, col = col, width = width, height = height, border = joined and joined.bottom or style },
  }
end

--- Inner width of the list, for right-aligned row content.
function M.width()
  return layout(1).width
end

---------------------------------------------------------------------------
-- Rows
---------------------------------------------------------------------------

--- A row from segments { text, hl_group? }. `opts.right` segments are aligned
--- to the right edge.
---@return table row { text, hls, kind, value, disabled, selected }
function M.row(segs, opts)
  opts = opts or {}
  local parts, hls, col = {}, {}, 0
  local function add(seg)
    if seg[2] then
      hls[#hls + 1] = { col, col + #seg[1], seg[2] }
    end
    parts[#parts + 1] = seg[1]
    col = col + #seg[1]
  end
  for _, s in ipairs(segs) do
    add(s)
  end
  if opts.right and #opts.right > 0 then
    local used, rw = dw(table.concat(parts)), 0
    for _, s in ipairs(opts.right) do
      rw = rw + dw(s[1])
    end
    local gap = (opts.width or M.width()) - used - rw - 1
    if gap >= 2 then
      add({ string.rep(" ", gap) })
      for _, s in ipairs(opts.right) do
        add(s)
      end
    end
  end
  for _, h in ipairs(opts.match or {}) do
    hls[#hls + 1] = { h[1], h[2], "SwarmMatch", 200 }
  end
  return {
    text = table.concat(parts),
    hls = hls,
    kind = opts.kind or "item",
    value = opts.value,
    disabled = opts.disabled,
    selected = opts.selected,
  }
end

--- Cuts `s` to display width `w` from the left: "…/end/of/path".
function M.truncate_left(s, w)
  if w <= 1 then
    return ""
  end
  if dw(s) <= w then
    return s
  end
  local n = vim.fn.strchars(s)
  local out = s
  local k = 0
  while dw(out) > w - 1 and k < n do
    k = k + 1
    out = vim.fn.strcharpart(s, k)
  end
  return "…" .. out
end

function M.header(text)
  return M.row({ { " " .. text, "SwarmCategory" } }, { kind = "header" })
end

function M.info(segs)
  return M.row(segs, { kind = "info" })
end

function M.blank()
  return { text = "", hls = {}, kind = "info" }
end

--- Byte ranges to highlight for fuzzy match positions (character indexes)
--- within `str`, which starts at byte `offset` of the row.
function M.match_ranges(str, positions, offset)
  local out = {}
  local nchars = vim.fn.strchars(str)
  for _, p in ipairs(positions or {}) do
    if p < nchars then
      local s = vim.fn.byteidx(str, p)
      local e = vim.fn.byteidx(str, p + 1)
      if s >= 0 and e > s then
        out[#out + 1] = { offset + s, offset + e }
      end
    end
  end
  return out
end

--- Fuzzy filters `items` (each with a `search` string) by `query`.
---@return { item: table, pos: integer[] }[] best matches first
function M.fuzzy(items, query)
  local out = {}
  if query == "" then
    for i, it in ipairs(items) do
      out[i] = { item = it, pos = {} }
    end
    return out
  end
  local keys = {}
  for i, it in ipairs(items) do
    keys[i] = { search = it.search, idx = i }
  end
  local res = vim.fn.matchfuzzypos(keys, query, { key = "search" })
  for i, k in ipairs(res[1]) do
    out[i] = { item = items[k.idx], pos = res[2][i] }
  end
  return out
end

--- Rows for matches: grouped under headers (item.group) when not filtering.
function M.grouped(matches, query, make_row)
  local rows, last = {}, nil
  for _, m in ipairs(matches) do
    local g = m.item.group
    if query == "" and g and g ~= last then
      if last ~= nil then
        rows[#rows + 1] = M.blank()
      end
      rows[#rows + 1] = M.header(g)
      last = g
    end
    rows[#rows + 1] = make_row(m.item, m.pos)
  end
  return rows
end

---------------------------------------------------------------------------
-- Rendering
---------------------------------------------------------------------------

local function query()
  if not (S.input_buf and api.nvim_buf_is_valid(S.input_buf)) then
    return ""
  end
  return api.nvim_buf_get_lines(S.input_buf, 0, 1, false)[1] or ""
end
M.query = query

local function selectable(row)
  return row and row.kind == "item"
end

local function place_cursor(reset)
  if not valid(S.list_win) then
    return
  end
  -- From the top first, so headers above the selection stay in view.
  if reset or not S.sel then
    pcall(api.nvim_win_set_cursor, S.list_win, { 1, 0 })
  end
  if S.sel then
    pcall(api.nvim_win_set_cursor, S.list_win, { S.sel, 0 })
  end
  vim.wo[S.list_win].cursorline = S.sel ~= nil
end

local function prompt_icon()
  return M.icons() and (vim.fn.nr2char(0xf002) .. " ") or "> "
end

local function draw_input()
  local buf = S.input_buf
  api.nvim_buf_clear_namespace(buf, ns_input, 0, -1)
  local icon = prompt_icon()
  api.nvim_buf_set_extmark(buf, ns_input, 0, 0, {
    virt_text = { { " " .. icon, "SwarmPrompt" } },
    virt_text_pos = "inline",
    right_gravity = false,
  })
  if query() == "" and S.spec.placeholder then
    api.nvim_buf_set_extmark(buf, ns_input, 0, 0, {
      virt_text = { { S.spec.placeholder, "SwarmPlaceholder" } },
      virt_text_win_col = dw(" " .. icon),
    })
  end
  if S.spec.crumbs and S.spec.crumbs ~= "" then
    local room = M.width() - dw(" " .. icon) - dw(query() ~= "" and query() or (S.spec.placeholder or "")) - 4
    local text = M.truncate_left(S.spec.crumbs, room)
    api.nvim_buf_set_extmark(buf, ns_input, 0, 0, {
      virt_text = { { text .. " ", "SwarmCrumb" } },
      virt_text_pos = "right_align",
    })
  end
end

local function window_config(L, which)
  local c = vim.deepcopy(L[which])
  c.relative = "editor"
  return c
end

local function footer_text()
  return " " .. (S.spec.footer or "<CR> select · <Esc> close") .. " "
end

local function open_windows(L)
  S.prev_win = api.nvim_get_current_win()
  S.input_buf = api.nvim_create_buf(false, true)
  S.list_buf = api.nvim_create_buf(false, true)
  for _, b in ipairs({ S.input_buf, S.list_buf }) do
    vim.bo[b].bufhidden = "wipe"
  end
  vim.bo[S.input_buf].filetype = "swarm_input"
  vim.bo[S.list_buf].filetype = "swarm"
  vim.bo[S.list_buf].modifiable = false
  -- Keep completion and autopair plugins out of the input.
  vim.b[S.input_buf].completion = false
  vim.b[S.input_buf].cmp_enabled = false
  vim.b[S.input_buf].minipairs_disable = true

  local list_cfg = window_config(L, "list")
  list_cfg.style = "minimal"
  list_cfg.focusable = false
  list_cfg.zindex = 50
  if not L.none then
    list_cfg.footer = { { footer_text(), "SwarmFooter" } }
    list_cfg.footer_pos = "center"
  end
  S.list_win = api.nvim_open_win(S.list_buf, false, list_cfg)

  local input_cfg = window_config(L, "input")
  input_cfg.style = "minimal"
  input_cfg.zindex = 51
  if not L.none then
    input_cfg.title = { { " " .. S.spec.title .. " ", "SwarmTitle" } }
    input_cfg.title_pos = "center"
  end
  S.input_win = api.nvim_open_win(S.input_buf, true, input_cfg)

  local whl = table.concat({
    "Normal:SwarmNormal",
    "NormalFloat:SwarmNormal",
    "FloatBorder:SwarmBorder",
    "FloatTitle:SwarmTitle",
    "FloatFooter:SwarmFooter",
    "CursorLine:SwarmSelected",
  }, ",")
  for _, w in ipairs({ S.input_win, S.list_win }) do
    vim.wo[w].winhighlight = whl
    vim.wo[w].wrap = false
  end
  vim.wo[S.list_win].cursorline = true
  vim.wo[S.input_win].sidescrolloff = 0
end

local function render()
  if not M.is_open() then
    return
  end
  local q = query()
  S.rendered = q
  local ok, rows = pcall(S.spec.source, q)
  if not ok then
    vim.notify("swarm: " .. tostring(rows), vim.log.levels.ERROR)
    rows = {}
  end
  rows = rows or {}
  if #rows == 0 then
    rows = { M.info({ { "  No matches", "SwarmMuted" } }) }
  end
  S.rows = rows

  local L = layout(#rows)
  api.nvim_win_set_config(S.input_win, window_config(L, "input"))
  api.nvim_win_set_config(S.list_win, window_config(L, "list"))

  local lines = {}
  for i, r in ipairs(rows) do
    lines[i] = r.text
  end
  vim.bo[S.list_buf].modifiable = true
  api.nvim_buf_set_lines(S.list_buf, 0, -1, false, lines)
  vim.bo[S.list_buf].modifiable = false
  api.nvim_buf_clear_namespace(S.list_buf, ns, 0, -1)
  for i, r in ipairs(rows) do
    for _, h in ipairs(r.hls) do
      api.nvim_buf_set_extmark(S.list_buf, ns, i - 1, h[1], {
        end_col = math.min(h[2], #r.text),
        hl_group = h[3],
        priority = h[4] or 100,
      })
    end
  end

  -- Select the row marked `selected`, else the first selectable one.
  S.sel = nil
  for i, r in ipairs(rows) do
    if selectable(r) and (r.selected or not S.sel) then
      S.sel = i
      if r.selected then
        break
      end
    end
  end
  place_cursor(true)
  draw_input()
end
M.refresh = render

local function move(delta)
  if S.rendered ~= query() then
    render()
  end
  if not S.sel then
    return
  end
  local n = #S.rows
  local i = S.sel
  for _ = 1, n do
    i = (i - 1 + delta) % n + 1
    if selectable(S.rows[i]) then
      S.sel = i
      break
    end
  end
  place_cursor()
end

-- Jump to the first item of the next/previous group.
local function jump(delta)
  if S.rendered ~= query() then
    render()
  end
  if not S.sel then
    return
  end
  local starts = {}
  for i, r in ipairs(S.rows) do
    if selectable(r) and (i == 1 or not selectable(S.rows[i - 1])) then
      starts[#starts + 1] = i
    end
  end
  if #starts < 2 then
    return move(delta)
  end
  local cur = 1
  for k, s in ipairs(starts) do
    if s <= S.sel then
      cur = k
    end
  end
  local target = (cur - 1 + delta) % #starts + 1
  S.sel = starts[target]
  place_cursor()
end

-- <Tab>/<S-Tab>: the step's own handler first (e.g. open a folder), else
-- jump between groups.
local function tab(delta)
  if S.rendered ~= query() then
    render()
  end
  if S.spec.on_tab and S.spec.on_tab(S.sel and S.rows[S.sel] or nil, query(), delta) then
    return
  end
  jump(delta)
end

local function submit()
  -- TextChangedI waits for typeahead, so fast typing + <CR> can get here first.
  if S.rendered ~= query() then
    render()
  end
  local row = S.sel and S.rows[S.sel] or nil
  S.spec.on_submit(row, query())
end

local function back()
  if S.spec and S.spec.on_back then
    S.spec.on_back()
  end
end

local function cancel()
  local spec = S.spec
  M.close()
  if spec and spec.on_cancel then
    spec.on_cancel()
  end
end

local function setup_input(buf)
  local function map(modes, lhs, fn, opts)
    vim.keymap.set(modes, lhs, fn, vim.tbl_extend("force", { buffer = buf, nowait = true, silent = true }, opts or {}))
  end
  map({ "i", "n" }, "<CR>", submit)
  map({ "i", "n" }, "<Down>", function()
    move(1)
  end)
  map({ "i", "n" }, "<Up>", function()
    move(-1)
  end)
  for _, k in ipairs({ "<C-n>", "<C-j>" }) do
    map("i", k, function()
      move(1)
    end)
  end
  for _, k in ipairs({ "<C-p>", "<C-k>" }) do
    map("i", k, function()
      move(-1)
    end)
  end
  map({ "i", "n" }, "<Tab>", function()
    tab(1)
  end)
  map({ "i", "n" }, "<S-Tab>", function()
    tab(-1)
  end)
  map({ "i", "n" }, "<C-c>", cancel)
  map("i", "<Esc>", cancel)
  map("n", "<Esc>", cancel)
  map("n", "q", cancel)
  map("n", "j", function()
    move(1)
  end)
  map("n", "k", function()
    move(-1)
  end)
  -- Backspace on an empty input goes back a step.
  map("i", "<BS>", function()
    if query() == "" then
      vim.schedule(back)
      return ""
    end
    return "<BS>"
  end, { expr = true })

  api.nvim_create_autocmd({ "TextChangedI", "TextChanged" }, {
    group = augroup,
    buffer = buf,
    callback = function()
      -- A paste with newlines: keep it on one line.
      if api.nvim_buf_line_count(buf) > 1 then
        local joined = table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "")
        api.nvim_buf_set_lines(buf, 0, -1, false, { joined })
        api.nvim_win_set_cursor(S.input_win, { 1, #joined })
      end
      render()
    end,
  })
  -- Focus moved elsewhere (e.g. a mouse click): close.
  api.nvim_create_autocmd("WinLeave", {
    group = augroup,
    buffer = buf,
    callback = function()
      vim.schedule(function()
        if M.is_open() and api.nvim_get_current_win() ~= S.input_win then
          cancel()
        end
      end)
    end,
  })
  api.nvim_create_autocmd("VimResized", {
    group = augroup,
    buffer = buf,
    callback = render,
  })
end

---------------------------------------------------------------------------
-- Public
---------------------------------------------------------------------------

---@param spec SwarmPickerSpec
function M.open(spec)
  hl.setup()
  S.spec = spec
  if not M.is_open() then
    open_windows(layout(1))
    setup_input(S.input_buf)
  elseif M.border() ~= "none" then
    api.nvim_win_set_config(S.input_win, { title = { { " " .. spec.title .. " ", "SwarmTitle" } }, title_pos = "center" })
    api.nvim_win_set_config(S.list_win, { footer = { { footer_text(), "SwarmFooter" } }, footer_pos = "center" })
  end
  -- The step's own keys, replacing the previous step's.
  for _, lhs in ipairs(S.extra_keys or {}) do
    pcall(vim.keymap.del, { "i", "n" }, lhs, { buffer = S.input_buf })
  end
  S.extra_keys = {}
  for lhs, fn in pairs(spec.keys or {}) do
    S.extra_keys[#S.extra_keys + 1] = lhs
    vim.keymap.set({ "i", "n" }, lhs, function()
      fn(query())
    end, { buffer = S.input_buf, nowait = true, silent = true })
  end
  local q = spec.query or ""
  api.nvim_buf_set_lines(S.input_buf, 0, -1, false, { q })
  api.nvim_set_current_win(S.input_win)
  api.nvim_win_set_cursor(S.input_win, { 1, #q })
  vim.cmd("startinsert!")
  render()
end

--- Replaces the input text (cursor at the end) and refreshes the list.
function M.set_query(q)
  if not M.is_open() then
    return
  end
  api.nvim_buf_set_lines(S.input_buf, 0, -1, false, { q })
  api.nvim_win_set_cursor(S.input_win, { 1, #q })
  render()
end

function M.close()
  if S.closing then
    return
  end
  S.closing = true
  local prev = S.prev_win
  for _, w in ipairs({ S.input_win, S.list_win }) do
    if valid(w) then
      pcall(api.nvim_win_close, w, true)
    end
  end
  S = {}
  vim.cmd("stopinsert")
  if valid(prev) then
    pcall(api.nvim_set_current_win, prev)
  end
end

return M
