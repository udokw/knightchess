extends Node3D
## 12 职业 Q 版棋子预览台
## 直接运行：godot --path . piece_preview.tscn
## 自动截图：godot --path . piece_preview.tscn -- --shots
## 键位：A/D 或 ←/→ 切职业，1-4 切动作，空格播攻击，Q/E 换队伍色，
##       L 全阵容，R 自转开关，F12 手动截图

const PR := preload("res://src/PieceRig.gd")
const TEAM_COLORS := [Color("e0503f"), Color("3d8ae0"), Color("3fb96a"), Color("e0a92f")]
const POSE_KEYS := ["idle", "run", "attack", "hit"]
const POSE_NAMES := ["待机", "跑动", "攻击", "受击"]

var rigs: Array = []
var current := 0
var team := 0
var series := "guofeng"
## 语音语言：zh 普通话 / yue 粤语
var voice_lang := "zh"
var pose := "idle"
var attack_t := 0.0
var playing := false
var spin := 0.42
var spin_on := true
var lineup := false
var _time := 0.0
var _cam: Camera3D
var _title: Label
var _sub: Label
var _bar: Control
var _style_buttons: Array = []
var _pose_buttons: Array = []
var _team_button: Button
var _series_button: Button
var _shot_mode := false
var _voice_player: AudioStreamPlayer


func _ready() -> void:
	_shot_mode = "--shots" in OS.get_cmdline_user_args()
	_voice_player = AudioStreamPlayer.new()
	_voice_player.volume_db = -2.0
	add_child(_voice_player)
	_build_env()
	_build_stage()
	_build_ui()
	_rebuild(team)
	_set_current(0)
	if _shot_mode:
		await _shot_mode_run()


# ------------------------------------------------------------------ 场景

func _build_env() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("151b26")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9fb4d0")
	env.ambient_light_energy = 0.45
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.glow_enabled = true
	env.glow_intensity = 0.32
	env.glow_bloom = 0.04
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -38, 0)
	sun.light_color = Color("fff2dc")
	sun.light_energy = 1.22
	sun.shadow_enabled = true
	add_child(sun)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-18, 150, 0)
	fill.light_color = Color("8fb8ff")
	fill.light_energy = 0.45
	add_child(fill)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-30, 20, 0)
	rim.light_color = Color("ffe0b0")
	rim.light_energy = 0.55
	add_child(rim)


func _build_stage() -> void:
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("2b3545")
	gm.roughness = 0.95
	ground.material_override = gm
	ground.position.y = -0.6
	add_child(ground)

	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 250.0
	cm.bottom_radius = 268.0
	cm.height = 8.0
	cm.radial_segments = 48
	disc.mesh = cm
	disc.position.y = 3.6
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("3a4658")
	dm.roughness = 0.82
	dm.metallic = 0.15
	disc.material_override = dm
	add_child(disc)

	_cam = Camera3D.new()
	_cam.name = "PreviewCam"
	_cam.fov = 38.0
	_cam.position = Vector3(0, 150, 260)
	add_child(_cam)
	_cam.look_at(Vector3(0, 62, 0))
	_cam.current = true


# ------------------------------------------------------------------ 界面

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root)

	_title = Label.new()
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_title.offset_left = 26
	_title.offset_top = 12
	_title.offset_right = 760
	_title.offset_bottom = 52
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.add_theme_font_size_override("font_size", 27)
	_title.add_theme_color_override("font_color", Color("f4efe2"))
	_title.add_theme_constant_override("outline_size", 6)
	_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	root.add_child(_title)

	_sub = Label.new()
	_sub.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	_sub.offset_left = 26
	_sub.offset_top = 54
	_sub.offset_right = 820
	_sub.offset_bottom = 132
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_sub.add_theme_font_size_override("font_size", 14)
	_sub.add_theme_color_override("font_color", Color("cfd8e6"))
	_sub.add_theme_constant_override("outline_size", 5)
	_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	root.add_child(_sub)

	_bar = Panel.new()
	_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_bar.offset_left = 20
	_bar.offset_right = -20
	_bar.offset_top = -180
	_bar.offset_bottom = -12
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.07, 0.10, 0.74)
	sb.set_corner_radius_all(14)
	_bar.add_theme_stylebox_override("panel", sb)
	root.add_child(_bar)

	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.offset_left = 14
	vb.offset_right = -14
	vb.offset_top = 10
	vb.offset_bottom = -10
	vb.add_theme_constant_override("separation", 8)
	_bar.add_child(vb)

	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	vb.add_child(grid)
	for i in PR.STYLE_NAMES.size():
		var b := _btn(PR.STYLE_NAMES[i], 14)
		var idx := i
		b.pressed.connect(func(): _set_current(idx))
		grid.add_child(b)
		_style_buttons.append(b)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vb.add_child(row)
	for i in POSE_NAMES.size():
		var b := _btn(POSE_NAMES[i], 14)
		var idx := i
		b.pressed.connect(func(): _set_pose(idx))
		row.add_child(b)
		_pose_buttons.append(b)
	_team_button = _btn("队伍色", 14)
	_team_button.pressed.connect(func(): _cycle_team(1))
	row.add_child(_team_button)
	_series_button = _btn("系列：国风", 14)
	_series_button.pressed.connect(_toggle_series)
	row.add_child(_series_button)
	var lb := _btn("全阵容", 14)
	lb.pressed.connect(_toggle_lineup)
	row.add_child(lb)
	var rb := _btn("自转", 14)
	rb.pressed.connect(func(): spin_on = not spin_on)
	row.add_child(rb)

	var hint := Label.new()
	hint.text = "A/D 切职业 · 1-4 切动作 · 空格 攻击 · V 语音 · T 普/粤 · Q/E 队伍色 · S 系列 · L 全阵容 · R 自转 · F12 截图"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	vb.add_child(hint)


