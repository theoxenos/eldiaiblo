extends Node2D

const MAP_WIDTH := 21
const MAP_HEIGHT := 15
const TILE_WIDTH := 64.0
const TILE_HEIGHT := 32.0
const MOVE_SPEED := 5.0
const MELEE_RANGE := 2.15
const ENEMY_SPAWNS: Array[Vector2] = [
	Vector2(4.5, 4.5), Vector2(10.5, 3.5), Vector2(15.5, 4.5),
	Vector2(9.5, 11.5), Vector2(16.5, 10.5), Vector2(4.5, 10.5),
	Vector2(11.5, 7.5), Vector2(17.5, 7.5)
]

var walls: Dictionary = {}
var enemies: Array[Dictionary] = []
var player_position := Vector2(2.5, 7.5)
var player_health := 100.0
var max_health := 100.0
var potions := 3
var floor_number := 1
var kills := 0
var attack_cooldown := 0.0
var attack_flash := 0.0
var attack_direction := Vector2(1.0, 0.0)
var hurt_flash := 0.0
var animation_time := 0.0
var status_message := ""
var status_timer := 0.0
var game_over := false


func _ready() -> void:
	_build_map()
	_spawn_floor()
	set_process(true)


func _process(delta: float) -> void:
	animation_time += delta
	attack_cooldown = maxf(0.0, attack_cooldown - delta)
	attack_flash = maxf(0.0, attack_flash - delta)
	hurt_flash = maxf(0.0, hurt_flash - delta)
	status_timer = maxf(0.0, status_timer - delta)

	if game_over:
		if Input.is_action_just_pressed("restart"):
			_start_new_run()
		queue_redraw()
		return

	var screen_input := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var movement := Vector2(screen_input.x * 0.5 + screen_input.y, screen_input.y - screen_input.x * 0.5)
	player_position = _move_actor(player_position, movement * MOVE_SPEED * delta)

	if Input.is_action_just_pressed("attack"):
		_attack()
	if Input.is_action_just_pressed("drink_potion"):
		_drink_potion()

	_update_enemies(delta)
	if _living_enemy_count() == 0 and player_position.distance_to(Vector2(19.5, 7.5)) < 0.85:
		_enter_next_floor()
	queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_tree().quit()


func _build_map() -> void:
	walls.clear()
	for x in range(MAP_WIDTH):
		walls[Vector2i(x, 0)] = true
		walls[Vector2i(x, MAP_HEIGHT - 1)] = true
	for y in range(MAP_HEIGHT):
		if y != 7:
			walls[Vector2i(0, y)] = true
			walls[Vector2i(MAP_WIDTH - 1, y)] = true

	for y in range(2, 6):
		walls[Vector2i(7, y)] = true
	for y in range(9, 13):
		walls[Vector2i(7, y)] = true
	for y in range(2, 5):
		walls[Vector2i(13, y)] = true
	for y in range(10, 13):
		walls[Vector2i(13, y)] = true

	for pillar in [Vector2i(4, 3), Vector2i(4, 11), Vector2i(10, 6), Vector2i(10, 9), Vector2i(16, 3), Vector2i(16, 11)]:
		walls[pillar] = true


func _spawn_floor() -> void:
	enemies.clear()
	var enemy_count: int = mini(4 + floor_number, ENEMY_SPAWNS.size())
	for i in range(enemy_count):
		var spawn_index := (i + floor_number - 1) % ENEMY_SPAWNS.size()
		enemies.append({
			"position": ENEMY_SPAWNS[spawn_index],
			"health": 48.0 + floor_number * 10.0,
			"max_health": 48.0 + floor_number * 10.0,
			"attack_timer": 0.4 + float(i % 3) * 0.35,
			"type": i % 2,
			"alive": true
		})
	status_message = "CATACUMBAS DEL SOL — NIVEL %d" % floor_number
	status_timer = 3.0


func _start_new_run() -> void:
	floor_number = 1
	kills = 0
	player_health = max_health
	potions = 3
	player_position = Vector2(2.5, 7.5)
	game_over = false
	_spawn_floor()


func _move_actor(position: Vector2, motion: Vector2) -> Vector2:
	var moved := position
	var horizontal := moved + Vector2(motion.x, 0.0)
	if not _is_blocked(horizontal):
		moved.x = horizontal.x
	var vertical := moved + Vector2(0.0, motion.y)
	if not _is_blocked(vertical):
		moved.y = vertical.y
	return moved


