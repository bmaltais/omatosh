-- Glassy: the window look of omatosh, shared by every Glassy theme.
--
-- A theme's hyprland.lua calls M.apply(tokens) with its colours. Everything else is here, once:
-- blur, shadow, rounded corners, and macOS-style titlebars on top of Omarchy's own.
--
-- Omarchy sets its titlebars up after the theme loads (default.hypr.workspace-modes, M.apply).
-- So the titlebars wrap that function: let Omarchy do its work with its buttons set aside, then
-- lay Glassy's options and buttons on top. If any piece is not as expected (the plugin is not
-- installed, Omarchy renamed something, an option is unknown to this plugin build), the stock
-- titlebars stay, and there is no config error.
--
-- The idea of wrapping Omarchy's apply comes from robertgarcia/omarchy-macos (MIT).

local M = {}

local BAR_HEIGHT = 32
local DEFAULT_BLUR = { size = 10, passes = 3, new_optimizations = true, xray = false, noise = 0.01, contrast = 1.0, popups = true }

local function blur_values(t, extra)
  local blur = {}
  for _, source in ipairs({ DEFAULT_BLUR, t.blur or {}, extra or {} }) do
    for k, v in pairs(source) do blur[k] = v end
  end
  return blur
end

-- Borders, corners, shadow and blur. Runs while the theme loads, which is before the toggles.
local function look(t)
  local focus, rest = t.border.focus, t.border.rest
  hl.config({
    general = {
      gaps_in = 6, gaps_out = 12, border_size = 1,
      col = { active_border = focus, inactive_border = rest },
    },
    group = { col = { border_active = focus, border_inactive = rest } },
    decoration = {
      rounding = 18, rounding_power = 2.6,
      shadow = {
        enabled = true, range = 60, render_power = 3, offset = { 0, 18 },
        color = t.shadow.color, color_inactive = t.shadow.inactive,
      },
      blur = blur_values(t, { enabled = true }),
    },
  })
end

-- Omarchy's Glassy toggles (bar, dock, window) load after the theme and replace the blur values
-- with their own. Put Glassy's back once the toggles are done. `enabled` is left alone on
-- purpose, so the no-animations toggle and software rendering still switch blur off.
local function reapply_blur(t)
  hl.config({ decoration = { blur = blur_values(t) } })
end

local function has_option(name)
  return hl.get_config("plugin.hyprbars." .. name) ~= nil
end

-- Only the options this plugin build knows; an unknown one would be a config error.
local function known(options)
  local out = {}
  for name, value in pairs(options) do
    if has_option(name) then out[name] = value end
  end
  return out
end

local function bar_options(t)
  local bar = t.bar
  local options = known({
    bar_height = BAR_HEIGHT,
    bar_blur = true,
    bar_color = bar.color,
    bar_color_inactive = bar.inactive,
    bar_text_font = "sans-serif",
    bar_text_size = 12,
    bar_text_weight = "600",
    bar_text_align = "center",
    bar_title_enabled = true,
    bar_app_icon = false,
    bar_buttons_alignment = "left",
    bar_padding = 14,
    bar_button_padding = 8,
    button_rounding = -1,
    icon_on_hover = true,
    inactive_button_color = bar.button_inactive,
  })
  options.col = { text = bar.text }
  return options
end

local function bar_buttons(glyph)
  local window = [[window = "address:%WINDOW%"]]
  local dispatch = "hyprctl dispatch 'hl.dsp.window."
  -- Omarchy's own actions. Tiling is Super + T, so there is no tile button.
  return {
    { color = "rgb(ff6159)", icon = "×", shape = "close", glyph = glyph,
      action = dispatch .. "close({ " .. window .. " })'" },
    { color = "rgb(ffbd2e)", icon = "−", shape = "minimize", glyph = glyph,
      action = "omarchy-hyprland-window-minimize %WINDOW%" },
    { color = "rgb(28c941)", icon = "+", shape = "maximize", glyph = glyph,
      action = dispatch .. "fullscreen({ mode = \"maximized\", action = \"toggle\", " .. window .. " })'" },
  }
end

local function lay_glassy_on_top(t, add_button)
  hl.config({ plugin = { hyprbars = bar_options(t) } })
  for _, b in ipairs(bar_buttons(t.bar.glyph)) do
    add_button({ bg_color = b.color, fg_color = b.glyph, size = 13, icon = b.icon, shape = b.shape, action = b.action })
  end
end

-- Runs Omarchy's apply with its buttons set aside, then lays Glassy on top.
local function glassy_apply(t, apply, ...)
  local bars = hl.plugin and hl.plugin.hyprbars
  -- No plugin yet: Omarchy loads it in this very call and reloads the config, and the next load
  -- finds it. Nothing to wrap now.
  if not bars or type(bars.add_button) ~= "function" then
    return apply(...)
  end

  local add_button = bars.add_button
  local set_aside = {}
  bars.add_button = function(button) set_aside[#set_aside + 1] = button end
  local done, err = pcall(apply, ...)
  bars.add_button = add_button
  if not done then error(err, 0) end

  -- If Glassy fails half way, Omarchy's own buttons go back, so the window is never left bare.
  local glassy_done = pcall(lay_glassy_on_top, t, add_button)
  if not glassy_done then
    for _, button in ipairs(set_aside) do pcall(add_button, button) end
  end
end

local function wrap_titlebars(t)
  local found, modes = pcall(require, "default.hypr.workspace-modes")
  if not found or type(modes) ~= "table" or type(modes.apply) ~= "function" then return end
  local apply = modes.apply
  modes.apply = function(...)
    glassy_apply(t, apply, ...)
    reapply_blur(t)
  end
end

function M.apply(t)
  look(t)
  wrap_titlebars(t)
end

return M