func _btn(text: String, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 36)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE
	return b


# ------------------------------------------------------------------ 构建 / 切换

func _rebuild(t: int) -> void:
	for r in rigs:
		var old: Node3D = r["root"]
		if is_instance_valid(old):
			old.visible = false
			old.queue_free()
	rigs.clear()
	for i in PR.STYLE_NAMES.size():
		var rig: Dictionary = PR.build(team, i, TEAM_COLORS[team], series, true)
		var root: Node3D = rig["root"]
		add_child(root)
		root.visible = false
		rigs.append(rig)
	if current >= rigs.size():
		current = 0
	_apply_layout()


func _set_current(i: int) -> void:
	lineup = false
	_voice_player.stop()
	current = posmod(i, rigs.size())
	pose = "idle"
	attack_t = 0.0
	playing = false
	_apply_layout()
	_update_labels()
	_paint_buttons()


func _set_pose(idx: int) -> void:
	pose = POSE_KEYS[clampi(idx, 0, POSE_KEYS.size() - 1)]
	attack_t = 0.0
	playing = pose == "attack"
	if pose == "attack":
		_play_voice()
		_spawn_skill_fx()
	_update_labels()
	_paint_buttons()


func _cycle_team(d: int) -> void:
	team = posmod(team + d, TEAM_COLORS.size())
	_rebuild(team)
	_set_current(current)


func _toggle_series() -> void:
	var idx := PR.SERIES.find(series)
	series = PR.SERIES[posmod(idx + 1, PR.SERIES.size())]
	_rebuild(team)
	_set_current(current)


func _toggle_lineup() -> void:
	lineup = not lineup
	_apply_layout()
	_update_labels()


func _apply_layout() -> void:
	for i in rigs.size():
		var root: Node3D = rigs[i]["root"]
		if lineup:
			root.visible = true
			root.position = _lineup_pos(i)
			root.rotation = Vector3.ZERO
			root.scale = Vector3(0.80, 0.80, 0.80)
		else:
			root.visible = i == current
			root.position = Vector3.ZERO
			root.rotation = Vector3(0, spin, 0)
			root.scale = Vector3.ONE


func _lineup_pos(i: int) -> Vector3:
	var col := i % 4
	var row := i / 4
	return Vector3((float(col) - 1.5) * 160.0, 0.0, (float(row) - 1.0) * 210.0)


# ------------------------------------------------------------------ 每帧

func _process(delta: float) -> void:
	_time += delta
	if rigs.is_empty():
		return
	if lineup:
		_cam.fov = 42.0
		_cam.look_at_from_position(Vector3(0, 540, 700), Vector3(0, 40, 0), Vector3.UP)
		for i in rigs.size():
			var r: Node3D = rigs[i]["root"]
			r.visible = true
			r.position = _lineup_pos(i)
			r.rotation = Vector3.ZERO
			r.scale = Vector3(0.80, 0.80, 0.80)
			PR.apply_pose(rigs[i], "idle", _time + float(i) * 0.6)
	else:
		_cam.fov = 40.0
		_cam.look_at_from_position(Vector3(0, 160, 300), Vector3(0, 58, 0), Vector3.UP)
		for i in rigs.size():
			rigs[i]["root"].visible = i == current
		var root: Node3D = rigs[current]["root"]
		root.scale = Vector3.ONE
		if spin_on:
			root.rotation.y += delta * 0.35
		else:
			root.rotation.y = spin
		_update_pose(delta)


