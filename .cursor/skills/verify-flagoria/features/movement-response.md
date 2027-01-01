# Movement response

Drive: drives/movement_response.gd
Source: Scripts/player/player_input.gd
Source: Scripts/player/player.gd

Keyboard and stick input steer the hero toward the requested velocity. From
rest at 45 Hz, walking and running reach at least 88% of cap at tick five
and full cap at tick six. Turning straight back crosses zero by tick six
and reaches full speed in the new direction by tick twelve. Diagonal
movement stays within the active keyboard or stick cap.

## Verification

- **Drive (live).** Start a world at seed 49, walk down a clear lane and
  reverse. Snapshots: `moving-forward` and `moving-reversed`.
- **Fixed-tick probe.** Compare keyboard and stick walk and run on a clear
  lane in single-player and as a dedicated client. Read the local hero's
  velocity after each physics update.

Time cost: one live drive, about 15 seconds. The fixed-tick probe is run on demand.
