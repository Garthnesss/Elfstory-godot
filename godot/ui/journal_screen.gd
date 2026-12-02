class_name JournalScreen
extends Control
## Quest journal + Lore Codex: active/completed quests and discovered steles.

signal closed

var session: ElfStorySession
var _panel: PanelContainer
var _body: VBoxContainer
var _tab := "quests" # "quests" | "lore"
var _btn_quests: Button
var _btn_lore: Button
var _data: Dictionary = {}


func setup(p_session: ElfStorySession, theme_in: Theme, panel: PanelContainer) -> void:
	session = p_session
	_panel = panel
	var col := UiKit.modal(self, theme_in, panel, "Journal & Lore", Vector2(640, 160), _close)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_btn_quests = UiKit.button("Quests")
	_btn_quests.pressed.connect(func() -> void: _switch_tab("quests"))
	_btn_lore = UiKit.button("Lore Codex")
	_btn_lore.pressed.connect(func() -> void: _switch_tab("lore"))
	tabs.add_child(_btn_quests)
	tabs.add_child(_btn_lore)
	col.add_child(tabs)
	var s := UiKit.scroll()
	col.add_child(s)
	_body = UiKit.column(6)
	s.add_child(_body)
	hide()


func open() -> void:
	_data = UiKit.parse(session.journal_json())
	_render()
	show()


func _switch_tab(tab: String) -> void:
	_tab = tab
	_render()


func _render() -> void:
	UiKit.clear(_body)
	var rows := UiKit.as_list(_data.get("quests"))
	var lore := UiKit.as_list(_data.get("lore"))
	_btn_quests.text = "Quests (%d)" % rows.size()
	_btn_lore.text = "Lore Codex (%d/%d)" % [lore.size(), UiKit.as_int(_data.get("loreTotal"))]
	_btn_quests.modulate = Color(1.0, 0.92, 0.65) if _tab == "quests" else Color(0.75, 0.72, 0.68)
	_btn_lore.modulate = Color(1.0, 0.92, 0.65) if _tab == "lore" else Color(0.75, 0.72, 0.68)

	if _tab == "lore":
		if lore.is_empty():
			_body.add_child(UiKit.wrapped("No carved steles transcribed yet. Step onto glowing stone tablets in the Vale and Reliquary to record their history.", 15, UiKit.MUTED))
		for entry_v: Variant in lore:
			var entry := UiKit.as_dict(entry_v)
			_body.add_child(UiKit.label("❖ " + str(entry.get("title", "")), 17, UiKit.GOLD))
			_body.add_child(UiKit.wrapped(str(entry.get("text", "")), 14))
		var lore_h := 200.0 if lore.is_empty() else clampf(160.0 + float(lore.size()) * 92.0, 260.0, 480.0)
		_panel.custom_minimum_size = Vector2(640.0, lore_h)
		return

	var done := 0
	for r_v: Variant in rows:
		if str(UiKit.as_dict(r_v).get("status")) == "completed":
			done += 1
	_body.add_child(UiKit.label("%d of %d quests finished" % [done, UiKit.as_int(_data.get("total"))], 14, UiKit.MUTED))
	if rows.is_empty():
		_body.add_child(UiKit.wrapped("No quests yet. Warden Vance, by the breach, has work for you.", 15))
	for r_v: Variant in rows:
		var q := UiKit.as_dict(r_v)
		var finished := str(q["status"]) == "completed"
		_body.add_child(UiKit.label(("✓ " if finished else "• ") + str(q["title"]), 18, UiKit.GOOD if finished else UiKit.GOLD))
		if finished:
			if q.get("outcome") != null:
				_body.add_child(UiKit.label(str(q["outcome"]), 14, UiKit.MUTED))
		else:
			_body.add_child(UiKit.wrapped(str(q["summary"]), 14))
			if q.get("hint") != null:
				_body.add_child(UiKit.wrapped("Next: " + str(q["hint"]), 14, UiKit.GOLD))
		for h: Variant in UiKit.as_list(q.get("history")):
			_body.add_child(UiKit.wrapped("   " + str(h), 13, UiKit.MUTED))
	var panel_h := 196.0 if rows.is_empty() else clampf(168.0 + float(rows.size()) * 78.0, 240.0, 480.0)
	_panel.custom_minimum_size = Vector2(640.0, panel_h)


func _close() -> void:
	hide()
	closed.emit()
