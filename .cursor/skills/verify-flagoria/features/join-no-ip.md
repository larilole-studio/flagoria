# Join requires a host address

Drive: drives/join_no_ip.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/shell/MainMenu.gd
Source: Scripts/net/join_address.gd

Assertion owner for blank-address UI and offline state is `drives/join_no_ip.gd`. The existing `test_join_port_button` checks that blank and whitespace-only retries emit no join request and that an explicit `localhost` retry requests port `9786`. A blank or whitespace-only Join leaves [saved servers](./saved-servers.md) untouched.

## How to get to it (user POV)

- Launch, select Multiplayer, and press Join with the address field blank. Join Server stays visible, the HUD stays hidden, and the status under the address field reads `Enter the host's IP address`.
- To join a host running on the same machine, enter `localhost` before pressing Join.

## Driving it with verify-flagoria helpers

No server is needed.

- **Drive (live).** Run `bin/launch.sh drives/join_no_ip.gd --display`. The drive opens Join Server, captures `before-join`, clicks Join with a blank field, waits 1.5 s, and captures `join-no-ip`.
- **Proof.** The second screenshot shows Join Server and the status under the blank field. The drive checks the exact prompt, hidden HUD, offline peer, and unset join host and port, then prints `VERIFY_DONE ok`.

## Paste an address

- On Android, tap the host address for the system text keyboard. Hold the field to open Godot's edit menu, which includes Paste.
- With a host or host and port on the clipboard, press Paste to replace the field. Blank clipboard text leaves the field alone.
- The display drive checks the Paste button and a sustained touch on the field. It captures `pasted-address` with `localhost:9799` filled in and `address-edit-menu` with the native edit menu open. The clipboard steps add about one second.
