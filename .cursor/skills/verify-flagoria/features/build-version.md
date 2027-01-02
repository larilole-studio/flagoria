# Build and server versions

Drive: drives/join_port.gd
Source: Scripts/shell/build_version.gd

The main menu and Pause show `Build: <tag> (<commit>)`. Android releases
use the exported release tag and short commit. Editor checkouts show
`dev` with the checkout commit. Pause adds `Server: <tag> (<commit>)` after
a dedicated server sends its build information along with the map. A server
configured with `FLAGORIA_BUILD_VERSION` reports that tag.

## Proof

- `test_main_menu_landscape_layout` mounts the main menu with release metadata
  and checks the exact build label and its bounds.
- `test_ingame_menu_leave` checks the exact Pause labels after a dedicated
  join with matching release tags and distinct commits. After leaving, it
  checks the offline release and editor dev rows and verifies that the server
  row stays hidden. The test logs the added fixture and assertion time.
- `bin/launch.sh drives/join_port.gd --display` captures `main-menu-version`
  and `pause-menu-versions`. The latter checks both labels after joining a
  dedicated server on the same checkout.

Time cost: one local dedicated join and disconnect in the headless test, plus
two screenshots in the existing join drive, under 2 s for the screenshots.
