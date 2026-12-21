// sway offers xdg_wm_base 5, aquamarine asks for 6: ask for 5. (A test shim, only ever LD_PRELOADed into the private Hyprland.)
#include <stdarg.h>
#include <string.h>
#include <wayland-client-core.h>
struct wl_proxy *wl_proxy_marshal_flags(struct wl_proxy *p, uint32_t op, const struct wl_interface *i, uint32_t ver, uint32_t flags, ...) {
  union wl_argument a[20]; va_list v; va_start(v, flags);
  for (int n = 0; n < 20; n++) a[n].o = va_arg(v, void *);
  va_end(v);
  if (op == 0 && i && !strcmp(wl_proxy_get_class(p), "wl_registry") && !strcmp(i->name, "xdg_wm_base") && ver > 5) { ver = 5; a[2].u = 5; }
  return wl_proxy_marshal_array_flags(p, op, i, ver, flags, a);
}
