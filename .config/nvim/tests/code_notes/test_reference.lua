-- Tests for libs/code_notes/reference.lua, in particular resolving the file
-- behind diffview.nvim's synthetic `diffview://` buffers (a reference taken from
-- the index pane must be the working tree path, not the `.git` path).
-- Run: nvim --headless -u NONE -l scripts/minitest.lua

package.path = vim.fn.stdpath("config") .. "/lua/?.lua;" .. package.path

local MiniTest = require("mini.test")
local T = MiniTest.new_set()
local reference = require("libs.code_notes.reference")

local function new_dir()
  local path = vim.fn.tempname()
  vim.fn.mkdir(path, "p")
  return vim.fs.normalize(vim.uv.fs_realpath(path) or path)
end

--- Run git in `dir`, failing the test on a non-zero exit code.
local function git(dir, args)
  local cmd = { "git", "-C", dir }
  vim.list_extend(cmd, args)
  local out = vim.fn.system(cmd)
  assert(vim.v.shell_error == 0, "git failed: " .. out)
  return out
end

--- Temporary repository with one commit containing `files`.
---@param files table<string, string> Relative path -> content.
---@return string root
local function new_repo(files)
  local root = new_dir()
  git(root, { "init", "-q", "-b", "main" })
  git(root, { "config", "user.email", "test@example.com" })
  git(root, { "config", "user.name", "test" })

  local seed = { ["README.md"] = "# readme" }
  for path, content in pairs(files) do
    seed[path] = content
  end

  for path, content in pairs(seed) do
    local abs = root .. "/" .. path
    vim.fn.mkdir(vim.fs.dirname(abs), "p")
    vim.fn.writefile(vim.split(content, "\n"), abs)
  end

  git(root, { "add", "-A" })
  git(root, { "commit", "-qm", "init" })
  return root
end

local function write(root, path, content)
  local abs = root .. "/" .. path
  vim.fn.mkdir(vim.fs.dirname(abs), "p")
  vim.fn.writefile(vim.split(content, "\n"), abs)
end

--- Run `fn` with `dir` as cwd.
local function with_cwd(dir, fn)
  local cwd = vim.fn.getcwd()
  vim.fn.chdir(dir)
  local ok, err = pcall(fn)
  vim.fn.chdir(cwd)
  if not ok then
    error(err)
  end
end

--- Edit `path` (absolute) in the current window.
local function edit(path)
  vim.cmd("edit " .. vim.fn.fnameescape(path))
end

T["regular buffers"] = MiniTest.new_set()

