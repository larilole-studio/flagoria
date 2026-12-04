# Stone Survey defense overlays

Drive: drives/stone_survey_defense.gd
Source: Scripts/mechanics/defense/defense_survey_art.gd
Source: Scripts/mechanics/defense/tower_guns.gd
Source: Scripts/mechanics/building/build_preview.gd
Source: Scripts/mechanics/conquest/land_score.gd

Wooden towers and ballistas show firing reach with a one-pixel ring in alternating stone shades and eight survey ticks. The solid gold ring on a selected flag still shows land coverage. A defensive shot draws a silver-tipped pixel bolt. The host determines hits and the existing flight message lets each peer draw the same bolt with its original duration and fade.

- `test_defense_survey_pixels` checks the ring's single-pixel stroke, dither, tick and transparent edges, and verifies the visible tip and shaft in two bolt orientations.
- `test_tower_arrow_flight` checks the existing flight, fade and expiry.
- Run `bin/launch.sh drives/stone_survey_defense.gd --display` from the verification skill directory. The host, connected client and late joiner select an owned flag and capture the two rings. After the late joiner connects, the host tower fires a fresh bolt that all three peers capture.
- Run `bin/launch.sh drives/build_ballista.gd --display` to see the shared ring on the stone ballista's placement preview.
