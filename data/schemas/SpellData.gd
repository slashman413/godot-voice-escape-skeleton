class_name SpellData
extends Resource
## Data-driven spell definition. Add new spells as .tres files without editing code.

@export var spell_id: StringName
@export var display_text: String = ""
@export var keywords: PackedStringArray = PackedStringArray()
@export_range(0.1, 1.0, 0.05) var min_match_ratio: float = 0.65

## Optional relay / co-op chaining settings
@export var required_prev_spell: StringName = &""
@export var require_different_peer: bool = true
@export var relay_window_sec: float = 5.0

## State flag unlocked when this spell succeeds
@export var unlocks_flag: StringName = &""
