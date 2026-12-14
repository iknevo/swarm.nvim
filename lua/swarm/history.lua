-- Remembers recently used locations and the last package manager.
local M = {}

local function file()
  return vim.fn.stdpath("data") .. "/swarm/history.json"
end

function M.read()
  local f = io.open(file(), "r")
  if not f then
    return { locations = {} }
  end
  local text = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, text)
  if not ok or type(data) ~= "table" then
    return { locations = {} }
  end
  data.locations = type(data.locations) == "table" and data.locations or {}
  return data
end

---@param location string
---@param pm string|nil
---@param limit integer
function M.add(location, pm, limit)
  local data = M.read()
  local list = { location }
  for _, l in ipairs(data.locations) do
    if l ~= location and #list < limit then
      list[#list + 1] = l
    end
  end
  data.locations = list
  data.pm = pm or data.pm
  vim.fn.mkdir(vim.fs.dirname(file()), "p")
  local f = io.open(file(), "w")
  if f then
    f:write(vim.json.encode(data))
    f:close()
  end
end

return M
