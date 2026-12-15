-- Shared helpers for building references to the current file/line(s).
--
-- Besides plain buffers, this resolves buffers opened by diffview.nvim: its
-- synthetic `diffview://` buffers (and its file panel) point at files that live
-- in the working tree, so a reference created from the staged/index side of a
-- diff still points at the file itself instead of a `.git` path.
local M = {}

local DIFFVIEW_URI = "diffview://"

---@class CodeNotes.Location
---@field path string Absolute, symlink-free path of the file.
---@field root string|nil Repository root `path` is relative to, when known.
---@field lines boolean Whether buffer lines are lines of `path` (false for
---   buffers that merely point at a file, such as a diffview file panel).

--- Absolute, symlink-free form of a path. Nil for values that are not usable as
--- a path: empty strings and URI-like names (`diffview://null`).
---@param path string?
---@return string?
local function normalize(path)
  if type(path) ~= "string" or path == "" or path:find("://", 1, true) then
    return nil
  end
  return vim.fs.normalize(vim.uv.fs_realpath(path) or path)
end

--- Split a path into its longest prefix that exists as a directory and the rest.
---@param path string
---@return string? dir
---@return string? rest
local function split_existing_dir(path)
  local dir = path:match("^(.*)/[^/]*$")
  while dir and dir ~= "" do
    if vim.fn.isdirectory(dir) == 1 then
      return dir, path:sub(#dir + 2)
    end
    dir = dir:match("^(.*)/[^/]*$")
  end
  return nil
end

--- Working tree a git dir belongs to.
--- A linked worktree (of a bare repo or of a regular one) records the worktree
--- it serves in its `gitdir` file, which points at `<worktree>/.git`. A plain
--- checkout just has the git dir inside the worktree at `<root>/.git`.
---@param git_dir string
---@return string?
local function git_dir_worktree(git_dir)
  local gitdir_file = git_dir .. "/gitdir"
  if vim.fn.filereadable(gitdir_file) == 1 then
    local target = vim.trim(vim.fn.readfile(gitdir_file)[1] or "")
    if target:sub(1, 1) ~= "/" then
      -- Git stores this relative to the git dir for some worktrees.
      target = vim.fs.normalize(git_dir .. "/" .. target)
    end

    local worktree = target:match("^(.-)/%.git$")
    if worktree and worktree ~= "" then
      return worktree
    end
    return nil
  end

  local root = git_dir:match("^(.-)/%.git$")
  if root and root ~= "" then
    return root
  end

  -- `<repo>/.bare/worktrees/<name>` for a bare repo, should the `gitdir` file
  -- be unavailable.
  local repo, name = git_dir:match("^(.-)/%.bare/worktrees/([^/]+)$")
  if repo then
    return repo .. "/" .. name
  end

  return nil
end

--- Whether `segment` is one of the revision contexts diffview embeds in its
--- buffer names: a `:0:`-style stage, an abbreviated commit hash or `[custom]`.
---@param segment string
---@return boolean
local function is_rev_context(segment)
  return segment:match("^:%d+:$") ~= nil
    or segment == "[custom]"
    or segment:match("^%x%x%x%x%x%x%x+$") ~= nil
end

--- Resolve the working tree file behind a synthetic diffview buffer name.
--- Diffview names them `diffview://<git dir>/<rev context>/<path>`, where the
--- path is relative to the worktree root: the staged version of a file is
--- `diffview:///repo/.git/:0:/src/main.lua`. Used only as a fallback, for when
--- diffview itself cannot tell us the file (e.g. it is still loading).
--- Its panels are `diffview:///panels/<n>/<name>` and
--- `diffview://<git dir>/log/<tabpage>/commit_log`; those hold no file.
---@param name string
---@return string? path
---@return string? root
local function parse_diffview_uri(name)
  local full = name:match("^diffview://(.*)$")
  if not full or full:sub(1, 1) ~= "/" or full:find("/panels/", 1, true) then
    return nil
  end

  local git_dir, rest = split_existing_dir(full)
  if not git_dir then
    return nil
  end

  if rest:match("^log/%d+/[^/]+$") then
    return nil
  end

  local context, path = rest:match("^([^/]+)/(.+)$")
  if context and is_rev_context(context) then
    rest = path
  end

  local root = git_dir_worktree(git_dir)
  if not root then
    return nil
  end

  return normalize(root .. "/" .. rest), normalize(root)
end

--- Adapter repository root of a diffview file/entry.
---@param object table?
---@return string?
local function adapter_root(object)
  local ctx = object and object.adapter and object.adapter.ctx
  return ctx and ctx.toplevel or nil
end

--- Diffview view whose layout or file panel shows a buffer.
---@param bufnr integer
---@return table? view
---@return table? file diffview.vcs.File shown by the buffer
---@return boolean panel Whether the buffer is the view's file panel.
local function diffview_view(bufnr)
  local ok, lib = pcall(require, "diffview.lib")
  if not ok or type(lib.views) ~= "table" then
    return nil
  end

  for _, view in ipairs(lib.views) do
    local layout = view.cur_layout
    for _, file in ipairs(layout and layout:files() or {}) do
      if file.bufnr == bufnr then
        return view, file, false
      end
    end

    local panel = view.panel
    if panel and panel.bufid == bufnr then
      return view, nil, true
    end
  end

  return nil
end

--- File entry selected in the panel of a diffview view (directories are not
--- file entries).
---@param view table
---@return table? entry
local function panel_entry(view)
  local entry = view:infer_cur_file()
  if type(entry) ~= "table" or type(entry.collapsed) == "boolean" or not entry.absolute_path then
    return nil
  end
  return entry
end

--- Location of the file a diffview buffer points at.
---@param bufnr integer
---@return CodeNotes.Location?
local function diffview_location(bufnr)
  local view, file, panel = diffview_view(bufnr)

  if view and panel then
    local entry = panel_entry(view)
    local path = entry and normalize(entry.absolute_path)
    if path then
      -- Panel lines are entries, not lines of the file.
      return { path = path, root = normalize(adapter_root(entry)), lines = false }
    end
  elseif view and file then
    -- A nulled pane (the missing side of an added or deleted file) shows no
    -- content, so its cursor lines are not lines of the file. `absolute_path`
    -- is still the path of the file, except for the shared null buffer, which
    -- falls back to the diff entry that is on display.
    local path = normalize(file.absolute_path)
    local source = file

    if not path then
      source = view.cur_entry or file
      path = normalize(source.absolute_path)
    end

    if path then
      return { path = path, root = normalize(adapter_root(source)), lines = not file.nulled }
    end
  end

  -- Diffview may still be loading, or no longer track this buffer at all.
  local path, root = parse_diffview_uri(vim.api.nvim_buf_get_name(bufnr))
  if path then
    return { path = path, root = root, lines = true }
  end

  return nil
end

--- Location the current buffer shows, nil when it has no file behind it
--- (diffview panels without a file selected, help buffers, terminals, ...).
---@return CodeNotes.Location?
local function current_location()
  local bufnr = vim.api.nvim_get_current_buf()

  if vim.api.nvim_buf_get_name(bufnr):find(DIFFVIEW_URI, 1, true) then
    return diffview_location(bufnr)
  end

  local path = normalize(vim.fn.expand("%:p"))
  if path then
    return { path = path, lines = true }
  end

  return nil
end

-- Extract relative file path from bare worktree URI
-- Input:  /path/to/monorepo/.bare/worktrees/feature-name/hash/backend/services/file.ts
-- Output: backend/services/file.ts (and real_worktree root)
local function extract_bare_worktree_path(file_path)
  -- Check if this is a bare worktree path
  if not file_path:find("/.bare/worktrees/") then
    return nil, nil
  end

  -- Extract monorepo root (everything before /.bare)
  local monorepo_root = file_path:match("^(.*/)")  -- start directory
  monorepo_root = monorepo_root:match("^(.*)/.bare/worktrees/")  -- up to /.bare/worktrees/

  -- Extract worktree name (first dir after /worktrees/)
  local worktree_name = file_path:match("/.bare/worktrees/([^/]+)")

  if not monorepo_root or not worktree_name then
    return nil, nil
  end

  local real_worktree = monorepo_root .. "/" .. worktree_name

  -- Verify the worktree exists
  if vim.fn.isdirectory(real_worktree) ~= 1 then
    return nil, nil
  end

  -- Extract the relative file path: everything after worktree_name/hash/
  -- Pattern: /.bare/worktrees/feature-name/HASH/backend/services/...
  -- We want: backend/services/...
  local _, _, relative_path = file_path:find("/.bare/worktrees/[^/]+/[^/]+/(.+)$")
  if not relative_path then
    return nil, nil
  end

  return real_worktree, relative_path
end

-- Get git root using git command (handles bare repos, worktrees, etc.)
-- Returns: (git_root, optional_relative_path_for_bare_worktrees)
local function find_git_root(file_path)
  -- First, check if this is a bare worktree path and extract the real worktree root + relative path
  local real_worktree, relative_path = extract_bare_worktree_path(file_path)
  if real_worktree then
    return real_worktree, relative_path
  end

  -- Standard case: try git rev-parse --show-toplevel from the actual filesystem path
  local dir = vim.fs.dirname(file_path)
  while dir and dir ~= "/" and dir ~= "" do
    if vim.fn.isdirectory(dir) == 1 then
      local cmd = "cd " .. vim.fn.shellescape(dir) .. " && git rev-parse --show-toplevel 2>/dev/null"
      local handle = io.popen(cmd)
      if handle then
        local result = handle:read("*a"):match("^(.-)[\r\n]*$")
        handle:close()
        if result and result ~= "" then
          return result, nil
        end
      end
      break
    end
    dir = vim.fs.dirname(dir)
  end

  return nil, nil
end

-- Compute relative path by stripping the base path prefix
local function make_relative(file_path, base_path)
  if not base_path or base_path == "/" then
    return file_path
  end

  -- Ensure base_path ends with /
  if not base_path:match("/$") then
    base_path = base_path .. "/"
  end

  -- Check if file_path starts with base_path
  if file_path:sub(1, #base_path) == base_path then
    return file_path:sub(#base_path + 1)
  end

  return file_path
end

--- Relative path of the file the current buffer shows, preferring the git work
--- tree root and falling back to the path relative to cwd when outside a repo.
--- Nil when the current buffer has no file behind it.
---@return string?
function M.relative_path()
  local location = current_location()
  if not location then
    return nil
  end

  if location.root then
    return make_relative(location.path, location.root)
  end

  -- Try to find git root (may also return a pre-computed relative path for bare worktrees)
  local git_root, pre_computed_relative = find_git_root(location.path)
  if pre_computed_relative then
    -- For bare worktree paths, we already have the relative path
    return pre_computed_relative
  end

  if git_root then
    -- `location.path` is symlink-free, so the root must be too for the prefix
    -- match to line up.
    return make_relative(location.path, normalize(git_root) or git_root)
  end

  -- Fallback: make relative to cwd
  return make_relative(location.path, normalize(vim.fn.getcwd()) or vim.fn.getcwd())
end

--- Format a reference for the current file and a line/range. `from` is nil for
--- locations without meaningful lines (e.g. a file selected in a diffview
--- panel). Nil when the current buffer has no file behind it.
---@param from integer?
---@param to integer?
---@return string?
function M.format(from, to)
  local path = M.relative_path()
  if not path then
    return nil
  end
  if not from then
    return path
  end
  if to and to > from then
    return string.format("%s#L%d-L%d", path, from, to)
  end
  return string.format("%s#L%d", path, from)
end

--- Current cursor line or, in visual mode, the selected range. Leaves visual
--- mode after capturing the range so callers can safely move the cursor/window.
--- Nil when the current buffer does not show the referenced file itself.
---@return integer? from
---@return integer? to
function M.line_range()
  local location = current_location()
  if not location or not location.lines then
    if vim.fn.mode():match("[vV\22]") then
      -- Leave visual mode so a following action starts from a clean state.
      vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    end
    return nil
  end

  -- mode() still reports visual here because a Lua function rhs runs like
  -- <Cmd> and does not leave the current mode.
  if vim.fn.mode():match("[vV\22]") then
    local from, to = vim.fn.line("v"), vim.fn.line(".")
    if from > to then
      from, to = to, from
    end
    -- "x" flag processes the Esc synchronously, so a following startinsert is
    -- not cancelled by a queued Esc.
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
    return from, to
  end

  local line = vim.fn.line(".")
  return line, line
end

--- Reference string for the current cursor line or, in visual mode, the
--- selected range: "path#L10" or "path#L45-L67". Nil when the current buffer
--- has no file behind it.
---@return string?
function M.line_ref()
  local from, to = M.line_range()
  return M.format(from, to)
end

return M
