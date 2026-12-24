# Detach to defend

Drive: drives/soldier_group_split.gd
Source: Scripts/player/soldier_command.gd
Source: Scripts/mechanics/npcs/soldier.gd
Source: Scripts/mechanics/npcs/soldier_art.gd
Source: Scripts/mechanics/npcs/soldier_formations.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/ui/soldier_order_strip.gd
Source: Scripts/ui/soldier_move_mode.gd

Tap an owned formation and choose **Detach**. The count starts at half the
formation. Adjust it with the stepper, choose **Defend**, then tap a point.
The aim prompt shows the count and offers Cancel. A rejected target leaves
the prompt armed.

The host validates the sender, formation, expected count and target. The
remainder keeps its order, and both groups keep their member origins and
share of the pooled health. Once the detachment arrives on the client, the
Orders strip selects it and shows its count. **All troops** and **Follow**
can recall both groups and reform a company when they gather.

Run `bin/launch.sh drives/soldier_group_split.gd --display`. The client drive
detaches six from a 20-soldier company by touch, gives the six Hold here, and
checks that the other 14 remain at their guard post. It recalls both groups,
waits for the company to reform, and repeats the split with the mouse. The
drive checks the stepper and aim banner at 1920×1080, 2400×1080, 960×540 and
1080×1920. Review `detach-count-landscape`, `detach-count-portrait`,
`detach-aim-landscape`, `detach-aim-portrait`, and `detachment-selected`.