func _is_blocked(position: Vector2) -> bool:
	for offset in [Vector2(-0.18, -0.18), Vector2(0.18, -0.18), Vector2(-0.18, 0.18), Vector2(0.18, 0.18)]:
		var cell := Vector2i(floori(position.x + offset.x), floori(position.y + offset.y))
		if cell.x < 0 or cell.y < 0 or cell.x >= MAP_WIDTH or cell.y >= MAP_HEIGHT or walls.has(cell):
			return true
	return false


func _attack() -> void:
	if attack_cooldown > 0.0:
		return
	attack_cooldown = 0.34
	attack_flash = 0.18
	var cursor_position := _screen_to_map(get_global_mouse_position())
	var selected_index := -1
	var selected_cursor_distance := INF
	for i in range(enemies.size()):
		if not enemies[i]["alive"]:
			continue
		var enemy_position: Vector2 = enemies[i]["position"]
		if player_position.distance_to(enemy_position) > MELEE_RANGE:
			continue
		var cursor_distance := cursor_position.distance_to(enemy_position)
		if cursor_distance < selected_cursor_distance:
			selected_cursor_distance = cursor_distance
			selected_index = i

	if selected_index >= 0:
		var target_position: Vector2 = enemies[selected_index]["position"]
		var direction := target_position - player_position
		if not direction.is_zero_approx():
			attack_direction = direction.normalized()
		enemies[selected_index]["health"] -= 36.0
		if enemies[selected_index]["health"] <= 0.0:
			enemies[selected_index]["alive"] = false
			kills += 1
			if _living_enemy_count() == 0:
				status_message = "THE SEAL IS BROKEN — FIND THE EASTERN STAIRS"
				status_timer = 5.0
	else:
		var aim_direction := cursor_position - player_position
		if not aim_direction.is_zero_approx():
			attack_direction = aim_direction.normalized()


func _drink_potion() -> void:
	if potions <= 0:
		status_message = "NO HEALING POTIONS REMAIN"
		status_timer = 1.8
		return
	if player_health >= max_health:
		status_message = "YOUR HEALTH IS ALREADY FULL"
		status_timer = 1.8
		return
	potions -= 1
	player_health = minf(max_health, player_health + 42.0)
	status_message = "THE POTION WARMS YOUR BLOOD"
	status_timer = 1.8


func _update_enemies(delta: float) -> void:
	for i in range(enemies.size()):
		if not enemies[i]["alive"]:
			continue
		enemies[i]["attack_timer"] = maxf(0.0, float(enemies[i]["attack_timer"]) - delta)
		var enemy_position: Vector2 = enemies[i]["position"]
		var to_player := player_position - enemy_position
		var distance := to_player.length()
		if distance < 1.15:
			if float(enemies[i]["attack_timer"]) == 0.0:
				var damage := 7.0 + float(floor_number) * 1.5
				player_health = maxf(0.0, player_health - damage)
				hurt_flash = 0.25
				enemies[i]["attack_timer"] = 1.15
				if player_health <= 0.0:
					game_over = true
					status_message = "YOU HAVE FALLEN"
					status_timer = 999.0
		elif distance < 9.0:
			var step := to_player.normalized() * minf(1.7 * delta, distance - 0.95)
			var next_position := _move_actor(enemy_position, step)
			if next_position.distance_to(player_position) > 0.7:
				enemies[i]["position"] = next_position


func _enter_next_floor() -> void:
	floor_number += 1
	player_position = Vector2(2.5, 7.5)
	player_health = minf(max_health, player_health + 18.0)
	potions = mini(3, potions + 1)
	_spawn_floor()


func _living_enemy_count() -> int:
	var count := 0
	for enemy in enemies:
		if enemy["alive"]:
			count += 1
	return count


func _map_to_screen(position: Vector2) -> Vector2:
	var camera_position := _map_to_world(player_position)
	var screen_center := get_viewport_rect().size * 0.5
	return screen_center + _map_to_world(position) - camera_position


func _map_to_world(position: Vector2) -> Vector2:
	return Vector2((position.x - position.y) * TILE_WIDTH * 0.5, (position.x + position.y) * TILE_HEIGHT * 0.5)


func _screen_to_map(screen_position: Vector2) -> Vector2:
	var relative := screen_position - get_viewport_rect().size * 0.5
	var scaled_x := relative.x / (TILE_WIDTH * 0.5)
	var scaled_y := relative.y / (TILE_HEIGHT * 0.5)
	return player_position + Vector2((scaled_x + scaled_y) * 0.5, (scaled_y - scaled_x) * 0.5)


