extends Node2D

enum Shot { BOMB, SPIT, BOLT }

const TRACK := Color("#829c88")
const PATH := Color("#d6ac74")

var bomb: BombTiming
var spit: SpitTiming
var bolt: BoltTiming
var shot := Shot.BOMB
var target_distance := 120.0
var destination := Vector2.ZERO
var travel_seconds := 0.0
var fuse_seconds := 0.0
var impact_seconds := 0.0
var hit := true
var _elapsed := 0.0
var _blast_radius := 0.0

@onready var stage := get_parent() as Control


func _ready() -> void:
	bomb = BombShot.TIMING.duplicate()
	spit = MobSpitProjectile.TIMING.duplicate()
	bolt = TowerGuns.TIMING.duplicate()
	stage.resized.connect(queue_redraw)


func configure(type: Shot, distance: float) -> float:
	shot = type
	target_distance = distance
	_blast_radius = Tuning.value(&"bomb.blast_radius")
	fuse_seconds = 0.0
	hit = true
	match shot:
		Shot.BOMB:
			destination = BombShot.landing(Vector2.ZERO, Vector2.RIGHT * distance, bomb.max_range)
			travel_seconds = BombShot.travel_seconds(destination.x, bomb)
			fuse_seconds = bomb.fuse_seconds
			impact_seconds = bomb.blast_seconds
		Shot.SPIT:
			destination = Vector2.RIGHT * minf(distance, spit.flight_range)
			travel_seconds = destination.x / spit.speed
			hit = distance <= spit.flight_range
			impact_seconds = spit.impact_seconds if hit else 0.0
		Shot.BOLT:
			var range_limit := bolt.speed * bolt.max_flight_seconds
			destination = Vector2.RIGHT * minf(distance, range_limit)
			travel_seconds = destination.x / bolt.speed
			hit = distance <= range_limit
			impact_seconds = bolt.impact_seconds if hit else 0.0
	return travel_seconds + fuse_seconds + impact_seconds


func scrub(seconds: float) -> void:
	_elapsed = seconds
	queue_redraw()


func _draw() -> void:
	if not is_node_ready():
		return
	var padding := _blast_radius if shot == Shot.BOMB else 18.0
	var width := target_distance + padding * 2.0
	var height := maxf(bomb.arc_height, padding) + 32.0
	var zoom := minf((stage.size.x - 12.0) / width, (stage.size.y - 12.0) / height)
	if zoom <= 0.0:
		return
	var origin := Vector2((stage.size.x - zoom * target_distance) * 0.5, stage.size.y * 0.69)
	draw_set_transform(origin, 0.0, Vector2.ONE * zoom)
	var target := Vector2.RIGHT * target_distance
	draw_line(Vector2(-12.0, 0.0), target + Vector2(12.0, 0.0), TRACK, 1.0 / zoom)
	draw_line(Vector2(0, -4), Vector2(0, 4), TRACK, 1.0 / zoom)
	draw_line(target - Vector2(0, 7), target + Vector2(0, 4), TRACK, 1.0 / zoom)
	if shot == Shot.BOMB:
		_draw_bomb(zoom)
	else:
		_draw_straight()


func _draw_bomb(zoom: float) -> void:
	for index in range(0, 20, 2):
		var start := BombShot.arc_point(Vector2.ZERO, destination, index / 20.0, bomb)
		var end := BombShot.arc_point(Vector2.ZERO, destination, (index + 1) / 20.0, bomb)
		draw_line(start, end, PATH, 1.0 / zoom, true)
	if _elapsed < travel_seconds:
		var position_on_arc := BombShot.arc_point(
			Vector2.ZERO, destination, _elapsed / travel_seconds, bomb
		)
		BombThrows.draw_pot(self, position_on_arc, false)
	elif _elapsed < travel_seconds + fuse_seconds:
		BombThrows.draw_warning(self, destination, _blast_radius)
		BombThrows.draw_pot(self, destination, true)
	else:
		var age := _elapsed - travel_seconds - fuse_seconds
		if age < impact_seconds:
			BombThrows.draw_burst(self, destination, _blast_radius, age / impact_seconds)


func _draw_straight() -> void:
	if _elapsed < travel_seconds:
		if shot == Shot.SPIT:
			var point := Vector2.RIGHT * spit.step_distance(_elapsed, destination.x)
			MobSpitProjectile.draw_shot(self, point, false)
		else:
			var point := bolt.step_position(Vector2.ZERO, destination, _elapsed)
			DefenseSurveyArt.draw_bolt(self, point, Vector2.RIGHT)
	elif hit and _elapsed < travel_seconds + impact_seconds:
		if shot == Shot.SPIT:
			MobSpitProjectile.draw_shot(self, destination, true)
		else:
			DefenseSurveyArt.draw_impact(
				self, destination, (_elapsed - travel_seconds) / impact_seconds
			)
