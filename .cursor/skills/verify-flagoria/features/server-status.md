# Join screen server status

Drive: drives/server_status.gd
Source: Scripts/net/server_status_query.gd
Source: Scripts/shell/menu_saved_servers.gd

The Join screen queries WebSocket servers when it opens and every 10 seconds while visible. A reply shows players online and the player limit. At the limit the row adds Full. A server that does not return status within two seconds shows Offline.

The fixture drive opens Multiplayer with two saved loopback addresses. One reports two occupied seats and the other accepts TCP connections without completing an upgrade. It selects a row while the checks run and captures `multiplayer-server-status` after both `2/2 Full` and `Offline` appear. Allow about 2 s for the timeout.