func _draw() -> void:
	_draw_floor_tiles()
	_draw_exit()
	var drawables: Array[Dictionary] = []
	for wall_cell in walls:
		drawables.append({"depth": float(wall_cell.x + wall_cell.y + 1), "kind": "wall", "cell": wall_cell})
	drawables.append({"depth": player_position.x + player_position.y, "kind": "player", "position": player_position})
	for enemy in enemies:
		drawables.append({"depth": enemy["position"].x + enemy["position"].y, "kind": "enemy", "enemy": enemy})
	drawables.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["depth"]) < float(b["depth"]))
	for drawable in drawables:
		if drawable["kind"] == "wall":
			_draw_wall(drawable["cell"])
		elif drawable["kind"] == "player":
			_draw_player(_map_to_screen(drawable["position"]))
		else:
			_draw_enemy(drawable["enemy"])
	_draw_hud()


func _draw_floor_tiles() -> void:
	for depth in range(MAP_WIDTH + MAP_HEIGHT - 1):
		for x in range(MAP_WIDTH):
			var y := depth - x
			if y < 0 or y >= MAP_HEIGHT:
				continue
			var center := _map_to_screen(Vector2(float(x) + 0.5, float(y) + 0.5))
			var variation := posmod(x * 13 + y * 7, 9)
			var floor_palette: Array[Color] = [
				Color(0.34, 0.22, 0.14), Color(0.37, 0.24, 0.15), Color(0.39, 0.25, 0.16),
				Color(0.31, 0.20, 0.13), Color(0.36, 0.23, 0.15)
			]
			var floor_color := floor_palette[variation % floor_palette.size()]
			var diamond := PackedVector2Array([
				center + Vector2(0.0, -TILE_HEIGHT * 0.5),
				center + Vector2(TILE_WIDTH * 0.5, 0.0),
				center + Vector2(0.0, TILE_HEIGHT * 0.5),
				center + Vector2(-TILE_WIDTH * 0.5, 0.0)
			])
			draw_colored_polygon(diamond, floor_color)
			var outline := PackedVector2Array(diamond)
			outline.append(diamond[0])
			draw_polyline(outline, Color(0.20, 0.12, 0.075, 0.9), 1.0)
			if variation == 2 or variation == 6:
				var tile_color := Color(0.10, 0.37, 0.37) if variation == 2 else Color(0.63, 0.22, 0.13)
				var motif := PackedVector2Array([
					center + Vector2(0.0, -6.0), center + Vector2(6.0, 0.0),
					center + Vector2(0.0, 6.0), center + Vector2(-6.0, 0.0)
				])
				draw_colored_polygon(motif, tile_color)
				draw_circle(center, 2.0, Color(0.91, 0.72, 0.43))


func _draw_wall(cell: Vector2i) -> void:
	var center := _map_to_screen(Vector2(float(cell.x) + 0.5, float(cell.y) + 0.5))
	var left := center + Vector2(-TILE_WIDTH * 0.5, 0.0)
	var right := center + Vector2(TILE_WIDTH * 0.5, 0.0)
	var bottom := center + Vector2(0.0, TILE_HEIGHT * 0.5)
	var top_left := left + Vector2(0.0, -45.0)
	var top_right := right + Vector2(0.0, -45.0)
	var top_bottom := bottom + Vector2(0.0, -45.0)
	var left_face := PackedVector2Array([left, bottom, top_bottom, top_left])
	var right_face := PackedVector2Array([bottom, right, top_right, top_bottom])
	var top_face := PackedVector2Array([
		top_left, center + Vector2(0.0, -61.0), top_right, top_bottom
	])
	draw_colored_polygon(left_face, Color(0.39, 0.21, 0.14))
	draw_colored_polygon(right_face, Color(0.29, 0.15, 0.10))
	draw_colored_polygon(top_face, Color(0.52, 0.34, 0.22))
	for course in [15.0, 30.0]:
		draw_line(left + Vector2(0.0, -course), bottom + Vector2(0.0, -course), Color(0.25, 0.13, 0.09, 0.8), 1.0)
		draw_line(bottom + Vector2(0.0, -course), right + Vector2(0.0, -course), Color(0.20, 0.10, 0.07, 0.8), 1.0)
	draw_line(top_left, center + Vector2(0.0, -61.0), Color(0.78, 0.53, 0.31, 0.75), 1.0)
	draw_line(top_bottom, top_right, Color(0.20, 0.11, 0.075, 0.8), 1.0)
	if posmod(cell.x + cell.y, 4) == 0:
		var tile_center := center + Vector2(16.0, -14.0)
		var tile_color := Color(0.10, 0.36, 0.36) if posmod(cell.x, 2) == 0 else Color(0.72, 0.31, 0.16)
		draw_colored_polygon(PackedVector2Array([
			tile_center + Vector2(0.0, -5.0), tile_center + Vector2(5.0, 0.0),
			tile_center + Vector2(0.0, 5.0), tile_center + Vector2(-5.0, 0.0)
		]), tile_color)
		draw_circle(tile_center, 1.5, Color(0.94, 0.78, 0.52))