func _update_pose(delta: float) -> void:
	var rig: Dictionary = rigs[current]
	match pose:
		"attack":
			if playing:
				attack_t = minf(1.0, attack_t + delta / 0.9)
				if attack_t >= 1.0:
					playing = false
					pose = "idle"
					_update_labels()
					return
			PR.apply_pose(rig, "attack", attack_t)
		"hit":
			PR.apply_pose(rig, "hit", fmod(_time, 1.0))
		"run":
			PR.apply_pose(rig, "run", _time)
		_:
			PR.apply_pose(rig, "idle", _time)


func _update_labels() -> void:
	if current >= rigs.size():
		return
	var rig: Dictionary = rigs[current]
	if lineup:
		_title.text = "12 职业 · 全阵容 · %s" % PR.SERIES_NAMES[PR.SERIES.find(series)]
	else:
		_title.text = "%02d / %s · %s" % [
			current + 1, PR.STYLE_NAMES[current],
			PR.SERIES_NAMES[PR.SERIES.find(series)]]
	var info := "队伍 %s · 节点 %d · 网格 %d · 枢轴 %d" % [
		PR.TEAM_TAGS[team],
		int(rig.get("node_count", 0)),
		int(rig.get("mesh_count", 0)),
		int(rig.get("pivot_count", 0)),
	]
	var sk: Dictionary = PR.skill_meta(current)
	if lineup:
		info += "\n4 × 3 排列，12 职业同台对照；点底部职业按钮可切回单件"
	elif pose == "attack":
		info += "\n攻击关键帧：%s\n技能：%s —— %s" % [
			PR.attack_meta(current), String(sk["name"]), String(sk["desc"])]
	else:
		info += "\n%s：%s\n技能：%s —— %s" % [
			POSE_NAMES[POSE_KEYS.find(pose)], String(PR.pose_meta().get(pose, "")),
			String(sk["name"]), String(sk["desc"])]
	_sub.text = info
	_team_button.text = "队伍色：%s" % PR.TEAM_TAGS[team]
	_series_button.text = "系列：%s" % PR.SERIES_NAMES[PR.SERIES.find(series)]


func _paint_buttons() -> void:
	for i in _style_buttons.size():
		var b: Button = _style_buttons[i]
		b.modulate = Color(1, 1, 1, 1) if i == current else Color(0.72, 0.76, 0.82, 1)
	for i in _pose_buttons.size():
		var b: Button = _pose_buttons[i]
		b.modulate = Color(1, 1, 1, 1) if POSE_KEYS[i] == pose else Color(0.72, 0.76, 0.82, 1)


## 试听当前职业语音；文件缺失时静默跳过
func _play_voice() -> void:
	if current >= rigs.size():
		return
	var path := PR.voice_event_path(current, "skill", voice_lang)
	if not ResourceLoader.exists(path):
		return
	var s: AudioStream = load(path)
	if s == null:
		return
	_voice_player.stop()
	_voice_player.stream = s
	_voice_player.play()


