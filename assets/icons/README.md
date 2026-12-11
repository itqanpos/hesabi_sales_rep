# App icon assets

Source of the launcher and web icons. Everything here is generated from
`assets/images/logo.png` (the 1024x1024 full-bleed master).

| File | Used by |
| --- | --- |
| `ic_launcher_background.png` | Android adaptive icon background layer (same image as the master) |
| `ic_launcher_foreground.png` | Android adaptive icon foreground layer (empty: the artwork is in the background layer) |
| `app_icon.ico` | Windows desktop build, for when this app gets a `windows/` runner (`windows/runner/resources/app_icon.ico`) |

Android mipmaps and the web `favicon.png` / `icons/Icon-*.png` are generated
from the same master by `dart run flutter_launcher_icons`
(see `flutter_launcher_icons.yaml`).