func _draw_exit() -> void:
	var center := _map_to_screen(Vector2(19.5, 7.5))
	var unlocked := _living_enemy_count() == 0
	var stone_color := Color(0.75, 0.49, 0.26) if unlocked else Color(0.45, 0.25, 0.16)
	_draw_ellipse(center + Vector2(0.0, 5.0), 19.0, 9.0, Color(0.025, 0.022, 0.02, 0.85))
	var arch := PackedVector2Array()
	for i in range(25):
		var angle := TAU * float(i) / 24.0
		arch.append(center + Vector2(cos(angle) * 13.0, sin(angle) * 27.0 - 8.0))
	var arch_outline := PackedVector2Array(arch)
	arch_outline.append(arch[0])
	draw_polyline(arch_outline, stone_color, 5.0)
	draw_polyline(arch_outline, Color(0.10, 0.36, 0.36, 0.9), 1.5)
	for i in range(2, 24, 4):
		draw_circle(arch[i], 2.5, Color(0.95, 0.53, 0.13))
	for side in [-1.0, 1.0]:
		var candle := center + Vector2(side * 24.0, 7.0)
		_draw_ellipse(candle + Vector2(0.0, 5.0), 5.0, 2.0, Color(0.12, 0.07, 0.035, 0.9))
		draw_rect(Rect2(candle + Vector2(-2.0, -4.0), Vector2(4.0, 9.0)), Color(0.86, 0.72, 0.49))
		draw_circle(candle + Vector2(0.0, -5.0), 2.0, Color(1.0, 0.57, 0.16))
	if unlocked:
		_draw_ellipse(center + Vector2(0.0, -8.0), 8.0, 18.0, Color(0.48, 0.27, 0.10, 0.48))
		draw_arc(center + Vector2(0.0, -8.0), 13.0, 0.0, TAU, 28, Color(0.92, 0.62, 0.25), 2.0)
	else:
		draw_circle(center + Vector2(0.0, -9.0), 5.0, Color(0.12, 0.09, 0.07))
		draw_circle(center + Vector2(0.0, -9.0), 2.0, Color(0.45, 0.12, 0.08))


func _draw_player(center: Vector2) -> void:
	_draw_ellipse(center + Vector2(0.0, 7.0), 14.0, 7.0, Color(0.02, 0.018, 0.016, 0.8))
	var bob := sin(animation_time * 7.0) * 1.2
	var robe := PackedVector2Array([
		center + Vector2(-10.0, -5.0 + bob), center + Vector2(10.0, -5.0 + bob),
		center + Vector2(14.0, 10.0), center + Vector2(0.0, 16.0), center + Vector2(-14.0, 10.0)
	])
	draw_colored_polygon(robe, Color(0.19, 0.12, 0.09) if hurt_flash <= 0.0 else Color(0.58, 0.19, 0.12))
	draw_polyline(PackedVector2Array([robe[0], robe[1], robe[2], robe[3], robe[4], robe[0]]), Color(0.38, 0.25, 0.14), 1.2)
	draw_line(center + Vector2(-9.0, 3.0 + bob), center + Vector2(9.0, 3.0 + bob), Color(0.10, 0.43, 0.41), 2.0)
	draw_line(center + Vector2(-7.0, 7.0), center + Vector2(7.0, 7.0), Color(0.83, 0.56, 0.25), 1.5)
	draw_circle(center + Vector2(0.0, -10.0 + bob), 7.0, Color(0.63, 0.48, 0.34))
	draw_colored_polygon(PackedVector2Array([
		center + Vector2(-8.0, -10.0 + bob), center + Vector2(-3.0, -19.0 + bob),
		center + Vector2(7.0, -16.0 + bob), center + Vector2(9.0, -8.0 + bob)
	]), Color(0.13, 0.12, 0.10))
	var screen_direction := _map_vector_to_screen(attack_direction).normalized()
	var weapon_start := center + Vector2(8.0, 0.0)
	var weapon_end := weapon_start + screen_direction * (28.0 if attack_flash > 0.0 else 17.0)
	draw_line(weapon_start, weapon_end, Color(0.13, 0.10, 0.08), 4.0)
	draw_line(weapon_start, weapon_end, Color(0.72, 0.68, 0.55), 2.0)
	draw_circle(center + Vector2(3.0, -10.0), 1.0, Color(0.08, 0.06, 0.05))


