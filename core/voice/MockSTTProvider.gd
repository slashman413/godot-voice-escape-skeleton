class_name MockSTTProvider
extends STTProvider
## Text-simulated STT provider for desktop testing without a microphone.


func simulate_speech(text: String) -> void:
	var cleaned := text.strip_edges()
	if not cleaned.is_empty():
		transcript_ready.emit(cleaned, true)
