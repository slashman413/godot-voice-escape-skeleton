class_name STTProvider
extends Node
## Abstract Speech-to-Text provider interface.

signal transcript_ready(text: String, is_final: bool)


func start_listening(_lang: String = "zh-TW") -> void:
	pass


func stop_listening() -> void:
	pass
