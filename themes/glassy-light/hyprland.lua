-- Glassy Light. The window logic is in glassy.lua beside this file; this passes the light colours.
require("omarchy.current.theme.glassy").apply({
  border = { focus = "rgba(ffffffbf)", rest = "rgba(ffffff8c)" },
  shadow = { color = "rgba(00000030)", inactive = "rgba(00000020)" },
  blur = { brightness = 1.05, vibrancy = 0.45, vibrancy_darkness = 0.0 },
  bar = {
    color = "rgba(f6f7fbb8)", inactive = "rgba(f6f7fb99)",
    text = "rgb(1c1d26)", glyph = "rgba(000000a0)", button_inactive = "rgba(00000026)",
  },
})
