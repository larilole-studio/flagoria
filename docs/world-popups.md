# In-world popups

Official look for menus that float over the game world: an anchored tooltip (style C). One shared component and theme covers every in-world popup. Do not add a new full-width flush panel for a world-floating menu.

## Look and layout

- Light bubble with inset padding and a clear margin around the text and controls.
- A tail aims at the target (building, placement cell, unit, or other world anchor).
- Title, level, current rate, cost, and gain stay in that order when those values apply.
- Resource amounts are icon-first, using the HUD pixel-art icons plus digits. See the house rule in AGENTS.md and #1008.
- A can't-afford or disabled action stays visible and dimmed, with its cost or shortage still shown.
- Primary and secondary actions are compact buttons inside the bubble, not edge-to-edge bars.

Pause, main, Worlds, Tuning, parchment map, scoreboard, HUD chrome, radials, and passive world nameplates are out of scope.

## On-screen bounds

The bubble stays fully on screen. Near a viewport edge it flips its side or tail rather than overflowing. Every action button's global rect stays fully inside both the popup rect and the viewport at 1920×1080, 2400×1080, 960×540, and portrait 1080×1920.

## Bounds check

A reusable assertion checks those button and viewport rects. Every in-world popup on the list in #1013, and every new in-world popup, must be covered by that check. The first implementation pull request under #1013 adds the shared component and the check; later pull requests convert the remaining surfaces and register them with the check.

## Surfaces

Mine and sawmill upgrades (including shortage), tower upgrade, trader offer, result and shortage, placement price and refusal, wall placement, rotate preview, demolish mode and refund, barracks training, soldier targeting, and quit confirmation.
