-- Glassy (dark). The window logic is in glassy.lua beside this file; this passes the dark colours.
require("omarchy.current.theme.glassy").apply({
  border = { focus = "rgba(ffffff3d)", rest = "rgba(ffffff24)" },
  shadow = { color = "rgba(0000007a)", inactive = "rgba(00000052)" },
  blur = { brightness = 0.8, vibrancy = 0.45, vibrancy_darkness = 0.3 },
  bar = {
    color = "rgba(1819219e)", inactive = "rgba(18192180)",
    text = "rgb(eceef6)", glyph = "rgba(000000a0)", button_inactive = "rgba(ffffff33)",
  },
})
