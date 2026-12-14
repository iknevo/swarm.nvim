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

local function notify(msg, level)
  vim.notify("swarm: " .. msg, level or vim.log.levels.INFO)
end

local function open_project(p)
  local hook = config.options.on_created
  if hook then
    local ok, err = pcall(hook, p)
    if not ok then
      notify("on_created failed: " .. tostring(err), vim.log.levels.ERROR)
    end
  end
  require("swarm.switch").open(p)
end

-- The commands worked: finish the project, optionally publish it, open it.
local function after_create(p)
  local ok, err = pcall(project.finish, p)
  if not ok then
    return notify(tostring(err), vim.log.levels.ERROR)
  end
  history.add({ location = p.location, pm = p.pm, template = p.template.id }, config.options.history or 5)
  -- So `z <name>` finds the project right away.
  local zo = config.options.zoxide
  if zo and zo ~= 0 and vim.fn.executable("zoxide") == 1 then
    pcall(vim.system, { "zoxide", "add", p.path })
  end
  local publish = project.publish_commands(p)
  if not publish then
    return open_project(p)
  end
  require("swarm.runner").run({
    project = p,
    commands = publish,
    title = ("Publishing %s to GitHub"):format(p.name),
    cleanup = false,
    hold = config.options.runner.hold,
    on_done = function(result)
      if result ~= "ok" then
        notify("the GitHub repository wasn't created; the project itself is fine", vim.log.levels.WARN)
      end
      open_project(p)
    end,
  })
end

--- Creates a project without the pickers.
---@param o { template: string|table, variant?: string, location?: string, name: string, pm?: string, answers?: table, github?: string|false }
---@param on_back fun()|nil called when a failed run is sent "back"
function M.create(o, on_back)
  local t = type(o.template) == "table" and o.template or templates.get(o.template)
  if not t then
    return notify(("no template %q"):format(tostring(o.template)), vim.log.levels.ERROR)
  end
  local github = o.github
  if github == nil then
    github = config.options.github or false
  end
  if github and vim.fn.executable("gh") ~= 1 then
    notify("gh isn't installed, so no GitHub repository will be created", vim.log.levels.WARN)
    github = false
  end
  local location = o.location or templates.location(t, o.answers)
  if not location then
    return notify("no location given", vim.log.levels.ERROR)
  end
  local p = project.new(vim.tbl_extend("force", o, { template = t, github = github, location = location }))
  if t.uses_pm and not p.pm then
    p.pm = (config.options.package_manager ~= "ask" and config.options.package_manager) or pm.installed()[1]
  end
  local err = project.validate_name(p.name, p.location, t)
  if err then
    return notify(err, vim.log.levels.ERROR)
  end
  -- Unsaved buffers are dealt with before anything is created.
  local unsaved = o.unsaved or require("swarm.switch").preflight()
  if not unsaved then
    return
  end
  p.discard = unsaved == "discard"

  local ok, cmds = pcall(function()
    project.prepare(p)
    return project.commands(p)
  end)
  if not ok then
    return notify(tostring(cmds), vim.log.levels.ERROR)
  end
  if #cmds == 0 then
    return after_create(p)
  end
  require("swarm.runner").run({
    project = p,
    commands = cmds,
    can_back = on_back ~= nil,
    hold = config.options.runner.hold,
    on_done = function(result)
      if result == "ok" then
        after_create(p)
      elseif result == "back" and on_back then
        on_back()
      end
    end,
  })
end

---------------------------------------------------------------------------
-- Steps
---------------------------------------------------------------------------

local function default_name(st)
  local d = st.template.default_name
  if type(d) == "function" then
    d = d(st.answers or {})
  end
  return d or "my-project"
end

-- What each finished step adds to the breadcrumb in the input.
local CRUMB = {
  template = function(st)
    return st.template and st.template.name
  end,
  variant = function(st)
    return st.variant and st.variant.name
  end,
  ask = function(st, step)
    local v = st.answers and st.answers[step.q.key]
    return v and picker.truncate_left(v, 24)
  end,
  pm = function(st)
    return st.pm
  end,
  location = function(st)
    return st.location and picker.truncate_left(short(st.location), 28)
  end,
}

