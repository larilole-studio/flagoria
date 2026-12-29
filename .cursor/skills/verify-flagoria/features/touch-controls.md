# Touch controls

Drive: drives/combat_hud.gd
Source: Scripts/ui/number_pad.gd
Source: Scripts/player/player_input.gd
Source: Scripts/player/player_hud.gd

On touch screens the hero moves with an on-screen joystick and attacks with a round attack button that also aims (see [Combat and aiming](./combat-and-aiming.md)). Both use sage soft-shadow discs. Attack mirrors the joystick across the viewport and matches the joystick base diameter. Customize HUD can move and resize them. Number fields and the join address open an on-screen number pad or letter keyboard.

## Sub-features

- `touch-joystick` a finger held still keeps the hero moving at top speed every physics frame; letting go stops it (#201).
- `touch-look` the attack button shows idle, pressed and aim art; the joystick shows its active knob only while dragged; the aim cone pulses 0.40 -> 0.55 -> 0.40 alpha every 0.8 s with one-pixel lines at any zoom.
- `number-pad` `Scripts/ui/number_pad.gd` (`attach`, `attach_spin_box`): the first digit or `.` replaces the selected value, but the first `Del` removes one character and the first `-` negates it (#292); a field left as `-0` commits as 0 (#356); keycaps use the menu theme. Used by [Map Settings](./map-settings-panel.md).
- `letter-keyboard` `NumberPad.attach_text`: the join address field in Join Server on the [main menu](./main-menu.md); letters, digits, `.`, `:`, `-` and `/` for hostnames and [WebSocket URLs](./join-port.md). The third row is 11 keys (`a`–`l`, `Colon`, `Minus`) and still fits the 480×270 viewport (#356). A first `-` on a selected address replaces it with `-`.
