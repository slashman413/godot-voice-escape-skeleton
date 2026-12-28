extends Node
## Pure decoupled signal bus. No gameplay system holds hard references to UI or sibling systems.

# --- Network lifecycle ---
signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal host_changed(new_host_id: int)
signal connection_status_changed(status_text: String)

# --- Scenario pack & room navigation ---
signal pack_loaded(pack_data: Dictionary)
signal room_view_changed(view_id: String)
signal role_changed(role_id: String)

# --- Interaction & UI modals ---
signal inspect_requested(title: String, clue_text: String, closeup_texture: Texture2D)
signal keypad_requested(hotspot_id: String, config: Dictionary)
signal silence_challenge_started(duration_sec: float, max_db: float, on_success: Array, on_fail: Array)
signal toast_requested(message: String, accent_color: Color)
signal scare_triggered(intensity: float)

# --- Local voice pipeline ---
signal mic_level_updated(db_level: float, is_speaking: bool)
signal voice_engine_status_changed(status_text: String)
signal local_transcript_received(transcript: String, is_final: bool)

# --- Authoritative state updates ---
signal state_flag_changed(flag_key: StringName, value: Variant)
signal inventory_changed(items: Array)
signal sanity_changed(new_sanity: float)
signal ritual_progress_updated(spell_id: StringName, step_status: String, actor_peer_id: int)
signal game_outcome_reached(outcome: String, message: String)
signal game_log_appended(message: String)
