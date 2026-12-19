 local M = {}

function M.setup()
  require('base16-colorscheme').setup({
    base00 = '#000000',
    base01 = '#200e0c',
    base02 = '#2c1916',
    base03 = '#af8783',
    base04 = '#e8bcb7',
    base05 = '#fedad6',
    base06 = '#fedad6',
    base07 = '#fedad6',
    base08 = '#ffb4ab',
    base09 = '#ffb868',
    base0A = '#ffb4ab',
    base0B = '#ffb4ab',
    base0C = '#ffb868',
    base0D = '#ffb4ab',
    base0E = '#ffb4ab',
    base0F = '#ffdad6',
  })

  local hi = function(group, opts)
    vim.api.nvim_set_hl(0, group, opts)
  end

  -- telescope.nvim
  hi('TelescopeNormal',         { fg = '#fedad6',          bg = '#000000' })
  hi('TelescopeBorder',         { fg = '#af8783',             bg = '#000000' })
  hi('TelescopePromptNormal',   { fg = '#fedad6',          bg = '#000000' })
  hi('TelescopePromptBorder',   { fg = '#af8783',             bg = '#000000' })
  hi('TelescopePromptPrefix',   { fg = '#ffb4ab',             bg = '#000000' })
  hi('TelescopePromptCounter',  { fg = '#e8bcb7',  bg = '#000000' })
  hi('TelescopePromptTitle',    { fg = '#000000',             bg = '#ffb4ab' })
  hi('TelescopePreviewTitle',   { fg = '#000000',             bg = '#ffb4ab' })
  hi('TelescopeResultsTitle',   { fg = '#000000',             bg = '#ffb868' })
  hi('TelescopeSelection',      { fg = '#fedad6',          bg = '#2c1916' })
  hi('TelescopeSelectionCaret', { fg = '#ffb4ab',             bg = '#2c1916' })
  hi('TelescopeMatching',       { fg = '#ffb4ab',             bold = true })

  -- mini.pick
  hi('MiniPickNormal',         { fg = '#fedad6',          bg = '#000000' })
  hi('MiniPickBorder',         { fg = '#af8783',             bg = '#000000' })
  hi('MiniPickPrompt',   { fg = '#fedad6',          bg = '#000000' })
  hi('MiniPickPromptPrefix',   { fg = '#ffb4ab',             bg = '#000000' })
  hi('MiniPickBorderText',    { fg = '#000000',             bg = '#ffb4ab' })
  hi('MiniPickMatchCurrent',      { fg = '#fedad6',          bg = '#2c1916' })
  hi('MiniPickPromptCaret', { fg = '#ffb4ab',             bg = '#2c1916' })
  hi('MiniPickMatchRanges',       { fg = '#ffb4ab',             bold = true })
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
