# Join an address with an optional port

Drive: drives/join_port.gd
Source: Scripts/net/join_address.gd
Source: Scripts/net/join_dial.gd
Source: Scripts/shell/menu_join_flow.gd
Source: Scripts/ui/number_pad.gd

Join Server accepts a hostname or an IPv4 address, with an optional `:port`. The default port is UDP `9786`. Enter `localhost` to join a host on the same machine. A [blank field](./join-no-ip.md) shows `Enter the host's IP address` before any connection attempt. `127.0.0.1:9799` and `localhost:9799` dial port 9799, and the typed text stays in the address field and in `Could not join …`. `:9799`, `host:`, `host:abc`, port `0` and port `65536` are rejected on the menu before any connection attempt. Port `1` is valid: with nothing listening, the failure screen shows `Could not join 127.0.0.1:1`. Bare IPv6 addresses such as `::1` are rejected. WebSocket URLs beginning with `ws://` or `wss://` use the WebSocket peer.
