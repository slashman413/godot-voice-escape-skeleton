extends Node
## Pure decoupled signal bus.

signal peer_connected(peer_id: int)
signal peer_disconnected(peer_id: int)
signal host_changed(new_host_id: int)
signal connection_status_changed(status_text: String)

signal pack_loaded(pack_data: Dictionary)
signal room_view_changed(view_id: String)
signal role_changed(role_id: String)

signal inspect_requested(title: String, clue_text: String, closeup_texture: Texture2D)
signal keypad_requested(hotspot_id: String, config: Dictionary)
signal silence_challenge_started(duration_sec: float, max_db: float, on_success: Array, on_fail: Array)
signal silence_challenge_ended(success: bool)
signal mic_unavailable(reason: String)
signal voice_engine_stopped(reason: String)
signal item_selection_cleared
signal toast_requested(message: String, accent_color: Color)
signal scare_triggered(intensity: float)

signal mic_level_updated(db_level: float, is_speaking: bool)
signal voice_engine_status_changed(status_text: String)
signal local_transcript_received(transcript: String, is_final: bool)

signal state_flag_changed(flag_key: StringName, value: Variant)
signal inventory_changed(items: Array)
signal sanity_changed(new_sanity: float)
signal ritual_progress_updated(spell_id: StringName, step_status: String, actor_peer_id: int)
signal game_outcome_reached(outcome: String, message: String)
signal game_log_appended(message: String)
## face_index (1-3) is only for kind == "face": which of the pack's
## three dedicated faces this key moment shows. Deterministic, never
## random (docs/ghost-face-moments.md).
signal jump_scare_requested(kind: String, message: String, face_index: int)
signal docs_changed(collected: int, total: int)
