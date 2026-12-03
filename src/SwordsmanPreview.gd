extends Node3D
## 国风·剑客 新骨架预览台（只用于出图，不接入旧 PiecePreview）
## 运行：godot --path . swordsman_preview.tscn
## 出图：
##   godot --path . --resolution 1100x1400 swordsman_preview.tscn -- --shot=out.png --view=hero
##   godot --path . --resolution 1600x1200 swordsman_preview.tscn -- --shot=sheet.png --view=sheet
## 交互：鼠标左键拖动旋转，滚轮缩放，F12 截图

const SwordsmanRig := preload("res://src/SwordsmanRig.gd")

var _model: Node3D
var _cam: Camera3D
var _yaw := 0.0
var _dist := 1.0
var _drag := false
var _shot_path := ""
var _view := "hero"
var _shot_mode := false
## 可选：加载真实 3D 资产（glb）而不是程序化骨架
var _model_path := ""
## 出图参数：初始朝向、透明背景、模型朝向修正
var _yaw_deg := 30.0
var _alpha_mode := false
var _flip_y := false
var _rot_deg := Vector3.ZERO
## 概念图正面投影贴图（可选）
var _tex_path := ""
var _angles: Array = [0.0, 34.0, 90.0, 180.0]
## 投影参数：设定图脚底 v、石座/靴子高度占比
var _vb := 0.80
var _base_top := 0.175
var _boot_top := 0.215
var _gain := 1.0
## 布光档位：default=现有三点高光，soft=平光（判 albedo 用，避免白袍过曝）
var _light := "default"
## 诊断：把材质换成无光照 albedo，只看 UV 贴图真值
var _unshaded := false
## 不建地台（灰盘/金环/背景板），出验收图必须开，避免把预览地台当成棋子底座
var _no_stage := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a.begins_with("--view="):
			_view = a.substr(7)
		elif a.begins_with("--model="):
			_model_path = a.substr(8)
		elif a.begins_with("--yaw="):
			_yaw_deg = float(a.substr(6))
		elif a.begins_with("--bg="):
			_alpha_mode = a.substr(5) == "alpha"
		elif a == "--flip":
			_flip_y = true
		elif a.begins_with("--rx="):
			_rot_deg.x = float(a.substr(5))
		elif a.begins_with("--ry="):
			_rot_deg.y = float(a.substr(5))
		elif a.begins_with("--rz="):
			_rot_deg.z = float(a.substr(5))
		elif a.begins_with("--tex="):
			_tex_path = a.substr(6)
		elif a.begins_with("--angles="):
			_angles = []
			for s in a.substr(9).split(",", false):
				_angles.append(float(s))
		elif a.begins_with("--vb="):
			_vb = float(a.substr(5))
		elif a.begins_with("--base="):
			_base_top = float(a.substr(7))
		elif a.begins_with("--boot="):
			_boot_top = float(a.substr(7))
		elif a.begins_with("--gain="):
			_gain = float(a.substr(7))
		elif a.begins_with("--light="):
			_light = a.substr(8)
		elif a == "--unshaded":
			_unshaded = true
		elif a == "--nostage":
			_no_stage = true
	_shot_mode = _shot_path != ""
	if _alpha_mode:
		get_viewport().transparent_bg = true
	_build_env()
	if not _no_stage:
		_build_stage()
	if _model_path != "":
		_model = _load_model(_model_path)
	else:
		var rig: Dictionary = SwordsmanRig.build()
		_model = rig["root"]
	if _flip_y:
		_model.rotation.y += PI
	_apply_albedo_fallback(_model, _model_path)
	if _tex_path != "":
		_apply_projection(_model, _tex_path)
	if _unshaded:
		_apply_unshaded(_model)
	add_child(_model)
	_build_camera()
	if _shot_mode:
		_run_shots()


## glTF 内嵌贴图偶尔导入缺失（材质 albedo_texture 为空）时，回落到 pieces_lod 的 2048 母版，
## 保证预览/验收图看到的就是游戏里实际用的那张贴图。
func _apply_albedo_fallback(root: Node3D, model_path: String) -> void:
	if model_path == "":
		return
	var alb := "res://assets/pieces_lod/%s_albedo.png" % model_path.get_file().get_basename()
	if not ResourceLoader.exists(alb):
		return
	var tex: Texture2D = load(alb)
	if tex == null:
		return
	var fixed := 0
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			if (mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV) == 0:
				continue
			var src := mi.get_active_material(s)
			if src is BaseMaterial3D and (src as BaseMaterial3D).albedo_texture != null:
				continue
			var m := StandardMaterial3D.new()
			m.metallic = 0.0
			m.roughness = 0.87
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.albedo_texture = tex
			mi.set_surface_override_material(s, m)
			fixed += 1
	if fixed > 0:
		print("albedo fallback -> ", alb, "  surfs=", fixed)


