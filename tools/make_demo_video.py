#!/usr/bin/env python3
"""
Generate a 35-40 second ElfStory Reborn gameplay demo montage MP4.

Captures 9 deterministic 1280x720 @ 30fps clips directly from Godot 4.7.2
(--write-movie) using temporary strictly-typed recorder files in godot/,
assembles them with ffmpeg (0.35s crossfades + audio normalization), and
renders a 3x3 keyframe contact sheet for visual inspection.

Output:
  build/elfstory_demo_montage.mp4
  build/demo_montage/contact_sheet.png
"""

from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GODOT_BIN = Path("/Applications/Godot.app/Contents/MacOS/Godot")
GODOT_DIR = ROOT / "godot"
BUILD_DIR = ROOT / "build"
WORK_DIR = BUILD_DIR / "demo_montage"
RAW_DIR = WORK_DIR / "raw"
OUT_MP4 = BUILD_DIR / "elfstory_demo_montage.mp4"
CONTACT_SHEET = WORK_DIR / "contact_sheet.png"
DEMO_SAVE_DIR = Path("/tmp/elfstory_demo_saves")

RECORDER_GD = GODOT_DIR / "_demo_recorder.gd"
RECORDER_TSCN = GODOT_DIR / "_demo_recorder.tscn"

# (shot_id, raw_duration_seconds)
SHOTS: list[tuple[str, float]] = [
    ("01_title", 3.8),
    ("02_oakhaven", 6.8),
    ("03_torin", 4.6),
    ("04_overworld", 4.8),
    ("05_dungeon_combat", 7.2),
    ("06_mire", 3.2),
    ("07_frost", 3.2),
    ("08_boss_malakor", 5.6),
    ("09_outro", 3.5),
]

TRIM_HEAD = 0.20
XFADE_DUR = 0.35

RECORDER_TSCN_CONTENT = """[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="res://_demo_recorder.gd" id="1"]

[node name="DemoRecorder" type="Node"]
script = ExtResource("1")
"""

