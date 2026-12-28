class_name STTProvider
extends Node

signal transcript_ready(text: String, is_final: bool)


func start_listening(_lang: String = "zh-TW") -> bool:
	return false


func stop_listening() -> void:
	pass
