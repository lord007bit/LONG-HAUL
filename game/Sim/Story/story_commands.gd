class_name StoryCommands
extends RefCounted
## Commands for the quest engine: start the campaign and advance dialogue.


class StartStory extends SimCommand:
	func command_name() -> StringName:
		return &"StartStory"

	func apply(world: SimWorld) -> SimResult:
		if world.story.started:
			return SimResult.failure(&"ERR_STORY_ALREADY_STARTED")
		return SimResult.success(world.story.start(world))


## Advances the open dialogue; `choice` picks an option on choice nodes.
class AdvanceDialogue extends SimCommand:
	var choice: int

	func _init(p_choice: int = -1) -> void:
		choice = p_choice

	func command_name() -> StringName:
		return &"AdvanceDialogue"

	func apply(world: SimWorld) -> SimResult:
		return world.story.advance(world, choice)


## Opening the phone marks every message read.
class ReadMessages extends SimCommand:
	func command_name() -> StringName:
		return &"ReadMessages"

	func apply(world: SimWorld) -> SimResult:
		var n: int = world.story.read_all()
		return SimResult.success([SimEvent.new(&"messages_read", world.clock.game_seconds, {"count": n})])
