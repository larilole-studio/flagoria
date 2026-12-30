## fixture
## launch: --seed 11
extends "res://.cursor/skills/verify-flagoria/drives/points_scoreboard.gd"


func run() -> void:
	if not await start_game():
		return
	root.size = Vector2i(960, 540)
	var campaign: RuinCampaign = current_scene.get_node("World/RuinCampaign")
	var clock: Node = root.get_node("DayNight")
	campaign.restore_state({"checkpoint": 2, "next": clock.match_seconds + 8.0, "scores": {"1": 2}})
	step("open Scores to inspect the last day of the campaign")
	if not await open_scores():
		done(false)
		return
	if campaign.report() != [2, 2]:
		done(false)
		return
	await snapshot("campaign-active")
	step("wait for the final dawn")
	var finished := await wait_until(func() -> bool: return campaign.report() == [3, 2], 12.0)
	if finished:
		await snapshot("campaign-complete")
	done(finished)