func _draw_enemy(enemy: Dictionary) -> void:
	var position: Vector2 = enemy["position"]
	var center := _map_to_screen(position)
	if not enemy["alive"]:
		_draw_ellipse(center + Vector2(0.0, 5.0), 15.0, 6.0, Color(0.08, 0.025, 0.02, 0.9))
		return
	_draw_ellipse(center + Vector2(0.0, 7.0), 14.0, 7.0, Color(0.02, 0.018, 0.016, 0.75))
	var is_wraith: bool = int(enemy["type"]) == 1
	var bob := sin(animation_time * 4.0 + position.x) * 2.0
	var body_color := Color(0.22, 0.27, 0.20) if not is_wraith else Color(0.27, 0.23, 0.29)
	if is_wraith:
		_draw_ellipse(center + Vector2(0.0, bob), 11.0, 16.0, body_color)
		_draw_ellipse(center + Vector2(0.0, -6.0 + bob), 7.0, 7.0, Color(0.37, 0.34, 0.34))
	else:
		draw_colored_polygon(PackedVector2Array([
			center + Vector2(-10.0, -5.0 + bob), center + Vector2(10.0, -5.0 + bob),
			center + Vector2(13.0, 10.0), center + Vector2(0.0, 15.0), center + Vector2(-13.0, 10.0)
		]), body_color)
		_draw_ellipse(center + Vector2(0.0, -10.0 + bob), 7.0, 7.0, Color(0.39, 0.36, 0.29))
	var eye_color := Color(0.92, 0.22, 0.07) if is_wraith else Color(0.77, 0.13, 0.06)
	draw_circle(center + Vector2(-3.0, -10.0 + bob), 1.4, eye_color)
	draw_circle(center + Vector2(3.0, -10.0 + bob), 1.4, eye_color)
	var health_fraction: float = clampf(float(enemy["health"]) / float(enemy["max_health"]), 0.0, 1.0)
	draw_rect(Rect2(center + Vector2(-13.0, -27.0), Vector2(26.0, 3.0)), Color(0.025, 0.02, 0.018, 0.9))
	if health_fraction > 0.0:
		draw_rect(Rect2(center + Vector2(-12.0, -26.0), Vector2(24.0 * health_fraction, 1.0)), Color(0.62, 0.13, 0.08))


