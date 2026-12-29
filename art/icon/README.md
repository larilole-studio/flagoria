# App icon

Sky Archipelago shows a stone keep and red pennant on a floating island.

- `sky_archipelago.png` is the production artwork.
- `icon.png` is the 256 px project and window icon.
- `launcher_main_192.png` supplies the legacy Android density variants.
- `launcher_fg_432.png` and `launcher_bg_432.png` are the Android adaptive
  layers. The scene is centered at 66dp, with extended sky in the motion margins.

Regenerate with `python3 tools/icon/make_icon.py`. Use `--check` to compare
the generated pixels with the committed PNGs. Use `--preview DIR` to render
the full-size icon, adaptive masks, safe-zone overlay, and home-screen mock.