## 技能表现：元素色扩散光环 + 技能名浮字（与 Arena.skill_burst 同一套色彩参数）
func _spawn_skill_fx() -> void:
	if current >= rigs.size():
		return
	# 清掉上一条技能名，避免连续试招时叠字
	for c in get_children():
		if c is Label3D and String(c.name).begins_with("SkillName"):
			c.visible = false
			c.queue_free()
	var sk: Dictionary = PR.skill_meta(current)
	var col := Color(String(sk["color"]))
	var root: Node3D = rigs[current]["root"]
	var g: Vector3 = root.position + Vector3(0, 10.0, 0)
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 30.0
	tm.outer_radius = 34.0
	tm.rings = 24
	tm.ring_segments = 8
	ring.mesh = tm
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = col
	mm.emission_enabled = true
	mm.emission = col
	mm.emission_energy_multiplier = 2.0
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.material_override = mm
	ring.position = g
	add_child(ring)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(ring, "scale", Vector3(3.2, 1.0, 3.2), 0.7)
	t.tween_property(ring, "position:y", 34.0, 0.7)
	t.tween_property(mm, "albedo_color:a", 0.0, 0.7)
	t.chain().tween_callback(ring.queue_free)
	var lbl := Label3D.new()
	lbl.name = "SkillName"
	lbl.text = String(sk["name"])
	lbl.font = load("res://assets/fonts/NotoSansSC-Regular.otf")
	lbl.font_size = 64
	lbl.pixel_size = 0.15
	lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lbl.shaded = false
	lbl.no_depth_test = true
	lbl.modulate = col
	lbl.outline_size = 18
	lbl.outline_modulate = Color(0.02, 0.02, 0.05, 0.9)
	lbl.position = g + Vector3(-132.0, 56.0, 0)
	add_child(lbl)
	var t2 := create_tween()
	t2.set_parallel(true)
	t2.tween_property(lbl, "position:y", 112.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t2.tween_property(lbl, "modulate:a", 0.0, 0.6).set_delay(0.3)
	t2.chain().tween_callback(lbl.queue_free)


# ------------------------------------------------------------------ 输入

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_A, KEY_LEFT:
			_set_current(current - 1)
		KEY_D, KEY_RIGHT:
			_set_current(current + 1)
		KEY_1:
			_set_pose(0)
		KEY_2:
			_set_pose(1)
		KEY_3:
			_set_pose(2)
		KEY_4:
			_set_pose(3)
		KEY_SPACE:
			_set_pose(2)
		KEY_Q:
			_cycle_team(-1)
		KEY_E:
			_cycle_team(1)
		KEY_S:
			_toggle_series()
		KEY_L:
			_toggle_lineup()
		KEY_R:
			spin_on = not spin_on
		KEY_F12:
			_save_manual()
		KEY_V:
			_play_voice()
		KEY_T:
			voice_lang = "yue" if voice_lang == "zh" else "zh"
			_play_voice()


func _save_manual() -> void:
	var dir := ProjectSettings.globalize_path("res://.screenshots/piece_preview")
	DirAccess.make_dir_recursive_absolute(dir)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := dir.path_join("manual_%s.png" % PR.STYLE_NAMES[current])
	print("[preview] ", path, " -> ", img.save_png(path))


# ------------------------------------------------------------------ 自动截图

func _shot_mode_run() -> void:
	_bar.visible = false
	spin_on = false
	lineup = false
	# 12 职业待机
	for i in PR.STYLE_NAMES.size():
		_set_current(i)
		pose = "idle"
		attack_t = 0.0
		playing = false
		_update_labels()
		rigs[i]["root"].rotation.y = spin
		await _frame_wait(3)
		await _snap("%02d_%s_idle" % [i, PR.STYLE_NAMES[i]])
	# 新增四职业的攻击关键帧：蓄力 / 爆发 / 收势
	for i in [8, 9, 10, 11]:
		_set_current(i)
		rigs[i]["root"].rotation.y = spin
		for frac in [0.30, 0.55, 0.80]:
			pose = "attack"
			attack_t = frac
			playing = false
			_update_labels()
			if frac == 0.55:
				_spawn_skill_fx()
			await _frame_wait(2)
			await _snap("%02d_%s_attack_%02d" % [i, PR.STYLE_NAMES[i], int(frac * 100.0)])
	# 回归：旧职业的挥击与受击仍可用
	_set_current(0)
	pose = "attack"
	attack_t = 0.55
	playing = false
	_update_labels()
	await _frame_wait(2)
	await _snap("00_骑士_attack_55")
	pose = "hit"
	_update_labels()
	await _frame_wait(2)
	await _snap("00_骑士_hit")
	# 回归：跑动姿态（带新配件）与蓝队配色
	_set_current(9)
	pose = "run"
	playing = false
	_update_labels()
	await _frame_wait(3)
	await _snap("09_吟游诗人_run")
	_cycle_team(1)
	_set_current(0)
	await _frame_wait(3)
	await _snap("00_骑士_team_blue")
	_cycle_team(-1)
	# 12 职业同台
	lineup = true
	_update_labels()
	await _frame_wait(4)
	await _snap("lineup")
	# 交互界面全景（含底部按钮）
	lineup = false
	_bar.visible = true
	_set_current(8)
	await _frame_wait(4)
	await _snap("ui_preview")
	# 黏土 Q 版系列：12 职业待机 + 攻击 + 全阵容
	series = "clay"
	_rebuild(team)
	for i in PR.STYLE_NAMES.size():
		_set_current(i)
		pose = "idle"
		attack_t = 0.0
		playing = false
		_update_labels()
		rigs[i]["root"].rotation.y = spin
		await _frame_wait(3)
		await _snap("clay_%02d_%s_idle" % [i, PR.STYLE_NAMES[i]])
	_set_current(10)
	pose = "attack"
	attack_t = 0.55
	playing = false
	_update_labels()
	await _frame_wait(2)
	await _snap("clay_10_忍者_attack_55")
	lineup = true
	_update_labels()
	await _frame_wait(4)
	await _snap("clay_lineup")
	series = "guofeng"
	print("[preview] shots done")
	get_tree().quit()


func _frame_wait(n: int) -> void:
	for k in n:
		await get_tree().process_frame


func _snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var dir := ProjectSettings.globalize_path("res://.screenshots/piece_preview")
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(name + ".png")
	print("[preview] ", path, " -> ", img.save_png(path))
