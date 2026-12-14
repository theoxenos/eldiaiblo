extends SceneTree

const GAME_SCENE = preload("res://scenes/main.tscn")


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	var game: Object = GAME_SCENE.instantiate()
	root.add_child(game as Node)
	await process_frame

	assert(game.get("enemies").size() == 5, "The first floor should contain five enemies.")
	assert(game.call("_is_blocked", Vector2(7.5, 3.5)), "Stone walls should block movement.")
	assert(not game.call("_is_blocked", Vector2(7.5, 7.5)), "The central doorway should remain open.")
	var moved: Vector2 = game.call("_move_actor", Vector2(6.6, 3.5), Vector2(0.4, 0.0))
	assert(moved.x < 7.0, "Movement should stop at the wall boundary.")

	var enemies: Array = game.get("enemies")
	var target: Dictionary = enemies[0]
	game.set("player_position", target["position"])
	game.call("_attack")
	assert(is_equal_approx(float(target["health"]), 22.0), "A melee strike should damage a nearby enemy.")
	game.set("attack_cooldown", 0.0)
	game.call("_attack")
	assert(not target["alive"], "A second melee strike should defeat the enemy.")
	assert(game.get("kills") == 1, "Defeating an enemy should increment the kill count.")

	game.set("player_health", 50.0)
	game.set("potions", 1)
	game.call("_drink_potion")
	assert(is_equal_approx(float(game.get("player_health")), 92.0), "A potion should restore vitality.")
	assert(game.get("potions") == 0, "Drinking should consume one potion.")

	enemies.clear()
	game.set("player_position", Vector2(19.5, 7.5))
	game.call("_process", 0.016)
	assert(game.get("floor_number") == 2, "Reaching the open stairs should advance the floor.")
	assert(game.get("player_position") == Vector2(2.5, 7.5), "A new floor should begin at the entrance.")
	print("Gameplay smoke tests passed.")
	quit()