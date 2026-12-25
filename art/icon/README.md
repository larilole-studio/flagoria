# App icon

The Flagoria crest shows a red flag on a gold pole inside a double gold frame
on dark teal.

- `crest_128.txt` stores the source pixels. The palette lives in
  `tools/icon/make_icon.py`, and `.` marks the dark-teal backdrop.
- `icon.png` is the 256 px project and window icon.
- `launcher_main_192.png` is the legacy Android icon.
- `launcher_fg_432.png` and `launcher_bg_432.png` are the Android adaptive
  layers. The generator fits the entire crest inside the 66dp safe circle.

Regenerate with `python3 tools/icon/make_icon.py`. Use `--check` to compare
the generated pixels with the committed PNGs. Use `--preview DIR` to render
the full-size icon, adaptive masks, safe-zone overlay, and home-screen mock.