local function crumbs(st)
  local parts = {}
  for k = 1, (st.i or 1) - 1 do
    local step = st.plan[k]
    local c = CRUMB[step.kind] and CRUMB[step.kind](st, step)
    if c and c ~= "" then
      parts[#parts + 1] = c
    end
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

  -- Before you type: the templates you used last, then everything by category.
  local idle = {}
  local limit = config.options.recent_templates or 0
  for _, id in ipairs(history.read().templates) do
    for _, it in ipairs(items) do
      if #idle < limit and it.t.id == id and #it.missing == 0 then
        idle[#idle + 1] = vim.tbl_extend("force", it, { group = "Recent" })
      end
    end
  end
  vim.list_extend(idle, items)

  picker.open({
    title = glyph(0xf135, "") .. (picker.icons() and " " or "") .. "New project",
    placeholder = "Search templates",
    query = st.template_query,
    footer = FOOTER,
    source = function(q)
      return picker.grouped(picker.fuzzy(q == "" and idle or items, q), q, function(it, pos)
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
        st.variant, st.name, st.answers = nil, nil, {}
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
  local data = location.load()
  local folder = glyph(0xf07b, "")
  local lead = "  " .. folder .. "  "
  local MAX = 80 -- rows shown while searching
  local TAGS = { ["Current directory"] = "here", Recent = "recent", ["Project directories"] = "projects", Zoxide = "zoxide" }

  local cache = {}
  local function children(dir, hidden)
    local key = dir .. (hidden and "\0" or "")
    cache[key] = cache[key] or location.children(dir, hidden)
    return cache[key]
  end

  -- "~/code/" style query for a folder.
  local function as_query(path)
    local q = short(path)
    return q:sub(-1) == "/" and q or (q .. "/")
  end

  -- A full-path row: "use this folder" / "will be created".
  local function target_row(path, note, note_hl)
    return picker.row({
      { "  " },
      { glyph(0xf07c, ">"), "SwarmPath" },
      { "  " },
      { picker.truncate_left(short(path), picker.width() - dw(note) - 10), "SwarmPath" },
    }, { value = { path = path, target = true }, right = { { note, note_hl } } })
  end

  local function browse_rows(q)
    local dir, frag = location.browse(q)
    local rows = { picker.blank() }
    if not dir or vim.fn.isdirectory(dir) == 0 then
      rows[#rows + 1] = target_row(location.typed(q), "will be created", "SwarmWarn")
      return rows
    end
    if frag == "" then
      rows[#rows + 1] = target_row(dir, "use this folder", "SwarmMuted")
    end
    local hidden = config.options.show_hidden or frag:sub(1, 1) == "."
    local items = {}
    for _, name in ipairs(children(dir, hidden)) do
      items[#items + 1] = { name = name, search = name }
    end
    local matches = picker.fuzzy(items, frag)
    if frag == "" and #matches > 0 then
      rows[#rows + 1] = picker.blank()
    end
    local exact = false
    for i = 1, math.min(#matches, MAX) do
      local name = matches[i].item.name
      exact = exact or name == frag
      rows[#rows + 1] = picker.row({
        { "  " },
        { folder, "SwarmPath" },
        { "  " },
        { name, "SwarmText" },
        { "/", "SwarmMuted" },
      }, {
        value = { path = (dir == "/" and "" or dir) .. "/" .. name },
        match = picker.match_ranges(name, matches[i].pos, #lead),
      })
    end
    if frag ~= "" and not exact then
      if #matches > 0 then
        rows[#rows + 1] = picker.blank()
      end
      rows[#rows + 1] = target_row(location.typed(q), "will be created", "SwarmWarn")
    end
    return rows
  end

  local function path_row(it, pos, tag)
    local right = tag and { { TAGS[it.group] or "", "SwarmMuted" } } or nil
    local room = picker.width() - dw(lead) - (tag and 12 or 1)
    local shown = picker.truncate_left(it.display, room)
    -- Match positions only line up when nothing was cut.
    local match = shown == it.display and picker.match_ranges(it.display, pos, #lead) or nil
    return picker.row({
      { "  " },
      { folder, "SwarmPath" },
      { "  " },
      { shown, "SwarmText" },
    }, {
      value = { path = it.path },
      right = right,
      selected = not tag and st.location == it.path,
      match = match,
    })
  end

  picker.open({
    title = st.template.name,
    placeholder = "Search, or type a path (~/…, /…, ./…)",
    crumbs = crumbs(st),
    footer = "<CR> select · <Tab> into folder · <S-Tab> up · <Esc> close",
    source = function(q)
      if location.typed(q) then
        return browse_rows(q)
      end
      if q == "" then
        local rows = { picker.blank() }
        vim.list_extend(rows, picker.grouped(picker.fuzzy(data.idle, ""), "", path_row))
        return rows
      end
      local rows = {}
      local matches = picker.fuzzy(data.all, q)
      for i = 1, math.min(#matches, MAX) do
        rows[#rows + 1] = path_row(matches[i].item, matches[i].pos, true)
      end
      return rows
    end,
    on_tab = function(row, q, delta)
      if delta > 0 then
        local path = row and row.value and row.value.path
        if path and not row.value.target and vim.fn.isdirectory(path) == 1 then
          picker.set_query(as_query(path))
        end
        return true
      end
      -- <S-Tab>: clear what's typed after the last /, then go up a folder.
      local dir, frag = location.browse(q)
      if not dir then
        return false
      end
      if frag ~= "" then
        picker.set_query(as_query(dir))
      elseif dir ~= "/" then
        picker.set_query(as_query(vim.fs.dirname(dir)))
      end
      return true
    end,
    on_submit = function(row)
      if row and row.value then
        st.location = row.value.path
        next_step()
      end
    end,
    on_back = prev_step,
  })
end

-- A question the template asks (its `ask` list): free text into st.answers.
function steps.ask(st, next_step, prev_step, step)
  local q = step.q
  st.answers = st.answers or {}
  local function check(text)
    local value = vim.trim(text ~= "" and text or (q.default or ""))
    if value == "" then
      return nil, nil
    end
    return value, q.validate and q.validate(value) or nil
  end
  picker.open({
    title = st.template.name,
    placeholder = q.placeholder or q.key,
    query = st.answers[q.key],
    crumbs = crumbs(st),
    footer = "<CR> continue · <BS> back · <Esc> close",
    source = function(text)
      local rows = { picker.blank() }
      if q.hint then
        rows[#rows + 1] = picker.info({ { "  " .. q.hint, "SwarmMuted" } })
      end
      local _, err = check(text)
      if err then
        rows[#rows + 1] = picker.info({ { "  " }, { glyph(0xf071, "!") .. "  " .. err, "SwarmError" } })
      end
      return rows
    end,
    on_submit = function(_, text)
      local value, err = check(text)
      if not value or err then
        return
      end
      st.answers[q.key] = value
      next_step()
    end,
    on_back = prev_step,
  })
end

local GITHUB = { [false] = "private", private = "public", public = false }

function steps.name(st, next_step, prev_step)
  local t = st.template
  local fallback = default_name(st)
  local has_gh = vim.fn.executable("gh") == 1
  if st.github == nil then
    st.github = has_gh and config.options.github or false
  end
  picker.open({
    title = t.name,
    placeholder = fallback,
    query = st.name,
    crumbs = crumbs(st),
    footer = has_gh and "<CR> create · <C-g> GitHub · <BS> back · <Esc> close" or "<CR> create · <BS> back · <Esc> close",
    keys = has_gh and {
      ["<C-g>"] = function()
        st.github = GITHUB[st.github]
        picker.refresh()
      end,
    } or nil,
    source = function(q)
      local name = q ~= "" and q or fallback
      local p = project.new({
        template = t,
        variant = st.variant,
        name = name,
        location = st.location,
        pm = st.pm,
        answers = st.answers,
      })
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
        local what
        if type(files) == "table" and next(files) then
          local n = vim.tbl_count(files)
          what = ("writes %d file%s"):format(n, n == 1 and "" or "s")
        elseif type(files) == "function" then
          what = "writes the template's files"
        elseif t.source then
          what = "copies " .. short(require("swarm.project").expand(t.source))
        else
          what = "creates the folder"
        end
        rows[#rows + 1] = picker.info({ { "  " .. what, "SwarmMuted" } })
      end
      if st.github then
        rows[#rows + 1] = picker.info({
          { "  $ gh repo create " .. name .. " --" .. st.github .. " --source . --push", "SwarmMuted" },
        })
      end
      return rows
    end,
    on_submit = function(_, q)
      local name = q ~= "" and q or fallback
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

-- The steps for the chosen template, in order. Steps that don't apply are
-- left out: no variants, a fixed or single package manager, no questions.
local function plan(st)
  local list = { { kind = "template" } }
  local t = st.template
  if not t then
    return list
  end
  if t.variants then
    list[#list + 1] = { kind = "variant" }
  end
  for _, q in ipairs(t.ask or {}) do
    list[#list + 1] = { kind = "ask", q = q }
  end
  if t.uses_pm then
    local fixed = config.options.package_manager
    local installed = pm.installed()
    if fixed ~= "ask" then
      st.pm = fixed
    elseif #installed == 1 then
      st.pm = installed[1]
    else
      list[#list + 1] = { kind = "pm" }
    end
  end
  -- A template with its own `location` (e.g. a themes folder) skips the step.
  local fixed_location = templates.location(t, st.answers)
  if fixed_location then
    st.location = fixed_location
  else
    list[#list + 1] = { kind = "location" }
  end
  list[#list + 1] = { kind = "name" }
  return list
end

local go
go = function(st, i)
  if i < 1 then
    return
  end
  st.plan = plan(st)
  if i > #st.plan then
    -- Asked while the name step is still open, so "Cancel" returns to it.
    local unsaved = require("swarm.switch").preflight()
    if not unsaved then
      return
    end
    picker.close()
    return M.create({
      template = st.template,
      variant = st.variant and st.variant.id,
      location = st.location,
      name = st.name,
      pm = st.pm,
      answers = st.answers,
      github = st.github or false,
      unsaved = unsaved,
    }, function()
      -- "Back" after a failed run: the name step, with everything kept.
      go(st, #plan(st))
    end)
  end
  st.i = i
  local step = st.plan[i]
  steps[step.kind](st, function()
    go(st, i + 1)
  end, function()
    go(st, i - 1)
  end, step)
end

--- Opens the wizard. With a template id, starts at the next step.
---@param template_id string|nil
function M.open(template_id)
  local st = { answers = {} }
  if template_id and template_id ~= "" then
    local t = templates.get(template_id)
    if not t then
      return notify(("no template %q"):format(template_id), vim.log.levels.ERROR)
    end
    local missing = templates.missing(t)
    if #missing > 0 then
      return notify(("%s needs %s"):format(t.name, table.concat(missing, ", ")), vim.log.levels.WARN)
    end
    st.template = t
    return go(st, 2)
  end
  go(st, 1)
end

return M
