class_name BaseInteraction
extends RefCounted
## Base strategy interface for custom hotspot interactions.
## Register new subclasses in InteractionRegistry.gd without touching RoomView or GameState.


func execute(_hotspot: Dictionary, _pack: Dictionary, _selected_item: String) -> void:
	pass