## 加载 glTF/GLB，并统一到模型高度 156、脚底 y=0、水平居中
func _load_model(path: String) -> Node3D:
	var ps: PackedScene = load(path)
	if ps == null:
		push_error("模型加载失败: " + path)
		return Node3D.new()
	var node: Node3D = ps.instantiate()
	node.rotation_degrees = _rot_deg
	var aabb := _mesh_aabb(node)
	var size := aabb.size
	var target_h := 156.0
	var s := target_h / maxf(size.y, 0.001)
	node.scale = Vector3(s, s, s)
	var c := aabb.get_center()
	node.position = Vector3(-c.x * s, -aabb.position.y * s, -c.z * s)
	print("model aabb=", aabb, " scale=", s, " rot=", _rot_deg)
	return node


func _mesh_aabb(root: Node3D, include_root := true) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var box := mi.mesh.get_aabb()
			var xf := Transform3D.IDENTITY
			var p: Node = mi
			while p != null and p != root:
				if p is Node3D:
					xf = (p as Node3D).transform * xf
				p = p.get_parent()
			if include_root and root is Node3D:
				xf = (root as Node3D).transform * xf
			box = xf * box
			if first:
				out = box
				first = false
			else:
				out = out.merge(box)
	return out


func _apply_projection(root: Node3D, tex_path: String) -> void:
	var sh: Shader = load("res://src/projection_piece.gdshader")
	var tex: Texture2D = load(tex_path)
	if sh == null or tex == null:
		push_error("投影贴图加载失败: " + tex_path)
		return
	var bb := _mesh_aabb(root, false)
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mat := ShaderMaterial.new()
			mat.shader = sh
			mat.set_shader_parameter("front_tex", tex)
			mat.set_shader_parameter("bb_min", bb.position)
			mat.set_shader_parameter("bb_max", bb.end)
			mat.set_shader_parameter("body_v_bottom", _vb)
			mat.set_shader_parameter("base_top", _base_top)
			mat.set_shader_parameter("boot_top", _boot_top)
			mat.set_shader_parameter("albedo_gain", _gain)
			(n as MeshInstance3D).material_override = mat
	print("projection bbox=", bb)


# ------------------------------------------------------------------ 场景

func _apply_unshaded(root: Node3D) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var src := mi.get_active_material(s)
			var tex: Texture2D = null
			if src is BaseMaterial3D:
				tex = (src as BaseMaterial3D).albedo_texture
			var m := StandardMaterial3D.new()
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			if tex != null:
				m.albedo_texture = tex
			else:
				m.albedo_color = Color("808080")
			mi.set_surface_override_material(s, m)


func _build_env() -> void:
	var soft := _light == "soft"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0) if _alpha_mode else Color("0d1017")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("9fb6d6")
	env.ambient_light_energy = 0.95 if soft else 0.62
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.86 if soft else 1.02
	env.glow_enabled = not soft
	env.glow_intensity = 0.22
	env.glow_bloom = 0.03
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var key := DirectionalLight3D.new()
	key.name = "Key"
	key.rotation_degrees = Vector3(-42, -36, 0)
	key.light_color = Color("fff1da")
	key.light_energy = 0.95 if soft else 2.15
	key.shadow_enabled = true
	key.shadow_bias = 0.02
	key.shadow_normal_bias = 1.2
	key.directional_shadow_max_distance = 900.0
	add_child(key)

	var fill := DirectionalLight3D.new()
	fill.name = "Fill"
	fill.rotation_degrees = Vector3(-12, 146, 0)
	fill.light_color = Color("8fb4ff")
	fill.light_energy = 0.18 if soft else 0.50
	add_child(fill)

	var rim_a := DirectionalLight3D.new()
	rim_a.name = "RimA"
	rim_a.rotation_degrees = Vector3(-24, 172, 0)
	rim_a.light_color = Color("ffd7a0")
	rim_a.light_energy = 0.35 if soft else 1.55
	add_child(rim_a)

	var rim_b := DirectionalLight3D.new()
	rim_b.name = "RimB"
	rim_b.rotation_degrees = Vector3(14, -118, 0)
	rim_b.light_color = Color("a8d8ff")
	rim_b.light_energy = 0.22 if _light == "soft" else 0.75
	add_child(rim_b)