func _draw_hud() -> void:
	var viewport_size := get_viewport_rect().size
	draw_rect(Rect2(Vector2(24.0, 22.0), Vector2(314.0, 112.0)), Color(0.035, 0.03, 0.027, 0.9))
	draw_rect(Rect2(Vector2(24.0, 22.0), Vector2(314.0, 112.0)), Color(0.64, 0.37, 0.20, 0.9), false, 1.0)
	_draw_text("ASHEN OATH", Vector2(42.0, 50.0), 22, Color(0.79, 0.65, 0.40))
	_draw_text("CATACUMBAS DEL SOL  /  NIVEL %02d" % floor_number, Vector2(43.0, 69.0), 12, Color(0.88, 0.70, 0.49))
	draw_rect(Rect2(Vector2(42.0, 82.0), Vector2(207.0, 12.0)), Color(0.09, 0.055, 0.05))
	var health_width := 203.0 * player_health / max_health
	if health_width > 0.0:
		draw_rect(Rect2(Vector2(44.0, 84.0), Vector2(health_width, 8.0)), Color(0.56, 0.12, 0.085))
	_draw_text("VITALITY  %d / %d" % [roundi(player_health), roundi(max_health)], Vector2(43.0, 111.0), 12, Color(0.76, 0.70, 0.60))
	draw_circle(Vector2(290.0, 89.0), 17.0, Color(0.10, 0.075, 0.052))
	draw_circle(Vector2(290.0, 88.0), 12.0, Color(0.47, 0.17, 0.09) if potions > 0 else Color(0.19, 0.15, 0.12))
	_draw_text("%d" % potions, Vector2(290.0, 93.0), 13, Color(0.95, 0.82, 0.60), HORIZONTAL_ALIGNMENT_CENTER)
	_draw_text("Q", Vector2(290.0, 119.0), 11, Color(0.65, 0.58, 0.46), HORIZONTAL_ALIGNMENT_CENTER)

	var remaining := _living_enemy_count()
	draw_rect(Rect2(Vector2(viewport_size.x - 248.0, 22.0), Vector2(224.0, 62.0)), Color(0.035, 0.03, 0.027, 0.84))
	draw_rect(Rect2(Vector2(viewport_size.x - 248.0, 22.0), Vector2(224.0, 62.0)), Color(0.64, 0.37, 0.20, 0.9), false, 1.0)
	_draw_text("THE RESTLESS DEAD", Vector2(viewport_size.x - 230.0, 48.0), 13, Color(0.75, 0.67, 0.54))
	_draw_text("%d REMAIN  ·  %d SLAIN" % [remaining, kills], Vector2(viewport_size.x - 230.0, 68.0), 12, Color(0.69, 0.61, 0.51))

	var panel := Rect2(Vector2(viewport_size.x * 0.5 - 260.0, viewport_size.y - 76.0), Vector2(520.0, 56.0))
	draw_rect(panel, Color(0.035, 0.03, 0.027, 0.9))
	draw_rect(panel, Color(0.64, 0.37, 0.20, 0.9), false, 1.0)
	_draw_text("WASD  MOVE", Vector2(panel.position.x + 20.0, panel.position.y + 23.0), 12, Color(0.79, 0.72, 0.61))
	_draw_text("LMB  STRIKE", Vector2(panel.position.x + 147.0, panel.position.y + 23.0), 12, Color(0.79, 0.72, 0.61))
	_draw_text("Q  POTION", Vector2(panel.position.x + 293.0, panel.position.y + 23.0), 12, Color(0.79, 0.72, 0.61))
	_draw_text("ESC  QUIT", Vector2(panel.position.x + 414.0, panel.position.y + 23.0), 11, Color(0.62, 0.56, 0.47))

	if remaining == 0 and not game_over:
		_draw_text("THE EASTERN STAIRS ARE OPEN", Vector2(viewport_size.x * 0.5, 118.0), 15, Color(0.91, 0.69, 0.38), HORIZONTAL_ALIGNMENT_CENTER)
		_draw_text("ENTER THE GLOWING ARCH", Vector2(viewport_size.x * 0.5, 139.0), 12, Color(0.76, 0.65, 0.47), HORIZONTAL_ALIGNMENT_CENTER)
	if status_timer > 0.0 and not status_message.is_empty():
		_draw_text(status_message, Vector2(viewport_size.x * 0.5, viewport_size.y * 0.5 - 128.0), 17, Color(0.89, 0.73, 0.47), HORIZONTAL_ALIGNMENT_CENTER)
	if game_over:
		draw_rect(Rect2(Vector2.ZERO, viewport_size), Color(0.035, 0.015, 0.012, 0.74))
		_draw_text("YOU HAVE FALLEN", viewport_size * 0.5 + Vector2(0.0, -10.0), 32, Color(0.78, 0.23, 0.15), HORIZONTAL_ALIGNMENT_CENTER)
		_draw_text("PRESS R TO DESCEND AGAIN", viewport_size * 0.5 + Vector2(0.0, 24.0), 15, Color(0.83, 0.73, 0.59), HORIZONTAL_ALIGNMENT_CENTER)
	var cursor := get_global_mouse_position()
	draw_arc(cursor, 6.0, 0.0, TAU, 16, Color(0.79, 0.67, 0.45, 0.8), 1.0)


func _draw_text(text: String, position: Vector2, size: int, color: Color, alignment: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(ThemeDB.fallback_font, position, text, alignment, -1.0, size, color)


func _draw_ellipse(center: Vector2, radius_x: float, radius_y: float, color: Color) -> void:
	var points := PackedVector2Array()
	for i in range(20):
		var angle := TAU * float(i) / 20.0
		points.append(center + Vector2(cos(angle) * radius_x, sin(angle) * radius_y))
	draw_colored_polygon(points, color)


func _map_vector_to_screen(vector: Vector2) -> Vector2:
	return Vector2((vector.x - vector.y) * TILE_WIDTH * 0.5, (vector.x + vector.y) * TILE_HEIGHT * 0.5)