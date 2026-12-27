class_name RoomData
extends Resource
## Data-driven escape-room view backed by realistic photos & state overlays.

@export var room_id: StringName
@export var display_name: String = ""
@export var base_photo: Texture2D
@export var unlocked_photo: Texture2D
@export var unlock_flag: StringName = &""
