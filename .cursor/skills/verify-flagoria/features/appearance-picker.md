# Player appearance picker

Drive: drives/appearance_picker.gd
Source: Scripts/shell/appearance_picker.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/shell/menu_worlds.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/net/join_appearance.gd
Source: Scripts/net/join_dial.gd
Source: Scripts/net/player_sessions.gd

Open Appearance in Self-Host before hosting or in Multiplayer before joining. Pick a curated color and a preset emblem, or draw an emblem on the 7×7 grid. The preview updates as you make changes.

The host accepts the choice once per owner for that world. A loaded or returning owner keeps their saved choice. If the requested color is already used, the host takes the first free palette color. When every palette color is in use, the host keeps the requested color and assigns an unused emblem for that color if needed. Choices from dormant owners still count. Invalid choices fall back to the default before resolving collisions.

- Run `bin/launch.sh drives/appearance_picker.gd --display`. Check the Multiplayer preview in `join-appearance` and the editable grid and custom preview in `host-custom-emblem`. The drive checks that hosting uses the displayed choice. Time cost: about 10 seconds.
- The [late-join save and restart scenario](./late-join-state.md) checks two-peer acceptance, a color collision, an unsupported choice and saved-choice precedence on reconnect. Time cost: no new processes.
