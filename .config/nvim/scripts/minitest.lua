-- Script for running the mini.test suite.
--
-- Usage: nvim --headless -u NONE -l scripts/minitest.lua
--
-- Environment variables:
--   TEST_FILE=<path|Lua pattern>  Run only matching test files.
--   TEST_FILTER=<Lua pattern>     Run only cases whose full name matches.
--   TEST_FILTER_OUT=<Lua pattern> Skip cases whose full name matches.
--
-- The exit status reflects the result (0 = all passed), so `make`, CI and
-- agents can rely on it instead of parsing the report.

local config_dir = vim.fn.stdpath("config")
local lazy_dir = vim.fn.stdpath("data") .. "/lazy"

vim.opt.rtp:prepend(config_dir)

--- Put mini.test on the runtimepath and require it.
---
--- The suite normally comes from `deps/`, but a plain LazyVim setup installs
--- mini.test as a plugin (either the split `mini.test` repo or as part of
--- `mini.nvim`), so fall back to those instead of failing to find the module.
local function load_mini_test()
  local roots = {
    config_dir .. "/deps/mini.test",
    config_dir .. "/deps/mini.nvim",
    lazy_dir .. "/mini.test",
    lazy_dir .. "/mini.nvim",
  }

  for _, root in ipairs(roots) do
    if vim.fn.filereadable(root .. "/lua/mini/test.lua") == 1 then
      vim.opt.rtp:prepend(root)
      return require("mini.test")
    end
  end

  error(
    "mini.test not found. Check it out to "
      .. config_dir
      .. "/deps, or install the mini.test or mini.nvim plugin. Looked in:\n  "
      .. table.concat(roots, "\n  ")
  )
end

local MiniTest = load_mini_test()

--- Path of `file` relative to the config dir, which is how test paths are
--- referred to on the command line.
---@param file string
---@return string
local function relative(file)
  return file:sub(#config_dir + 2)
end

--- Test files to run: every `test_*.lua` under `tests/`, or the ones selected
--- by `TEST_FILE` (a path relative to the config dir, or a Lua pattern matched
--- against it). Errors when `TEST_FILE` matches nothing.
---@return string[]
local function resolve_files()
  local files = vim.fn.globpath(config_dir .. "/tests", "**/test_*.lua", true, true)
  local selector = vim.env.TEST_FILE

  if not selector or selector == "" then
    return files
  end

  -- A concrete path wins over pattern matching, so `TEST_FILE=tests/foo/...`
  -- does not need escaping when it contains Lua pattern characters.
  for _, file in ipairs(files) do
    if relative(file) == selector then
      return { file }
    end
  end

  local matched = vim.tbl_filter(function(file)
    return relative(file):find(selector) ~= nil
  end, files)

  if #matched == 0 then
    error("TEST_FILE matched no test file: " .. selector, 0)
  end

  return matched
end

--- Full name of a case, matching the `group | case` form used in the report.
---@param case table
---@return string
local function case_name(case)
  return table.concat(case.desc, " | ")
end

--- Keep cases selected by `TEST_FILTER` and dropped by `TEST_FILTER_OUT`.
---@param case table
---@return boolean
local function filter_cases(case)
  local name = case_name(case)
  local keep = vim.env.TEST_FILTER
  local drop = vim.env.TEST_FILTER_OUT

  if keep and keep ~= "" and not name:find(keep) then
    return false
  end
  if drop and drop ~= "" and name:find(drop) then
    return false
  end
  return true
end

-- Resolve the selection up front so a bad `TEST_FILE` fails immediately with a
-- readable message instead of a traceback out of mini.test's collector.
local ok, files = pcall(resolve_files)
if not ok then
  io.stderr:write(tostring(files) .. "\n")
  os.exit(1, false)
end

-- Options are passed explicitly so `MiniTest.run()` does not go looking for a
-- "project script" at `scripts/minitest.lua` -- that is this very file.
--
-- The default reporter quits with a status matching the result once the run
-- finishes, which is what makes the exit status meaningful. Do not add an
-- `os.exit()` after `MiniTest.run()`: execution is scheduled asynchronously,
-- so exiting there would kill the run before any case executes.
MiniTest.run({
  collect = {
    find_files = function()
      return files
    end,
    filter_cases = filter_cases,
  },
})
