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
local real_tokens = {
  border = { focus = "f", rest = "r" },
  shadow = { color = "c", inactive = "i" },
  blur = { brightness = 0.8 },
  bar = { color = "rgba(1819219e)", inactive = "rgba(18192180)", text = "t", glyph = "g", button_inactive = "x" },
}

-- The settings file lives under XDG_CONFIG_HOME, which scripts/check points at a scratch folder.
local config_home = os.getenv("XDG_CONFIG_HOME")
local function write_settings(text)
  os.execute("mkdir -p '" .. config_home .. "/omatosh'")
  local f = assert(io.open(config_home .. "/omatosh/glassy.conf", "w"))
  f:write(text or "")
  f:close()
end
local function remove_settings() os.remove(config_home .. "/omatosh/glassy.conf") end
local function latest(w, path)
  for i = #w.configs, 1, -1 do
    local v = w.configs[i]
    for _, key in ipairs(path) do
      if type(v) == "table" then v = v[key] else v = nil end
    end
    if v ~= nil then return v end
  end
end

-- Builds a fresh world: a mock hl, an Omarchy apply that adds `omarchy_buttons` buttons, and Glassy loaded over it.
local function world(opts)
  opts = opts or {}
  local w = { configs = {}, added = {}, omarchy_buttons = {}, layer_rules = {} }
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
    layer_rule = (not opts.no_layer_rule) and function(rule)
      if opts.layer_rule_fails then error("bad rule") end
      w.layer_rules[#w.layer_rules + 1] = rule
    end or nil,
    get_config = function(name)
      if name == "animations.enabled" then return opts.animations end
      local known = opts.known or { ["plugin.hyprbars.bar_height"] = true, ["plugin.hyprbars.bar_blur"] = true,
        ["plugin.hyprbars.bar_color"] = true, ["plugin.hyprbars.bar_color_inactive"] = true,
        ["plugin.hyprbars.bar_buttons_alignment"] = true }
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

-- the shell's bar is blurred behind (the rule of Omarchy's bar-glassy toggle), once, when the theme loads
expect("bar: blur rule for the shell's bar", #w.layer_rules == 1 and w.layer_rules[1].match.namespace == "^omarchy-bar$"
  and w.layer_rules[1].blur == true and w.layer_rules[1].ignore_alpha == 0.3)
w = world({ no_layer_rule = true })
expect("bar: a Hyprland without layer rules loads", pcall(w.glassy.apply, tokens))
w = world({ layer_rule_fails = true })
expect("bar: a refused rule is not a config error", pcall(w.glassy.apply, tokens))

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

-- ---- settings
remove_settings()
w = world()
w.glassy.apply(real_tokens)
expect("settings: none is the designed look", latest(w, { "decoration", "rounding" }) == 18 and latest(w, { "decoration", "shadow", "range" }) == 60
  and latest(w, { "decoration", "blur", "size" }) == 10 and latest(w, { "decoration", "shadow", "offset" })[2] == 18)
w.modes.apply()
expect("settings: none is the designed bar", latest(w, { "plugin", "hyprbars", "bar_color" }) == "rgba(1819219e)"
  and latest(w, { "plugin", "hyprbars", "bar_color_inactive" }) == "rgba(18192180)" and latest(w, { "plugin", "hyprbars", "bar_buttons_alignment" }) == "left")

write_settings("corners = 5\nshadow = 100\nglass = 0\nblur = 100\nbuttons = right\n")
w = world()
w.glassy.apply(real_tokens)
w.modes.apply()
expect("settings: corners", latest(w, { "decoration", "rounding" }) == 5)
expect("settings: shadow 100 keeps Hyprland's range limit of 100", latest(w, { "decoration", "shadow", "range" }) == 100)
expect("settings: blur 100 doubles the size", latest(w, { "decoration", "blur", "size" }) == 20)
expect("settings: glass 0 is solid", latest(w, { "plugin", "hyprbars", "bar_color" }) == "rgba(181921ff)" and latest(w, { "plugin", "hyprbars", "bar_color_inactive" }) == "rgba(181921ff)")
expect("settings: buttons right", latest(w, { "plugin", "hyprbars", "bar_buttons_alignment" }) == "right")