func _build_stage() -> void:
	if _alpha_mode:
		return
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(4000, 4000)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("171c25")
	gm.roughness = 0.97
	ground.material_override = gm
	ground.position.y = -0.2
	add_child(ground)

	# 圆形地台：让角色落地，不显得漂在虚空
	var disc := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 92.0
	cm.bottom_radius = 96.0
	cm.height = 5.0
	cm.radial_segments = 64
	disc.mesh = cm
	disc.position.y = -2.6
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color("232a35")
	dm.roughness = 0.86
	dm.metallic = 0.08
	disc.material_override = dm
	add_child(disc)

	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 88.0
	tm.outer_radius = 91.0
	tm.rings = 64
	tm.ring_segments = 8
	ring.mesh = tm
	ring.position.y = -0.4
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color("6b5533")
	rm.metallic = 0.55
	rm.roughness = 0.42
	ring.material_override = rm
	add_child(ring)

	# 背景柔光板：一块巨大的深蓝竖向渐变，拉开层次
	var backdrop := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2600, 2000)
	backdrop.mesh = qm
	backdrop.position = Vector3(0, 420, -620)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_texture = _gradient_tex()
	backdrop.material_override = bm
	add_child(backdrop)


func _gradient_tex() -> ImageTexture:
	var h := 128
	var img := Image.create(4, h, false, Image.FORMAT_RGB8)
	for y in h:
		var t := float(y) / float(h - 1)
		var c := Color("0a0d13").lerp(Color("28354a"), pow(t, 1.7))
		for x in 4:
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _build_camera() -> void:
	_cam = Camera3D.new()
	_cam.name = "Cam"
	_cam.fov = 30.0
	_cam.position = Vector3(0, 118, 360)
	add_child(_cam)
	_cam.look_at(Vector3(0, 86, 0))
	_cam.current = true


# ------------------------------------------------------------------ 出图

func _run_shots() -> void:
	if _view == "sheet":
		await _shot_sheet()
	else:
		await _shot_hero()
	get_tree().quit()


func _shot_hero() -> void:
	_model.rotation.y = deg_to_rad(_yaw_deg)
	await _warm(10)
	var img := get_viewport().get_texture().get_image()
	img.save_png(_shot_path)
	print("saved ", _shot_path, " ", img.get_width(), "x", img.get_height())


func _shot_sheet() -> void:
	var imgs: Array = []
	for a in _angles:
		_model.rotation.y = deg_to_rad(float(a))
		await _warm(4)
		await RenderingServer.frame_post_draw
		imgs.append(get_viewport().get_texture().get_image())
	var w: int = imgs[0].get_width()
	var h: int = imgs[0].get_height()
	var cols := 2
	var rows: int = int(ceil(float(imgs.size()) / float(cols)))
	var cell := Vector2i(w / cols, h / rows)
	var sheet: Image = (imgs[0] as Image).duplicate()
	sheet.fill(Color("0b0e14"))
	for i in imgs.size():
		var im: Image = (imgs[i] as Image).duplicate()
		im.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
		var dst := Vector2i((i % cols) * cell.x, (i / cols) * cell.y)
		sheet.blit_rect(im, Rect2i(Vector2i.ZERO, cell), dst)
	sheet.save_png(_shot_path)
	print("saved ", _shot_path, " ", sheet.get_width(), "x", sheet.get_height())


func _warm(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw


func _save_manual() -> void:
	var img := get_viewport().get_texture().get_image()
	var path := "res://.screenshots/swordsman_manual.png"
	img.save_png(path)
	print("saved ", path)


# ------------------------------------------------------------------ 交互

func _unhandled_input(e: InputEvent) -> void:
	if _shot_mode:
		return
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_dist = clampf(_dist - 0.08, 0.65, 1.6)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_dist = clampf(_dist + 0.08, 0.65, 1.6)
	if e is InputEventMouseMotion and _drag:
		var mm := e as InputEventMouseMotion
		_yaw += mm.relative.x * 0.006
	if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_F12:
		_save_manual()


func _process(_delta: float) -> void:
	if _shot_mode or _model == null:
		return
	_model.rotation.y = _yaw
	var d := 360.0 * _dist
	_cam.position = Vector3(0, 118 + (1.0 - _dist) * 40.0, d)
	_cam.look_at(Vector3(0, 86, 0))
