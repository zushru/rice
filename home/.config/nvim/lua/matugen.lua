 local M = {}

function M.setup()
  require('base16-colorscheme').setup({
    base00 = '#000000',
    base01 = '#141315',
    base02 = '#1e1d1f',
    base03 = '#948f96',
    base04 = '#cac5cc',
    base05 = '#e6e1e3',
    base06 = '#e6e1e3',
    base07 = '#e6e1e3',
    base08 = '#ffb4ab',
    base09 = '#e1bdcb',
    base0A = '#cac4cf',
    base0B = '#ccc2dc',
    base0C = '#e1bdcb',
    base0D = '#ccc2dc',
    base0E = '#cac4cf',
    base0F = '#e7e0ec',
  })

  local hi = function(group, opts)
    vim.api.nvim_set_hl(0, group, opts)
  end

  -- telescope.nvim
  hi('TelescopeNormal',         { fg = '#e6e1e3',          bg = '#000000' })
  hi('TelescopeBorder',         { fg = '#948f96',             bg = '#000000' })
  hi('TelescopePromptNormal',   { fg = '#e6e1e3',          bg = '#000000' })
  hi('TelescopePromptBorder',   { fg = '#948f96',             bg = '#000000' })
  hi('TelescopePromptPrefix',   { fg = '#ccc2dc',             bg = '#000000' })
  hi('TelescopePromptCounter',  { fg = '#cac5cc',  bg = '#000000' })
  hi('TelescopePromptTitle',    { fg = '#000000',             bg = '#ccc2dc' })
  hi('TelescopePreviewTitle',   { fg = '#000000',             bg = '#cac4cf' })
  hi('TelescopeResultsTitle',   { fg = '#000000',             bg = '#e1bdcb' })
  hi('TelescopeSelection',      { fg = '#e6e1e3',          bg = '#1e1d1f' })
  hi('TelescopeSelectionCaret', { fg = '#ccc2dc',             bg = '#1e1d1f' })
  hi('TelescopeMatching',       { fg = '#ccc2dc',             bold = true })

  -- mini.pick
  hi('MiniPickNormal',         { fg = '#e6e1e3',          bg = '#000000' })
  hi('MiniPickBorder',         { fg = '#948f96',             bg = '#000000' })
  hi('MiniPickPrompt',   { fg = '#e6e1e3',          bg = '#000000' })
  hi('MiniPickPromptPrefix',   { fg = '#ccc2dc',             bg = '#000000' })
  hi('MiniPickBorderText',    { fg = '#000000',             bg = '#ccc2dc' })
  hi('MiniPickMatchCurrent',      { fg = '#e6e1e3',          bg = '#1e1d1f' })
  hi('MiniPickPromptCaret', { fg = '#ccc2dc',             bg = '#1e1d1f' })
  hi('MiniPickMatchRanges',       { fg = '#ccc2dc',             bold = true })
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
