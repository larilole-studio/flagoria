# Long-press Move to

Drive: drives/soldier_move_to.gd
Source: Scripts/ui/soldier_move_mode.gd
Source: Scripts/player/soldier_command.gd
Source: Scripts/ui/soldier_order_radial.gd

In the soldier radial, double tap Move to to arm a map long-press for the player's living soldiers. A tooltip anchored to the hero describes the gesture and includes Cancel. Escape also disarms the mode. A short tap or a drag leaves the mode armed. A valid long-press sends the move and dismisses the tooltip while the existing target marker shows the chosen point.

Run `bin/launch.sh drives/soldier_move_to.gd --display`. The fixture checks Cancel fits inside both the tooltip and the viewport with `WorldTooltipBounds.check`. It also verifies short-tap filtering, cancellation, the long-press order, and arrival at the walkable target. It captures `move-to-armed` and `move-to-marker`. Expect about 15 seconds.