-- above 50 the slider goes on from the designed look to the floor, with no dead part
local bar_at = {}
for _, glass in ipairs({ 50, 75, 100 }) do
  write_settings("glass = " .. glass .. "\n")
  w = world()
  w.glassy.apply(real_tokens)
  w.modes.apply()
  bar_at[glass] = latest(w, { "plugin", "hyprbars", "bar_color" })
end
expect("settings: glass 75 is between the designed look and the floor", bar_at[50] > bar_at[75] and bar_at[75] > bar_at[100])
-- 0.54 is the floor; the inactive bar was designed below it (0.5) and stays as designed
expect("settings: glass 100 stops at the readable floor", latest(w, { "plugin", "hyprbars", "bar_color" }) == "rgba(1819218a)")
expect("settings: glass never makes a bar more see-through than designed below the floor", latest(w, { "plugin", "hyprbars", "bar_color_inactive" }) == "rgba(18192180)")

-- a broken file is the defaults, key by key, and never an error
for _, text in ipairs({ "corners = banana\nshadow = 500\nglass 50\nblur = -3\nbuttons = up\n=\n", "corners = 12 # px\n", "\0\0\0", "corners = 99\n", "corners = 1.5\n", "corners = 1000000\n" }) do
  write_settings(text)
  w = world()
  local ok = pcall(w.glassy.apply, real_tokens)
  expect("broken file is no error: " .. text:sub(1, 12), ok and latest(w, { "decoration", "rounding" }) == 18 and latest(w, { "decoration", "shadow", "range" }) == 60)
end
write_settings("corners = 5\nshadow = abc\n")
w = world()
w.glassy.apply(real_tokens)
expect("a good key counts beside a bad one", latest(w, { "decoration", "rounding" }) == 5 and latest(w, { "decoration", "shadow", "range" }) == 60)
os.execute("chmod 000 '" .. config_home .. "/omatosh/glassy.conf'")
w = world()
expect("an unreadable file is the defaults", pcall(w.glassy.apply, real_tokens) and latest(w, { "decoration", "rounding" }) == 18)
os.execute("chmod 644 '" .. config_home .. "/omatosh/glassy.conf'")

-- refresh: live, blur and shadow go off for 0 and come back only if animations are on
remove_settings()
w = world({ animations = true })
w.glassy.apply(real_tokens)
w.modes.apply()
write_settings("blur = 0\nshadow = 0\n")
w.glassy.refresh()
expect("refresh: blur 0 turns blur off", latest(w, { "decoration", "blur", "enabled" }) == false)
expect("refresh: shadow 0 turns shadow off", latest(w, { "decoration", "shadow", "enabled" }) == false)
write_settings("blur = 30\nshadow = 30\n")
w.glassy.refresh()
expect("refresh: blur back on when animations are on", latest(w, { "decoration", "blur", "enabled" }) == true and latest(w, { "decoration", "blur", "size" }) == 6)
expect("refresh: shadow back on when animations are on", latest(w, { "decoration", "shadow", "enabled" }) == true and latest(w, { "decoration", "shadow", "range" }) == 36)
w = world({ animations = false })
write_settings("blur = 0\nshadow = 0\n")
w.glassy.apply(real_tokens)
w.modes.apply()
write_settings("blur = 70\nshadow = 70\n")
w.glassy.refresh()
expect("refresh: never turns blur on under no-animations", latest(w, { "decoration", "blur", "enabled" }) == false)
expect("refresh: never turns shadow on under no-animations", latest(w, { "decoration", "shadow", "enabled" }) == false)
write_settings("blur = 70\n")
w = world()
w.glassy.apply(real_tokens)
w.modes.apply()
expect("blur above 0 never sets enabled after the toggles", latest(w, { "decoration", "blur", "enabled" }) == true and w.configs[#w.configs].decoration.blur.enabled == nil)
write_settings("blur = 0\n")
w = world()
w.glassy.apply(real_tokens)
w.modes.apply()
expect("blur 0 stays off after the toggles", w.configs[#w.configs].decoration.blur.enabled == false)
w.glassy.refresh()
expect("refresh before any theme is a no-op", pcall(function() package.loaded["glassy"] = nil; require("glassy").refresh() end))
remove_settings()

print(failures == 0 and "glassy_test: ok" or ("glassy_test: " .. failures .. " failed"))
os.exit(failures == 0 and 0 or 1)
