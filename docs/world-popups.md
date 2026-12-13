# In-world popups

Only in-world popups anchored to game objects use the shared anchored tooltip (Style C). Do not add a new full-width flush panel for a world-floating menu.

## Look and layout

- Light bubble with inset padding and a clear margin around the text and controls.
- A tail aims at the target (such as a building or trader).
- Title, level, current rate, cost, and gain stay in that order when those values apply.
- Resource amounts are icon-first, using the HUD pixel-art icons plus digits. See the house rule in AGENTS.md and #1008.
- A can't-afford or disabled action stays visible and dimmed, with its cost or shortage still shown.
- Primary and secondary actions are compact buttons inside the bubble, not edge-to-edge bars.

Game and system menus keep their pre-rollout styling and must never use the white Style C card. This includes Pause, Settings submenus, quit confirmation, the main menu, Worlds, Admin panels, and Tuning. The parchment map, scoreboard, HUD chrome, radials, and passive world nameplates are out of scope.

## Map targeting

When a tap, click or long-press picks a map target or position, show hints, costs and refusals in a screen-edge strip. This applies to soldier Move to, Attack and Guard, building placement and rotation, wall placement and Position, and demolish. Keep the map target clear and keep Cancel, Rotate, Place and Position reachable. Costs and shortages use resource icons and digits.

## On-screen bounds

The bubble stays fully on screen. Near a viewport edge it flips its side or tail rather than overflowing. Every action button's global rect stays fully inside both the popup rect and the viewport at 1920×1080, 2400×1080, 960×540, and portrait 1080×1920.

## Bounds check

A reusable assertion checks those button and viewport rects. Every object-anchored popup must register its action buttons with that check.

## Surfaces

Mine and sawmill upgrades (including shortage), tower upgrade, trader offer, result and shortage, and barracks Train.
