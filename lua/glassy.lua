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

-- ---- the user's settings: ~/.config/omatosh/glassy.conf, `key = value` lines, `#` comments.
-- A missing, unreadable or broken file, a missing key or a bad value gives that key's default, silently:
-- a settings file must never cause a config error. With no file the look is the one designed here.
-- Written by plugin/glassy-settings, which validates the same way; 50 is the look as designed.
local DEFAULTS = { corners = 18, shadow = 50, glass = 50, blur = 50, buttons = "left" }
local RANGES = { corners = { 0, 28 }, shadow = { 0, 100 }, glass = { 0, 100 }, blur = { 0, 100 } }

local function read_settings()
  local settings = {}
  for k, v in pairs(DEFAULTS) do settings[k] = v end
  pcall(function()
    local config_home = os.getenv("XDG_CONFIG_HOME")
    if not config_home or config_home == "" then config_home = (os.getenv("HOME") or "") .. "/.config" end
    local file = io.open(config_home .. "/omatosh/glassy.conf", "r")
    if not file then return end
    for line in file:lines() do
      local key, value = line:match("^%s*(%a+)%s*=%s*(%S+)%s*$")
      local range = key and RANGES[key]
      if range and value:match("^%d+$") and #value <= 3 then
        local n = tonumber(value)
        if n >= range[1] and n <= range[2] then settings[key] = n end
      elseif key == "buttons" and (value == "left" or value == "right") then
        settings.buttons = value
      end
    end
    file:close()
  end)
  return settings
end

-- Glass: from solid at 0 to the theme's own opacity at 50, then on to the most see-through a terminal's
-- text can bear at 100, so the whole slider does something. 0.54 is where the theme foreground keeps 4.5:1 over both a black and a white backdrop
-- (scripts/check-colors.py checks it). plugin/glassy-settings does the same sum for the terminals.
local GLASS_FLOOR = 0.54

local function glass_opacity(designed, glass)
  if glass <= 50 then return 1 - (1 - designed) * glass / 50 end
  return designed - (designed - math.min(designed, GLASS_FLOOR)) * (glass - 50) / 50
end

-- "rgba(rrggbbaa)" with its alpha put through the glass setting; anything else is passed on unchanged.
local function glass_color(color, glass)
  local rgb, alpha = tostring(color):match("^rgba%((%x%x%x%x%x%x)(%x%x)%)$")
  if not rgb then return color end
  local opacity = glass_opacity(tonumber(alpha, 16) / 255, glass)
  return string.format("rgba(%s%02x)", rgb, math.floor(opacity * 255 + 0.5))
end

local function round(x) return math.floor(x + 0.5) end

-- What the setting does to blur and shadow, which Omarchy's no-animations toggle (and software
-- rendering) also switch off. Glassy only switches one off for 0, and back on only if it was the one
-- that switched it off and animations are on; it never turns them on by itself.
local state = { theme = nil, blur_off = false, shadow_off = false }

local function animations_on()
  local ok, enabled = pcall(hl.get_config, "animations.enabled")
  return not ok or enabled ~= false
end

local function blur_values(t, settings)
  local blur = {}
  for _, source in ipairs({ DEFAULT_BLUR, t.blur or {} }) do
    for k, v in pairs(source) do blur[k] = v end
  end
  if settings.blur > 0 then blur.size = math.max(1, round(blur.size * settings.blur / 50)) end
  return blur
end

local function shadow_values(t, settings)
  local scale = settings.shadow / 50
  return {
    -- Hyprland refuses a range over 100, and that is a config error: 100 stays at 100.
    range = math.min(100, round(60 * scale)), render_power = 3, offset = { 0, round(18 * scale) },
    color = t.shadow.color, color_inactive = t.shadow.inactive,
  }
end

-- Hyprland blurs behind the shell's bar. Omarchy adds this rule only for a bar whose background is `glassy` (default/hypr/toggles/
-- bar-glassy.lua), but the theme's shell.bar.toml makes the bar translucent while the background is `opaque` (which shows the theme's
-- alpha: `glassy` caps it at 0.35), so the same rule comes with the theme. A pixel at or under 0.3 alpha is left sharp. A Hyprland
-- without the rule API gets none. The theme's text contrast counts on this blur (see docs/menubar.md).
local function bar_blur()
  if hl.layer_rule then
    pcall(hl.layer_rule, { match = { namespace = "^omarchy-bar$" }, blur = true, ignore_alpha = 0.3 })
  end
