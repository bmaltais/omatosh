-- Unit test of lua/glassy.lua against a mock of Hyprland's `hl` and of Omarchy's workspace-modes.
-- Run: lua tests/glassy_test.lua (scripts/check does). Prints a line per failure; exits 1 on any.
package.path = "./lua/?.lua;" .. package.path

local failures = 0
local function expect(what, condition)
  if not condition then failures = failures + 1; print("FAIL: " .. what) end
end

local tokens = {
  border = { focus = "f", rest = "r" },
  shadow = { color = "c", inactive = "i" },
  blur = { brightness = 0.8 },
  bar = { color = "b", inactive = "bi", text = "t", glyph = "g", button_inactive = "x" },
}

-- Builds a fresh world: a mock hl, an Omarchy apply that adds `omarchy_buttons` buttons, and Glassy loaded over it.
local function world(opts)
  opts = opts or {}
  local w = { configs = {}, added = {}, omarchy_buttons = {} }
  local plugin
  if not opts.no_plugin then
    plugin = { hyprbars = { add_button = function(b)
      if opts.glassy_button_fails and b.shape then error("bad button") end
      w.added[#w.added + 1] = b
    end } }
  end
  w.original_add = plugin and plugin.hyprbars.add_button
  _G.hl = {
    plugin = plugin,
    config = function(t) w.configs[#w.configs + 1] = t end,
    get_config = function(name)
      local known = opts.known or { ["plugin.hyprbars.bar_height"] = true, ["plugin.hyprbars.bar_blur"] = true,
        ["plugin.hyprbars.bar_color"] = true, ["plugin.hyprbars.bar_buttons_alignment"] = true }
      return known[name]
    end,
  }
  w.apply_calls = 0
  local modes = { apply = function()
    w.apply_calls = w.apply_calls + 1
    if hl.plugin then
      hl.plugin.hyprbars.add_button({ icon = "omarchy-1" })
      hl.plugin.hyprbars.add_button({ icon = "omarchy-2" })
    end
    if opts.omarchy_raises then error("omarchy broke", 0) end
  end }
  if opts.no_apply then modes.apply = nil end
  package.preload["default.hypr.workspace-modes"] = opts.no_modes and function() error("no such module") end or function() return modes end
  package.loaded["default.hypr.workspace-modes"] = nil
  package.loaded["glassy"] = nil
  w.glassy = require("glassy")
  w.modes = modes
  return w
end

local function icons(w) local out = {} for _, b in ipairs(w.added) do out[#out + 1] = b.icon end return table.concat(out, ",") end

-- normal: Omarchy's buttons are set aside and Glassy's three go on, in order
local w = world()
w.glassy.apply(tokens)
w.modes.apply()
expect("normal: Glassy's buttons only", icons(w) == "×,−,+")
expect("normal: add_button restored", hl.plugin.hyprbars.add_button == w.original_add)
expect("normal: shapes for the plugin", w.added[1].shape == "close" and w.added[2].shape == "minimize" and w.added[3].shape == "maximize")

local function config_with(w, key)
  for i = #w.configs, 1, -1 do if w.configs[i][key] then return w.configs[i] end end
end

-- only options this plugin build knows
local last = config_with(w, "plugin")
expect("options: known ones set", last.plugin.hyprbars.bar_height == 32 and last.plugin.hyprbars.bar_buttons_alignment == "left")
expect("options: unknown ones left out", last.plugin.hyprbars.icon_on_hover == nil and last.plugin.hyprbars.inactive_button_color == nil)

-- blur: values reapplied after apply, `enabled` never
local reapplied = w.configs[#w.configs]
expect("blur: values reapplied", reapplied and reapplied.decoration.blur.size == 10 and reapplied.decoration.blur.brightness == 0.8)
expect("blur: enabled left alone after apply", reapplied and reapplied.decoration.blur.enabled == nil)
expect("blur: enabled set when the theme loads", w.configs[1].decoration.blur.enabled == true)

-- Omarchy's apply raises: the error comes out unchanged and add_button is back
w = world({ omarchy_raises = true })
w.glassy.apply(tokens)
local ok, err = pcall(w.modes.apply)
expect("raise: error rethrown", not ok and err == "omarchy broke")
expect("raise: add_button restored", hl.plugin.hyprbars.add_button == w.original_add)
expect("raise: no Glassy buttons added", #w.added == 0)

-- Glassy's own buttons fail: Omarchy's come back, nothing raises
w = world({ glassy_button_fails = true })
w.glassy.apply(tokens)
ok = pcall(w.modes.apply)
expect("glassy fails: no error", ok)
expect("glassy fails: Omarchy's buttons replayed", icons(w) == "omarchy-1,omarchy-2")

-- plugin not loaded: stock path, nothing else
w = world({ no_plugin = true })
w.glassy.apply(tokens)
ok = pcall(w.modes.apply)
expect("no plugin: no error", ok and w.apply_calls == 1)

-- Omarchy changed: apply renamed or the module gone: no wrap, no error
w = world({ no_apply = true })
expect("renamed apply: no error", pcall(w.glassy.apply, tokens))
w = world({ no_modes = true })
expect("missing module: no error", pcall(w.glassy.apply, tokens))

print(failures == 0 and "glassy_test: ok" or ("glassy_test: " .. failures .. " failed"))
os.exit(failures == 0 and 0 or 1)
