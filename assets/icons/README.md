# App icon assets

Source of the launcher and web icons. Everything here is generated from one
master: the Hesabi mark (invoice sheet + bars inside the ring) with the new
green/teal gradient, on a transparent background.

| File | Used by |
| --- | --- |
| `../images/logo.png` | Master icon: the mark on a white plate at 78% of a 1024 canvas. Also the login screen logo (clipped to a circle). Source of the Android mipmaps and the web icons |
| `ic_launcher_background.png` | Android adaptive icon background layer: plain white plate |
| `ic_launcher_foreground.png` | Android adaptive icon foreground layer: the transparent mark at 62% of the canvas, inside the adaptive safe zone |
| `app_icon.ico` | Windows desktop build, for when this app gets a `windows/` runner (`windows/runner/resources/app_icon.ico`) |

Android mipmaps and the web `favicon.png` / `icons/Icon-*.png` are generated
from the same master by `dart run flutter_launcher_icons`
(see `flutter_launcher_icons.yaml`).

`Icon-maskable-192.png` / `Icon-maskable-512.png` are not produced by the
generator: they are hand-padded copies of the mark at 78% of the canvas, which
keeps the whole mark inside the maskable safe zone.

The white plate is deliberate: the artwork's paper is white, so the mark keeps
its own definition instead of floating on a transparent square. The login
screen clips the master to a circle, so the plate becomes the circle's fill.
