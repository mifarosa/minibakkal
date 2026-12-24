extends "res://tests/test_case.gd"
## Base for tests that run the real game scene headless.

const Content := preload("res://scripts/data/content.gd")
const Bot := preload("res://tools/bot.gd")

var main: Node
var bot: Bot


func _start(prepare: Callable = Callable()) -> bool:
	Game._new_game()
	if prepare.is_valid():
		prepare.call()
	main = load("res://scenes/main.tscn").instantiate()
	main.skip_title = true
	tree.root.add_child(main)
	tree.current_scene = main  # as in the real game, where main.tscn is the main scene
	var ok := await wait_until(func(): return main.player != null and main.playing, 900)
	bot = Bot.new(main, Game)
	return ok


func _finish() -> void:
	Game.move_vec = Vector2.ZERO
	if is_instance_valid(main):
		main.queue_free()
	await frames(3)
	Game._new_game()
	Game.save_game()


## Walks to the target until `until` holds. Returns whether it did within the frame budget.
func _walk(target: Callable, until: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if until.call():
			bot.stop()
			return true
		bot.steer(target.call())
		await tree.process_frame
	bot.stop()
	return until.call()
