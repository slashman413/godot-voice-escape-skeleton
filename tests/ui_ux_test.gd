extends Node
## Automated Godot 4.3 UI/UX, CC0 audio asset, theme, modal tween/shake,
## sanity color grading, and multi-resolution layout verification.

var _fails: int = 0


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("[ui-ux] PASS ", msg)
	else:
		print("[ui-ux] FAIL ", msg)
		_fails += 1


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	# 1. Verify all 6 CC0 Kenney UI audio streams load cleanly
	for cue in ["ui_click", "ui_open", "ui_close", "ui_confirm", "ui_error", "ui_hover"]:
		var p := "res://assets/audio/%s.ogg" % cue
		_check(ResourceLoader.exists(p), "CC0 SFX exists: " + p)
		var stream := ResourceLoader.load(p)
		_check(stream is AudioStream, "CC0 SFX loads as AudioStream: " + cue)

	# 2. Verify dedicated UI SFX player does not share _sfx_player
	AudioManager.play_ui_sfx("ui_click", -14.0)
	_check(AudioManager._ui_player != null and AudioManager._ui_player != AudioManager._sfx_player,
		"AudioManager uses dedicated _ui_player")

	# 3. Instantiate Main scene and test Theme + Sanity bar + Modals + RoomView shake
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	_check(main_scene != null, "scenes/main.tscn loads")
	var main_inst := main_scene.instantiate()
	add_child(main_inst)
	await get_tree().process_frame
	await get_tree().process_frame

	# Check Theme has all 5 button states (normal, hover, pressed, disabled, focus)
	var th: Theme = main_inst.theme
	_check(th != null, "Main scene has custom Theme")
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		_check(th.has_stylebox(st, "Button"), "Theme defines Button stylebox: " + st)

	# Check Sanity color grading + non-color-only warning symbol
	EventBus.sanity_changed.emit(85.0)
	await get_tree().process_frame
	var sb_high := main_inst._sanity_bar.get_theme_stylebox("fill") as StyleBoxFlat
	_check(sb_high != null and sb_high.bg_color.is_equal_approx(Color.html("#4ea898")),
		"Sanity 85 -> calm teal-gold bar (#4ea898)")
	_check(main_inst._sanity_value_label.text == "85 / 100",
		"Sanity 85 label clean: " + main_inst._sanity_value_label.text)

	EventBus.sanity_changed.emit(45.0)
	await get_tree().process_frame
	var sb_mid := main_inst._sanity_bar.get_theme_stylebox("fill") as StyleBoxFlat
	_check(sb_mid != null and sb_mid.bg_color.is_equal_approx(Color.html("#e09f3e")),
		"Sanity 45 -> warning amber bar (#e09f3e)")

	EventBus.sanity_changed.emit(20.0)
	await get_tree().process_frame
	var sb_low := main_inst._sanity_bar.get_theme_stylebox("fill") as StyleBoxFlat
	_check(sb_low != null and sb_low.bg_color.is_equal_approx(Color.html("#c1292e")),
		"Sanity 20 -> danger crimson bar (#c1292e)")
	_check(main_inst._sanity_value_label.text.begins_with("[!]"),
		"Sanity 20 adds non-color warning symbol: " + main_inst._sanity_value_label.text)

	# Check InspectModal open -> tween -> close
	var inspect_modal: InspectModal = null
	var keypad_modal: KeypadModal = null
	for c in main_inst.get_children():
		if c is InspectModal:
			inspect_modal = c
		elif c is KeypadModal:
			keypad_modal = c
	_check(inspect_modal != null and keypad_modal != null, "InspectModal & KeypadModal mounted")

	EventBus.inspect_requested.emit("測試文件", "這是一份測試文件內容。", null)
	await get_tree().process_frame
	_check(inspect_modal.visible, "InspectModal opens on inspect_requested")
	_check(inspect_modal._pop_tween != null, "InspectModal triggers pop-in tween")
	inspect_modal._close()
	_check(not inspect_modal.visible, "InspectModal closes cleanly")

	# Check KeypadModal wrong code shakes & stays open, correct code closes
	EventBus.keypad_requested.emit("test_pad", {"label": "測試密碼鎖", "code": "1234", "on_success": [], "on_fail": []})
	await get_tree().process_frame
	_check(keypad_modal.visible, "KeypadModal opens on keypad_requested")
	keypad_modal._input_edit.text = "9999"
	keypad_modal._submit()
	await get_tree().process_frame
	_check(keypad_modal.visible, "KeypadModal stays open on wrong code for instant retry")
	_check(keypad_modal._shake_tween != null, "KeypadModal triggers trauma shake on wrong code")
	keypad_modal._input_edit.text = "1234"
	keypad_modal._submit()
	await get_tree().process_frame
	_check(not keypad_modal.visible, "KeypadModal closes on correct code")

	# Check RoomView trauma shake respects horror_fx_enabled
	var rv: RoomView = main_inst._room_view
	rv.horror_fx_enabled = false
	rv._shake_trauma = 0.0
	EventBus.scare_triggered.emit(0.9)
	_check(is_equal_approx(rv._shake_trauma, 0.0), "RoomView shake disabled when horror_fx_enabled=false")
	rv.horror_fx_enabled = true
	EventBus.scare_triggered.emit(0.9)
	_check(rv._shake_trauma >= 0.85, "RoomView trauma shake activates when horror_fx_enabled=true")

	# 4. Multi-resolution layout check (Desktop HD, FHD, Mobile Portrait, Mobile Landscape)
	for res in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(390, 844), Vector2i(844, 390)]:
		get_tree().root.size = res
		inspect_modal._fit_panel()
		keypad_modal._fit_panel()
		await get_tree().process_frame
		var iw := inspect_modal._panel.custom_minimum_size.x
		var kw := keypad_modal._panel.custom_minimum_size.x
		_check(iw > 0.0 and iw <= float(res.x), "InspectModal fits %dx%d (w=%.0f)" % [res.x, res.y, iw])
		_check(kw > 0.0 and kw <= float(res.x), "KeypadModal fits %dx%d (w=%.0f)" % [res.x, res.y, kw])

	# 5. Collapsible top-left HUD info card + compact backpack popup
	_check(main_inst._hud_details != null and main_inst._hud_toggle_btn != null, "Collapsible top-left HUD mounted")
	main_inst._set_hud_expanded(false, false)
	await get_tree().process_frame
	_check(not main_inst._hud_details.visible and main_inst._hud_chip_label.visible,
		"Top-left HUD collapses to compact chip")
	_check(main_inst._hud_toggle_btn.text == "展開", "Collapsed toggle button says 展開")
	main_inst._set_hud_expanded(true, false)
	await get_tree().process_frame
	_check(main_inst._hud_details.visible and not main_inst._hud_chip_label.visible,
		"Top-left HUD expands cleanly")

	_check(main_inst._bag_btn != null and main_inst._inv_popup != null, "Backpack button & popup mounted")
	_check(not main_inst._inv_popup.visible, "Backpack popup starts collapsed")
	main_inst._rebuild_inventory(["銅製門匙", "紫外線手電筒", "紅繩"])
	await get_tree().process_frame
	_check(main_inst._bag_label.text == "包包(3)", "Backpack label shows item count: " + main_inst._bag_label.text)
	GameState.inventory = ["銅製門匙", "紫外線手電筒", "紅繩"]
	main_inst._rebuild_inventory(GameState.inventory)
	main_inst._apply_responsive_scale()
	main_inst._set_bag_open(true, false)
	await get_tree().process_frame
	_check(main_inst._inv_popup.visible and main_inst._bag_icon.is_open, "Backpack popup opens cleanly")
	_check(main_inst._inv_scroll.custom_minimum_size.y >= 100.0,
		"Backpack scroll area keeps non-zero height after responsive resize (h=%.0f)" % main_inst._inv_scroll.custom_minimum_size.y)
	_check(main_inst._inventory_box.get_child_count() == 3,
		"Backpack renders all 3 item buttons (got %d)" % main_inst._inventory_box.get_child_count())
	main_inst._set_bag_open(false, false)
	await get_tree().process_frame
	_check(not main_inst._inv_popup.visible and not main_inst._bag_icon.is_open, "Backpack popup closes cleanly")

	# 6. Verify no missing-glyph tofu chars remain in StoryBeatOverlay button text
	var sbo := StoryBeatOverlay.new()
	main_inst.add_child(sbo)
	await get_tree().process_frame
	_check(not sbo._continue_btn.text.contains("▶"), "StoryBeatOverlay uses supported arrow instead of ▶")
	sbo.queue_free()

	# 7. SilenceChallengeOverlay ambient calibration, spike tolerance, sustained fail & manual fallback
	var sco: SilenceChallengeOverlay = null
	for c in main_inst.get_children():
		if c is SilenceChallengeOverlay:
			sco = c
			break
	_check(sco != null, "SilenceChallengeOverlay mounted in main")
	if sco != null:
		var sco_results: Array = []
		var on_sco_end := func(ok: bool) -> void: sco_results.append(ok)
		EventBus.silence_challenge_ended.connect(on_sco_end)
		# 7a: Ambient floor at -24 dB (previously instant-failed -28 dB) calibrates and passes
		sco._start(1.0, -28.0, [], [])
		for _i in range(9):
			sco._on_mic_db(-24.0, false)
			sco._process(0.1)
		_check(not sco._calibrating and sco._effective_max_db >= -13.0,
			"Silence challenge adapts threshold to ambient floor (eff=%.1f)" % sco._effective_max_db)
		for _i in range(12):
			sco._on_mic_db(-24.0, false)
			sco._process(0.1)
		_check(sco_results.size() == 1 and sco_results[0] == true,
			"Silence challenge passes in steady -24 dB ambient noise")
		# 7b: Single brief spike does not instant-fail; sustained loud noise fails
		sco._start(1.5, -28.0, [], [])
		for _i in range(9):
			sco._on_mic_db(-45.0, false)
			sco._process(0.1)
		sco._on_mic_db(-10.0, true)
		sco._process(0.15)
		_check(sco._active, "Brief 0.15s noise spike does not instant-fail silence challenge")
		sco._on_mic_db(-10.0, true)
		sco._process(0.35)
		_check(sco_results.size() == 2 and sco_results[1] == false,
			"Sustained loud noise fails silence challenge")
		# 7c: Manual fallback mode works even when mic is active and ignores mic noise
		sco._start(0.5, -28.0, [], [])
		sco._on_mic_db(-40.0, false)
		sco._enter_fallback("manual")
		_check(sco._fallback_mode and sco._hold_btn.visible, "Manual fallback switches to hold-button mode")
		sco._holding = true
		for _i in range(6):
			sco._on_mic_db(-5.0, true)
			sco._process(0.1)
		_check(sco_results.size() == 3 and sco_results[2] == true,
			"Manual fallback ignores mic noise and passes when held")
		EventBus.silence_challenge_ended.disconnect(on_sco_end)

	# 8. Outcome modal bounded + scrollable on mobile landscape, inventory buttons pass drag, SpellMatcher splits/punctuation
	get_tree().root.size = Vector2i(844, 390)
	var long_ending := "你推開古宅大門走進清晨的霧裡。\n\n".repeat(16)
	main_inst._show_outcome("won", long_ending)
	await get_tree().process_frame
	_check(main_inst._outcome_panel.visible and main_inst._outcome_scroll is TouchScrollContainer,
		"Outcome modal opens with TouchScrollContainer")
	_check(main_inst._outcome_card.custom_minimum_size.y <= 390.0,
		"Outcome card height stays bounded inside 844x390 mobile viewport (h=%.0f)" % main_inst._outcome_card.custom_minimum_size.y)
	main_inst._outcome_panel.visible = false

	var first_inv_btn := main_inst._inventory_box.get_child(0) as Button
	_check(first_inv_btn != null and first_inv_btn.mouse_filter == Control.MOUSE_FILTER_PASS,
		"Inventory buttons use MOUSE_FILTER_PASS so touch drag scrolls smoothly")

	var sm := SpellMatcher.new()
	sm.configure_from_pack({"spells": [{"id": "s_test", "keywords": ["黑門", "喚影"], "min_match_ratio": 0.5}], "taboos": []})
	_check(sm._normalize("「黑門請開，喚影歸位！」") == "黑門請開喚影歸位",
		"SpellMatcher strips CJK punctuation cleanly")
	sm.process_transcript("黑門請開", true, "voice")
	_check(sm._recent_chunks.size() == 1, "SpellMatcher buffers first 4-char ASR chunk")
	var combined_after := sm._build_combined_text() + sm._normalize("喚影歸位")
	_check(sm._score_spell(combined_after, sm.active_spells[0]) >= 0.99,
		"SpellMatcher combines split 4-char chunks into full spell match")
	sm.free()

	main_inst.queue_free()
	await get_tree().process_frame
	print("[ui-ux] FAILS=%d" % _fails)
	get_tree().quit(1 if _fails > 0 else 0)
