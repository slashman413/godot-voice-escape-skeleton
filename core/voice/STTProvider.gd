class_name STTProvider
extends Node
## Abstract Speech-to-Text provider interface.
## Subclass this to integrate Vosk (streaming) or whisper.cpp (utterance-based)
## without modifying SpellMatcher, NetworkManager, or any puzzle script.

signal transcript_ready(text: String, is_final: bool)


func feed_pcm_chunk(_pcm_mono: PackedFloat32Array, _sample_rate: int) -> void:
	## Override for streaming STT engines (e.g., Vosk).
	pass


func transcribe_utterance(_pcm_mono: PackedFloat32Array, _sample_rate: int) -> void:
	## Override for batch/VAD-gated STT engines (e.g., whisper.cpp GDExtension).
	pass


func set_grammar_hints(_phrases: PackedStringArray) -> void:
	## Optional: pass active spell keywords to constrain Vosk grammar / boost accuracy.
	pass
