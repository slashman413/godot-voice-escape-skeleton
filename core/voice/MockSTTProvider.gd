class_name MockSTTProvider
extends STTProvider
## Development & automated-test STT provider.
## Lets developers simulate voice chanting and taboo words via text input or hotkeys.


func simulate_speech(text: String) -> void:
	var cleaned := text.strip_edges()
	if cleaned.is_empty():
		return
	transcript_ready.emit(cleaned, true)