RECORDER_GD_CONTENT = r"""extends Node
## Temporary deterministic demo montage recorder for tools/make_demo_video.py.
## Strictly typed for Godot 4.7.2 project.godot warning-as-error settings.

const MAIN_SCENE: PackedScene = preload("res://Main.tscn")
const MainScript := preload("res://Main.gd")

const FPS: float = 30.0
const SEED: int = 20261120

const UI_GOLD := Color(0.95, 0.78, 0.42)
const UI_BRASS := Color(0.72, 0.55, 0.28)
const UI_INK := Color(0.96, 0.91, 0.80)

var main: MainScript
var _shot: String = "02_oakhaven"
var _frame: int = 0
var _duration: float = 4.0
var _done: Dictionary = {}

var _pill_panel: PanelContainer = null
var _pill_label: Label = null
var _outro_overlay: Control = null

var _yaw_start: float = 0.0
var _yaw_end: float = 0.0
var _zoom_start: float = 1.0
var _zoom_end: float = 1.0
var _combat_halted: bool = false


static func _as_int(v: Variant, fallback: int = 0) -> int:
	if v is int:
		return v
	if v is float:
		var vf: float = v
		return int(vf)
	return fallback


static func _as_bool(v: Variant, fallback: bool = false) -> bool:
	return v if v is bool else fallback


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shot="):
			_shot = arg.trim_prefix("--shot=")

	main = MAIN_SCENE.instantiate() as MainScript
	add_child(main)
	main.saving_enabled = false

	if _shot != "01_title":
		main.close_title()
		main.session.new_game("Garth", "Vanguard", SEED)
		main.reset_view()

	_build_overlay()
	_setup_shot()


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.name = "DemoOverlay"
	layer.layer = 20
	add_child(layer)

	_pill_panel = PanelContainer.new()
	_pill_panel.anchor_left = 0.5
	_pill_panel.anchor_right = 0.5
	_pill_panel.anchor_top = 0.0
	_pill_panel.anchor_bottom = 0.0
	_pill_panel.offset_left = -260.0
	_pill_panel.offset_right = 260.0
	_pill_panel.offset_top = 14.0
	_pill_panel.offset_bottom = 54.0
	_pill_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_pill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pill_panel.modulate = Color(1.0, 1.0, 1.0, 0.0)

	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.085, 0.05, 0.90)
	sb.border_color = UI_BRASS
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.45)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0.0, 3.0)
	sb.content_margin_left = 20.0
	sb.content_margin_right = 20.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	_pill_panel.add_theme_stylebox_override("panel", sb)

	_pill_label = Label.new()
	_pill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pill_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Cinzel", "Palatino", "Georgia", "serif"])
	font.font_weight = 700
	_pill_label.add_theme_font_override("font", font)
	_pill_label.add_theme_font_size_override("font_size", 16)
	_pill_label.add_theme_color_override("font_color", UI_GOLD)
	_pill_panel.add_child(_pill_label)
	layer.add_child(_pill_panel)
	_pill_panel.visible = false

	# Outro centered title card (hidden unless 09_outro)
	_outro_overlay = Control.new()
	_outro_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_outro_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_outro_overlay.visible = false
	layer.add_child(_outro_overlay)

	var vig := ColorRect.new()
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.color = Color(0.03, 0.025, 0.02, 0.56)
	_outro_overlay.add_child(vig)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_outro_overlay.add_child(center)

	var card := PanelContainer.new()
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.10, 0.07, 0.04, 0.90)
	csb.border_color = UI_BRASS
	csb.set_border_width_all(2)
	csb.set_corner_radius_all(12)
	csb.content_margin_left = 48.0
	csb.content_margin_right = 48.0
	csb.content_margin_top = 28.0
	csb.content_margin_bottom = 28.0
	card.add_theme_stylebox_override("panel", csb)
	center.add_child(card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	card.add_child(vbox)

	var title_lbl := Label.new()
	title_lbl.text = "ELFSTORY REBORN"
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_override("font", font)
	title_lbl.add_theme_font_size_override("font_size", 42)
	title_lbl.add_theme_color_override("font_color", UI_GOLD)
	vbox.add_child(title_lbl)

	var sub_lbl := Label.new()
	sub_lbl.text = "3D Tabletop Roguelite  ·  Godot 4.7 + Rust"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var body_font := SystemFont.new()
	body_font.font_names = PackedStringArray(["Palatino", "Georgia", "serif"])
	sub_lbl.add_theme_font_override("font", body_font)
	sub_lbl.add_theme_font_size_override("font_size", 18)
	sub_lbl.add_theme_color_override("font_color", UI_INK)
	vbox.add_child(sub_lbl)


func _set_caption(text: String) -> void:
	if text == "":
		_pill_panel.visible = false
	else:
		_pill_label.text = text
		_pill_panel.visible = true


func _setup_shot() -> void:
	match _shot:
		"01_title":
			_duration = 3.8
			_set_caption("")
		"02_oakhaven":
			_duration = 6.8
			_set_caption("OAKHAVEN — THE BREACHED WAYSTATION")
			main.session.debug_warp("oakhaven", 13, 13)
			main.camera_snapped = false
			main.chase_mode = false
			_yaw_start = -0.35
			_yaw_end = 0.28
			_zoom_start = 1.28
			_zoom_end = 0.88
			main.cam_yaw = _yaw_start
			main.cam_zoom = _zoom_start
			main.refresh()
		"03_torin":
			_duration = 4.6
			_set_caption("HANDCRAFTED MINIATURES & LIVING WAYSTATION")
			main.session.debug_warp("oakhaven", 7, 5)
			main.camera_snapped = false
			main.chase_mode = false
			_yaw_start = 0.18
			_yaw_end = -0.18
			_zoom_start = 0.72
			_zoom_end = 0.72
			main.cam_yaw = _yaw_start
			main.cam_zoom = _zoom_start
			main.refresh()
		"04_overworld":
			_duration = 4.8
			_set_caption("EXPLORE THE SILVERWOOD VALE")
			main.session.debug_warp("overworld", 7, 17)
			main.camera_snapped = false
			main.chase_mode = false
			_yaw_start = -0.16
			_yaw_end = 0.18
			_zoom_start = 0.86
			_zoom_end = 0.82
			main.cam_yaw = _yaw_start
			main.cam_zoom = _zoom_start
			main.refresh()
		"05_dungeon_combat":
			_duration = 7.2
			_set_caption("TACTICAL TURN-BASED COMBAT")
			_warp_adjacent_to("dungeon_1", "crypt_skeleton", 1)
			main.chase_mode = true
			_yaw_start = -0.18
			_yaw_end = 0.22
			main.cam_yaw = _yaw_start
			main.refresh()
		"06_mire":
			_duration = 3.2
			_set_caption("SIDE DUNGEONS — FUNGAL HOLLOW")
			_warp_adjacent_to("mire_1", "spore_hulk", 1)
			if _find_enemy_by_arch("spore_hulk").is_empty():
				_warp_adjacent_to("mire_1", "blight_weaver", 1)
			main.chase_mode = false
			_yaw_start = -0.25
			_yaw_end = 0.22
			_zoom_start = 0.78
			_zoom_end = 0.78
			main.cam_yaw = _yaw_start
			main.cam_zoom = _zoom_start
			main.refresh()
		"07_frost":
			_duration = 3.2
			_set_caption("FROSTPEAK CAVERN")
			_warp_adjacent_to("frost_1", "rime_revenant", 1)
			if _find_enemy_by_arch("rime_revenant").is_empty():
				_warp_adjacent_to("frost_1", "dread_wraith", 1)
			main.chase_mode = true
			_yaw_start = 0.22
			_yaw_end = -0.20
			main.cam_yaw = _yaw_start
			main.refresh()
		"08_boss_malakor":
			_duration = 5.6
			_set_caption("FACE MALAKOR, SOVEREIGN OF CINDER")
			_warp_adjacent_to("dungeon_5", "boss_malakor", 1)
			main.chase_mode = true
			_yaw_start = -0.35
			_yaw_end = 0.35
			main.cam_yaw = _yaw_start
			main.refresh()
		"09_outro":
			_duration = 3.5
			_set_caption("")
			main.session.debug_warp("oakhaven", 13, 10)
			main.camera_snapped = false
			main.chase_mode = false
			_yaw_start = -0.45
			_yaw_end = 0.10
			_zoom_start = 1.42
			_zoom_end = 1.32
			main.cam_yaw = _yaw_start
			main.cam_zoom = _zoom_start
			main.refresh()
			var ui_layer := main.get_node_or_null("UI") as CanvasLayer
			if ui_layer != null:
				ui_layer.visible = false
			_outro_overlay.visible = true
			_outro_overlay.modulate = Color(1.0, 1.0, 1.0, 0.0)


func _enemies() -> Array:
	var z: Dictionary = main.state.get("zone", {}) as Dictionary
	return z.get("enemies", []) as Array


func _find_enemy_by_arch(arch: String) -> Dictionary:
	for e_var: Variant in _enemies():
		if e_var is Dictionary:
			var e: Dictionary = e_var as Dictionary
			if str(e.get("archetype", "")) == arch:
				return e
	return {}


func _find_target_enemy(preferred_arch: String) -> Dictionary:
	var e := _find_enemy_by_arch(preferred_arch)
	if not e.is_empty():
		return e
	for e_var: Variant in _enemies():
		if e_var is Dictionary:
			var ed: Dictionary = e_var as Dictionary
			if _as_bool(ed.get("isBoss", false)):
				return ed
	var all_e := _enemies()
	if not all_e.is_empty() and all_e[0] is Dictionary:
		return all_e[0] as Dictionary
	return {}


func _warp_adjacent_to(zone_id: String, preferred_arch: String, dist: int) -> void:
	main.session.debug_warp(zone_id, -1, -1)
	main.refresh()
	var target := _find_target_enemy(preferred_arch)
	if not target.is_empty():
		var tx := _as_int(target.get("x", 0))
		var ty := _as_int(target.get("y", 0))
		var offsets: Array[Vector2i] = [
			Vector2i(0, dist), Vector2i(-dist, 0), Vector2i(dist, 0), Vector2i(0, -dist),
			Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
		]
		for off: Vector2i in offsets:
			var wx := tx + off.x
			var wy := ty + off.y
			main.session.debug_warp(zone_id, wx, wy)
			main.refresh()
			var p: Dictionary = main.state.get("player", {}) as Dictionary
			if _as_int(p.get("x", -999)) == wx and _as_int(p.get("y", -999)) == wy:
				break
	main.camera_snapped = false


func _step_toward_enemy(preferred_arch: String) -> void:
	if _combat_halted:
		return
	var p: Dictionary = main.state.get("player", {}) as Dictionary
	if _as_int(p.get("hp", 10)) <= 12 and _shot == "08_boss_malakor":
		_combat_halted = true
		return
	var target := _find_target_enemy(preferred_arch)
	if target.is_empty():
		return
	var px := _as_int(p.get("x", 0))
	var py := _as_int(p.get("y", 0))
	var tx := _as_int(target.get("x", 0))
	var ty := _as_int(target.get("y", 0))
	var dx := tx - px
	var dy := ty - py
	var step := Vector2i.ZERO
	if absi(dx) + absi(dy) == 1:
		step = Vector2i(dx, dy)
	elif absi(dx) >= absi(dy) and dx != 0:
		step = Vector2i(signi(dx), 0)
	elif dy != 0:
		step = Vector2i(0, signi(dy))
	if step != Vector2i.ZERO:
		main.flush_cues()
		var ev: String = main.session.move_player(step.x, step.y)
		main.handle_event(ev)
		main.refresh()


func _resolve_prompt_if_open() -> void:
	if not main.prompt_open and not main.dialogue_panel.visible:
		return
	var parsed: Variant = JSON.parse_string(main.session.prompt_json())
	if parsed is Dictionary:
		var pd: Dictionary = parsed as Dictionary
		var opts: Array = pd.get("options", []) as Array
		for o_var: Variant in opts:
			if o_var is Dictionary:
				var opt: Dictionary = o_var as Dictionary
				if not _as_bool(opt.get("disabled", false)):
					main._on_prompt_choice(str(opt.get("id", "")))
					return
	main._on_dialogue_close()


func _once(key: String, cond: bool, fn: Callable) -> void:
	if cond and not _done.has(key):
		_done[key] = true
		fn.call()


func _process(_delta: float) -> void:
	_frame += 1
	var t: float = float(_frame) / FPS
	var p: float = clampf(t / _duration, 0.0, 1.0)
	var smooth: float = p * p * (3.0 - 2.0 * p)

	# Animate camera for non-title shots
	if _shot != "01_title":
		main.cam_yaw = lerpf(_yaw_start, _yaw_end, smooth)
		if not main.chase_mode:
			main.cam_zoom = lerpf(_zoom_start, _zoom_end, smooth)

	# Fade chapter pill in/out
	if _pill_panel.visible:
		var alpha: float = 1.0
		if t < 0.35:
			alpha = clampf(t / 0.35, 0.0, 1.0)
		elif t > _duration - 0.40:
			alpha = clampf((_duration - t) / 0.40, 0.0, 1.0)
		_pill_panel.modulate = Color(1.0, 1.0, 1.0, alpha)

	match _shot:
		"01_title":
			_once("c1", t >= 1.3, func() -> void:
				if main.title_screen != null:
					main.title_screen._select_class("Runecaster")
					main.play_sfx("ui_click"))
			_once("c2", t >= 2.4, func() -> void:
				if main.title_screen != null:
					main.title_screen._select_class("Vanguard")
					main.play_sfx("ui_click"))
		"02_oakhaven":
			_once("s1", t >= 1.2, func() -> void: _walk_world(Vector2i(0, -1)))
			_once("s2", t >= 2.2, func() -> void: _walk_world(Vector2i(0, -1)))
			_once("s3", t >= 3.2, func() -> void: _walk_world(Vector2i(0, -1)))
			_once("s4", t >= 4.2, func() -> void: _walk_world(Vector2i(0, -1)))
		"03_torin":
			_once("talk", t >= 1.1, func() -> void: main.do_interact())
		"04_overworld":
			_once("r1", t >= 0.7, func() -> void: _step_toward_enemy("plague_rat"))
			_once("r2", t >= 1.3, func() -> void: _step_toward_enemy("plague_rat"))
			_once("r3", t >= 1.9, func() -> void: _step_toward_enemy("plague_rat"))
			_once("r4", t >= 2.5, func() -> void: _step_toward_enemy("plague_rat"))
			_once("r5", t >= 3.1, func() -> void: _step_toward_enemy("plague_rat"))
		"05_dungeon_combat":
			_once("d1", t >= 0.9, func() -> void: _step_toward_enemy("crypt_skeleton"))
			_once("d2", t >= 2.1, func() -> void:
				main.flush_cues()
				main.do_session_action(func() -> String: return main.session.trigger_hotbar(0)))
			_once("d3", t >= 2.9, func() -> void:
				main.flush_cues()
				main.do_session_action(func() -> String: return main.session.confirm_target()))
			_once("d4", t >= 4.1, func() -> void: _step_toward_enemy("crypt_skeleton"))
			_once("d5", t >= 5.1, func() -> void: _step_toward_enemy("crypt_skeleton"))
		"06_mire":
			_once("m1", t >= 1.0, func() -> void: _step_toward_enemy("spore_hulk"))
			_once("m2", t >= 1.9, func() -> void: _step_toward_enemy("spore_hulk"))
		"07_frost":
			_once("f1", t >= 0.9, func() -> void:
				main.flush_cues()
				main.do_session_action(func() -> String: return main.session.trigger_hotbar(0)))
			_once("f2", t >= 1.5, func() -> void:
				main.flush_cues()
				main.do_session_action(func() -> String: return main.session.confirm_target()))
			_once("f3", t >= 2.2, func() -> void: _step_toward_enemy("rime_revenant"))
		"08_boss_malakor":
			_once("b_prompt", t >= 1.3, func() -> void: _resolve_prompt_if_open())
			_once("b1", t >= 2.2, func() -> void:
				_resolve_prompt_if_open()
				main.flush_cues()
				main.do_session_action(func() -> String: return main.session.trigger_hotbar(0)))
			_once("b2", t >= 2.9, func() -> void:
				main.flush_cues()
				main.do_session_action(func() -> String: return main.session.confirm_target()))
			_once("b3", t >= 3.9, func() -> void: _step_toward_enemy("boss_malakor"))
		"09_outro":
			var oa: float = clampf(t / 0.7, 0.0, 1.0)
			_outro_overlay.modulate = Color(1.0, 1.0, 1.0, oa)

	if t >= _duration:
		get_tree().quit(0)


func _walk_world(dir: Vector2i) -> void:
	main.flush_cues()
	var ev: String = main.session.move_player(dir.x, dir.y)
	main.handle_event(ev)
	main.refresh()
	main.play_step()
"""


