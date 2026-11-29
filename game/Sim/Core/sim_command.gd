class_name SimCommand
extends RefCounted
## Base class for all state-changing requests from the presentation layer.
## Subclasses validate first and only mutate the world when validation passes.

func command_name() -> StringName:
	return &"SimCommand"


func apply(_world: SimWorld) -> SimResult:
	return SimResult.failure(&"ERR_COMMAND_NOT_IMPLEMENTED", {"command": String(command_name())})
