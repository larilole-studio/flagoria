extends RefCounted


static func params(seed_value := 11) -> MapGenParams:
	## Geometry fixtures use fixed footprints and distances on continuous land.
	var fixture := MapGenParams.make_defaults()
	fixture.altitude_seed = seed_value
	fixture.moisture_seed = seed_value
	fixture.temperature_seed = seed_value
	fixture.items_seed = seed_value
	fixture.biome_seed = seed_value
	fixture.biome_frequency = 0.0
	fixture.water_max_alt = -1.0
	fixture.island_radius = 0
	fixture.archipelago_spacing = 0
	return fixture