def run(cmd: list[str], cwd: Path | None = None) -> subprocess.CompletedProcess[str]:
    print("+", " ".join(str(c) for c in cmd))
    return subprocess.run(cmd, cwd=cwd, text=True, check=True)


def probe_streams(path: Path) -> tuple[bool, bool, float]:
    out = subprocess.check_output(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "stream=codec_type:format=duration",
            "-of",
            "json",
            str(path),
        ],
        text=True,
    )
    data = json.loads(out)
    types = {s.get("codec_type") for s in data.get("streams", [])}
    dur = float(data.get("format", {}).get("duration", 0.0))
    return ("video" in types, "audio" in types, dur)


def record_shots() -> list[tuple[str, Path, bool, float]]:
    if DEMO_SAVE_DIR.exists():
        shutil.rmtree(DEMO_SAVE_DIR)
    DEMO_SAVE_DIR.mkdir(parents=True, exist_ok=True)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    recorded: list[tuple[str, Path, bool, float]] = []
    for shot_id, _dur in SHOTS:
        avi_path = RAW_DIR / f"shot_{shot_id}.avi"
        if avi_path.exists():
            avi_path.unlink()
        run(
            [
                str(GODOT_BIN),
                "--path",
                str(GODOT_DIR),
                "--resolution",
                "1280x720",
                "--windowed",
                "--fixed-fps",
                "30",
                "--disable-vsync",
                "--write-movie",
                str(avi_path),
                "res://_demo_recorder.tscn",
                "--",
                f"--shot={shot_id}",
                f"--elfstory-save-dir={DEMO_SAVE_DIR}",
            ]
        )
        if not avi_path.exists() or avi_path.stat().st_size == 0:
            raise RuntimeError(f"Godot did not produce movie file: {avi_path}")
        has_v, has_a, dur = probe_streams(avi_path)
        if not has_v:
            raise RuntimeError(f"Recorded file has no video stream: {avi_path}")
        print(f"  -> {avi_path.name}: {dur:.2f}s (video={has_v}, audio={has_a})")
        recorded.append((shot_id, avi_path, has_a, dur))
    return recorded