end

-- Borders, corners, shadow and blur. Runs while the theme loads, which is before the toggles.
local function look(t, settings)
  local focus, rest = t.border.focus, t.border.rest
  local shadow, blur = shadow_values(t, settings), blur_values(t, settings)
  shadow.enabled = settings.shadow > 0
  blur.enabled = settings.blur > 0
  state.shadow_off, state.blur_off = settings.shadow == 0, settings.blur == 0
  hl.config({
    general = {
      gaps_in = 6, gaps_out = 12, border_size = 1,
      col = { active_border = focus, inactive_border = rest },
    },
    group = { col = { border_active = focus, border_inactive = rest } },
    decoration = { rounding = settings.corners, rounding_power = 2.6, shadow = shadow, blur = blur },
  })
  bar_blur()
end

-- Omarchy's Glassy toggles (bar, dock, window) load after the theme and replace the blur values
-- with their own. Put Glassy's back once the toggles are done. `enabled` is left alone unless the
-- setting is 0, so the no-animations toggle and software rendering still switch blur off.
local function reapply_blur(t, settings)
  local blur = blur_values(t, settings)
  if settings.blur == 0 then
    blur.enabled = false
    state.blur_off = true
  elseif state.blur_off then
    blur.enabled = animations_on()
    state.blur_off = false
  end
  hl.config({ decoration = { blur = blur } })
end

-- The same for shadow, while the settings change live.
local function reapply_shadow(t, settings)
  local shadow = shadow_values(t, settings)
  if settings.shadow == 0 then
    shadow.enabled = false
    state.shadow_off = true
  elseif state.shadow_off then
    shadow.enabled = animations_on()
    state.shadow_off = false
  end
  hl.config({ decoration = { shadow = shadow } })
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

local function bar_options(t, settings)
  local bar = t.bar
  local options = known({
    bar_height = BAR_HEIGHT,
    bar_blur = settings.blur > 0,
    bar_color = glass_color(bar.color, settings.glass),
    bar_color_inactive = glass_color(bar.inactive, settings.glass),
    bar_text_font = "sans-serif",
    bar_text_size = 12,
    bar_text_weight = "600",
    bar_text_align = "center",
    bar_title_enabled = true,
    bar_app_icon = false,
    bar_buttons_alignment = settings.buttons,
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

local function lay_glassy_on_top(t, settings, add_button)
  hl.config({ plugin = { hyprbars = bar_options(t, settings) } })
  for _, b in ipairs(bar_buttons(t.bar.glyph)) do
    add_button({ bg_color = b.color, fg_color = b.glyph, size = 13, icon = b.icon, shape = b.shape, action = b.action })
  end
end

-- Runs Omarchy's apply with its buttons set aside, then lays Glassy on top.
local function glassy_apply(t, settings, apply, ...)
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
  local glassy_done = pcall(lay_glassy_on_top, t, settings, add_button)
  if not glassy_done then
    for _, button in ipairs(set_aside) do pcall(add_button, button) end
  end
end

local function wrap_titlebars(t)
  local found, modes = pcall(require, "default.hypr.workspace-modes")
  if not found or type(modes) ~= "table" or type(modes.apply) ~= "function" then return end
  local apply = modes.apply
  modes.apply = function(...)
    local settings = read_settings()
    glassy_apply(t, settings, apply, ...)
    reapply_blur(t, settings)
  end
end

function M.apply(t)
  state.theme = t
  look(t, read_settings())
  wrap_titlebars(t)
end

-- Reads the settings again and applies them to the running session (called through `hyprctl eval`
-- by plugin/glassy-settings). No config reload, so it can follow a slider. Any failure is swallowed:
-- the look stays as it was.
function M.refresh()
  local t = state.theme
  if not t then return end
  local settings = read_settings()
  pcall(function()
    hl.config({ decoration = { rounding = settings.corners } })
    reapply_shadow(t, settings)
    reapply_blur(t, settings)
    if hl.plugin and hl.plugin.hyprbars then
      hl.config({ plugin = { hyprbars = bar_options(t, settings) } })
    end
  end)
end

return M
