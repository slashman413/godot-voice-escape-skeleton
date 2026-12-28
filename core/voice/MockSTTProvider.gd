class_name MockSTTProvider
extends STTProvider


func simulate_speech(text: String) -> void:
	var cleaned := text.strip_edges()
	if not cleaned.is_empty():
		transcript_ready.emit(cleaned, true)