def assemble_montage(recorded: list[tuple[str, Path, bool, float]]) -> float:
    cmd: list[str] = ["ffmpeg", "-y"]
    for _shot_id, avi_path, _has_a, _dur in recorded:
        cmd.extend(["-i", str(avi_path)])

    filters: list[str] = []
    trimmed_durs: list[float] = []
    n = len(recorded)

    for i, (_shot_id, _avi_path, has_a, dur) in enumerate(recorded):
        tdur = max(0.5, dur - TRIM_HEAD)
        trimmed_durs.append(tdur)
        filters.append(
            f"[{i}:v]trim=start={TRIM_HEAD:.3f},setpts=PTS-STARTPTS,"
            f"scale=1280:720:flags=lanczos,fps=30,format=yuv420p,setsar=1[v{i}]"
        )
        if has_a:
            filters.append(
                f"[{i}:a]atrim=start={TRIM_HEAD:.3f},asetpts=PTS-STARTPTS,"
                f"aresample=48000,aformat=sample_fmts=fltp:channel_layouts=stereo[a{i}]"
            )
        else:
            filters.append(
                f"anullsrc=channel_layout=stereo:sample_rate=48000:duration={tdur:.3f}[a{i}]"
            )

    # Chain xfade / acrossfade
    v_cur = "v0"
    a_cur = "a0"
    cur_len = trimmed_durs[0]
    for i in range(1, n):
        offset = max(0.1, cur_len - XFADE_DUR)
        v_next = f"vx{i}" if i < n - 1 else "vchain"
        a_next = f"ax{i}" if i < n - 1 else "achain"
        filters.append(
            f"[{v_cur}][v{i}]xfade=transition=fade:duration={XFADE_DUR:.3f}:offset={offset:.3f}[{v_next}]"
        )
        filters.append(
            f"[{a_cur}][a{i}]acrossfade=d={XFADE_DUR:.3f}:c1=tri:c2=tri[{a_next}]"
        )
        v_cur = v_next
        a_cur = a_next
        cur_len = offset + trimmed_durs[i]

    fade_out_start = max(0.5, cur_len - 0.80)
    filters.append(
        f"[vchain]fade=t=in:st=0:d=0.40,fade=t=out:st={fade_out_start:.3f}:d=0.80[vout]"
    )
    filters.append(
        f"[achain]afade=t=in:st=0:d=0.40,afade=t=out:st={fade_out_start:.3f}:d=0.80[aout]"
    )

    cmd.extend(
        [
            "-filter_complex",
            ";".join(filters),
            "-map",
            "[vout]",
            "-map",
            "[aout]",
            "-c:v",
            "libx264",
            "-crf",
            "19",
            "-preset",
            "medium",
            "-pix_fmt",
            "yuv420p",
            "-c:a",
            "aac",
            "-b:a",
            "192k",
            "-movflags",
            "+faststart",
            str(OUT_MP4),
        ]
    )
    run(cmd)
    return cur_len


