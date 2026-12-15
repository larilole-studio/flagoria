extends RefCounted
## Parent-side readiness check for a child that publishes live JSON snapshots.

const ProbeHelpers = preload("res://tests/helpers/test_helpers.gd")
const WaitBudget = preload("res://tests/helpers/wait_budget.gd")


static func wait_ready(
	probe: Dictionary, scenario: String, timeout_ms: int, frame: Signal
) -> Dictionary:
	var pid: int = probe["pid"]
	if pid <= 0:
		printerr("FAIL %s: could not launch host probe" % scenario)
		return {}
	var budget := WaitBudget.new(timeout_ms)
	var snapshot := {}
	while OS.is_process_running(pid):
		snapshot = ProbeHelpers.read_probe_result(probe["out"])
		if snapshot.get("ready", false):
			return snapshot
		if not budget.has_time():
			printerr("FAIL %s: timed out waiting for host readiness: %s" % [scenario, snapshot])
			return {}
		await frame
	printerr(
		(
			"FAIL %s: host probe exited before readiness (exit status %d)"
			% [scenario, OS.get_process_exit_code(pid)]
		)
	)
	return {}
