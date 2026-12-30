# Territory slots for producers

Drive: drives/producer_cap.gd
Source: Scripts/mechanics/structures/producer_slots.gd
Source: Scripts/mechanics/structures/placement_production.gd
Source: Scripts/mechanics/building/construction_placer.gd
Source: Scripts/mechanics/building/structure_requests.gd
Source: Scripts/ui/production_upgrade_popup.gd

Each kingdom starts with one mine slot and one sawmill slot. Every held castle
foundation and tower-centered enclosed city earns one slot of each kind.
A castle away from the starting keeps earns one pair. Choosing Logistics on
any castle at level 6 or 11 earns one more pair. Slot counts follow holdings and respect the
20-per-kind upper bound. Existing buildings keep producing after a loss of
territory or when loaded over the slot count. The producer menu shows used
and available slots.

The highest-level producer of each kind runs at full speed. Map position
breaks ties. Each extra producer completes cycles more slowly. Convert its
base placement cost and the primary producer’s next upgrade price using the
Trader’s exchange rate. The extra cycle takes at least the ratio of those
costs, rounded up to a whole number of standard cycles. At level 1 that means
five cycles for an extra mine and three for an extra sawmill. Slot counts
and cycle rates are derived from the host’s holdings and levels.

- The displayed fixture shows the second sawmill refusal and the hard cap
  after loading legacy holdings.
- `test_producer_territory_slots` covers the starting slot, refused extra
  placement, ruin unlock and save round trip.
- `test_extra_producer_marginal_output` covers the cadence at opening and
  developed tiers. Expected added headless time is under one second.
