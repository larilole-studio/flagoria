# Saved servers

Drive: drives/saved_servers.gd
Source: Scripts/shell/menu_saved_servers.gd
Source: Scripts/shell/saved_servers.gd

Select **Multiplayer** to open Join Server. Tap **Public** to fill `play.larilole.com` or **Friends** to fill `peters.larilole.com`. Friends shows the invite field immediately. A custom server can request an invite code when you try to join. You can also type or paste a custom address. Join Server restores the last custom address after a game restart.

Each successful connection saves its normalized address. For a bare domain, this is a `wss://` address after a secure WebSocket connection, or `host:9786` after UDP fallback. The most recent saved connection appears first. Rejoining the same address keeps one entry. Built-in addresses appear in the preset row.

Tap an address to fill the field, then press **Join**. To remove a selected address, press **Delete** and confirm with **Yes**. **No** cancels.

- **Peer test.** `test_join_port_dedicated` checks saving after a real connection, seeing the saved row after returning to Join Server, joining through that row, and keeping a single copy. `test_join_port_button` checks that rejected, failed and blank joins leave storage unchanged.
- **Drive.** Run `VERIFY_WINDOW_SIZE=2400x1080 ./.cursor/skills/verify-flagoria/bin/launch.sh drives/saved_servers.gd --display`. Review `01-multiplayer-empty.png` and `02-multiplayer-saved.png` for the empty and seeded history. Review `03-multiplayer-public.png` and `04-multiplayer-friends.png` for the selected addresses and invite field visibility at a mobile landscape aspect ratio. The drive also checks the blank prompt, saved-address selection, deletion confirmation and persistence, and restoration of the custom address after a scene reload. It prints `VERIFY_DONE ok`. The preset and custom address steps add about 3 seconds.
