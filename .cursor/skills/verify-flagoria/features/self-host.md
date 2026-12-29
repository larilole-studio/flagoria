# Self-Host

Drive: drives/self_host.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/shell/menu_worlds.gd
Source: Scripts/shell/MainMenu.gd

From the root menu, open **Self-Host**. The saved worlds come from the same
list as Singleplayer. Select a save and choose **Host saved world**, or choose
**Host new world**. Set a host name and open Appearance before starting.
In Map Settings, **Host with these** creates a new world with the current
settings. Back returns to Self-Host, and keyboard and Android Back return
to the root. Back on the active Self-Host screen stops the session.

The drive saves a new world started from Map Settings and reopens it from
Self-Host. Compare both captures.

- `self-host-saved-worlds` shows the saved world, host name and appearance
  fields, and the hosting and setup actions.
- `self-host-address` shows the active Self-Host screen with the address
  and UDP port friends can enter in Join Server. The in-game menu keeps
  the address available after continuing into the world.
