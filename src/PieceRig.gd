extends RefCounted
## Q 版棋子原型（12 职业）—— 分部件骨架 + 分层材质
## 当前用于 PiecePreview 预览；Arena 仍使用旧棋子，确认造型后再切换。
## 用法：
##   const PR := preload("res://src/PieceRig.gd")
##   var rig := PR.build(0, 0, Color("e0503f"))
##   PR.apply_pose(rig, "idle", 1.2)
##
## 12 职业独立建模，队伍色决定主色，剪影靠头饰与武器区分（造型对齐 cn_*.jpg 中式概念图）：
##   0 剑客=白衣红缘+高马尾+长剑；1 道士=白蓝道袍+发髻+拂尘；
##   2 弓手=绿短袍+抹额马尾+长弓+箭袋；3 帝王=玄色金纹+冕冠+米白披风+玉笏；
##   4 暗器=紫袍银饰+眼罩+铁爪+匕首；5 镖师=蓝白明光甲+圆盾+单刀；
##   6 女将=红金甲+红缨披风+长枪+圆盾；7 机关=青铜圆灯头+琥珀眼+活塞臂；
##   8 丹师=米白红缘+护目镜+葫芦；9 乐师=白发+白青长袍+琵琶；
##   10 影卫=黑忍装+黑长披风+双短刀；11 御龙=深青金边+龙角冠+金龙杖。

const STYLE_NAMES := ["骑士", "法师", "弓手", "国王", "刺客", "守卫", "女武神", "机械兵",
	"炼金术士", "吟游诗人", "忍者", "龙骑士"]
const TEAM_TAGS := ["红", "蓝", "绿", "金"]
## 两套系列：国风（cn_*.jpg 概念图）与黏土 Q 版（哑光黏土质感）
const SERIES := ["guofeng", "clay"]
const SERIES_NAMES := ["国风", "黏土Q版"]
## 每职业的技能展示信息（名称 / 元素色 / 简述），用于预览与棋盘技能提示
## 与 design-demos/pieces/a-cn-kit.html 的十二侠主动技能同名同色
const SKILLS := [
	{"name": "青锋破阵", "color": "ff8a6a", "desc": "本回合移动 +2"},
	{"name": "玄门符箓", "color": "7fc8ff", "desc": "指定对手停一轮"},
	{"name": "百步穿杨", "color": "8fe07a", "desc": "6 格内破盾或击退 2 格"},
	{"name": "天子诏令", "color": "ffd36a", "desc": "本回合额外掷骰一次"},
	{"name": "墨影潜行", "color": "8a8ad8", "desc": "与对手棋子交换位置"},
	{"name": "铁壁押镖", "color": "9fd0ff", "desc": "本队全场获得护盾"},
	{"name": "红缨陷阵", "color": "ff6a5c", "desc": "本回合移动 +3"},
	{"name": "机关逆转", "color": "ffb24a", "desc": "本回合点数翻转"},
	{"name": "九转还魂", "color": "7fe0a0", "desc": "基地棋子直接上起点"},
	{"name": "十面埋伏", "color": "66d8c8", "desc": "对手全体后退并破盾"},
	{"name": "袖里乾坤", "color": "b79cff", "desc": "4 格内两名敌子后退"},
	{"name": "龙吟九霄", "color": "6fd8c0", "desc": "移动 +3 且跳过落点"},
]

## 12 职业语音（assets/audio/voices/cn/<slugs>_<event>_<zh|yue>.wav）
## event：idle / select / skill / hit / capture / win
const VOICE_SLUGS := [
	"jianke", "daoshi", "gongshou", "diwang",
	"anqi", "biaoshi", "nvjiang", "jiguan",
	"danshi", "yueshi", "yingwei", "yulong",
]
const VOICE_EVENTS := ["idle", "select", "skill", "hit", "capture", "win"]
const VOICE_LANGS := ["zh", "yue"]

const HEAD_R := 27.0
const FACE_Z := 25.4


static func build(team: int, kind: int, tc: Color, series := "guofeng", with_base := true) -> Dictionary:
	kind = clampi(kind, 0, STYLE_NAMES.size() - 1)
	series = series if series in SERIES else "guofeng"
	var root := Node3D.new()
	root.name = "PieceRig"
	var m := _materials(tc, kind)
	if series == "clay":
		_clayify(m)
	var rig := {
		"root": root, "team": team, "kind": kind, "mats": m,
		"pivots": {}, "pose": "idle", "series": series,
	}
	if with_base:
		_build_base(root, m)
	var body := _pivot(root, Vector3(0, 52, 0), "Body")
	rig["pivots"]["body"] = body
	_build_limbs(rig, m)
	_build_head(rig, m)
	_build_outfit(rig, m)
	if series == "clay":
		# 黏土 Q 版：头再放大一档，强化软萌比例
		var head: Node3D = rig["pivots"]["head"]
		head.scale = Vector3(1.12, 1.12, 1.12)
	rig["node_count"] = _count_nodes(root)
	rig["mesh_count"] = _count_meshes(root)
	rig["pivot_count"] = (rig["pivots"] as Dictionary).size()
	_store_base(rig)
	apply_pose(rig, "idle", 0.0)
	return rig


# ------------------------------------------------------------------ 材质

static func _mat(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	return m


static var _tex_fabric_n: ImageTexture
static var _tex_fabric_a: ImageTexture
static var _tex_leather_n: ImageTexture
static var _tex_leather_a: ImageTexture
static var _tex_metal_n: ImageTexture
static var _tex_metal_a: ImageTexture
static var _tex_metal_r: ImageTexture


## 布料：关掉镜面高光，再叠一层程序化织物法线/明度噪声，避免纯色塑料片
static func _cloth(albedo: Color) -> StandardMaterial3D:
	var m := _mat(albedo, 0.0, 1.0)
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_apply_fabric(m)
	return m


static func _noise_normal(size: int, freq: float, seed: int, strength: float) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	var h := PackedFloat32Array()
	h.resize(size * size)
	for y in size:
		for x in size:
			h[y * size + x] = n.get_noise_2d(float(x), float(y))
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var xl := h[y * size + posmod(x - 1, size)]
			var xr := h[y * size + posmod(x + 1, size)]
			var yu := h[posmod(y - 1, size) * size + x]
			var yd := h[posmod(y + 1, size) * size + x]
			var v := Vector3((xl - xr) * strength, (yu - yd) * strength, 1.0).normalized()
			img.set_pixel(x, y, Color(v.x * 0.5 + 0.5, v.y * 0.5 + 0.5, v.z * 0.5 + 0.5))
	return ImageTexture.create_from_image(img)


static func _noise_albedo(size: int, freq: float, seed: int, lo: float, hi: float) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed
	n.frequency = freq
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var v := lerpf(lo, hi, 0.5 + n.get_noise_2d(float(x), float(y)) * 0.5)
			img.set_pixel(x, y, Color(v, v, v))
	return ImageTexture.create_from_image(img)


static func _apply_fabric(m: StandardMaterial3D) -> void:
	if _tex_fabric_n == null:
		_tex_fabric_n = _noise_normal(64, 0.20, 11, 1.7)
		_tex_fabric_a = _noise_albedo(64, 0.12, 12, 0.90, 1.0)
	m.albedo_texture = _tex_fabric_a
	m.normal_enabled = true
	m.normal_texture = _tex_fabric_n
	m.normal_scale = 0.55
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.55, 0.55, 0.55)


static func _apply_leather(m: StandardMaterial3D) -> void:
	if _tex_leather_n == null:
		_tex_leather_n = _noise_normal(64, 0.32, 21, 2.2)
		_tex_leather_a = _noise_albedo(64, 0.20, 22, 0.84, 1.0)
	m.albedo_texture = _tex_leather_a
	m.normal_enabled = true
	m.normal_texture = _tex_leather_n
	m.normal_scale = 0.65
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.75, 0.75, 0.75)


static func _apply_metal(m: StandardMaterial3D) -> void:
	if _tex_metal_n == null:
		_tex_metal_n = _noise_normal(64, 0.09, 31, 0.55)
		_tex_metal_a = _noise_albedo(64, 0.16, 32, 0.84, 1.0)
		_tex_metal_r = _noise_albedo(64, 0.11, 33, 0.72, 1.0)
	# 金属也别给纯色：叠一层轻微斑驳的反照率与粗糙度，避免“塑料壳”
	m.albedo_texture = _tex_metal_a
	m.roughness_texture = _tex_metal_r
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE
	m.normal_enabled = true
	m.normal_texture = _tex_metal_n
	m.normal_scale = 0.35
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.35, 0.35, 0.35)


static func _rim(m: StandardMaterial3D, amount: float, tint := 0.18) -> void:
	m.rim_enabled = true
	m.rim = amount
	m.rim_tint = tint


