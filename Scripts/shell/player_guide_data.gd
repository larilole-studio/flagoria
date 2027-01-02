extends RefCounted

const SiegeWindows := preload("res://Scripts/mechanics/conquest/siege_windows.gd")

const CATEGORIES := [&"Getting started", &"Building", &"Combat & castles", &"Resources"]


static func pages() -> Dictionary:
	var minutes := SiegeWindows.WINDOW_SECONDS / 60.0
	var duration := (
		"%d-minute" % int(minutes)
		if minutes == floorf(minutes)
		else "%s-second" % str(SiegeWindows.WINDOW_SECONDS)
	)
	return {
		&"sieges":
		{
			"title": "Sieges",
			"category": &"Combat & castles",
			"body":
			(
				(
					"An attack on a home castle automatically starts a %s siege window "
					+ "if its owner is online. Further attacks do not reset the timer.\n\n"
					+ "Disconnecting does not end an active siege. Attackers can still capture "
					+ "the castle until the window expires. Outside an active siege, an offline "
					+ "player’s home castle is protected from capture.\n\n"
					+ "While the owner is offline, buildings within %d tiles of the "
					+ "home castle share a raid limit of %d damage. Outside an active siege, "
					+ "each building keeps at least %d HP. The shared limit resets when the "
					+ "owner rejoins."
				)
				% [
					duration,
					SiegeWindows.PERIMETER_RADIUS,
					SiegeWindows.RAID_BUDGET,
					SiegeWindows.PERIMETER_MINIMUM_HP,
				]
			),
		},
	}
