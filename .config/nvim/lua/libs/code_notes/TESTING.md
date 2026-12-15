# Tests

Tests for the `libs/` modules using [mini.test](https://github.com/nvim-mini/mini.test).

Documentation: https://nvim-mini.org/mini.nvim/TESTING

`mini.test` is picked up from `deps/` when checked out there, otherwise from
the installed `mini.test` or `mini.nvim` plugin, so a plain LazyVim setup needs
no extra preparation.

## Running tests

### From CLI

```sh
# All tests
nvim --headless -u NONE -l scripts/minitest.lua

# One file (path relative to this config dir)
TEST_FILE=tests/code_notes/test_parse_ref.lua nvim --headless -u NONE -l scripts/minitest.lua

# Every file whose path matches a Lua pattern
TEST_FILE=code_notes nvim --headless -u NONE -l scripts/minitest.lua

# Filter cases by name (Lua pattern, matched against "group | case")
TEST_FILTER="backtick" nvim --headless -u NONE -l scripts/minitest.lua

# Skip cases matching a pattern
TEST_FILTER_OUT="no ref" nvim --headless -u NONE -l scripts/minitest.lua
```

The runner exits non-zero when a case fails (or when `TEST_FILE` selects
nothing), so it can gate a commit or a CI step.

Recommended shell alias (add to `~/.zshrc`):

```sh
alias nvtest="nvim --headless -u NONE -l $HOME/.config/nvim/scripts/minitest.lua"
```

### From Neovim (interactive)

Open a test file (`tests/test_*.lua`) and run:

```vim
" Run entire current file
:lua MiniTest.run_file()

" Run test at cursor position (nearest case)
:lua MiniTest.run_at_location()
```

Both commands require the current buffer to be a test file. They won't work from a regular source file. Results appear in a split buffer; press `q` or `<Esc>` to close it.

Or use keymaps (add to your config):

```lua
vim.keymap.set("n", "<leader>tf", "<cmd>lua MiniTest.run_file()<cr>", { desc = "Run test file" })
vim.keymap.set("n", "<leader>tn", "<cmd>lua MiniTest.run_at_location()<cr>", { desc = "Run nearest test" })
```

Results appear in a split buffer. Press `q` or `<Esc>` to close it.

See also: https://nvim-mini.org/mini.nvim/TESTING

## Writing tests

Test files live in `tests/` and must start with `test_`. They return a table created by `MiniTest.new_set()`.

```lua
local T = MiniTest.new_set()

T["group name"] = MiniTest.new_set()

T["group name"]["test case"] = function()
  MiniTest.expect.equality(1 + 1, 2)
end

return T
```

### Available expectations

- `MiniTest.expect.equality(left, right)` — assert `left == right`
- `MiniTest.expect.no_equality(left, right)` — assert `left ~= right`
- `MiniTest.expect.error(f, pattern)` — assert `f()` throws matching error
- `MiniTest.expect.no_error(f)` — assert `f()` doesn't throw

### Skip a test

```lua
T["skipped"] = function()
  MiniTest.skip("not implemented yet")
end
```

## Test coverage

The suite covers every module under `lua/libs`:

| Test file | Coverage |
|-----------|----------|
| `code_notes/test_parse_ref.lua` | `parse_ref`: backtick, markdown link, bare ref, whole file, inline, ranges, no ref |
| `code_notes/test_format_ref.lua` | `format_ref` presets, `{cursor}` marker, config assignment |
| `code_notes/test_reference.lua` | `relative_path`, `line_ref`, `format`; diffview buffers (index/commit panes, added/deleted files, file panel, bare and linked worktrees) |
| `code_notes/test_preview_selection.lua` | range preview extmark lifecycle |
| `code_notes/test_storage.lua` | per-project persistence, unsaved-change tracking, buffer options |
| `branch_grep/test_branch_grep.lua` | branch and working-tree paths for the branch grep picker |
| `import_graph/test_import_graph.lua` | import graph extraction and queries |
| `worktree_switcher/test_switcher.lua` | worktree cwd synchronization configuration and API |

