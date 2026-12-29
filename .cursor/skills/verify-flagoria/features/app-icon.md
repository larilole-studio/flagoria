# App icon

Drive: not player-facing

The Sky Archipelago pixel-art scene is the project, window and Android launcher icon.

## Sub-features

- `icon-generate` `python3 tools/icon/make_icon.py` renders `art/icon/*.png` from `art/icon/sky_archipelago.png` (see `art/icon/README.md`).
- `icon-wired` `project.godot` `config/icon` and the Android `launcher_icons/*` in `export_presets.cfg`.

## How to get to it (user POV)

- Window title bar icon; Android launcher after installing the debug APK (`docs/android-apk.md`).

## Driving it with verify-flagoria helpers

- **Proof.** The generator check compares all four PNGs pixel for pixel. The smoke step prints `PASS app icon and 3 launcher icons` (the project icon and each Android launcher key with its square size). Time cost: under a second inside `tools/verify.sh`.

## Gotchas

- Verify compares generated pixels with the committed icons.
