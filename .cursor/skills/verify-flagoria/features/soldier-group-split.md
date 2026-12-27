# Detach to defend

Drive: drives/soldier_group_split.gd
Source: Scripts/player/soldier_command.gd
Source: Scripts/mechanics/npcs/soldier.gd
Source: Scripts/mechanics/npcs/soldier_art.gd
Source: Scripts/mechanics/npcs/soldier_formations.gd
Source: Scripts/mechanics/npcs/soldier_requests.gd
Source: Scripts/ui/soldier_order_strip.gd
Source: Scripts/ui/soldier_move_mode.gd

Open **Orders** and choose **Split** from **All troops** or from a selected
squad. All troops takes the detachment from the largest available squad.
If the army has only separate soldiers, Split sends one soldier. The count
starts at half the source squad. Use **Half**, **−** or **+** to adjust it.
Choose **Send** and tap the destination. The prompt shows the count and
offers **Cancel**. A rejected target leaves the prompt armed.

The host validates the sender, source squad, expected count and target.
The remainder keeps its order, and both groups keep their member origins
and their share of the pooled health. Once the detachment replicates, Orders
selects it and displays its count. Use the arrows to cycle through squads
and **All**, or tap near a squad on the map. **All** and **Follow** recall
the army.

Run `bin/launch.sh drives/soldier_group_split.gd --display`. The client uses
touch at 960×540 to send two detachments to separate guard posts from
All troops while preserving the original guard order. It cycles between
the squads, changes one squad's order, selects by a near tap, and recalls
all troops. The drive checks the Orders strip, stepper, and aim banner at
1920×1080, 2400×1080, 960×540 and 1080×1920.
Review `mobile-orders`, `split-count-landscape`, `split-count-portrait`,
`split-aim-landscape`, `first-post-marked`, `second-post-marked`, and
`all-three-squads`. Host rejection and two-peer ownership checks are in
`tests/mechanics/npcs/test_soldier_command.gd` and
`tests/net/test_soldier_sync.gd`.
