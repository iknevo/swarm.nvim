-- The wizard: template → variant → package manager → location → name, then
-- create the project and switch to it.
local config = require("swarm.config")
local templates = require("swarm.templates")
local project = require("swarm.project")
local picker = require("swarm.picker")
local pm = require("swarm.pm")
local history = require("swarm.history")

local M = {}

local glyph = picker.glyph
local dw = vim.fn.strdisplaywidth

function M.setup(opts)
  config.setup(opts)
end

local function pad(s, w)
  return s .. string.rep(" ", math.max(0, w - dw(s)))
end

local function short(path)
  return vim.fn.fnamemodify(path, ":~")
end

local FOOTER = "<CR> select · <Tab> next group · <BS> back · <Esc> close"

---------------------------------------------------------------------------
-- Creating
---------------------------------------------------------------------------

local function after_create(p)
  local ok, err = pcall(project.finish, p)
  if not ok then
    vim.notify("swarm: " .. tostring(err), vim.log.levels.ERROR)
    return
  end
  history.add(p.location, p.pm, config.options.history or 5)
  if config.options.on_created then
    pcall(config.options.on_created, p)
  end
  require("swarm.switch").open(p)
end

--- Creates a project without the pickers.
---@param o { template: string|table, variant?: string, location: string, name: string, pm?: string }
function M.create(o)
  local t = type(o.template) == "table" and o.template or templates.get(o.template)
  if not t then
    return vim.notify(("swarm: no template %q"):format(tostring(o.template)), vim.log.levels.ERROR)
  end
  local p = project.new(vim.tbl_extend("force", o, { template = t }))
  if t.uses_pm and not p.pm then
    p.pm = (config.options.package_manager ~= "ask" and config.options.package_manager) or pm.installed()[1]
  end
  local err = project.validate_name(p.name, p.location, t)
  if err then
    return vim.notify("swarm: " .. err, vim.log.levels.ERROR)
  end
  local ok, perr = pcall(project.prepare, p)
  if not ok then
    return vim.notify("swarm: " .. tostring(perr), vim.log.levels.ERROR)
  end
  local script = project.script(p)
  if not script then
    return after_create(p)
  end
  require("swarm.runner").run(p, script, function(success)
    if success then
      after_create(p)
    end
  end)
end

---------------------------------------------------------------------------
-- Steps
---------------------------------------------------------------------------