static func _glow(c: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	return m


## 药水瓶：半透明 + 自发光，小尺寸下也能读出液体颜色
static func _potion(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, 0.86)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.16
	m.metallic_specular = 0.7
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.1
	return m


static func _materials(tc: Color, kind: int) -> Dictionary:
	var m := {}
	# 皮肤：粗糙度高、镜面弱，边缘一圈很淡的 rim
	m["skin"] = _mat(Color("ffd6bd"), 0.0, 0.68)
	m["skin"].metallic_specular = 0.32
	_rim(m["skin"], 0.14, 0.24)
	m["skin_dark"] = _mat(Color("e0a68c"), 0.0, 0.72)
	# 布料：无镜面高光
	m["cloth"] = _cloth(tc)
	m["cloth_dark"] = _cloth(tc.darkened(0.40))
	m["cloth_light"] = _cloth(tc.lightened(0.24))
	# 金属：高金属度但不做镜面地板，粗糙度 0.44 读成“磨砂盔甲”
	m["metal"] = _mat(tc.darkened(0.12), 0.72, 0.44)
	_rim(m["metal"], 0.28, 0.30)
	_apply_metal(m["metal"])
	m["steel"] = _mat(Color("c8d2e0"), 0.78, 0.38)
	_rim(m["steel"], 0.18, 0.22)
	_apply_metal(m["steel"])
	m["gold"] = _mat(Color("dfae4a"), 0.86, 0.32)
	_rim(m["gold"], 0.22, 0.26)
	_apply_metal(m["gold"])
	m["dark"] = _mat(Color("252c36"), 0.35, 0.58)
	# 皮革：介于布和金属之间，带颗粒
	m["leather"] = _mat(Color("6a482c"), 0.02, 0.78)
	_apply_leather(m["leather"])
	m["leather_dark"] = _mat(Color("3f2a18"), 0.02, 0.82)
	_apply_leather(m["leather_dark"])
	m["ivory"] = _cloth(Color("f0e6d2"))
	m["white"] = _cloth(Color("f2efe6"))
	m["under"] = _cloth(Color("2a303a"))
	m["wood"] = _mat(Color("5a3a22"), 0.02, 0.80)
	_apply_leather(m["wood"])
	# 中式职业色板：内衬 / 绑带 / 青铜 / 银 / 玉 / 琥珀 / 青 / 紫 / 红 / 绿 / 蓝
	m["hood"] = _cloth(Color("23262e"))
	m["wrap"] = _cloth(Color("e6dfcc"))
	m["brass"] = _mat(Color("c8973f"), 0.82, 0.34)
	_rim(m["brass"], 0.20, 0.24)
	_apply_metal(m["brass"])
	m["bronze"] = _mat(Color("9a6a38"), 0.42, 0.58)
	_rim(m["bronze"], 0.22, 0.26)
	_apply_metal(m["bronze"])
	m["silver"] = _mat(Color("c4ccd8"), 0.50, 0.46)
	_rim(m["silver"], 0.18, 0.22)
	_apply_metal(m["silver"])
	m["jade"] = _mat(Color("6fcf9e"), 0.10, 0.30)
	m["jade"].emission_enabled = true
	m["jade"].emission = Color("3f9f70")
	m["jade"].emission_energy_multiplier = 0.55
	m["amber"] = _glow(Color("ffb24a"), 1.5)
	m["teal"] = _cloth(Color("3f8f84"))
	m["teal_dark"] = _cloth(Color("245a55"))
	m["purple"] = _cloth(Color("5f4685"))
	m["purple_dark"] = _cloth(Color("3c2a55"))
	m["red"] = _cloth(Color("b63a38"))
	m["red_dark"] = _cloth(Color("7e2626"))
	m["green"] = _cloth(Color("5f8a48"))
	m["green_dark"] = _cloth(Color("3f5f30"))
	m["blue"] = _cloth(Color("3f6fa0"))
	m["blue_light"] = _cloth(Color("a0c4dc"))
	m["black"] = _cloth(Color("1d1f26"))
	m["cream"] = _cloth(Color("f0e8d6"))
	m["white"] = _cloth(Color("f4f2ea"))
	m["team"] = _cloth(tc)
	m["team_dark"] = _cloth(tc.darkened(0.45))
	m["wing"] = _cloth(tc.darkened(0.52))
	m["glass_g"] = _potion(Color("5ce08a"))
	m["glass_v"] = _potion(Color("a07cff"))
	m["glass_o"] = _potion(Color("ffa648"))
	# 头发：概念图里绝大多数是黑发，只有乐师是白发
	var hair := Color("1b1d24")
	if kind == 9:
		hair = Color("eceff2")
	m["hair"] = _mat(hair, 0.0, 0.56)
	m["hair"].metallic_specular = 0.42
	_rim(m["hair"], 0.18, 0.20)
	m["hair_light"] = _mat(hair.lightened(0.16), 0.0, 0.52)
	# 五官：深棕瞳色，更贴近概念图
	m["eye_white"] = _mat(Color("fbfdff"), 0.0, 0.35)
	m["iris"] = _mat(Color("5a3a2a"), 0.0, 0.30)
	m["pupil"] = _mat(Color("141a22"), 0.0, 0.30)
	m["highlight"] = _glow(Color("ffffff"), 0.7)
	m["lash"] = _mat(Color("2a1f22"), 0.0, 0.55)
	m["mouth"] = _mat(Color("a8565a"), 0.0, 0.62)
	m["blush"] = _mat(Color("ffb0ba"), 0.0, 0.80)
	# 发光件
	m["glow"] = _glow(tc.lightened(0.25), 1.8)
	m["jewel"] = _glow(tc.lightened(0.10), 1.2)
	m["ring"] = _glow(tc, 1.1)
	# 翎羽 / 飘带颜色
	var plume_col := Color("f4ede0")
	match kind:
		0, 6:
			plume_col = Color("c83a3a")
		9:
			plume_col = Color("5fc0b0")
		11:
			plume_col = Color("e8c46a")
		10:
			plume_col = Color("23262e")
	m["plume"] = _cloth(plume_col)
	# 按职业分配服装主色：先给所有部位一个默认色，再按职业覆盖
	m["robe"] = m["cream"]
	m["robe_dark"] = m["black"]
	m["robe_light"] = m["white"]
	m["trim"] = m["gold"]
	m["cape"] = m["cloth_dark"]
	m["sash"] = m["team"]
	match kind:
		0:
			m["robe"] = m["cream"]
			m["robe_dark"] = m["red_dark"]
			m["robe_light"] = m["white"]
			m["trim"] = m["red"]
			m["cape"] = m["red"]
		1:
			m["robe"] = m["white"]
			m["robe_dark"] = m["blue"]
			m["robe_light"] = m["blue_light"]
			m["trim"] = m["blue"]
			m["cape"] = m["blue_light"]
		2:
			m["robe"] = m["green"]
			m["robe_dark"] = m["green_dark"]
			m["robe_light"] = m["cream"]
			m["trim"] = m["cream"]
			m["cape"] = m["green_dark"]
		3:
			m["robe"] = m["black"]
			m["robe_dark"] = m["black"]
			m["robe_light"] = m["gold"]
			m["trim"] = m["gold"]
			m["cape"] = m["black"]
		4:
			m["robe"] = m["purple"]
			m["robe_dark"] = m["purple_dark"]
			m["robe_light"] = m["silver"]
			m["trim"] = m["silver"]
			m["cape"] = m["purple_dark"]
		5:
			m["robe"] = m["blue"]
			m["robe_dark"] = m["blue"]
			m["robe_light"] = m["white"]
			m["trim"] = m["silver"]
			m["cape"] = m["blue"]
		6:
			m["robe"] = m["red"]
			m["robe_dark"] = m["red_dark"]
			m["robe_light"] = m["gold"]
			m["trim"] = m["gold"]
			m["cape"] = m["red_dark"]
		7:
			m["robe"] = m["bronze"]
			m["robe_dark"] = m["dark"]
			m["robe_light"] = m["brass"]
			m["trim"] = m["gold"]
			m["cape"] = m["dark"]
		8:
			m["robe"] = m["cream"]
			m["robe_dark"] = m["red_dark"]
			m["robe_light"] = m["white"]
			m["trim"] = m["red"]
			m["cape"] = m["red_dark"]
		9:
			m["robe"] = m["white"]
			m["robe_dark"] = m["teal_dark"]
			m["robe_light"] = m["teal"]
			m["trim"] = m["teal"]
			m["cape"] = m["teal"]
		10:
			m["robe"] = m["black"]
			m["robe_dark"] = m["under"]
			m["robe_light"] = m["dark"]
			m["trim"] = m["silver"]
			m["cape"] = m["black"]
		11:
			m["robe"] = m["teal_dark"]
			m["robe_dark"] = m["black"]
			m["robe_light"] = m["teal"]
			m["trim"] = m["gold"]
			m["cape"] = m["teal"]
	# 四肢通用：袖子跟袍色，手露肤，靴子深皮革
	m["tunic"] = m["robe"]
	m["sleeve"] = m["robe"]
	m["glove"] = m["skin"]
	m["leg"] = m["robe_dark"]
	m["boot"] = m["leather_dark"]
	# 束腰按职业配色；队伍色只留在底座光环，避免每人腰上顶一块队伍色
	match kind:
		0:
			m["sash"] = m["red"]
		1:
			m["sash"] = m["blue"]
		2:
			m["sash"] = m["leather_dark"]
		3:
			m["sash"] = m["gold"]
		4:
			m["sash"] = m["silver"]
		5:
			m["sash"] = m["white"]
		6:
			m["sash"] = m["gold"]
		7:
			m["sash"] = m["brass"]
		8:
			m["sash"] = m["red"]
		9:
			m["sash"] = m["teal"]
		10:
			m["sash"] = m["black"]
		11:
			m["sash"] = m["gold"]
	return m


## 黏土系列：去掉布纹/金属噪声与镜面，统一成哑光、微暖、色彩更干净的黏土
static func _clayify(m: Dictionary) -> void:
	var done := {}
	for key in m:
		var mat: Material = m[key]
		if not (mat is StandardMaterial3D):
			continue
		if done.has(mat):
			continue
		done[mat] = true
		var sm: StandardMaterial3D = mat
		# 发光件/药水保持原样
		if sm.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
			continue
		sm.albedo_texture = null
		sm.roughness_texture = null
		sm.normal_enabled = false
		sm.normal_texture = null
		sm.uv1_triplanar = false
		sm.uv1_scale = Vector3.ONE
		sm.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		sm.rim_enabled = false
		sm.metallic = 0.0
		sm.metallic_specular = 0.10
		sm.roughness = clampf(sm.roughness + 0.18, 0.0, 0.96)
		# 颜色只做轻微暖化，保留黏土的饱和度，避免整只棋子发白发纸
		var c: Color = sm.albedo_color
		c = c.lerp(Color("f2e7d8"), 0.03)
		c = c.lightened(0.02)
		c.s = clampf(c.s * 1.04, 0.0, 1.0)
		sm.albedo_color = c
		if sm.emission_enabled:
			sm.emission = sm.emission.lerp(c, 0.35)
			sm.emission_energy_multiplier *= 0.75


# ------------------------------------------------------------------ 网格工具

static func _sphere(r: float, seg := 24, rings := 12) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = seg
	s.rings = rings
	return s


static func _capsule(r: float, h: float, seg := 16) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = maxf(h, r * 2.0 + 0.1)
	c.radial_segments = seg
	c.rings = 6
	return c


static func _cyl(rt: float, rb: float, h: float, seg := 24) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = rt
	c.bottom_radius = rb
	c.height = h
	c.radial_segments = seg
	return c


static func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


static func _torus(inner: float, outer: float, rings := 28, seg := 8) -> TorusMesh:
	var t := TorusMesh.new()
	t.inner_radius = inner
	t.outer_radius = outer
	t.rings = rings
	t.ring_segments = seg
	return t


static func _pivot(parent: Node3D, pos: Vector3, nm: String) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	n.position = pos
	parent.add_child(n)
	return n


static func _mi(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material,
		rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count_nodes(ch)
	return c


static func _count_meshes(n: Node) -> int:
	var c := 1 if n is MeshInstance3D else 0
	for ch in n.get_children():
		c += _count_meshes(ch)
	return c


# ------------------------------------------------------------------ 底座 / 身体

static func _build_base(root: Node3D, m: Dictionary) -> void:
	_mi(root, _cyl(46.0, 48.0, 6.0, 32), Vector3(0, 3, 0), m["dark"])
	_mi(root, _cyl(40.0, 41.0, 2.4, 32), Vector3(0, 7.2, 0), m["metal"])
	_mi(root, _torus(36.0, 44.0, 36, 10), Vector3(0, 8.0, 0), m["ring"])


static func _build_limbs(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	# 胯：加宽，避免“大头小身”
	_mi(body, _sphere(19.0, 20, 10), Vector3(0, 2, 0), m["cloth_dark"],
		Vector3.ZERO, Vector3(1.25, 0.80, 1.05))
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		# 腿：髋 → 膝 → 靴
		var leg := _pivot(body, Vector3(12.0 * sd, 0, 0), "Leg_" + side)
		rig["pivots"]["leg_" + side] = leg
		_mi(leg, _sphere(8.5, 16, 8), Vector3.ZERO, m["leg"])
		_mi(leg, _capsule(8.0, 24.0), Vector3(0, -12, 0), m["leg"])
		var knee := _pivot(leg, Vector3(0, -24, 0), "Knee_" + side)
		rig["pivots"]["knee_" + side] = knee
		_mi(knee, _sphere(7.5, 16, 8), Vector3.ZERO, m["leg"])
		_mi(knee, _capsule(7.0, 20.0), Vector3(0, -10, 0), m["leg"])
		_mi(knee, _box(Vector3(15.0, 10.0, 23.0)), Vector3(0, -17, 3.0), m["boot"])
		_mi(knee, _sphere(7.0, 14, 7), Vector3(0, -19, 11.0), m["boot"],
			Vector3.ZERO, Vector3(1.0, 0.7, 1.15))
		# 手臂：肩 → 肘 → 手
		var arm := _pivot(body, Vector3(25.0 * sd, 35, 0), "Arm_" + side)
		rig["pivots"]["arm_" + side] = arm
		_mi(arm, _sphere(9.0, 16, 8), Vector3.ZERO, m["sleeve"])
		_mi(arm, _capsule(7.5, 20.0), Vector3(0, -10, 0), m["sleeve"])
		var elbow := _pivot(arm, Vector3(0, -20, 0), "Elbow_" + side)
		rig["pivots"]["elbow_" + side] = elbow
		_mi(elbow, _sphere(6.8, 14, 7), Vector3.ZERO, m["sleeve"])
		_mi(elbow, _capsule(6.2, 18.0), Vector3(0, -9, 0), m["sleeve"])
		_mi(elbow, _sphere(6.4, 16, 8), Vector3(0, -19, 0), m["glove"])
	# 躯干：上窄下宽
	_mi(body, _cyl(21.0, 28.0, 42.0, 28), Vector3(0, 21, 0), m["tunic"])
	# 脖子
	_mi(body, _cyl(7.0, 8.0, 10.0, 14), Vector3(0, 43, 0), m["skin"])


static func _build_head(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	var kind := int(rig["kind"])
	var head := _pivot(body, Vector3(0, 45, 0), "Head")
	rig["pivots"]["head"] = head
	# 机械兵没有血肉头部，跳过通用皮肤球，否则会把方头机关整个包住
	if kind != 7:
		_mi(head, _sphere(HEAD_R, 32, 18), Vector3(0, 28, 0), m["skin"],
			Vector3.ZERO, Vector3(1.0, 1.03, 0.96))
	match kind:
		0:
			_swordsman_head(rig, m)
		1:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_taoist_topknot(rig, m)
		2:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_archer_headband(rig, m)
		3:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_emperor_crown(rig, m)
		4:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_rogue_patch(rig, m)
		5:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_escort_headband(rig, m)
		6:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_general_helm(rig, m)
		7:
			_mech_head(rig, m)
		8:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_alchemist_goggles(rig, m)
		9:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_musician_hairpin(rig, m)
		10:
			_face(rig, m)
			_shadow_head(rig, m)
		11:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_dragon_crown(rig, m)
		_:
			_face(rig, m)
			_hair(rig, m, m["hair"])
			_emperor_crown(rig, m)


static func _face(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	for sd in [-1.0, 1.0]:
		# 眼白 / 虹膜 / 瞳孔 / 高光 + 上眼线：五层，近看有动漫眼睛的层次
		_mi(head, _sphere(6.6, 20, 10), Vector3(10.5 * sd, 23.5, FACE_Z - 0.5),
			m["eye_white"], Vector3.ZERO, Vector3(1.0, 1.22, 0.38))
		_mi(head, _sphere(4.1, 18, 9), Vector3(10.5 * sd, 23.0, FACE_Z + 2.1),
			m["iris"], Vector3.ZERO, Vector3(1.0, 1.10, 0.46))
		_mi(head, _sphere(2.0, 12, 6), Vector3(10.5 * sd, 22.9, FACE_Z + 3.2),
			m["pupil"], Vector3.ZERO, Vector3(1.0, 1.10, 0.42))
		_mi(head, _sphere(1.45, 8, 4), Vector3(10.5 * sd - 1.5 * sd, 25.2, FACE_Z + 3.7),
			m["highlight"])
		_mi(head, _box(Vector3(13.5, 1.6, 1.6)), Vector3(10.5 * sd, 29.4, FACE_Z + 1.2),
			m["lash"], Vector3(0, 0, 0.10 * sd))
		# 眉：细一点、颜色更浅，避免凶相
		_mi(head, _box(Vector3(8.0, 1.4, 1.4)), Vector3(10.5 * sd, 32.4, FACE_Z + 0.9),
			m["hair_light"], Vector3(0, 0, -0.05 * sd))
		# 腮红
		_mi(head, _sphere(3.2, 12, 6), Vector3(18.5 * sd, 15.0, 23.2),
			m["blush"], Vector3.ZERO, Vector3(1.2, 0.55, 0.30))
	# 鼻子
	_mi(head, _sphere(1.4, 10, 5), Vector3(0, 17.5, FACE_Z + 1.9), m["skin_dark"])
	# 嘴：中线 + 两侧上挑
	_mi(head, _box(Vector3(4.8, 1.2, 1.0)), Vector3(0, 11.2, FACE_Z + 1.7), m["mouth"])
	_mi(head, _box(Vector3(2.4, 1.1, 1.0)), Vector3(-3.4, 11.9, FACE_Z + 1.7),
		m["mouth"], Vector3(0, 0, 0.55))
	_mi(head, _box(Vector3(2.4, 1.1, 1.0)), Vector3(3.4, 11.9, FACE_Z + 1.7),
		m["mouth"], Vector3(0, 0, -0.55))


static func _hair(rig: Dictionary, _m: Dictionary, hair_mat: Material) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 后脑发团（不挡脸）
	_mi(head, _sphere(28.0, 24, 12), Vector3(0, 27, -15), hair_mat,
		Vector3.ZERO, Vector3(1.0, 0.95, 0.68))
	# 头顶发盖：压到眉毛以上
	_mi(head, _sphere(28.0, 24, 12), Vector3(0, 44, -2), hair_mat,
		Vector3.ZERO, Vector3(1.03, 0.42, 1.0))
	# 刘海：四缕错落的发片，最低点停在眉毛上方
	for i in 4:
		var x := -18.0 + float(i) * 12.0
		_mi(head, _sphere(6.4, 14, 7), Vector3(x, 40.0 - absf(x) * 0.03, 19.5), hair_mat,
			Vector3(0.20, 0.0, -0.10 + 0.06 * float(i)),
			Vector3(1.0, 1.15, 0.65))
	# 鬓角：贴脸侧后方，不盖眼睛
	for sd in [-1.0, 1.0]:
		_mi(head, _capsule(3.2, 16.0, 12), Vector3(27.0 * sd, 18, 2), hair_mat,
			Vector3(0.04, 0, 0.10 * sd))


## 马尾/发束：发带 + 四节渐细发束，绕到脑后向上翘
static func _ponytail(rig: Dictionary, m: Dictionary, base: Vector3, tilt: float,
		length: float, hair_mat: Material) -> void:
	var head: Node3D = rig["pivots"]["head"]
	var pt := _pivot(head, base, "Ponytail")
	rig["pivots"]["ponytail"] = pt
	pt.rotation.x = tilt
	_mi(pt, _torus(6.0, 8.4, 16, 6), Vector3.ZERO, m["trim"], Vector3(PI * 0.5, 0, 0))
	var n := 4
	for i in n:
		var t := float(i) / float(n)
		var r := lerpf(7.2, 2.6, t)
		var y := 6.0 + t * length
		_mi(pt, _capsule(r, 15.0, 12), Vector3(0, y, -t * 5.0), hair_mat)
	_mi(pt, _sphere(3.0, 12, 6), Vector3(0, 6.0 + length + 5.0, -5.0), hair_mat)


# ------------------------------------------------------------------ 角色头部

## 剑客：露脸 + 黑发高马尾 + 红发带，白衣红缘
static func _swordsman_head(rig: Dictionary, m: Dictionary) -> void:
	_face(rig, m)
	_hair(rig, m, m["hair"])
	var head: Node3D = rig["pivots"]["head"]
	# 两侧长鬓，盖住耳根
	for sd in [-1.0, 1.0]:
		_mi(head, _capsule(4.2, 26.0, 12), Vector3(25.0 * sd, 22, 2), m["hair"],
			Vector3(0.04, 0, 0.10 * sd))
	_ponytail(rig, m, Vector3(0, 57, -10), -0.90, 46.0, m["hair"])
	# 发带结与两条垂带
	_mi(head, _sphere(4.0, 12, 6), Vector3(0, 50, -20), m["plume"])
	for sd in [-1.0, 1.0]:
		_mi(head, _capsule(2.4, 22.0, 8), Vector3(5.0 * sd, 40, -24), m["plume"],
			Vector3(-0.35, 0, 0.18 * sd))


## 道士：黑发高髻 + 玉簪 + 蓝色发带，不再戴西式尖帽
static func _taoist_topknot(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 发髻底座
	_mi(head, _sphere(12.0, 18, 9), Vector3(0, 56, -3), m["hair"],
		Vector3.ZERO, Vector3(1.0, 0.85, 0.95))
	_mi(head, _torus(9.0, 12.0, 20, 6), Vector3(0, 51, -3), m["trim"],
		Vector3(PI * 0.5, 0, 0))
	# 发髻顶
	_mi(head, _sphere(7.2, 16, 8), Vector3(0, 66, -4), m["hair"])
	# 玉簪：横穿发髻，两端露头
	_mi(head, _cyl(1.5, 1.5, 34.0, 8), Vector3(0, 64, -4), m["jade"],
		Vector3(0, 0, PI * 0.5))
	_mi(head, _sphere(2.6, 10, 5), Vector3(17.0, 64, -4), m["jade"])
	# 垂在耳前的两缕发丝
	for sd in [-1.0, 1.0]:
		_mi(head, _capsule(3.6, 24.0, 10), Vector3(24.0 * sd, 20, 5), m["hair"],
			Vector3(0.05, 0, 0.12 * sd))


## 弓手：黑发中马尾 + 绿色抹额，去掉兜帽
static func _archer_headband(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 抹额：略压眉上，前额一枚小玉扣
	_mi(head, _torus(25.2, 28.4, 32, 8), Vector3(0, 36.5, 0), m["green"],
		Vector3(PI * 0.5, 0, 0))
	_mi(head, _sphere(3.4, 12, 6), Vector3(0, 36.5, 25.0), m["cream"])
	_ponytail(rig, m, Vector3(0, 48, -20), -1.05, 34.0, m["hair"])
	# 两侧碎发
	for sd in [-1.0, 1.0]:
		_mi(head, _capsule(3.6, 20.0, 10), Vector3(24.0 * sd, 24, 4), m["hair"],
			Vector3(0.06, 0, 0.10 * sd))


## 帝王：冕冠 + 两侧垂珠 + 金冠带，保留黑发清秀面容
static func _emperor_crown(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 冠带：贴发顶的金箍
	_mi(head, _cyl(22.0, 23.0, 6.0, 24), Vector3(0, 55, 0), m["gold"])
	_mi(head, _torus(21.0, 23.0, 28, 6), Vector3(0, 57.5, 0), m["jade"])
	# 冕板：扁平圆盘（不是方板），略向前倾
	var board := _mi(head, _cyl(27.0, 24.0, 4.0, 28), Vector3(0, 63.0, -2.0), m["black"],
		Vector3(-0.10, 0, 0))
	_mi(head, _torus(23.5, 26.5, 32, 6), Vector3(0, 64.6, -2.0), m["gold"],
		Vector3(-0.10, 0, 0))
	board.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 两侧垂珠：金珠 + 玉珠交替，到下颌高度
	for sd in [-1.0, 1.0]:
		for k in 3:
			for j in 3:
				var bead: Material = m["gold"] if (j % 2 == 0) else m["jade"]
				_mi(head, _sphere(1.9, 10, 5),
					Vector3((16.0 + float(k) * 5.0) * sd, 57.0 - float(j) * 5.4, 12.0),
					bead)
	# 额前正中的玉饰
	_mi(head, _sphere(3.2, 12, 6), Vector3(0, 56.0, 21.5), m["jade"])


## 暗器：黑发侧披 + 单眼镜面 + 银护颊，紫衣
static func _rogue_patch(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 侧披长发：从右鬓垂到肩前
	for k in 4:
		_mi(head, _capsule(4.6 - float(k) * 0.5, 20.0, 10),
			Vector3(24.0, 26.0 - float(k) * 10.0, 6.0 + float(k) * 2.0), m["hair"],
			Vector3(0.05, 0, 0.10))
	# 左眼金属眼罩：银片 + 皮带
	_mi(head, _sphere(9.0, 18, 9), Vector3(-10.5, 24.5, 24.0), m["silver"],
		Vector3.ZERO, Vector3(1.0, 1.15, 0.30))
	_mi(head, _torus(24.0, 27.0, 32, 6), Vector3(0, 32, 0), m["leather_dark"],
		Vector3(PI * 0.5, 0, 0))
	_mi(head, _sphere(2.2, 10, 5), Vector3(-10.5, 24.5, 27.0), m["jewel"])
	# 右侧银护颊
	_mi(head, _sphere(6.0, 14, 7), Vector3(21.0, 16.0, 16.0), m["silver"],
		Vector3.ZERO, Vector3(0.7, 1.1, 0.5))


## 镖师：蓝白甲 + 抹额 + 小发髻，露脸
static func _escort_headband(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 蓝色抹额，前额一枚银扣
	_mi(head, _torus(25.2, 28.6, 32, 8), Vector3(0, 36.5, 0), m["blue"],
		Vector3(PI * 0.5, 0, 0))
	_mi(head, _sphere(3.6, 12, 6), Vector3(0, 36.5, 25.2), m["silver"])
	# 顶髻
	_mi(head, _sphere(9.0, 16, 8), Vector3(0, 60, -3), m["hair"],
		Vector3.ZERO, Vector3(1.0, 0.80, 0.95))
	_mi(head, _torus(7.0, 9.4, 18, 6), Vector3(0, 55.5, -3), m["silver"],
		Vector3(PI * 0.5, 0, 0))
	# 两侧鬓发
	for sd in [-1.0, 1.0]:
		_mi(head, _capsule(3.6, 20.0, 10), Vector3(24.5 * sd, 23, 3), m["hair"],
			Vector3(0.05, 0, 0.10 * sd))


## 女将：红漆金边半盔 + 红缨 + 双侧红飘带，露脸
static func _general_helm(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 红漆半盔：只盖头顶后侧，保留黑发与脸
	_mi(head, _sphere(28.8, 26, 14), Vector3(0, 40, -5), m["red_dark"],
		Vector3.ZERO, Vector3(1.0, 0.60, 0.95))
	_mi(head, _torus(25.0, 28.2, 32, 8), Vector3(0, 44.0, -3), m["gold"])
	_mi(head, _sphere(8.0, 16, 8), Vector3(0, 47.0, 18.0), m["gold"],
		Vector3.ZERO, Vector3(1.2, 0.55, 0.5))
	_mi(head, _sphere(2.6, 10, 5), Vector3(0, 47.0, 22.0), m["jewel"])
	# 双耳侧红飘带：向上翘起的两条
	for sd in [-1.0, 1.0]:
		_mi(head, _capsule(3.6, 34.0, 10), Vector3(27.0 * sd, 50.0, -4.0), m["plume"],
			Vector3(-0.20, 0, 0.42 * sd), Vector3(0.8, 1.0, 0.35))
	# 盔顶红缨
	var plume := _pivot(head, Vector3(0, 48.0, -2.0), "Plume")
	rig["pivots"]["plume"] = plume
	_mi(plume, _cyl(1.8, 4.4, 12.0, 10), Vector3(0, 4.0, 0), m["gold"])
	for k in 3:
		_mi(plume, _capsule(4.2, 28.0, 10), Vector3(-4.0 + float(k) * 4.0, 18.0, -2.0),
			m["plume"], Vector3(-0.45, 0, 0.08 * float(k - 1)),
			Vector3(0.8, 1.0, 0.35))
	# 额前发丝
	for i in 3:
		_mi(head, _sphere(5.4, 12, 6), Vector3(-11.0 + float(i) * 11.0, 33.0, 24.0),
			m["hair"], Vector3(0.16, 0, -0.08 + 0.08 * float(i)), Vector3(1.1, 0.60, 0.55))


## 机关：青铜圆灯头 + 琥珀独眼 + 铜箍，不再用方头
static func _mech_head(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 圆形灯罩头
	_mi(head, _sphere(26.5, 28, 16), Vector3(0, 28, 0), m["bronze"],
		Vector3.ZERO, Vector3(1.0, 1.06, 1.0))
	# 上下铜箍
	_mi(head, _torus(24.0, 27.0, 32, 8), Vector3(0, 15.0, 0), m["brass"])
	_mi(head, _torus(24.0, 27.0, 32, 8), Vector3(0, 41.0, 0), m["brass"])
	# 正面圆镜：深色圈 + 琥珀独眼
	_mi(head, _cyl(14.0, 14.0, 3.0, 24), Vector3(0, 28.0, 23.6), m["dark"],
		Vector3(PI * 0.5, 0, 0))
	_mi(head, _cyl(9.6, 9.6, 2.0, 24), Vector3(0, 28.0, 25.4), m["amber"],
		Vector3(PI * 0.5, 0, 0))
	_mi(head, _torus(9.6, 12.6, 24, 7), Vector3(0, 28.0, 25.8), m["brass"],
		Vector3(PI * 0.5, 0, 0))
	# 嘴部栅格：三道横向铜条
	for k in 3:
		_mi(head, _cyl(2.2, 2.2, 14.0, 8), Vector3(0, 12.0 + float(k) * 4.0, 20.0), m["brass"],
			Vector3(0, 0, PI * 0.5))
	# 顶部提环
	_mi(head, _torus(7.0, 9.5, 20, 6), Vector3(0, 52.0, 0), m["brass"],
		Vector3(PI * 0.5, 0, 0))
	# 两侧旋钮
	for sd in [-1.0, 1.0]:
		_mi(head, _sphere(4.6, 14, 7), Vector3(25.0 * sd, 30.0, 0), m["brass"])
		_mi(head, _cyl(2.0, 2.0, 6.0, 8), Vector3(28.0 * sd, 30.0, 0), m["dark"],
			Vector3(0, 0, PI * 0.5))
	# 头顶小天线（保留极简，不做方盒）
	var ant := _pivot(head, Vector3(0, 56.0, -8.0), "Antenna")
	rig["pivots"]["antenna"] = ant
	_mi(ant, _cyl(1.0, 1.8, 14.0, 8), Vector3(0, 7.0, 0), m["brass"])
	_mi(ant, _sphere(3.0, 10, 5), Vector3(0, 15.0, 0), m["amber"])


## 炼金术士：乱发 + 额上护目镜 + 皮带
static func _alchemist_goggles(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 头顶乱翘发丝
	for i in 3:
		_mi(head, _sphere(5.4, 12, 6), Vector3(-8.0 + float(i) * 8.0, 51.0, -2.0 + float(i) * 2.0),
			m["hair"], Vector3(0.2, 0, 0.3 - 0.3 * float(i)), Vector3(1.0, 1.3, 0.8))
	# 额头皮带
	_mi(head, _box(Vector3(40.0, 5.0, 2.0)), Vector3(0, 41.5, 25.5), m["leather_dark"])
	# 双镜片：黄铜圈 + 绿色玻璃（前移到额头表面之外）
	for sd in [-1.0, 1.0]:
		_mi(head, _torus(5.4, 8.0, 20, 7), Vector3(9.5 * sd, 42.0, 27.0), m["brass"],
			Vector3(PI * 0.5, 0, 0))
		_mi(head, _cyl(5.2, 5.2, 1.4, 16), Vector3(9.5 * sd, 42.0, 27.8), m["teal_dark"],
			Vector3(PI * 0.5, 0, 0))
	# 镜桥
	_mi(head, _box(Vector3(8.0, 2.2, 2.0)), Vector3(0, 42.0, 27.2), m["brass"])
	# 一边镜片挂小瓶
	_mi(head, _sphere(2.6, 10, 5), Vector3(17.0, 35.0, 22.0), m["glass_v"])


## 乐师：白发 + 玉簪发髻 + 垂到腰间的长发，去掉贝雷帽
static func _musician_hairpin(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 长发：四缕从后脑垂到腰际
	for i in 4:
		var x := -13.0 + float(i) * 8.6
		_mi(head, _capsule(4.2, 44.0, 10), Vector3(x, 8.0, -20.0), m["hair"],
			Vector3(0.10, 0, 0.04 * float(i - 1)), Vector3(1.0, 1.2, 0.8))
	# 发髻 + 青玉簪
	_mi(head, _sphere(10.0, 16, 8), Vector3(0, 57, -4), m["hair"],
		Vector3.ZERO, Vector3(1.0, 0.82, 0.95))
	_mi(head, _cyl(1.3, 1.3, 30.0, 8), Vector3(0, 57, -4), m["jade"],
		Vector3(0, 0, PI * 0.5))
	_mi(head, _sphere(2.4, 10, 5), Vector3(15.0, 57, -4), m["jade"])
	_mi(head, _sphere(2.4, 10, 5), Vector3(-15.0, 57, -4), m["teal"])
	# 垂带
	for sd in [-1.0, 1.0]:
		_mi(head, _capsule(2.2, 26.0, 8), Vector3(20.0 * sd, 38, -18), m["teal"],
			Vector3(-0.25, 0, 0.10 * sd))


## 影卫：黑头巾 + 遮口面罩 + 后垂布带，只露眼睛
static func _shadow_head(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	_mi(head, _sphere(29.0, 24, 12), Vector3(0, 28, -15), m["hood"],
		Vector3.ZERO, Vector3(1.0, 1.0, 0.72))
	_mi(head, _sphere(29.0, 24, 12), Vector3(0, 42, -3), m["hood"],
		Vector3.ZERO, Vector3(1.04, 0.62, 1.0))
	for sd in [-1.0, 1.0]:
		_mi(head, _sphere(18.0, 18, 9), Vector3(23.0 * sd, 24, -3), m["hood"],
			Vector3.ZERO, Vector3(0.68, 1.0, 0.95))
	# 面罩：停在眼睛下缘，包裹下巴与口鼻
	_mi(head, _sphere(27.0, 24, 12), Vector3(0, 5, 0), m["hood"],
		Vector3.ZERO, Vector3(1.01, 0.38, 1.01))
	# 额前一条窄黑带，不做发光金属片
	_mi(head, _torus(25.4, 28.2, 32, 6), Vector3(0, 35.0, 0), m["black"],
		Vector3(PI * 0.5, 0, 0))
	# 后垂布带
	var band := _pivot(head, Vector3(0, 38.0, -25.0), "Band")
	rig["pivots"]["band"] = band
	_mi(band, _capsule(4.0, 30.0, 10), Vector3(0, -14.0, -8.0), m["hood"],
		Vector3(-0.30, 0, 0.15))


## 御龙：黑发金冠 + 双龙角 + 金冠带，露脸
static func _dragon_crown(rig: Dictionary, m: Dictionary) -> void:
	var head: Node3D = rig["pivots"]["head"]
	# 金冠带
	_mi(head, _torus(23.0, 26.5, 32, 8), Vector3(0, 45.0, 0), m["gold"],
		Vector3(PI * 0.5, 0, 0))
	_mi(head, _sphere(4.0, 12, 6), Vector3(0, 45.0, 24.5), m["jade"])
	# 双龙角：两段金角，向外上方弯
	for sd in [-1.0, 1.0]:
		_mi(head, _cyl(3.4, 5.4, 20.0, 10), Vector3(17.0 * sd, 50.0, 2.0), m["gold"],
			Vector3(0.10, 0, -0.50 * sd))
		_mi(head, _cyl(1.0, 3.4, 16.0, 10), Vector3(26.0 * sd, 62.0, 2.0), m["gold"],
			Vector3(0.05, 0, -0.85 * sd))
	# 头顶龙首冠饰：金珠 + 小角 + 青玉眼
	_mi(head, _sphere(8.0, 16, 8), Vector3(0, 55.0, -4.0), m["gold"],
		Vector3.ZERO, Vector3(1.0, 0.70, 1.0))
	_mi(head, _cyl(1.0, 2.4, 10.0, 8), Vector3(-5.0, 62.0, -5.0), m["gold"],
		Vector3(0, 0, 0.35))
	_mi(head, _cyl(1.0, 2.4, 10.0, 8), Vector3(5.0, 62.0, -5.0), m["gold"],
		Vector3(0, 0, -0.35))
	_mi(head, _sphere(1.8, 8, 4), Vector3(0, 55.0, 4.0), m["jade"])
	# 额前黑发
	for i in 3:
		_mi(head, _sphere(5.6, 12, 6), Vector3(-11.0 + float(i) * 11.0, 34.0, 24.0),
			m["hair"], Vector3(0.16, 0, -0.08 + 0.08 * float(i)), Vector3(1.1, 0.60, 0.55))


# ------------------------------------------------------------------ 服装 / 武器

static func _build_outfit(rig: Dictionary, m: Dictionary) -> void:
	match int(rig["kind"]):
		0:
			_knight_outfit(rig, m)
		1:
			_mage_outfit(rig, m)
		2:
			_archer_outfit(rig, m)
		3:
			_king_outfit(rig, m)
		4:
			_assassin_outfit(rig, m)
		5:
			_guard_outfit(rig, m)
		6:
			_valkyrie_outfit(rig, m)
		7:
			_mech_outfit(rig, m)
		8:
			_alchemist_outfit(rig, m)
		9:
			_bard_outfit(rig, m)
		10:
			_ninja_outfit(rig, m)
		11:
			_dragon_outfit(rig, m)
		_:
			_king_outfit(rig, m)


## 披风：五片弧形面板拼出布褶，避免一整块“纸板”
static func _cape(rig: Dictionary, m: Dictionary, w: float, h: float, trim := false) -> void:
	var cape: Node3D = rig["pivots"]["cape"]
	var n := 5
	for i in n:
		var f := (float(i) / float(n - 1)) * 2.0 - 1.0
		var ang := f * 0.92
		var pw := w * 0.26
		var hh := h * (1.0 - absf(f) * 0.12)
		var px := sin(ang) * w * 0.33
		var pz := -2.0 + (1.0 - cos(ang)) * w * 0.33
		_mi(cape, _box(Vector3(pw, hh, 2.0)), Vector3(px, -hh * 0.5, pz),
			m["cape"], Vector3(0.09, -ang, 0.0))
		if trim:
			_mi(cape, _box(Vector3(pw, 4.0, 2.6)), Vector3(px, -hh + 2.0, pz + 0.3),
				m["white"], Vector3(0.09, -ang, 0.0))
	# 领扣
	_mi(cape, _box(Vector3(w * 0.42, 3.2, 3.0)), Vector3(0, -1.0, 0), m["gold"])


## 长袍：喇叭形下摆 + 下摆滚边 + 交叠前襟，避免一整块圆柱
static func _robe(rig: Dictionary, y: float, h: float, top_r: float, bot_r: float,
		main: Material, trim: Material) -> void:
	var body: Node3D = rig["pivots"]["body"]
	_mi(body, _cyl(top_r, bot_r, h, 28), Vector3(0, y, 0), main)
	_mi(body, _torus(bot_r - 1.8, bot_r + 1.4, 36, 8), Vector3(0, y - h * 0.5, 0), trim)
	# 交叠衣襟：两条斜向布带，比平板更贴合圆柱
	for sd in [-1.0, 1.0]:
		_mi(body, _capsule(3.0, 36.0, 10), Vector3(10.0 * sd, 28.0, 20.5), trim,
			Vector3(0.24, 0, 0.60 * sd))


## 束腰：腰带 + 结扣，颜色用队伍色保证多人对战可读
static func _sash(rig: Dictionary, m: Dictionary, y: float, r: float) -> void:
	var body: Node3D = rig["pivots"]["body"]
	_mi(body, _torus(r - 1.5, r + 2.0, 28, 8), Vector3(0, y, 0), m["sash"])
	_mi(body, _sphere(5.2, 12, 6), Vector3(0, y, r + 1.5), m["sash"])
	for sd in [-1.0, 1.0]:
		_mi(body, _capsule(2.2, 18.0, 8), Vector3(4.0 * sd, y - 10.0, r + 2.0), m["sash"],
			Vector3(0.12, 0, 0.16 * sd))


## 圆盾：正面圆盘 + 金属包边 + 中心盾钉
static func _round_shield(rig: Dictionary, m: Dictionary, r: float, face: Material,
		rim: Material, boss: Material) -> void:
	var sh := _pivot(rig["pivots"]["elbow_l"], Vector3(-2, -12, 14), "Shield")
	rig["pivots"]["shield"] = sh
	_mi(sh, _cyl(r, r, 4.0, 30), Vector3.ZERO, face, Vector3(PI * 0.5, 0, 0))
	_mi(sh, _torus(r - 3.2, r, 30, 7), Vector3(0, 0, 2.2), rim, Vector3(PI * 0.5, 0, 0))
	_mi(sh, _sphere(r * 0.30, 16, 8), Vector3(0, 0, 3.6), boss)
	for i in 6:
		var a := TAU * float(i) / 6.0
		_mi(sh, _sphere(1.2, 8, 4), Vector3(cos(a) * r * 0.72, sin(a) * r * 0.72, 2.6), rim)


## 弓：五段弧形弓臂 + 弓弦 + 握把，挂在左手
static func _bow(rig: Dictionary, m: Dictionary) -> void:
	var bow := _pivot(rig["pivots"]["elbow_l"], Vector3(-4, -19, 10), "Bow")
	rig["pivots"]["bow"] = bow
	bow.rotation = Vector3(0.0, 0.0, 0.10)
	for i in 5:
		var a := -1.10 + float(i) * 0.55
		_mi(bow, _capsule(2.0, 18.0, 8), Vector3(sin(a) * 9.0, cos(a) * 30.0, 0), m["wood"],
			Vector3(0, 0, -a))
	_mi(bow, _cyl(0.5, 0.5, 55.0, 6), Vector3(0, 9.0, 1.2), m["white"])
	_mi(bow, _cyl(4.4, 4.4, 12.0, 10), Vector3(0, 0, 0), m["leather_dark"])


## 拂尘：木柄 + 白色马尾丝，挂在右手
static func _whisk(rig: Dictionary, m: Dictionary) -> void:
	var wh := _pivot(rig["pivots"]["elbow_r"], Vector3(0, -19, 8), "Whisk")
	rig["pivots"]["whisk"] = wh
	wh.rotation = Vector3(0.2, 0, 0.18)
	_mi(wh, _cyl(1.8, 2.2, 34.0, 10), Vector3(0, 12.0, 0), m["wood"])
	_mi(wh, _torus(3.0, 4.4, 16, 6), Vector3(0, 29.0, 0), m["gold"])
	for i in 5:
		var a := -0.5 + float(i) * 0.25
		_mi(wh, _capsule(1.6, 26.0, 8), Vector3(sin(a) * 5.0, 42.0, cos(a) * 3.0),
			m["white"], Vector3(0.15, 0, -a * 0.5))


## 琵琶：梨形琴身 + 琴颈 + 四弦 + 弦轴，斜抱在身前
static func _pipa(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	var lute := _pivot(body, Vector3(0, 18, 29), "Lute")
	rig["pivots"]["lute"] = lute
	lute.rotation = Vector3(0.10, 0.0, -0.72)
	_mi(lute, _sphere(13.0, 22, 11), Vector3(0, -7, 0), m["wood"],
		Vector3.ZERO, Vector3(1.0, 1.28, 0.42))
	_mi(lute, _torus(11.0, 13.2, 24, 6), Vector3(0, -7, 0), m["teal"],
		Vector3(PI * 0.5, 0, 0), Vector3(1.0, 1.28, 1.0))
	_mi(lute, _box(Vector3(4.4, 28.0, 3.0)), Vector3(0, 13, 0), m["wood"])
	_mi(lute, _box(Vector3(6.0, 4.4, 3.2)), Vector3(0, 26, 0), m["teal"])
	_mi(lute, _sphere(3.2, 10, 5), Vector3(0, -10, 5.2), m["gold"])
	for k in 4:
		_mi(lute, _cyl(0.35, 0.35, 34.0, 4), Vector3(-2.4 + float(k) * 1.6, 10.0, 2.4), m["white"])


## 葫芦：上下两球 + 束腰 + 木塞，挂在右手
static func _gourd(rig: Dictionary, m: Dictionary) -> void:
	var g := _pivot(rig["pivots"]["elbow_r"], Vector3(0, -19, 8), "Flask")
	rig["pivots"]["flask"] = g
	_mi(g, _sphere(8.0, 18, 9), Vector3(0, -2.0, 0), m["cream"],
		Vector3.ZERO, Vector3(1.0, 0.95, 1.0))
	_mi(g, _sphere(5.6, 16, 8), Vector3(0, 8.0, 0), m["cream"])
	_mi(g, _torus(4.6, 6.4, 18, 6), Vector3(0, 3.0, 0), m["red"],
		Vector3(PI * 0.5, 0, 0))
	_mi(g, _cyl(2.2, 2.2, 6.0, 8), Vector3(0, 14.0, 0), m["wood"])
	_mi(g, _sphere(2.0, 10, 5), Vector3(0, 17.5, 0), m["gold"])


## 金龙杖：金杖 + 龙首 + 双角 + 青色流苏，挂在右手
static func _dragon_staff(rig: Dictionary, m: Dictionary) -> void:
	var st := _pivot(rig["pivots"]["elbow_r"], Vector3(0, -19, 8), "Lance")
	rig["pivots"]["lance"] = st
	st.rotation = Vector3(0.16, 0, 0.06)
	_mi(st, _cyl(2.4, 2.4, 96.0, 10), Vector3(0, 22.0, 0), m["gold"])
	_mi(st, _sphere(7.0, 18, 9), Vector3(0, 76.0, 0), m["gold"],
		Vector3.ZERO, Vector3(1.0, 0.85, 0.9))
	_mi(st, _cyl(0.0, 5.0, 16.0, 10), Vector3(0, 92.0, 0), m["gold"])
	for sd in [-1.0, 1.0]:
		_mi(st, _cyl(1.0, 2.6, 12.0, 8), Vector3(5.0 * sd, 86.0, 0), m["gold"],
			Vector3(0, 0, -0.55 * sd))
	_mi(st, _sphere(2.2, 10, 5), Vector3(0, 78.0, 4.4), m["jade"])
	for i in 3:
		_mi(st, _capsule(1.2, 18.0, 6), Vector3(-8.0 + float(i) * 3.0, 68.0, 2.0), m["teal"],
			Vector3(0.2, 0, 0.15 * float(i - 1)))


## 铁爪：银护臂 + 三根弯刃，挂在左手
static func _claw(rig: Dictionary, m: Dictionary) -> void:
	var arm := _pivot(rig["pivots"]["elbow_l"], Vector3(0, -10, 2), "Claw")
	rig["pivots"]["claw"] = arm
	_mi(arm, _cyl(7.8, 7.0, 18.0, 14), Vector3(0, 0, 0), m["silver"])
	for k in 3:
		var a := -0.42 + float(k) * 0.42
		_mi(arm, _capsule(1.6, 26.0, 8), Vector3(sin(a) * 7.0, -24.0, cos(a) * 5.0),
			m["silver"], Vector3(0.22, 0, -a * 0.55))


## 单刀：略弯的刀身 + 护手 + 刀柄
static func _dao(rig: Dictionary, m: Dictionary) -> void:
	var sword := _pivot(rig["pivots"]["elbow_r"], Vector3(0, -19, 7), "Sword")
	rig["pivots"]["sword"] = sword
	sword.rotation = Vector3(0.0, -0.25, 0.16)
	_mi(sword, _box(Vector3(9.0, 42.0, 2.6)), Vector3(0, 16.0, 0), m["steel"])
	_mi(sword, _sphere(4.4, 14, 7), Vector3(0, 37.0, 0), m["steel"],
		Vector3.ZERO, Vector3(0.9, 1.0, 0.4))
	_mi(sword, _torus(4.6, 6.8, 18, 6), Vector3(0, -3.0, 0), m["gold"],
		Vector3(PI * 0.5, 0, 0))
	_mi(sword, _cyl(2.6, 2.6, 14.0, 8), Vector3(0, -9.0, 0), m["leather_dark"])
	_mi(sword, _sphere(2.6, 10, 5), Vector3(0, -17.0, 0), m["gold"])


## 剑客：白衣红缘长袍 + 红披肩 + 高马尾，长剑扛肩
static func _knight_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	var cape := _pivot(body, Vector3(0, 34, -26), "Cape")
	rig["pivots"]["cape"] = cape
	_robe(rig, -10.0, 58.0, 21.0, 35.0, m["robe"], m["trim"])
	_mi(body, _torus(9.0, 13.0, 24, 8), Vector3(0, 40, 0), m["trim"],
		Vector3(PI * 0.5, 0, 0))
	# 红色单肩披巾
	_mi(body, _sphere(19.0, 20, 10), Vector3(-9, 38, -10), m["red"],
		Vector3.ZERO, Vector3(1.10, 0.45, 1.0))
	# 宽袖 + 红袖口
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(9.6, 7.2, 13.0, 16),
			Vector3(0, -13, 0), m["robe"])
		_mi(rig["pivots"]["elbow_" + side], _torus(6.8, 8.6, 20, 6),
			Vector3(0, -18.0, 0), m["trim"], Vector3(PI * 0.5, 0, 0))
	_sash(rig, m, 9.0, 23.0)
	_cape(rig, m, 42.0, 50.0, true)
	# 长剑：斜扛在右肩
	var sword := _pivot(rig["pivots"]["elbow_r"], Vector3(0, -19, 7), "Sword")
	rig["pivots"]["sword"] = sword
	sword.rotation = Vector3(0.05, -0.25, 1.05)
	_mi(sword, _box(Vector3(8.6, 48.0, 3.0)), Vector3(0, 18.0, 0), m["steel"])
	_mi(sword, _sphere(4.0, 14, 7), Vector3(0, 42.0, 0), m["steel"],
		Vector3.ZERO, Vector3(0.8, 1.0, 0.4))
	_mi(sword, _torus(4.4, 6.6, 18, 6), Vector3(0, -4.0, 0), m["gold"],
		Vector3(PI * 0.5, 0, 0))
	_mi(sword, _cyl(2.6, 2.6, 14.0, 8), Vector3(0, -11.0, 0), m["leather_dark"])
	_mi(sword, _sphere(3.6, 12, 6), Vector3(0, -20.0, 0), m["gold"])
	for i in 3:
		_mi(sword, _capsule(1.2, 12.0, 6), Vector3(0, -24.0 - float(i) * 4.0, 0), m["red"],
			Vector3(0.18 * float(i - 1), 0, 0))


## 道士：白蓝层叠道袍 + 交领 + 宽袖 + 玉坠，右手拂尘
static func _mage_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	_robe(rig, -8.0, 54.0, 22.0, 35.0, m["robe"], m["trim"])
	# 浅蓝内衬前襟 + 玉坠
	_mi(body, _box(Vector3(15.0, 42.0, 2.2)), Vector3(0, 18, 21.8), m["robe_light"])
	_mi(body, _box(Vector3(2.2, 42.0, 2.6)), Vector3(0, 18, 23.0), m["trim"])
	# 蓝色披肩
	_mi(body, _sphere(20.0, 20, 10), Vector3(0, 38, -4), m["robe_dark"],
		Vector3.ZERO, Vector3(1.10, 0.40, 1.02))
	# 宽袖 + 蓝袖口
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(9.6, 7.4, 12.0, 16),
			Vector3(0, -12, 0), m["robe"])
		_mi(rig["pivots"]["elbow_" + side], _torus(6.8, 8.8, 20, 6),
			Vector3(0, -17.5, 0), m["trim"], Vector3(PI * 0.5, 0, 0))
	_sash(rig, m, 8.0, 23.0)
	_mi(body, _capsule(1.0, 10.0, 6), Vector3(0, 29, 23.4), m["gold"])
	_mi(body, _sphere(3.2, 12, 6), Vector3(0, 23, 24.0), m["jade"])
	_whisk(rig, m)


## 弓手：绿短袍 + 奶白滚边 + 皮护腕 + 背箭袋 + 长弓
static func _archer_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	_robe(rig, -6.0, 48.0, 22.0, 31.0, m["robe"], m["trim"])
	# 奶白交领
	for sd in [-1.0, 1.0]:
		_mi(body, _capsule(3.0, 30.0, 10), Vector3(9.0 * sd, 28, 22.0), m["cream"],
			Vector3(0.24, 0, 0.52 * sd))
	_sash(rig, m, 8.0, 23.0)
	# 绿色短披肩
	_mi(body, _sphere(19.0, 18, 9), Vector3(0, 38, -5), m["robe_dark"],
		Vector3.ZERO, Vector3(1.10, 0.42, 1.0))
	# 皮护腕
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(7.6, 7.0, 10.0, 14),
			Vector3(0, -12, 0), m["leather"])
	# 箭袋 + 三支箭
	var quiver := _pivot(body, Vector3(16, 20, -22), "Quiver")
	quiver.rotation.x = -0.28
	_mi(quiver, _cyl(7.6, 6.6, 34.0, 14), Vector3.ZERO, m["leather_dark"])
	_mi(quiver, _torus(6.6, 8.2, 20, 6), Vector3(0, 16, 0), m["gold"],
		Vector3(PI * 0.5, 0, 0))
	for i in 3:
		var ax := -4.4 + float(i) * 4.4
		_mi(quiver, _cyl(0.9, 0.9, 24.0, 6), Vector3(ax, 23, 0), m["wood"])
		_mi(quiver, _box(Vector3(4.6, 5.0, 1.2)), Vector3(ax, 35, 0), m["cream"],
			Vector3(0, 0, 0.25 * float(i - 1)))
	_bow(rig, m)


## 帝王：玄色金纹长袍 + 金肩甲 + 米白长披风 + 玉笏
static func _king_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	m["cape"] = m["cream"]
	var cape := _pivot(body, Vector3(0, 34, -26), "Cape")
	rig["pivots"]["cape"] = cape
	_robe(rig, -8.0, 56.0, 22.0, 34.0, m["robe"], m["trim"])
	# 金色团纹前襟
	_mi(body, _box(Vector3(13.0, 40.0, 2.2)), Vector3(0, 20, 22.4), m["robe_dark"])
	for i in 3:
		_mi(body, _torus(4.5, 6.0, 16, 6), Vector3(0, 32.0 - float(i) * 10.0, 23.6),
			m["gold"], Vector3(PI * 0.5, 0, 0))
	_mi(body, _sphere(2.4, 12, 6), Vector3(0, 32, 24.6), m["jade"])
	# 金肩甲
	for sd in [-1.0, 1.0]:
		_mi(body, _sphere(13.0, 18, 9), Vector3(25.0 * sd, 37, 0), m["gold"],
			Vector3.ZERO, Vector3(1.10, 0.62, 1.0))
		_mi(body, _torus(8.6, 11.0, 20, 6), Vector3(25.0 * sd, 33, 0), m["gold"],
			Vector3(PI * 0.5, 0, 0))
	# 宽袖金边
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(9.4, 7.6, 12.0, 16),
			Vector3(0, -12, 0), m["robe"])
		_mi(rig["pivots"]["elbow_" + side], _torus(7.0, 9.0, 20, 6),
			Vector3(0, -17.5, 0), m["gold"], Vector3(PI * 0.5, 0, 0))
	_sash(rig, m, 8.0, 23.0)
	_cape(rig, m, 52.0, 78.0, true)
	# 玉笏：右手竖持
	var tablet := _pivot(rig["pivots"]["elbow_r"], Vector3(0, -19, 8), "Tablet")
	rig["pivots"]["tablet"] = tablet
	tablet.rotation = Vector3(0.10, 0, 0.06)
	_mi(tablet, _box(Vector3(8.0, 28.0, 2.4)), Vector3(0, 8.0, 0), m["jade"])
	_mi(tablet, _box(Vector3(9.6, 3.0, 3.0)), Vector3(0, -5.0, 0), m["gold"])
	_mi(tablet, _box(Vector3(9.6, 3.0, 3.0)), Vector3(0, 21.0, 0), m["gold"])


## 暗器：紫袍银饰 + 短紫披风 + 左臂铁爪 + 右匕首
static func _assassin_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	var cape := _pivot(body, Vector3(0, 34, -26), "Cape")
	rig["pivots"]["cape"] = cape
	_robe(rig, -8.0, 52.0, 21.0, 32.0, m["robe"], m["trim"])
	# 银线前襟与交领
	_mi(body, _box(Vector3(2.2, 38.0, 2.4)), Vector3(0, 20, 22.6), m["silver"])
	for sd in [-1.0, 1.0]:
		_mi(body, _capsule(2.8, 28.0, 10), Vector3(9.0 * sd, 27, 22.2), m["silver"],
			Vector3(0.24, 0, 0.50 * sd))
	# 深紫肩披
	_mi(body, _sphere(19.0, 18, 9), Vector3(0, 38, -4), m["purple_dark"],
		Vector3.ZERO, Vector3(1.08, 0.42, 1.0))
	# 宽袖银边
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(9.0, 7.2, 11.0, 16),
			Vector3(0, -12, 0), m["robe"])
		_mi(rig["pivots"]["elbow_" + side], _torus(6.6, 8.6, 20, 6),
			Vector3(0, -17.0, 0), m["silver"], Vector3(PI * 0.5, 0, 0))
	_sash(rig, m, 8.0, 23.0)
	_cape(rig, m, 34.0, 46.0)
	_claw(rig, m)
	# 右匕首
	var dagger := _pivot(rig["pivots"]["elbow_r"], Vector3(0, -19, 7), "Dagger")
	rig["pivots"]["dagger"] = dagger
	dagger.rotation = Vector3(0.10, 0, -0.30)
	_mi(dagger, _box(Vector3(3.6, 26.0, 4.6)), Vector3(0, 12.0, 0), m["steel"])
	_mi(dagger, _box(Vector3(9.0, 2.8, 4.4)), Vector3(0, -1.5, 0), m["silver"])
	_mi(dagger, _cyl(1.9, 1.9, 10.0, 8), Vector3(0, -7.0, 0), m["leather_dark"])
	_mi(dagger, _sphere(2.2, 10, 5), Vector3(0, -12.5, 0), m["silver"])


## 镖师：蓝白明光甲 + 圆盾 + 单刀 + 蓝抹额顶髻
static func _guard_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	_robe(rig, -6.0, 48.0, 22.0, 32.0, m["robe"], m["white"])
	# 胸甲：蓝底 + 银白护心镜
	_mi(body, _sphere(17.0, 20, 10), Vector3(0, 28, 12), m["robe"],
		Vector3.ZERO, Vector3(1.05, 0.95, 0.55))
	_mi(body, _torus(9.0, 12.5, 24, 8), Vector3(0, 28, 21.6), m["silver"],
		Vector3(PI * 0.5, 0, 0))
	_mi(body, _sphere(3.6, 14, 7), Vector3(0, 28, 23.4), m["gold"])
	# 甲片横条
	for i in 3:
		_mi(body, _box(Vector3(34.0 - float(i) * 3.0, 3.2, 2.4)),
			Vector3(0, 17.0 - float(i) * 6.0, 21.8), m["white"])
	# 白肩甲
	for sd in [-1.0, 1.0]:
		_mi(body, _sphere(12.0, 18, 9), Vector3(25.0 * sd, 36, 0), m["white"],
			Vector3.ZERO, Vector3(1.12, 0.62, 1.02))
		_mi(body, _torus(8.0, 10.4, 20, 6), Vector3(25.0 * sd, 33, 0), m["silver"],
			Vector3(PI * 0.5, 0, 0))
	# 护腕 / 护腿
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(7.8, 7.2, 11.0, 14),
			Vector3(0, -12, 0), m["silver"])
		_mi(rig["pivots"]["knee_" + side], _torus(7.6, 9.8, 18, 6),
			Vector3(0, -10, 0), m["white"])
	_sash(rig, m, 8.0, 23.0)
	_round_shield(rig, m, 19.0, m["robe"], m["silver"], m["gold"])
	_dao(rig, m)


## 女将：红金甲 + 红披风 + 长枪 + 圆盾 + 红缨
static func _valkyrie_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	var cape := _pivot(body, Vector3(0, 34, -26), "Cape")
	rig["pivots"]["cape"] = cape
	_robe(rig, -6.0, 48.0, 22.0, 32.0, m["robe"], m["gold"])
	# 金胸甲 + 青玉扣
	_mi(body, _sphere(17.0, 20, 10), Vector3(0, 28, 12), m["gold"],
		Vector3.ZERO, Vector3(1.02, 0.92, 0.55))
	_mi(body, _sphere(4.6, 14, 7), Vector3(0, 28, 22.0), m["jade"])
	for i in 3:
		_mi(body, _box(Vector3(32.0 - float(i) * 3.0, 3.0, 2.4)),
			Vector3(0, 17.0 - float(i) * 6.0, 21.4), m["gold"])
	# 金肩甲 + 红缨
	for sd in [-1.0, 1.0]:
		_mi(body, _sphere(12.5, 18, 9), Vector3(25.0 * sd, 37, 0), m["gold"],
			Vector3.ZERO, Vector3(1.12, 0.64, 1.02))
		for k in 3:
			_mi(body, _capsule(2.0, 20.0 + float(k) * 5.0, 6),
				Vector3((24.0 + float(k) * 4.0) * sd, 44.0 + float(k) * 3.0, -6.0 - float(k) * 3.0),
				m["red"], Vector3(0.25, 0, -0.55 * sd))
	# 宽袖金边
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(9.0, 7.2, 11.0, 16),
			Vector3(0, -12, 0), m["robe"])
		_mi(rig["pivots"]["elbow_" + side], _torus(6.8, 8.8, 20, 6),
			Vector3(0, -17.0, 0), m["gold"], Vector3(PI * 0.5, 0, 0))
	_sash(rig, m, 8.0, 23.0)
	_cape(rig, m, 46.0, 66.0, true)
	# 长枪
	var spear := _pivot(rig["pivots"]["elbow_r"], Vector3(0, -19, 8), "Spear")
	rig["pivots"]["spear"] = spear
	spear.rotation = Vector3(0.20, 0, 0.05)
	_mi(spear, _cyl(2.0, 2.0, 98.0, 10), Vector3(0, 22.0, 0), m["wood"])
	_mi(spear, _cyl(0.0, 4.8, 22.0, 10), Vector3(0, 82.0, 0), m["steel"])
	_mi(spear, _torus(4.8, 6.8, 18, 6), Vector3(0, 70.0, 0), m["gold"])
	for i in 3:
		_mi(spear, _capsule(1.4, 16.0, 6), Vector3(0, 64.0 - float(i) * 3.0, 2.0 + float(i) * 1.5),
			m["red"], Vector3(0.25, 0, 0.30 * float(i - 1)))
	_round_shield(rig, m, 18.0, m["robe"], m["gold"], m["gold"])


## 机关：青铜圆润机体 + 铆钉齿轮 + 琥珀核心 + 活塞臂
static func _mech_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	# 圆桶胸腔 + 束腰，不再用方块
	_mi(body, _sphere(22.0, 24, 12), Vector3(0, 26, 0), m["bronze"],
		Vector3.ZERO, Vector3(1.05, 1.08, 0.92))
	_mi(body, _cyl(15.0, 19.0, 14.0, 20), Vector3(0, 6, 0), m["brass"])
	_mi(body, _torus(19.0, 23.0, 28, 8), Vector3(0, 14, 0), m["brass"],
		Vector3(PI * 0.5, 0, 0))
	# 铆钉一圈
	for i in 10:
		var a := TAU * float(i) / 10.0
		_mi(body, _sphere(1.7, 8, 4), Vector3(cos(a) * 19.5, 30.0, sin(a) * 17.5),
			m["brass"])
	# 胸口琥珀核心
	_mi(body, _torus(6.0, 9.0, 20, 7), Vector3(0, 27, 18.0), m["brass"],
		Vector3(PI * 0.5, 0, 0))
	_mi(body, _sphere(4.8, 16, 8), Vector3(0, 27, 19.6), m["amber"])
	# 背部圆罐 + 双侧排气
	_mi(body, _cyl(10.0, 10.0, 26.0, 16), Vector3(0, 30, -24), m["bronze"])
	_mi(body, _sphere(10.0, 18, 9), Vector3(0, 43, -24), m["brass"],
		Vector3.ZERO, Vector3(1.0, 0.55, 1.0))
	for sd in [-1.0, 1.0]:
		_mi(body, _cyl(2.4, 2.4, 24.0, 8), Vector3(11.0 * sd, 14, -26), m["brass"])
	# 肩关节 + 活塞臂
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(body, _sphere(10.0, 16, 8), Vector3(25.0 * sd, 36, 0), m["brass"])
		_mi(rig["pivots"]["elbow_" + side], _cyl(7.4, 6.4, 13.0, 12),
			Vector3(0, -6, 0), m["brass"])
		_mi(rig["pivots"]["elbow_" + side], _cyl(2.2, 2.2, 18.0, 8),
			Vector3(0, -15, 0), m["steel"])
		_mi(rig["pivots"]["elbow_" + side], _sphere(7.0, 14, 7),
			Vector3(0, -19, 0), m["bronze"])
		_mi(rig["pivots"]["knee_" + side], _torus(7.4, 9.4, 18, 6),
			Vector3(0, -10, 0), m["brass"])


## 丹师：米白红缘长袍 + 红腰带 + 药包 + 葫芦
static func _alchemist_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	_robe(rig, -8.0, 54.0, 22.0, 34.0, m["robe"], m["trim"])
	# 红色前襟与交领
	_mi(body, _box(Vector3(15.0, 42.0, 2.2)), Vector3(0, 18, 22.0), m["robe_dark"])
	_mi(body, _box(Vector3(2.4, 42.0, 2.6)), Vector3(0, 18, 23.2), m["trim"])
	for sd in [-1.0, 1.0]:
		_mi(body, _capsule(3.0, 30.0, 10), Vector3(9.0 * sd, 27, 22.4), m["trim"],
			Vector3(0.24, 0, 0.50 * sd))
	# 肩部短披
	_mi(body, _sphere(19.0, 18, 9), Vector3(0, 38, -4), m["robe_dark"],
		Vector3.ZERO, Vector3(1.08, 0.40, 1.0))
	# 宽袖红边
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(9.2, 7.4, 11.0, 16),
			Vector3(0, -12, 0), m["robe"])
		_mi(rig["pivots"]["elbow_" + side], _torus(6.8, 8.8, 20, 6),
			Vector3(0, -17.0, 0), m["trim"], Vector3(PI * 0.5, 0, 0))
	_sash(rig, m, 8.0, 23.0)
	# 药包与三色药瓶
	_mi(body, _box(Vector3(11.0, 12.0, 9.0)), Vector3(-17, -2, 14), m["leather"])
	for i in 3:
		var x := -10.0 + float(i) * 10.0
		_mi(body, _cyl(2.6, 3.2, 8.0, 12), Vector3(x, 0.0, 20.2),
			[m["glass_g"], m["glass_v"], m["glass_o"]][i])
		_mi(body, _cyl(1.4, 1.4, 2.6, 8), Vector3(x, 4.6, 20.2), m["leather_dark"])
	_gourd(rig, m)


## 乐师：白青长袍 + 宽袖 + 青披帛 + 琵琶
static func _bard_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	_robe(rig, -8.0, 56.0, 22.0, 35.0, m["robe"], m["robe_light"])
	# 青色交领与中线
	for sd in [-1.0, 1.0]:
		_mi(body, _capsule(3.0, 34.0, 10), Vector3(9.0 * sd, 27, 22.2), m["teal"],
			Vector3(0.24, 0, 0.50 * sd))
	_mi(body, _box(Vector3(2.2, 40.0, 2.4)), Vector3(0, 19, 22.8), m["teal"])
	# 青披帛：双肩垂下的长飘带
	for sd in [-1.0, 1.0]:
		var ribbon := _pivot(body, Vector3(23.0 * sd, 38, -4), "Ribbon")
		rig["pivots"]["ribbon_" + ("r" if sd < 0.0 else "l")] = ribbon
		_mi(ribbon, _capsule(3.2, 40.0, 8), Vector3(6.0 * sd, -18, -3), m["teal"],
			Vector3(0.20, 0, -0.20 * sd))
		_mi(ribbon, _capsule(2.4, 26.0, 8), Vector3(10.0 * sd, -36, 3), m["teal_dark"],
			Vector3(0.30, 0, -0.10 * sd))
	# 宽袖青边
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(9.8, 7.6, 12.0, 16),
			Vector3(0, -12, 0), m["robe"])
		_mi(rig["pivots"]["elbow_" + side], _torus(7.0, 9.0, 20, 6),
			Vector3(0, -17.0, 0), m["teal"], Vector3(PI * 0.5, 0, 0))
	_sash(rig, m, 8.0, 23.0)
	_pipa(rig, m)


## 影卫：黑衣红衬 + 黑长披风 + 绑手绑腿 + 双短刀
static func _ninja_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	var cape := _pivot(body, Vector3(0, 34, -26), "Cape")
	rig["pivots"]["cape"] = cape
	_robe(rig, -6.0, 46.0, 21.0, 30.0, m["robe"], m["red_dark"])
	# 红色内衬交领
	for sd in [-1.0, 1.0]:
		_mi(body, _capsule(3.0, 30.0, 10), Vector3(8.0 * sd, 29, 21.8), m["red_dark"],
			Vector3(0.24, 0, 0.52 * sd))
	_mi(body, _box(Vector3(2.2, 34.0, 2.6)), Vector3(0, 24, 22.2), m["red_dark"])
	# 腰带 + 黑色肩披
	_mi(body, _torus(20.0, 24.0, 28, 8), Vector3(0, 8, 0), m["leather_dark"])
	_mi(body, _sphere(20.0, 18, 9), Vector3(0, 38, -4), m["black"],
		Vector3.ZERO, Vector3(1.12, 0.44, 1.02))
	# 绑手绑腿
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(7.4, 6.8, 12.0, 14),
			Vector3(0, -12, 0), m["wrap"])
		_mi(rig["pivots"]["knee_" + side], _torus(7.6, 9.6, 18, 6),
			Vector3(0, -9, 0), m["wrap"])
	_cape(rig, m, 42.0, 62.0)
	# 双短刀：刀身朝外下垂
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		var blade := _pivot(rig["pivots"]["elbow_" + side], Vector3(0, -19, 6), "Blade_" + side)
		rig["pivots"]["blade_" + side] = blade
		blade.rotation = Vector3(0.16, 0, 0.55 * sd)
		_mi(blade, _box(Vector3(3.0, 24.0, 4.4)), Vector3(0, 13.0, 0), m["steel"])
		_mi(blade, _torus(2.2, 3.6, 12, 5), Vector3(0, 1.0, 0), m["gold"],
			Vector3(PI * 0.5, 0, 0))
		_mi(blade, _cyl(1.8, 1.8, 10.0, 8), Vector3(0, -5.0, 0), m["leather_dark"])
	# 交叉苦无：平时缩到 0，只在攻击交叉帧展开成 X
	var fx := _pivot(body, Vector3(0, 24, 27), "CrossFx")
	rig["pivots"]["cross_fx"] = fx
	for sd in [-1.0, 1.0]:
		_mi(fx, _box(Vector3(3.2, 46.0, 3.2)), Vector3.ZERO, m["steel"],
			Vector3(0, 0, 0.72 * sd))
		_mi(fx, _box(Vector3(6.4, 5.0, 4.2)),
			Vector3(15.2 * sd, -17.2, 0), m["gold"], Vector3(0, 0, 0.72 * sd))
	fx.scale = Vector3.ZERO


## 御龙：深青金边长袍 + 金肩甲 + 青披风 + 金龙杖
static func _dragon_outfit(rig: Dictionary, m: Dictionary) -> void:
	var body: Node3D = rig["pivots"]["body"]
	var cape := _pivot(body, Vector3(0, 34, -26), "Cape")
	rig["pivots"]["cape"] = cape
	_robe(rig, -8.0, 56.0, 22.0, 34.0, m["robe"], m["trim"])
	# 金线前襟与青玉胸饰
	_mi(body, _box(Vector3(13.0, 42.0, 2.2)), Vector3(0, 19, 22.2), m["teal"])
	_mi(body, _box(Vector3(2.4, 42.0, 2.6)), Vector3(0, 19, 23.4), m["gold"])
	_mi(body, _torus(5.0, 7.0, 18, 6), Vector3(0, 30, 24.0), m["gold"],
		Vector3(PI * 0.5, 0, 0))
	_mi(body, _sphere(3.0, 12, 6), Vector3(0, 30, 25.2), m["jade"])
	# 金肩甲 + 青玉钉
	for sd in [-1.0, 1.0]:
		_mi(body, _sphere(13.0, 18, 9), Vector3(25.0 * sd, 37, 0), m["gold"],
			Vector3.ZERO, Vector3(1.12, 0.62, 1.02))
		_mi(body, _torus(8.4, 11.0, 20, 6), Vector3(25.0 * sd, 33, 0), m["gold"],
			Vector3(PI * 0.5, 0, 0))
		_mi(body, _sphere(2.6, 10, 5), Vector3(25.0 * sd, 42, 8), m["jade"])
	# 宽袖金边
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		_mi(rig["pivots"]["elbow_" + side], _cyl(9.4, 7.6, 12.0, 16),
			Vector3(0, -12, 0), m["robe"])
		_mi(rig["pivots"]["elbow_" + side], _torus(7.0, 9.0, 20, 6),
			Vector3(0, -17.0, 0), m["gold"], Vector3(PI * 0.5, 0, 0))
	_sash(rig, m, 8.0, 23.0)
	_cape(rig, m, 44.0, 66.0)
	_dragon_staff(rig, m)


# ------------------------------------------------------------------ 动作

static func _store_base(rig: Dictionary) -> void:
	var base := {}
	for k in rig["pivots"]:
		var n: Node3D = rig["pivots"][k]
		base[k] = {"p": n.position, "r": n.rotation, "s": n.scale}
	rig["base"] = base


static func _reset(rig: Dictionary) -> void:
	var base: Dictionary = rig.get("base", {})
	for k in base:
		var n: Node3D = rig["pivots"][k]
		var b: Dictionary = base[k]
		n.position = b["p"]
		n.rotation = b["r"]
		n.scale = b["s"]


## 四类动作姿态：idle / run / attack / hit
## 全部是分部件补间（绕枢轴旋转 + 位移 + 缩放），不依赖骨骼与蒙皮。
static func apply_pose(rig: Dictionary, action: String, t: float) -> void:
	_reset(rig)
	var p: Dictionary = rig["pivots"]
	var body: Node3D = p["body"]
	var head: Node3D = p["head"]
	var arm_r: Node3D = p["arm_r"]
	var arm_l: Node3D = p["arm_l"]
	var leg_r: Node3D = p["leg_r"]
	var leg_l: Node3D = p["leg_l"]
	var knee_r: Node3D = p["knee_r"]
	var knee_l: Node3D = p["knee_l"]
	var cape: Node3D = p.get("cape", null)
	var plume: Node3D = p.get("plume", null)
	var rune: Node3D = p.get("rune", null)
	var scarf: Node3D = p.get("scarf", null)
	var tail: Node3D = p.get("tail", null)
	var band: Node3D = p.get("band", null)
	rig["pose"] = action
	match action:
		"idle":
			body.position.y = 52.0 + sin(t * 2.2) * 1.6
			body.rotation.z = sin(t * 1.7) * 0.025
			body.rotation.x = sin(t * 1.1) * 0.015
			head.rotation.x = sin(t * 1.3 + 0.4) * 0.04
			head.rotation.z = sin(t * 1.6 + 1.0) * 0.03
			arm_r.rotation.z = -0.08 + sin(t * 2.0) * 0.02
			arm_l.rotation.z = 0.08 - sin(t * 2.0) * 0.02
			arm_r.rotation.x = sin(t * 1.5) * 0.03
			arm_l.rotation.x = -sin(t * 1.5 + 0.6) * 0.03
			if cape != null:
				cape.rotation.x = 0.10 + sin(t * 2.6) * 0.08
			if plume != null:
				plume.rotation.z = sin(t * 3.0) * 0.12
			if rune != null:
				rune.rotation.y = t * 0.9
			if scarf != null:
				scarf.rotation.x = 0.22 + sin(t * 2.4) * 0.12
			if tail != null:
				tail.rotation.y = sin(t * 1.5) * 0.10
			if band != null:
				band.rotation.z = 0.10 + sin(t * 2.8) * 0.10
		"run":
			var ph := t * 10.0
			body.position.y = 52.0 + absf(sin(ph)) * 7.0
			body.rotation.x = 0.14
			body.rotation.z = sin(ph) * 0.04
			leg_r.rotation.x = sin(ph) * 0.85
			leg_l.rotation.x = -sin(ph) * 0.85
			knee_r.rotation.x = maxf(0.0, -sin(ph)) * 1.0
			knee_l.rotation.x = maxf(0.0, sin(ph)) * 1.0
			arm_r.rotation.x = -sin(ph) * 0.7
			arm_l.rotation.x = sin(ph) * 0.7
			head.rotation.x = -0.06
			if cape != null:
				cape.rotation.x = 0.45 + sin(ph * 2.0) * 0.06
			if plume != null:
				plume.rotation.z = sin(ph) * 0.10
			if scarf != null:
				scarf.rotation.x = 0.85 + sin(ph * 2.0) * 0.10
			if tail != null:
				tail.rotation.x = -0.20 + sin(ph) * 0.10
		"attack":
			match int(rig["kind"]):
				8:
					_attack_alchemist(rig, t)
				9:
					_attack_bard(rig, t)
				10:
					_attack_ninja(rig, t)
				11:
					_attack_dragon(rig, t)
				_:
					_attack_default(rig, t)
		"hit":
			var a := sin(clampf(t, 0.0, 1.0) * PI)
			body.rotation.x = -0.30 * a
			body.position.z = -7.0 * a
			body.position.y = 52.0 + 3.0 * a
			head.rotation.x = -0.22 * a
			head.rotation.z = 0.12 * a
			arm_r.rotation.z = -0.60 * a
			arm_l.rotation.z = 0.60 * a
			arm_r.rotation.x = 0.25 * a
			arm_l.rotation.x = 0.25 * a
			leg_r.rotation.x = -0.25 * a
			leg_l.rotation.x = 0.20 * a
			if cape != null:
				cape.rotation.x = 0.55 * a
			if plume != null:
				plume.rotation.z = 0.30 * a
			if scarf != null:
				scarf.rotation.x = 0.55 * a
			if band != null:
				band.rotation.z = 0.35 * a


## 默认攻击：原有八职业共用的挥击（右臂抡斩 + 躯干前冲）
static func _attack_default(rig: Dictionary, t: float) -> void:
	var p: Dictionary = rig["pivots"]
	var body: Node3D = p["body"]
	var head: Node3D = p["head"]
	var arm_r: Node3D = p["arm_r"]
	var arm_l: Node3D = p["arm_l"]
	var leg_r: Node3D = p["leg_r"]
	var leg_l: Node3D = p["leg_l"]
	var knee_r: Node3D = p["knee_r"]
	var cape: Node3D = p.get("cape", null)
	var plume: Node3D = p.get("plume", null)
	var rune: Node3D = p.get("rune", null)
	var a := sin(clampf(t, 0.0, 1.0) * PI)
	var swing := smoothstep(0.16, 0.62, t)
	body.position.z = 10.0 * smoothstep(0.28, 0.58, t) * (1.0 - smoothstep(0.70, 1.0, t))
	body.rotation.x = -0.16 * a
	body.rotation.y = 0.18 * a
	head.rotation.x = 0.10 * a
	arm_r.rotation.x = lerpf(-2.35, -0.30, swing) * (1.0 - smoothstep(0.72, 1.0, t) * 0.9)
	arm_r.rotation.z = -0.22
	arm_l.rotation.x = -0.45 * a
	arm_l.rotation.z = 0.30 * a
	leg_r.rotation.x = 0.38
	leg_l.rotation.x = -0.28
	knee_r.rotation.x = 0.18
	if cape != null:
		cape.rotation.x = 0.40
	if plume != null:
		plume.rotation.z = -0.15 * a
	if rune != null:
		rune.rotation.y = t * 5.0


## 炼金术士攻击：后引蓄力 → 前抛翻腕 → 前压收势（扔药瓶）
static func _attack_alchemist(rig: Dictionary, t: float) -> void:
	var p: Dictionary = rig["pivots"]
	var body: Node3D = p["body"]
	var head: Node3D = p["head"]
	var arm_r: Node3D = p["arm_r"]
	var arm_l: Node3D = p["arm_l"]
	var elbow_r: Node3D = p["elbow_r"]
	var leg_r: Node3D = p["leg_r"]
	var leg_l: Node3D = p["leg_l"]
	var cape: Node3D = p.get("cape", null)
	var flask: Node3D = p.get("flask", null)
	var tt := clampf(t, 0.0, 1.0)
	var wind := smoothstep(0.0, 0.30, tt) * (1.0 - smoothstep(0.30, 0.42, tt))
	var throw_ := smoothstep(0.30, 0.48, tt)
	var follow := smoothstep(0.48, 0.72, tt) * (1.0 - smoothstep(0.84, 1.0, tt))
	body.position.y = 52.0 - 4.0 * wind
	body.position.z = -4.0 * wind + 13.0 * throw_ * (1.0 - smoothstep(0.78, 1.0, tt))
	body.rotation.x = -0.10 * wind + 0.20 * follow
	body.rotation.y = 0.26 * wind - 0.30 * throw_
	head.rotation.x = 0.10 * throw_
	arm_r.rotation.x = lerpf(-0.20, -2.45, wind)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, -0.18, throw_)
	arm_r.rotation.z = -0.30 + 0.18 * throw_
	elbow_r.rotation.x = -0.90 * wind - 0.60 * throw_
	arm_l.rotation.x = -0.55 * wind - 0.25 * follow
	arm_l.rotation.z = 0.25 * wind + 0.35 * throw_
	leg_r.rotation.x = 0.22 + 0.20 * wind
	leg_l.rotation.x = -0.20 - 0.12 * wind
	if flask != null:
		flask.rotation.x = -0.40 * wind + 2.40 * throw_
	if cape != null:
		cape.rotation.x = 0.30 + 0.50 * follow


## 吟游诗人攻击：左手按弦，右手横扫拨弦，躯干随节奏侧摆（音波）
static func _attack_bard(rig: Dictionary, t: float) -> void:
	var p: Dictionary = rig["pivots"]
	var body: Node3D = p["body"]
	var head: Node3D = p["head"]
	var arm_r: Node3D = p["arm_r"]
	var arm_l: Node3D = p["arm_l"]
	var elbow_r: Node3D = p["elbow_r"]
	var elbow_l: Node3D = p["elbow_l"]
	var leg_r: Node3D = p["leg_r"]
	var leg_l: Node3D = p["leg_l"]
	var cape: Node3D = p.get("cape", null)
	var lute: Node3D = p.get("lute", null)
	var tt := clampf(t, 0.0, 1.0)
	var raise_ := smoothstep(0.0, 0.22, tt)
	var sweep := smoothstep(0.22, 0.55, tt)
	var settle := smoothstep(0.55, 0.85, tt)
	body.position.y = 52.0 + 3.0 * sin(tt * PI)
	body.rotation.y = -0.16 * raise_ + 0.30 * sweep - 0.14 * settle
	body.rotation.z = 0.05 * sin(tt * TAU)
	head.rotation.y = -0.10 * raise_ + 0.18 * sweep
	head.rotation.x = 0.08 * sin(tt * PI * 3.0)
	arm_r.rotation.x = lerpf(-0.45, -1.00, raise_)
	arm_r.rotation.z = lerpf(-0.30, 0.95, sweep)
	elbow_r.rotation.x = -0.75 + 0.25 * sin(tt * PI * 4.0)
	arm_l.rotation.x = -1.00
	arm_l.rotation.z = -0.55
	elbow_l.rotation.x = -0.70
	leg_r.rotation.x = 0.18 * sin(tt * PI * 2.0)
	leg_l.rotation.x = -0.12
	if lute != null:
		lute.rotation.z = -0.75 + 0.12 * sin(tt * PI * 2.0)
	if cape != null:
		cape.rotation.x = 0.30 + 0.25 * sweep


## 忍者攻击：下蹲蓄势 → 前冲半转 → 双臂交叉苦无 → 展开收势（瞬身）
static func _attack_ninja(rig: Dictionary, t: float) -> void:
	var p: Dictionary = rig["pivots"]
	var body: Node3D = p["body"]
	var head: Node3D = p["head"]
	var arm_r: Node3D = p["arm_r"]
	var arm_l: Node3D = p["arm_l"]
	var elbow_r: Node3D = p["elbow_r"]
	var elbow_l: Node3D = p["elbow_l"]
	var leg_r: Node3D = p["leg_r"]
	var leg_l: Node3D = p["leg_l"]
	var knee_r: Node3D = p["knee_r"]
	var knee_l: Node3D = p["knee_l"]
	var cape: Node3D = p.get("cape", null)
	var scarf: Node3D = p.get("scarf", null)
	var cross_fx: Node3D = p.get("cross_fx", null)
	var tt := clampf(t, 0.0, 1.0)
	var crouch := smoothstep(0.0, 0.18, tt) * (1.0 - smoothstep(0.30, 0.46, tt))
	var dash := smoothstep(0.18, 0.38, tt) * (1.0 - smoothstep(0.62, 0.80, tt))
	var cross := smoothstep(0.58, 0.72, tt) * (1.0 - smoothstep(0.84, 0.96, tt))
	var finish := smoothstep(0.80, 1.0, tt)
	body.position.y = 52.0 - 14.0 * crouch + 6.0 * dash
	body.position.z = 30.0 * dash - 8.0 * finish
	body.rotation.x = 0.28 * crouch + 0.18 * dash
	# 瞬身只在起手阶段快速半转，收招时转回正面，保证交叉苦无可读
	body.rotation.y = 1.60 * smoothstep(0.18, 0.40, tt) * (1.0 - smoothstep(0.46, 0.60, tt))
	body.scale = Vector3(1.0, 1.0 - 0.10 * crouch, 1.0 + 0.10 * dash)
	leg_r.rotation.x = 0.90 * crouch
	leg_l.rotation.x = -0.80 * crouch
	knee_r.rotation.x = 0.70 * crouch
	knee_l.rotation.x = 0.70 * crouch
	arm_r.rotation.z = lerpf(-0.20, 0.55, cross)
	arm_l.rotation.z = lerpf(0.20, -0.55, cross)
	arm_r.rotation.x = -0.50 * crouch - 0.75 * cross
	arm_l.rotation.x = -0.50 * crouch - 0.75 * cross
	# 肘部向内折，让两把小苦无在胸前交叉成 X
	elbow_r.rotation.z = 1.10 * cross
	elbow_l.rotation.z = -1.10 * cross
	head.rotation.x = 0.20 * crouch - 0.10 * cross
	if scarf != null:
		scarf.rotation.x = 0.50 + 1.10 * dash
	if cape != null:
		cape.rotation.x = 0.50 + 0.90 * dash
	if cross_fx != null:
		# 交叉帧展开 X：刀身出现在胸前，随收势缩回
		cross_fx.scale = Vector3(cross, cross, cross)
		cross_fx.rotation.y = 0.25 * cross


## 龙骑士攻击：下蹲 → 跃起抬枪 → 俯冲下刺 → 落地回正
static func _attack_dragon(rig: Dictionary, t: float) -> void:
	var p: Dictionary = rig["pivots"]
	var body: Node3D = p["body"]
	var head: Node3D = p["head"]
	var arm_r: Node3D = p["arm_r"]
	var arm_l: Node3D = p["arm_l"]
	var elbow_r: Node3D = p["elbow_r"]
	var leg_r: Node3D = p["leg_r"]
	var leg_l: Node3D = p["leg_l"]
	var knee_r: Node3D = p["knee_r"]
	var knee_l: Node3D = p["knee_l"]
	var cape: Node3D = p.get("cape", null)
	var tail: Node3D = p.get("tail", null)
	var lance: Node3D = p.get("lance", null)
	var tt := clampf(t, 0.0, 1.0)
	var crouch := smoothstep(0.0, 0.22, tt) * (1.0 - smoothstep(0.30, 0.46, tt))
	var rise := smoothstep(0.22, 0.45, tt) * (1.0 - smoothstep(0.55, 0.68, tt))
	var dive := smoothstep(0.52, 0.74, tt) * (1.0 - smoothstep(0.88, 1.0, tt))
	var settle := smoothstep(0.86, 1.0, tt)
	body.position.y = 52.0 - 12.0 * crouch + 26.0 * rise - 14.0 * dive - 3.0 * settle
	body.position.z = -3.0 * crouch + 8.0 * rise + 24.0 * dive
	body.rotation.x = 0.12 * crouch + 0.55 * rise + 0.75 * dive
	head.rotation.x = -0.15 * rise + 0.20 * dive
	arm_r.rotation.x = lerpf(0.20, -1.80, crouch)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, -0.60, rise)
	arm_r.rotation.x = lerpf(arm_r.rotation.x, 0.90, dive)
	arm_r.rotation.z = -0.10
	elbow_r.rotation.x = -0.25 * dive
	arm_l.rotation.x = -0.60 * rise - 0.30 * dive
	arm_l.rotation.z = 0.40 * rise
	leg_r.rotation.x = 0.80 * crouch + 0.70 * rise - 0.30 * settle
	leg_l.rotation.x = -0.70 * crouch - 0.40 * rise
	knee_r.rotation.x = 0.90 * crouch + 0.60 * rise
	knee_l.rotation.x = 0.80 * crouch + 0.40 * rise
	if lance != null:
		lance.rotation.x = -0.50 * crouch + 0.60 * dive
	if cape != null:
		cape.rotation.x = 0.25 + 0.70 * rise + 0.40 * dive
	if tail != null:
		tail.rotation.x = -0.20 * rise + 0.30 * dive


static func pose_meta() -> Dictionary:
	return {
		"idle": "呼吸：躯干上下 1.6u、左右微摆 0.025rad，头部滞后摆动，披风/羽饰独立摆动",
		"run": "小跑：髋部 7u 弹跳，双腿 ±0.85rad 交替，膝部回勾，手臂反相摆动，披风后扬",
		"attack": "挥击：右臂从 -2.35rad 蓄力扫到 -0.30rad，躯干前冲 10u 并侧转 0.18rad",
		"hit": "受击：躯干后仰 0.30rad、后撤 7u，双手外张，头部侧甩，披风外翻",
	}


## 攻击关键帧说明：新增四职业各自独立，其余沿用挥击
static func attack_meta(kind: int) -> String:
	match kind:
		8:
			return "扔药瓶：右臂后引 -2.45rad 蓄力 → 前抛翻腕 → 身体前压 13u 收势"
		9:
			return "拨弦：左手按弦，右手从 -0.90rad 横扫到 +1.05rad，躯干侧摆 0.30rad"
		10:
			return "瞬身：下蹲 -14u → 前冲 30u 半转 1.40rad → 双臂交叉苦无 → 展开收势"
		11:
			return "跃击：下蹲 -12u → 跃起 +26u 抬枪 → 俯冲 24u 下刺 → 落地回正"
		_:
			return String(pose_meta()["attack"])


## 职业技能展示信息
static func skill_meta(kind: int) -> Dictionary:
	return SKILLS[clampi(kind, 0, SKILLS.size() - 1)]


## 职业语音路径（普通话 zh / 粤语 yue）；文件缺失时由调用方静默跳过
static func voice_event_path(kind: int, event := "skill", lang := "zh") -> String:
	var slug: String = VOICE_SLUGS[clampi(kind, 0, VOICE_SLUGS.size() - 1)]
	var ev := event if event in VOICE_EVENTS else "skill"
	var lg := lang if lang in VOICE_LANGS else "zh"
	return "res://assets/audio/voices/cn/%s_%s_%s.wav" % [slug, ev, lg]
