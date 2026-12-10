local namespace = vim.api.nvim_create_namespace 'custom_inline_diff'
local enabled_buffers = {}
local refresh_pending = false

local function render(bufnr, hunks)
  vim.api.nvim_buf_clear_namespace(bufnr, namespace, 0, -1)
  local line_count = vim.api.nvim_buf_line_count(bufnr)

  for _, hunk in ipairs(hunks) do
    local added = hunk.added
    local removed = hunk.removed

    if removed.count > 0 then
      local deleted_lines = {}
      for _, line in ipairs(removed.lines) do
        deleted_lines[#deleted_lines + 1] = { { '- ' .. line, 'DiffDelete' } }
      end

      local anchor = added.count == 0 and added.start or added.start - 1
      vim.api.nvim_buf_set_extmark(bufnr, namespace, math.min(math.max(anchor, 0), line_count - 1), 0, {
        virt_lines = deleted_lines,
        virt_lines_above = anchor < line_count,
        priority = 200,
      })
    end

    local first_row = math.max(added.start - 1, 0)
    local last_row = math.min(added.start + added.count - 2, line_count - 1)
    for row = first_row, last_row do
      vim.api.nvim_buf_set_extmark(bufnr, namespace, row, 0, {
        end_row = row + 1,
        end_col = 0,
        hl_group = 'DiffAdd',
        hl_eol = true,
        virt_text = { { '+ ', 'DiffAdd' } },
        virt_text_pos = 'inline',
        right_gravity = false,
        priority = 200,
      })
    end
  end
end

local function refresh()
  refresh_pending = false
  for bufnr in pairs(enabled_buffers) do
    if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_is_loaded(bufnr) then
      render(bufnr, require('gitsigns').get_hunks(bufnr) or {})
    else
      enabled_buffers[bufnr] = nil
    end
  end
end

local function schedule_refresh()
  if refresh_pending then return end
  refresh_pending = true
  vim.schedule(refresh)
end

local function hide(bufnr)
  enabled_buffers[bufnr] = nil
  if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_is_loaded(bufnr) then
    vim.api.nvim_buf_clear_namespace(bufnr, namespace, 0, -1)
  end
end

local function show(bufnr)
  local hunks = require('gitsigns').get_hunks(bufnr)
  if hunks == nil then
    vim.notify('InlineDiff needs Gitsigns to attach to this file first. Open a file in a Git repository and try again.', vim.log.levels.WARN)
    return
  end

  enabled_buffers[bufnr] = true
  render(bufnr, hunks)
  vim.cmd 'normal! zR'
end

vim.api.nvim_create_user_command('InlineDiff', function(options)
  local bufnr = vim.api.nvim_get_current_buf()
  if options.bang then
    hide(bufnr)
  else
    show(bufnr)
  end
end, { bang = true, desc = 'Show all Git changes inline; use ! to hide' })

vim.keymap.set('n', '<leader>ti', function()
  local bufnr = vim.api.nvim_get_current_buf()
  if enabled_buffers[bufnr] then
    hide(bufnr)
  else
    show(bufnr)
  end
end, { desc = '[T]oggle [I]nline Git diff' })

local group = vim.api.nvim_create_augroup('custom-inline-diff', { clear = true })
vim.api.nvim_create_autocmd('User', {
  group = group,
  pattern = 'GitSignsUpdate',
  callback = schedule_refresh,
})
vim.api.nvim_create_autocmd('BufEnter', {
  group = group,
  callback = function(event)
    if enabled_buffers[event.buf] then schedule_refresh() end
  end,
})
vim.api.nvim_create_autocmd('BufWipeout', {
  group = group,
  callback = function(event) hide(event.buf) end,
})
