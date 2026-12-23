 local M = {}

function M.setup()
  require('base16-colorscheme').setup({
    base00 = '#000000',
    base01 = '#151010',
    base02 = '#201919',
    base03 = '#6d6666',
    base04 = '#b5b0b0',
    base05 = '#f3f2f2',
    base06 = '#f3f2f2',
    base07 = '#f3f2f2',
    base08 = '#fd4663',
    base09 = '#999999',
    base0A = '#999999',
    base0B = '#a6a6a6',
    base0C = '#bfbfbf',
    base0D = '#bfbfbf',
    base0E = '#bfbfbf',
    base0F = '#d9d9d9',
  })

  local hi = function(group, opts)
    vim.api.nvim_set_hl(0, group, opts)
  end

  -- telescope.nvim
  hi('TelescopeNormal',         { fg = '#f3f2f2',          bg = '#000000' })
  hi('TelescopeBorder',         { fg = '#6d6666',             bg = '#000000' })
  hi('TelescopePromptNormal',   { fg = '#f3f2f2',          bg = '#000000' })
  hi('TelescopePromptBorder',   { fg = '#6d6666',             bg = '#000000' })
  hi('TelescopePromptPrefix',   { fg = '#a6a6a6',             bg = '#000000' })
  hi('TelescopePromptCounter',  { fg = '#b5b0b0',  bg = '#000000' })
  hi('TelescopePromptTitle',    { fg = '#000000',             bg = '#a6a6a6' })
  hi('TelescopePreviewTitle',   { fg = '#000000',             bg = '#999999' })
  hi('TelescopeResultsTitle',   { fg = '#000000',             bg = '#999999' })
  hi('TelescopeSelection',      { fg = '#f3f2f2',          bg = '#201919' })
  hi('TelescopeSelectionCaret', { fg = '#a6a6a6',             bg = '#201919' })
  hi('TelescopeMatching',       { fg = '#a6a6a6',             bold = true })

  -- mini.pick
  hi('MiniPickNormal',         { fg = '#f3f2f2',          bg = '#000000' })
  hi('MiniPickBorder',         { fg = '#6d6666',             bg = '#000000' })
  hi('MiniPickPrompt',   { fg = '#f3f2f2',          bg = '#000000' })
  hi('MiniPickPromptPrefix',   { fg = '#a6a6a6',             bg = '#000000' })
  hi('MiniPickBorderText',    { fg = '#000000',             bg = '#a6a6a6' })
  hi('MiniPickMatchCurrent',      { fg = '#f3f2f2',          bg = '#201919' })
  hi('MiniPickPromptCaret', { fg = '#a6a6a6',             bg = '#201919' })
  hi('MiniPickMatchRanges',       { fg = '#a6a6a6',             bold = true })
end

-- Register a signal handler for SIGUSR1 (matugen updates).
-- The handler re-requires this module, which re-runs the code below, so the
-- previous handle is stopped first; otherwise handlers double on every signal.
if _G.__matugen_signal then
  _G.__matugen_signal:stop()
  _G.__matugen_signal:close()
end

local signal = vim.uv.new_signal()
_G.__matugen_signal = signal
signal:start(
  'sigusr1',
  vim.schedule_wrap(function()
    package.loaded['matugen'] = nil
    require('matugen').setup()
  end)
)

return M
