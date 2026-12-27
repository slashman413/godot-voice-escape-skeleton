class_name TabooData
extends Resource
## Data-driven forbidden word rule (inspired by Cursed Companions).

@export var taboo_id: StringName
@export var forbidden_words: PackedStringArray = PackedStringArray()
@export var sanity_penalty: float = 15.0
