# Hold to chop

Drive: drives/hold_to_chop.gd
Source: Scripts/mechanics/interact/chop_stick.gd
Source: Scripts/mechanics/interact/interaction.gd
Source: Scripts/mechanics/trees/chop_action.gd
Source: Scripts/player/player_input.gd

Select chop on the tool wheel. Hold Space, the left mouse button on the playfield, or the on-screen Attack button for a quarter second. Walk with WASD, the arrow keys, or the movement joystick. The hero starts on the nearest tree within 80 world pixels that should stay in reach through the swings, then looks for another. Releasing stops an unfinished chop. An aimed drag or short tap of Attack still uses the [chop sweep](./chop-trees.md). Multiplayer cuts use the existing [host cut and yield confirmation](./cut-sync.md).

The fixture drive paints a grove and uses player input to fell two trees while walking with D and Space. It checks full hit sequences and wood yields. Then it releases Space after the next tree's first hit and checks that the tree stays up. It resumes the route with the joystick and a second finger on Attack, checks two more stumps, and uses the mouse and D for the last tree. The distant tree stays standing.

Review `grove`, `keyboard-swing`, `keyboard-stumps`, `released`, `touch-stumps`, and `mouse-stump`. The two stumps in `keyboard-stumps` should follow the hero's route. The next tree should be standing in `released`. The resource counter should rise with each cut.
