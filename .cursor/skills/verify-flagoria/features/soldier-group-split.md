# Soldier group split

Drive: drives/soldier_group_split.gd
Source: Scripts/player/soldier_command.gd
Source: Scripts/mechanics/npcs/soldier.gd
Source: Scripts/mechanics/npcs/soldier_art.gd
Source: Scripts/mechanics/npcs/soldier_formations.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/ui/soldier_split_popover.gd
Source: Scripts/ui/world_tooltip.gd

Tap an owned formation on the map and choose **Split company**. The anchored popover starts at Half.
Choose Half, 5, All, or step the count by one. Tap a destination to send
that many soldiers. Tap the company again, tap another HUD control, or
press Escape to dismiss. Drags do not send an order.

The host validates the sender, formation, count, and destination. The
remainder keeps its original order, and both groups retain their members'
barracks assignments and pooled health.

Run `bin/launch.sh drives/soldier_group_split.gd --display`. The fixture
opens a 20-soldier company by touch, checks the popover and its five buttons
at desktop and mobile viewport sizes, and uses the presets and stepper.
The drive captures `split-popover` at six selected and `split-arrived`
with six at the new destination and 14 still guarding the original one.
