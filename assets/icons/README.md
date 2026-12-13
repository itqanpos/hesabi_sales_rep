# App icon assets

Source of the launcher and web icons. Everything here is generated from
`assets/images/logo.png` (the 1024x1024 full-bleed master).

| File | Used by |
| --- | --- |
| `ic_launcher_background.png` | Android adaptive icon background layer: the master, blurred, so the ring outside the safe zone keeps the artwork's own colours |
| `ic_launcher_foreground.png` | Android adaptive icon foreground layer: the artwork at 64% of the canvas, inside the adaptive safe zone, feathered into the background |
| `app_icon.ico` | Windows desktop build, for when this app gets a `windows/` runner (`windows/runner/resources/app_icon.ico`) |

Android mipmaps and the web `favicon.png` / `icons/Icon-*.png` are generated
from the same master by `dart run flutter_launcher_icons`
(see `flutter_launcher_icons.yaml`).

The two adaptive layers are not the master alone: the artwork sits off-centre
(the arrow runs to the bottom-left, the pin to the top-right), so a full-bleed
icon loses the pin's white centre once a launcher applies its mask. The
foreground layer carries the artwork at 64% and the background layer is the
master blurred, which keeps the whole mark inside every mask (circle, squircle).

`Icon-maskable-192.png` / `Icon-maskable-512.png` are the same idea for the web
manifest: a full-bleed square with the artwork inside the maskable safe zone.
The generator cannot produce those itself, so `build_web.yml` restores the
committed pair after it runs.
