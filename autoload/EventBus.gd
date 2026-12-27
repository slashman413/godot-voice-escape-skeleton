extends Node
## Central signal bus that decouples UI, RoomView, Voice, and Network layers.
## Rule: Systems emit and subscribe here instead of holding direct node references.

# --- Network lifecycle ---
signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal connection_status_changed(status_text: String)

# --- Local voice pipeline ---
signal mic_level_updated(db_level: float, is_speaking: bool)
signal local_transcript_received(transcript: String)
signal local_spell_matched(spell_id: StringName, confidence: float, raw_text: String)
signal local_taboo_triggered(taboo_id: StringName, matched_word: String)

# --- Authoritative game state updates (broadcast from Host) ---
signal state_flag_changed(flag_key: StringName, value: Variant)
signal sanity_changed(new_sanity: float)
signal ritual_progress_updated(spell_id: StringName, step_status: String, actor_peer_id: int)
signal game_log_appended(message: String)
