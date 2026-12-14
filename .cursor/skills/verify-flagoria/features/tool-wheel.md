# Tool wheel

Drive: drives/tool_wheel.gd
Source: Scripts/ui/tool_wheel.gd

The button inward of Attack and below Run arms Sword, Bomb, Chop or Command. A press under 200 ms with less than 6 px of movement swaps to the previous tool. Hold or drag to open the centered B2 ring. Drag up for Sword, down for Bomb, right for Chop or left for Command. Release to equip. Releasing in the dead zone, pressing Escape or losing window focus dismisses the ring. The backdrop blocks game controls while the ring is open.

Wall and Plank stay in the construction picker. Sword and Bomb use combat mode, Chop uses interact mode, and Command uses the existing troop command gesture.

Hold Q and aim from the center with the mouse, scroll or use up/down, then release. Keys 1–4 select Sword, Bomb, Chop and Command directly. Customize HUD can move or resize the opener.

Selecting a tool is local. Sword swings, Bomb throws, Chop actions and Command
orders use their host request paths when performed by a client. The
[paired Interact drive](./interact-mode.md#paired-drive) uses the touch wheel to
equip these tools.

## Proof

Run `bin/launch.sh drives/tool_wheel.gd --display` at seed 11. The drive checks touch hold, neutral release, directional selection, HUD and movement capture, and previous-tool swap. It captures `tool-closed`, `tool-open`, and `tool-selected`. The tool wheel tests cover mouse and keyboard, custom HUD layout, and the dedicated host. Expect about 15 seconds for the drive.

- `test_tool_wheel_keys` covers direct keyboard selection, Q navigation and the mouse gesture.
- `test_tool_wheel_custom_layout` covers the opener beside a customized Run button.
- `test_tool_wheel_headless_host` covers the dedicated host omitting the wheel.