T["regular buffers"]["relative_path is relative to the git root"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one\nline two" })
  with_cwd(root, function()
    edit(root .. "/src/main.lua")
    MiniTest.expect.equality(reference.relative_path(), "src/main.lua")
  end)
  vim.fn.delete(root, "rf")
end

T["regular buffers"]["format adds a line reference"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one\nline two" })
  with_cwd(root, function()
    edit(root .. "/src/main.lua")
    MiniTest.expect.equality(reference.format(2, 2), "src/main.lua#L2")
    MiniTest.expect.equality(reference.format(1, 2), "src/main.lua#L1-L2")
  end)
  vim.fn.delete(root, "rf")
end

T["regular buffers"]["format without lines is the plain path"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one\nline two" })
  with_cwd(root, function()
    edit(root .. "/src/main.lua")
    MiniTest.expect.equality(reference.format(nil, nil), "src/main.lua")
  end)
  vim.fn.delete(root, "rf")
end

T["regular buffers"]["line_ref uses the cursor line"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one\nline two\nline three" })
  with_cwd(root, function()
    edit(root .. "/src/main.lua")
    vim.api.nvim_win_set_cursor(0, { 3, 0 })
    MiniTest.expect.equality(reference.line_ref(), "src/main.lua#L3")
  end)
  vim.fn.delete(root, "rf")
end

T["buffers without a file"] = MiniTest.new_set()

--- Put `name` on a throwaway current buffer, run `fn`, delete the buffer.
---@param name string
---@param fn fun()
local function with_buffer(name, fn)
  local buf = vim.api.nvim_create_buf(true, false)
  if name ~= "" then
    vim.api.nvim_buf_set_name(buf, name)
  end
  vim.api.nvim_set_current_buf(buf)
  local ok, err = pcall(fn)
  vim.api.nvim_buf_delete(buf, { force = true })
  if not ok then
    error(err)
  end
end

T["buffers without a file"]["a scratch buffer has no reference"] = function()
  with_buffer("", function()
    MiniTest.expect.equality(reference.relative_path(), nil)
    MiniTest.expect.equality(reference.line_ref(), nil)
  end)
end

T["buffers without a file"]["a named scratch buffer has no line reference"] = function()
  with_buffer("code-notes://scratch", function()
    MiniTest.expect.equality(reference.line_ref(), nil)
  end)
end

-- Names of diffview buffers, resolved without asking diffview (as it does when
-- the view is gone but the buffer is still around).
T["diffview buffer names"] = MiniTest.new_set()

--- Resolve a reference from a throwaway buffer named `name`. The buffer is
--- deleted again: names like `diffview://null` belong to diffview itself, and
--- leaving a decoy around would break a real view opened later.
---@param name string
---@return string? path
---@return string? line_ref
local function ref_of_buffer(name)
  local buf = vim.api.nvim_create_buf(true, false)
  vim.api.nvim_buf_set_name(buf, name)
  vim.api.nvim_set_current_buf(buf)

  local path, line_ref = reference.relative_path(), reference.line_ref()
  vim.api.nvim_buf_delete(buf, { force = true })
  return path, line_ref
end

T["diffview buffer names"]["a staged file resolves to the file in the worktree"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one\nline two" })
  with_cwd(root, function()
    local path, line_ref = ref_of_buffer("diffview://" .. root .. "/.git/:0:/src/main.lua")
    MiniTest.expect.equality(path, "src/main.lua")
    MiniTest.expect.equality(line_ref, "src/main.lua#L1")
  end)
  vim.fn.delete(root, "rf")
end

T["diffview buffer names"]["a committed file resolves to the file in the worktree"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one\nline two" })
  with_cwd(root, function()
    local path = ref_of_buffer("diffview://" .. root .. "/.git/deadbee1234/src/main.lua")
    MiniTest.expect.equality(path, "src/main.lua")
  end)
  vim.fn.delete(root, "rf")
end

T["diffview buffer names"]["a custom diff resolves to the file in the worktree"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one" })
  with_cwd(root, function()
    local path = ref_of_buffer("diffview://" .. root .. "/.git/[custom]/src/main.lua")
    MiniTest.expect.equality(path, "src/main.lua")
  end)
  vim.fn.delete(root, "rf")
end

T["diffview buffer names"]["the null buffer has no reference"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one" })
  with_cwd(root, function()
    local path, line_ref = ref_of_buffer("diffview://null")
    MiniTest.expect.equality(path, nil)
    MiniTest.expect.equality(line_ref, nil)
  end)
  vim.fn.delete(root, "rf")
end

T["diffview buffer names"]["a panel buffer has no reference"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one" })
  with_cwd(root, function()
    local path = ref_of_buffer("diffview:///panels/1/DiffviewFilePanel")
    MiniTest.expect.equality(path, nil)
  end)
  vim.fn.delete(root, "rf")
end

--- Run git with raw arguments, failing the test on a non-zero exit code.
local function git_raw(args)
  local cmd = { "git" }
  vim.list_extend(cmd, args)
  local out = vim.fn.system(cmd)
  assert(vim.v.shell_error == 0, "git failed: " .. out)
  return out
end

--- Git dir of the linked worktree at `worktree`.
---@param worktree string
---@return string
local function git_dir_of(worktree)
  return vim.trim(vim.fn.system({ "git", "-C", worktree, "rev-parse", "--path-format=absolute", "--git-dir" }))
end

T["diffview buffer names"]["a linked worktree of a bare repo resolves to the worktree file"] = function()
  local root = new_dir()
  git_raw({ "init", "-q", "--bare", "-b", "main", root .. "/.bare" })
  git_raw({ "--git-dir=" .. root .. "/.bare", "worktree", "add", "-q", root .. "/view", "--orphan", "-b", "main" })

  local worktree = vim.fs.normalize(vim.uv.fs_realpath(root .. "/view"))
  git(worktree, { "config", "user.email", "test@example.com" })
  git(worktree, { "config", "user.name", "test" })
  write(worktree, "src/main.lua", "line one")
  git(worktree, { "add", "-A" })
  git(worktree, { "commit", "-qm", "init" })

  with_cwd(worktree, function()
    local name = "diffview://" .. git_dir_of(worktree) .. "/:0:/src/main.lua"
    local path = ref_of_buffer(name)
    MiniTest.expect.equality(path, "src/main.lua")
  end)

  vim.fn.delete(root, "rf")
end

T["diffview buffer names"]["a linked worktree of a regular repo resolves to the worktree file"] = function()
  local root = new_repo({ ["src/main.lua"] = "line one" })
  git(root, { "worktree", "add", "-q", root .. "-wt", "-b", "other" })

  local worktree = vim.fs.normalize(vim.uv.fs_realpath(root .. "-wt"))
  with_cwd(worktree, function()
    local name = "diffview://" .. git_dir_of(worktree) .. "/:0:/src/main.lua"
    local path = ref_of_buffer(name)
    MiniTest.expect.equality(path, "src/main.lua")
  end)

  vim.fn.delete(root .. "-wt", "rf")
  vim.fn.delete(root, "rf")
end

T["diffview"] = MiniTest.new_set()

--- Whether diffview.nvim is installed for these tests.
local function diffview_available()
  local lazy_dir = vim.fn.stdpath("data") .. "/lazy"
  vim.opt.rtp:append(lazy_dir .. "/diffview.nvim")
  vim.opt.rtp:append(lazy_dir .. "/plenary.nvim")

  if not pcall(require, "diffview.bootstrap") then
    return false
  end
  -- `diffview.lib` needs the globals that `diffview.bootstrap` defines, so load
  -- it only after the bootstrap above.
  return pcall(require, "diffview.lib")
end

--- Open a diffview for the current working tree. `args` is a list of
--- `:DiffviewOpen` arguments.
---@param args string[]
---@return table view
local function open_diffview(args)
  require("diffview").open(args)

  local view
  vim.wait(5000, function()
    view = require("diffview.lib").get_current_view()
    return view ~= nil
  end)
  assert(view, ":DiffviewOpen did not open a view")

  -- Let the layout finish opening its buffers.
  vim.wait(2000, function() return false end)
  return view
end

--- Close the diffview opened by `open_diffview`.
local function close_diffview(root)
  pcall(function()
    require("diffview").close()
  end)
  vim.wait(500, function() return false end)
  if root then
    vim.fn.delete(root, "rf")
  end
end

--- Select the file panel entry for `path`, so the view shows that entry.
---@param view table
---@param path string
local function select_entry(view, path)
  for line = 1, vim.api.nvim_buf_line_count(view.panel.bufid) do
    local comp = view.panel.components.comp:get_comp_on_line(line)
    if comp and comp.name == "file" and comp.context.path == path then
      vim.api.nvim_set_current_win(view.panel.winid)
      vim.api.nvim_win_set_cursor(view.panel.winid, { line, 0 })
      require("diffview.actions").select_entry()
      vim.wait(2000, function() return false end)
      return true
    end
  end
  return false
end

--- Focus a layout pane of the view and return it.
---@param view table
---@param sym "a"|"b"|"c"|"d"
local function focus_pane(view, sym)
  local win = view.cur_layout[sym]
  assert(win and win.id and vim.api.nvim_win_is_valid(win.id), "missing pane " .. sym)
  vim.api.nvim_set_current_win(win.id)
  vim.api.nvim_win_set_cursor(win.id, { 1, 0 })
  return win
end

T["diffview"]["index pane references the working tree file"] = function()
  if not diffview_available() then
    return MiniTest.skip("diffview.nvim is not available")
  end

  local root = new_repo({ ["src/main.lua"] = "line one\nline two" })
  write(root, "src/main.lua", "line one changed\nline two")
  git(root, { "add", "src/main.lua" })
  write(root, "src/main.lua", "line one changed\nline two\nstaged and unstaged")

  local view
  with_cwd(root, function()
    view = open_diffview({ "--imply-local" })
  end)

  local index_file = view.cur_layout.a.file
  MiniTest.expect.equality(index_file.rev.type, 3) -- RevType.STAGE
  MiniTest.expect.equality(index_file.nulled, false)

  -- The index pane is a `diffview://.../.git/:0:/src/main.lua` buffer.
  MiniTest.expect.no_equality(vim.api.nvim_buf_get_name(index_file.bufnr):find("diffview://", 1, true), nil)

  focus_pane(view, "a")
  MiniTest.expect.equality(reference.relative_path(), "src/main.lua")
  MiniTest.expect.equality(reference.line_ref(), "src/main.lua#L1")

  close_diffview(root)
end

T["diffview"]["commit panes reference the working tree file"] = function()
  if not diffview_available() then
    return MiniTest.skip("diffview.nvim is not available")
  end

  local root = new_repo({ ["src/main.lua"] = "line one\nline two" })
  write(root, "src/main.lua", "line one two\nline two")
  git(root, { "add", "src/main.lua" })
  git(root, { "commit", "-qm", "second" })

  local view
  with_cwd(root, function()
    view = open_diffview({ "HEAD~1..HEAD" })
  end)

  for _, sym in ipairs({ "a", "b" }) do
    focus_pane(view, sym)
    MiniTest.expect.equality(reference.relative_path(), "src/main.lua")
  end

  close_diffview(root)
end

T["diffview"]["nulled pane of a deleted file references the file"] = function()
  if not diffview_available() then
    return MiniTest.skip("diffview.nvim is not available")
  end

  local root = new_repo({ ["doomed.txt"] = "doomed\n" })
  vim.fn.delete(root .. "/doomed.txt")

  local view
  with_cwd(root, function()
    view = open_diffview({ "--imply-local" })
  end)
  MiniTest.expect.equality(select_entry(view, "doomed.txt"), true)

  -- The pane showing the deleted file holds no content, so only the file is
  -- referenced (`diffview://null` has no path of its own).
  focus_pane(view, "b")
  MiniTest.expect.equality(reference.relative_path(), "doomed.txt")
  MiniTest.expect.equality(reference.line_ref(), "doomed.txt")

  close_diffview(root)
end

T["diffview"]["file panel resolves the selected entry"] = function()
  if not diffview_available() then
    return MiniTest.skip("diffview.nvim is not available")
  end

  local root = new_repo({ ["src/main.lua"] = "line one", ["src/other.lua"] = "other" })
  write(root, "src/main.lua", "line one changed")

  local view
  with_cwd(root, function()
    view = open_diffview({ "--imply-local" })
  end)
  MiniTest.expect.equality(select_entry(view, "src/main.lua"), true)

  -- Panel lines are entries, not lines of the file.
  vim.api.nvim_set_current_win(view.panel.winid)
  MiniTest.expect.equality(reference.relative_path(), "src/main.lua")
  MiniTest.expect.equality(reference.line_ref(), "src/main.lua")

  close_diffview(root)
end

T["diffview"]["panel directory has no reference"] = function()
  if not diffview_available() then
    return MiniTest.skip("diffview.nvim is not available")
  end

  -- Two files in `src` keep the directory from being flattened away.
  local root = new_repo({ ["src/a.lua"] = "a", ["src/b.lua"] = "b" })
  write(root, "src/a.lua", "a changed")

  local view
  with_cwd(root, function()
    view = open_diffview({ "--imply-local" })
  end)

  local dir_line
  for line = 1, vim.api.nvim_buf_line_count(view.panel.bufid) do
    local comp = view.panel.components.comp:get_comp_on_line(line)
    if comp and comp.name == "dir_name" then
      dir_line = line
      break
    end
  end
  MiniTest.expect.equality(type(dir_line), "number")

  vim.api.nvim_set_current_win(view.panel.winid)
  vim.api.nvim_win_set_cursor(view.panel.winid, { dir_line, 0 })
  MiniTest.expect.equality(reference.relative_path(), nil)

  close_diffview(root)
end

return T