def build_contact_sheet(recorded: list[tuple[str, Path, bool, float]]) -> None:
    thumbs: list[Path] = []
    for idx, (shot_id, avi_path, _has_a, dur) in enumerate(recorded):
        seek = max(TRIM_HEAD + 0.2, dur * 0.55)
        thumb = RAW_DIR / f"thumb_{idx:02d}_{shot_id}.png"
        run(
            [
                "ffmpeg",
                "-y",
                "-ss",
                f"{seek:.2f}",
                "-i",
                str(avi_path),
                "-frames:v",
                "1",
                "-vf",
                "scale=640:360",
                str(thumb),
            ]
        )
        thumbs.append(thumb)

    cmd = ["ffmpeg", "-y"]
    for t in thumbs:
        cmd.extend(["-i", str(t)])
    inputs = "".join(f"[{i}:v]" for i in range(len(thumbs)))
    cmd.extend(
        [
            "-filter_complex",
            f"{inputs}concat=n={len(thumbs)}:v=1:a=0,tile=3x3[sheet]",
            "-map",
            "[sheet]",
            str(CONTACT_SHEET),
        ]
    )
    run(cmd)


def main() -> int:
    if not GODOT_BIN.exists():
        print(f"ERROR: Godot not found at {GODOT_BIN}", file=sys.stderr)
        return 1

    try:
        RECORDER_GD.write_text(RECORDER_GD_CONTENT, encoding="utf-8")
        RECORDER_TSCN.write_text(RECORDER_TSCN_CONTENT, encoding="utf-8")
        recorded = record_shots()
        expected_len = assemble_montage(recorded)
        build_contact_sheet(recorded)
        _, _, actual_len = probe_streams(OUT_MP4)
        print(
            f"\nDEMO_VIDEO_OK: {OUT_MP4} "
            f"(duration={actual_len:.2f}s, expected~={expected_len:.2f}s, "
            f"size={OUT_MP4.stat().st_size / (1024 * 1024):.2f} MB)"
        )
        print(f"CONTACT_SHEET: {CONTACT_SHEET}")
        return 0
    finally:
        for p in (RECORDER_GD, RECORDER_TSCN, Path(str(RECORDER_GD) + ".uid"), Path(str(RECORDER_TSCN) + ".uid")):
            if p.exists():
                p.unlink()
        if DEMO_SAVE_DIR.exists():
            shutil.rmtree(DEMO_SAVE_DIR, ignore_errors=True)


if __name__ == "__main__":
    raise SystemExit(main())