local function crumbs(st)
  local parts = {}
  if st.template and st.i > 1 then
    parts[#parts + 1] = st.template.name
  end
  if st.variant and st.i > 2 then
    parts[#parts + 1] = st.variant.name
  end
  if st.pm and st.i > 3 and st.template.uses_pm then
    parts[#parts + 1] = st.pm
  end
  if st.location and st.i > 4 then
    parts[#parts + 1] = picker.truncate_left(short(st.location), 28)
  end
  return table.concat(parts, " › ")
end

local steps = {}

function steps.template(st, next_step)
  local items = {}
  for _, t in ipairs(templates.list()) do
    local missing = templates.missing(t)
    items[#items + 1] = {
      t = t,
      missing = missing,
      group = t.category,
      search = t.name .. " " .. t.id,
    }
  end
  local namew = 0
  for _, it in ipairs(items) do
    namew = math.max(namew, dw(it.t.name))
  end

  picker.open({
    title = glyph(0xf135, "") .. (picker.icons() and " " or "") .. "New project",
    placeholder = "Search templates",
    query = st.template_query,
    footer = FOOTER,
    source = function(q)
      return picker.grouped(picker.fuzzy(items, q), q, function(it, pos)
        local t = it.t
        local icon = glyph(t.icon, "•")
        local dim = #it.missing > 0
        local lead = "  " .. icon .. "  "
        local right = dim and { { "needs " .. table.concat(it.missing, ", "), "SwarmWarn" } } or nil
        return picker.row({
          { "  " },
          { icon, dim and "SwarmMuted" or require("swarm.hl").icon(t.id, t.color) },
          { "  " },
          { pad(t.name, namew), dim and "SwarmMuted" or "SwarmText" },
          { "   " },
          { t.desc, "SwarmMuted" },
        }, {
          value = it,
          right = right,
          disabled = dim,
          selected = st.template and st.template.id == t.id and q == (st.template_query or ""),
          match = picker.match_ranges(t.name, pos, #lead),
        })
      end)
    end,
    on_submit = function(row, q)
      if not row then
        return
      end
      local it = row.value
      if #it.missing > 0 then
        vim.notify(("swarm: %s needs %s"):format(it.t.name, table.concat(it.missing, ", ")), vim.log.levels.WARN)
        return
      end
      if st.template ~= it.t then
        st.variant, st.name = nil, nil
      end
      st.template = it.t
      st.template_query = q
      next_step()
    end,
  })
end

function steps.variant(st, next_step, prev_step)
  local t = st.template
  local items = {}
  for _, v in ipairs(t.variants) do
    items[#items + 1] = { v = v, search = v.name .. " " .. v.id }
  end
  local namew = 0
  for _, v in ipairs(t.variants) do
    namew = math.max(namew, dw(v.name))
  end
  picker.open({
    title = t.name,
    placeholder = "Choose a variant",
    crumbs = crumbs(st),
    footer = FOOTER,
    source = function(q)
      local rows = { picker.blank() }
      for _, m in ipairs(picker.fuzzy(items, q)) do
        local v = m.item.v
        local icon = glyph(v.icon or t.icon, "•")
        rows[#rows + 1] = picker.row({
          { "  " },
          { icon, require("swarm.hl").icon(t.id .. "_" .. v.id, v.color or t.color) },
          { "  " },
          { pad(v.name, namew), "SwarmText" },
          { "   " },
          { v.desc or v.id, "SwarmMuted" },
        }, {
          value = v,
          selected = st.variant and st.variant.id == v.id,
          match = picker.match_ranges(v.name, m.pos, #("  " .. icon .. "  ")),
        })
      end
      return rows
    end,
    on_submit = function(row)
      if row then
        st.variant = row.value
        next_step()
      end
    end,
    on_back = prev_step,
  })
end

function steps.pm(st, next_step, prev_step)
  local installed = pm.installed()
  local last = history.read().pm
  picker.open({
    title = st.template.name,
    placeholder = "Package manager",
    crumbs = crumbs(st),
    footer = FOOTER,
    source = function(q)
      local rows = { picker.blank() }
      local items = {}
      for _, name in ipairs(installed) do
        items[#items + 1] = { name = name, search = name }
      end
      for _, m in ipairs(picker.fuzzy(items, q)) do
        local name = m.item.name
        local icon = glyph(0xf1b2, "•")
        rows[#rows + 1] = picker.row({
          { "  " },
          { icon, "SwarmIcon" },
          { "  " },
          { name, "SwarmText" },
        }, {
          value = name,
          right = name == last and { { "last used", "SwarmMuted" } } or nil,
          selected = (st.pm or last) == name,
          match = picker.match_ranges(name, m.pos, #("  " .. icon .. "  ")),
        })
      end
      return rows
    end,
    on_submit = function(row)
      if row then
        st.pm = row.value
        next_step()
      end
    end,
    on_back = prev_step,
  })
end

function steps.location(st, next_step, prev_step)
  local location = require("swarm.location")
  local items = location.items()
  local folder = glyph(0xf07b, "")
  picker.open({
    title = st.template.name,
    placeholder = "Search, or type a path (~/…, /…, ./…)",
    crumbs = crumbs(st),
    footer = FOOTER,
    source = function(q)
      local rows = {}
      local typed = location.typed(q)
      if typed then
        local exists = vim.fn.isdirectory(typed) == 1
        rows[#rows + 1] = picker.blank()
        rows[#rows + 1] = picker.row({
          { "  " },
          { glyph(0xf07c, ">"), "SwarmPath" },
          { "  " },
          { picker.truncate_left(short(typed), picker.width() - 24), "SwarmPath" },
        }, {
          value = typed,
          right = { { exists and "use this folder" or "will be created", exists and "SwarmMuted" or "SwarmWarn" } },
        })
        return rows
      end
      if q == "" then
        rows[#rows + 1] = picker.blank()
      end
      vim.list_extend(
        rows,
        picker.grouped(picker.fuzzy(items, q), q, function(it, pos)
          local room = picker.width() - dw("  " .. folder .. "  ") - 1
          local shown = picker.truncate_left(it.display, room)
          -- Match positions only line up when nothing was cut.
          local match = shown == it.display and picker.match_ranges(it.display, pos, #("  " .. folder .. "  ")) or nil
          return picker.row({
            { "  " },
            { folder, "SwarmPath" },
            { "  " },
            { shown, "SwarmText" },
          }, {
            value = it.path,
            selected = q == "" and st.location == it.path,
            match = match,
          })
        end)
      )
      return rows
    end,
    on_submit = function(row)
      if row then
        st.location = row.value
        next_step()
      end
    end,
    on_back = prev_step,
  })
end

function steps.name(st, next_step, prev_step)
  local t = st.template
  picker.open({
    title = t.name,
    placeholder = t.default_name,
    query = st.name,
    crumbs = crumbs(st),
    footer = "<CR> create · <BS> back · <Esc> close",
    source = function(q)
      local name = q ~= "" and q or t.default_name
      local p = project.new({ template = t, variant = st.variant, name = name, location = st.location, pm = st.pm })
      local rows = { picker.blank() }
      rows[#rows + 1] = picker.info({
        { "  " },
        { glyph(0xf07b, ""), "SwarmPath" },
        { picker.icons() and "  " or "" },
        { picker.truncate_left(short(p.path), picker.width() - 6), "SwarmPath" },
      })
      local err = project.validate_name(name, st.location, t)
      if err then
        rows[#rows + 1] = picker.info({ { "  " }, { glyph(0xf071, "!") .. "  " .. err, "SwarmError" } })
      end
      rows[#rows + 1] = picker.blank()
      local ok, cmds = pcall(project.commands, p)
      if ok and #cmds > 0 then
        for _, argv in ipairs(cmds) do
          local line = "  $ " .. project.display(argv)
          if dw(line) > picker.width() - 1 then
            line = vim.fn.strcharpart(line, 0, picker.width() - 2) .. "…"
          end
          rows[#rows + 1] = picker.info({ { line, "SwarmMuted" } })
        end
      else
        local files = project.field(p, "files")
        local n = type(files) == "table" and vim.tbl_count(files) or 0
        local what = n > 0 and ("writes %d file%s"):format(n, n == 1 and "" or "s") or "copies the template"
        rows[#rows + 1] = picker.info({ { "  " .. what, "SwarmMuted" } })
      end
      return rows
    end,
    on_submit = function(_, q)
      local name = q ~= "" and q or t.default_name
      if project.validate_name(name, st.location, t) then
        return
      end
      st.name = name
      next_step()
    end,
    on_back = function()
      st.name = picker.query()
      prev_step()
    end,
  })
end

local ORDER = { "template", "variant", "pm", "location", "name" }

local function skip(name, st)
  if name == "variant" then
    return not st.template.variants
  end
  if name == "pm" then
    if not st.template.uses_pm then
      return true
    end
    local fixed = config.options.package_manager
    if fixed ~= "ask" then
      st.pm = fixed
      return true
    end
    local installed = pm.installed()
    if #installed == 1 then
      st.pm = installed[1]
      return true
    end
  end
  return false
end

local go
go = function(st, i, dir)
  if i < 1 then
    return
  end
  if i > #ORDER then
    picker.close()
    return M.create({
      template = st.template,
      variant = st.variant and st.variant.id,
      location = st.location,
      name = st.name,
      pm = st.pm,
    })
  end
  local name = ORDER[i]
  if skip(name, st) then
    return go(st, i + dir, dir)
  end
  st.i = i
  steps[name](st, function()
    go(st, i + 1, 1)
  end, function()
    go(st, i - 1, -1)
  end)
end

--- Opens the wizard. With a template id, starts at the next step.
---@param template_id string|nil
function M.open(template_id)
  local st = {}
  if template_id and template_id ~= "" then
    local t = templates.get(template_id)
    if not t then
      return vim.notify(("swarm: no template %q"):format(template_id), vim.log.levels.ERROR)
    end
    local missing = templates.missing(t)
    if #missing > 0 then
      return vim.notify(("swarm: %s needs %s"):format(t.name, table.concat(missing, ", ")), vim.log.levels.WARN)
    end
    st.template = t
    return go(st, 2, 1)
  end
  go(st, 1, 1)
end

return M
