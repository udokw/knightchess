extends RefCounted
## 国风系列 · 剑客 —— 全新骨架（从零搭建，不复用旧 PieceRig 的身体/比例/服装）
##
## 设计基准（对齐 cn 概念图）：
##   白衣红缘、高马尾红发带、持长剑；约 3.3 头身，肩窄腰收、下摆外扩。
## 骨架约定（Y 向上，面朝 +Z，脚底 y=0）：
##   hips(58) → spine(64) → head(113)；肩 y=102，肘 y=82，腕 y=64；
##   髋 y=56，膝 y=34，踝 y=14，靴底 y≈0。
## 只做静态展示姿态；后续动作按这套新枢轴再补。

const H := {
	"hips": 58.0,
	"spine": 64.0,
	"head": 113.0,
	"shoulder_y": 0.0,
}

## ------------------------------------------------------------------ 材质

static var _tex_fabric_n: ImageTexture
static var _tex_fabric_a: ImageTexture
static var _tex_satin_n: ImageTexture
static var _tex_skin_n: ImageTexture
static var _tex_metal_n: ImageTexture
static var _tex_metal_r: ImageTexture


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


static func _materials() -> Dictionary:
	var m := {}
	# 布料：真丝/细棉，无镜面高光，叠程序化织纹
	if _tex_fabric_n == null:
		_tex_fabric_n = _noise_normal(64, 0.24, 71, 1.25)
		_tex_fabric_a = _noise_albedo(64, 0.14, 72, 0.93, 1.0)
		_tex_satin_n = _noise_normal(64, 0.10, 73, 0.45)
	if _tex_metal_n == null:
		_tex_metal_n = _noise_normal(64, 0.07, 74, 0.35)
		_tex_metal_r = _noise_albedo(64, 0.20, 75, 0.82, 1.0)

	m["white"] = _cloth(Color("f2ece0"))
	m["white_shade"] = _cloth(Color("ddd4c4"))
	m["red"] = _satin(Color("b23a35"))
	m["red_dark"] = _satin(Color("7e2422"))
	m["red_light"] = _satin(Color("cf5a50"))
	m["ink"] = _cloth(Color("24262c"))
	m["ink_soft"] = _cloth(Color("34363e"))
	m["skin"] = _skin(Color("ffd9c4"))
	m["skin_shade"] = _skin(Color("eab49b"))
	m["hair"] = _hair(Color("1a1b22"))
	m["hair_light"] = _hair(Color("2e3039"))
	m["steel"] = _metal(Color("c9d3e0"), 0.86, 0.26)
	m["steel_edge"] = _metal(Color("eef4fb"), 0.92, 0.16)
	m["gold"] = _metal(Color("dfb45c"), 0.84, 0.30)
	m["leather"] = _mat(Color("5c2a26"), 0.0, 0.78)
	m["eye_white"] = _mat(Color("fdfdff"), 0.0, 0.28)
	m["iris"] = _mat(Color("6b4432"), 0.0, 0.22)
	m["pupil"] = _mat(Color("121418"), 0.0, 0.20)
	m["highlight"] = _glow(Color("ffffff"), 1.2)
	m["lash"] = _mat(Color("2a1a1c"), 0.0, 0.48)
	m["mouth"] = _mat(Color("b3585a"), 0.0, 0.55)
	m["blush"] = _mat(Color("ffb2b6"), 0.0, 0.86)
	m["jade"] = _jade()
	return m


static func _mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


static func _cloth(c: Color) -> StandardMaterial3D:
	var m := _mat(c, 0.0, 0.94)
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.albedo_texture = _tex_fabric_a
	m.normal_enabled = true
	m.normal_texture = _tex_fabric_n
	m.normal_scale = 0.5
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.6, 0.6, 0.6)
	return m


## 红缘/腰带：缎面，有一层柔和高光而不是塑料镜面
static func _satin(c: Color) -> StandardMaterial3D:
	var m := _mat(c, 0.04, 0.52)
	m.normal_enabled = true
	m.normal_texture = _tex_satin_n
	m.normal_scale = 0.4
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.9, 0.9, 0.9)
	m.rim_enabled = true
	m.rim = 0.16
	m.rim_tint = 0.35
	return m


static func _skin(c: Color) -> StandardMaterial3D:
	var m := _mat(c, 0.0, 0.58)
	m.metallic_specular = 0.30
	m.subsurf_scatter_enabled = true
	m.subsurf_scatter_strength = 0.12
	m.rim_enabled = true
	m.rim = 0.10
	m.rim_tint = 0.42
	return m


static func _hair(c: Color) -> StandardMaterial3D:
	var m := _mat(c, 0.0, 0.38)
	m.metallic_specular = 0.45
	m.rim_enabled = true
	m.rim = 0.34
	m.rim_tint = 0.30
	return m


static func _metal(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := _mat(c, metal, rough)
	m.albedo_texture = _tex_metal_r
	m.roughness_texture = _tex_metal_r
	m.normal_enabled = true
	m.normal_texture = _tex_metal_n
	m.normal_scale = 0.28
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.4, 0.4, 0.4)
	m.rim_enabled = true
	m.rim = 0.18
	m.rim_tint = 0.25
	return m


static func _glow(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


static func _jade() -> StandardMaterial3D:
	var m := _mat(Color("5fc48d"), 0.10, 0.28)
	m.emission_enabled = true
	m.emission = Color("2f8f62")
	m.emission_energy_multiplier = 0.45
	return m


## ------------------------------------------------------------------ 网格工具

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
	c.height = h
	c.radial_segments = seg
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


## ------------------------------------------------------------------ 组装

static func build() -> Dictionary:
	var root := Node3D.new()
	root.name = "Swordsman"
	var m := _materials()
	var rig := {"root": root, "mats": m, "pivots": {}}

	var body := _pivot(root, Vector3.ZERO, "Body")
	rig["pivots"]["body"] = body
	var hips := _pivot(body, Vector3(0, H["hips"], 0), "Hips")
	rig["pivots"]["hips"] = hips
	var spine := _pivot(body, Vector3(0, H["spine"], 0), "Spine")
	rig["pivots"]["spine"] = spine
	var head := _pivot(body, Vector3(0, H["head"], 0), "Head")
	rig["pivots"]["head"] = head

	_build_legs(rig, m, hips)
	_build_torso(rig, m, spine)
	_build_head(rig, m, head)
	_build_robe(rig, m, body, hips, spine)
	_build_sword(rig, m)

	# 静态自信站姿：重心略偏右腿，头轻侧转，剑尖斜指后下
	hips.rotation.z = 0.030
	spine.rotation.z = -0.030
	spine.rotation.y = -0.060
	head.rotation.y = 0.085
	head.rotation.z = 0.035
	(rig["pivots"]["leg_r"] as Node3D).rotation.x = 0.055
	(rig["pivots"]["leg_l"] as Node3D).rotation.x = -0.035
	(rig["pivots"]["arm_r"] as Node3D).rotation.z = -0.10
	(rig["pivots"]["arm_l"] as Node3D).rotation.z = 0.13
	(rig["pivots"]["arm_l"] as Node3D).rotation.x = -0.10
	(rig["pivots"]["elbow_l"] as Node3D).rotation.x = -0.16
	return rig


## 腿：髋球 → 大腿 → 膝 → 小腿 → 靴（体块比旧骨架更修长，膝以下收窄）
static func _build_legs(rig: Dictionary, m: Dictionary, hips: Node3D) -> void:
	_mi(hips, _sphere(15.5, 24, 12), Vector3(0, 0, 0), m["white"],
		Vector3.ZERO, Vector3(1.18, 0.78, 0.98))
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		var leg := _pivot(hips, Vector3(10.5 * sd, -2, 0), "Leg_" + side)
		rig["pivots"]["leg_" + side] = leg
		_mi(leg, _sphere(8.0, 18, 9), Vector3.ZERO, m["white"])
		# 大腿：内层裤 + 外层袍摆覆盖，先给白绸裤
		_mi(leg, _capsule(7.2, 24.0), Vector3(0, -11, 0), m["white_shade"])
		var knee := _pivot(leg, Vector3(0, -22, 0), "Knee_" + side)
		rig["pivots"]["knee_" + side] = knee
		_mi(knee, _sphere(7.0, 16, 8), Vector3.ZERO, m["white_shade"])
		_mi(knee, _capsule(6.0, 18.0), Vector3(0, -9, 0), m["white_shade"])
		# 绑腿红带
		_mi(knee, _torus(5.6, 7.4, 18, 6), Vector3(0, -16.0, 0), m["red"],
			Vector3(PI * 0.5, 0, 0))
		var ankle := _pivot(knee, Vector3(0, -19, 0), "Ankle_" + side)
		rig["pivots"]["ankle_" + side] = ankle
		# 黑靴：靴筒 + 圆头 + 红沿
		_mi(ankle, _cyl(6.4, 7.0, 10.0, 18), Vector3(0, 2.0, 0), m["ink"])
		_mi(ankle, _torus(6.2, 7.8, 18, 6), Vector3(0, 6.8, 0), m["red"],
			Vector3(PI * 0.5, 0, 0))
		_mi(ankle, _box(Vector3(12.6, 6.6, 20.0)), Vector3(0, -4.4, 4.0), m["ink"])
		_mi(ankle, _sphere(6.4, 18, 9), Vector3(0, -4.2, 12.0), m["ink"],
			Vector3.ZERO, Vector3(1.02, 0.66, 1.12))
		_mi(ankle, _box(Vector3(12.8, 1.8, 3.0)), Vector3(0, -1.4, 19.2), m["red"])


## 躯干：收腰 + 挺胸，内衬、胸甲层、肩线分层
static func _build_torso(rig: Dictionary, m: Dictionary, spine: Node3D) -> void:
	# 腰腹（内层白绸）
	_mi(spine, _cyl(17.0, 19.0, 24.0, 28), Vector3(0, 8, 0), m["white"])
	# 胸廓：上宽下收，做出体块转折
	_mi(spine, _cyl(21.0, 17.5, 22.0, 28), Vector3(0, 30, 0), m["white"])
	_mi(spine, _sphere(19.0, 24, 12), Vector3(0, 39, 0), m["white"],
		Vector3.ZERO, Vector3(1.10, 0.55, 0.92))
	# 后背弧度，避免正面像一个直筒
	_mi(spine, _sphere(17.0, 22, 11), Vector3(0, 30, -5.0), m["white"],
		Vector3.ZERO, Vector3(1.0, 1.15, 0.55))
	# 脖子 + 立领底
	_mi(spine, _cyl(5.6, 6.6, 12.0, 16), Vector3(0, 48.0, 0), m["skin"])
	_mi(spine, _cyl(7.4, 8.4, 6.0, 20), Vector3(0, 44.0, 0), m["white_shade"])
	# 交领：左右两片前襟，从肩斜压到腰，做出“衣层厚度”
	for sd in [-1.0, 1.0]:
		_mi(spine, _box(Vector3(15.0, 34.0, 2.6)), Vector3(6.4 * sd, 27.0, 17.8),
			m["white"], Vector3(0, 0, -0.34 * sd))
		# 红缘：压在前襟外侧的一道窄边
		_mi(spine, _box(Vector3(3.6, 34.4, 2.9)), Vector3(13.2 * sd, 26.6, 18.2),
			m["red"], Vector3(0, 0, -0.34 * sd))
	# 领口 V 字红边
	for sd in [-1.0, 1.0]:
		_mi(spine, _box(Vector3(3.2, 15.0, 3.0)), Vector3(4.8 * sd, 38.0, 18.6),
			m["red"], Vector3(0, 0, -0.72 * sd))
	# 肩甲：白色圆肩，红缘压边
	for sd in [-1.0, 1.0]:
		_mi(spine, _sphere(11.5, 20, 10), Vector3(20.0 * sd, 38.0, 0),
			m["white"], Vector3.ZERO, Vector3(1.12, 0.66, 1.0))
		_mi(spine, _torus(8.0, 9.6, 20, 6), Vector3(20.0 * sd, 33.8, 0),
			m["red"], Vector3(PI * 0.5, 0, 0))
	# 手臂：肩 → 肘 → 腕，宽袖在肘部张开
	for sd in [-1.0, 1.0]:
		var side := "r" if sd < 0.0 else "l"
		var arm := _pivot(spine, Vector3(21.0 * sd, 38.0, 0), "Arm_" + side)
		rig["pivots"]["arm_" + side] = arm
		_mi(arm, _sphere(7.2, 18, 9), Vector3.ZERO, m["white"])
		_mi(arm, _capsule(6.0, 20.0), Vector3(0, -10, 0), m["white"])
		var elbow := _pivot(arm, Vector3(0, -20, 0), "Elbow_" + side)
		rig["pivots"]["elbow_" + side] = elbow
		_mi(elbow, _sphere(6.0, 16, 8), Vector3.ZERO, m["white"])
		_mi(elbow, _capsule(5.4, 17.0), Vector3(0, -8.5, 0), m["skin"])
		# 宽袖：上窄下阔的喇叭袖，外侧开口
		_mi(arm, _cyl(7.0, 10.5, 20.0, 20), Vector3(0, -10.0, 0), m["white"])
		_mi(elbow, _cyl(10.2, 12.6, 16.0, 20), Vector3(0, -8.0, 0), m["white"])
		_mi(elbow, _torus(9.6, 11.6, 22, 6), Vector3(0, -15.6, 0), m["red"],
			Vector3(PI * 0.5, 0, 0))
		# 手
		var hand := _pivot(elbow, Vector3(0, -18.0, 0), "Hand_" + side)
		rig["pivots"]["hand_" + side] = hand
		_mi(hand, _sphere(4.9, 16, 8), Vector3(0, 0, 0), m["skin"],
			Vector3.ZERO, Vector3(0.9, 1.05, 0.72))
		_mi(hand, _sphere(2.6, 12, 6), Vector3(0, -3.0, 2.2), m["skin"],
			Vector3.ZERO, Vector3(1.1, 0.8, 1.0))
	# 腰封：红缎宽带 + 结 + 两条垂带
	_mi(spine, _cyl(18.2, 18.8, 7.4, 26), Vector3(0, 6.0, 0), m["red"])
	_mi(spine, _sphere(5.2, 14, 7), Vector3(0, 6.0, 18.6), m["red_light"],
		Vector3.ZERO, Vector3(1.15, 0.9, 0.7))
	for sd in [-1.0, 1.0]:
		_mi(spine, _box(Vector3(4.2, 25.0, 1.6)), Vector3(4.6 * sd, -6.0, 19.0),
			m["red_dark"], Vector3(0.05, 0, 0.05 * sd))
	# 腰侧玉坠 + 红穗
	_mi(spine, _capsule(1.0, 10.0, 8), Vector3(-15.0, 2.0, 15.0), m["gold"],
		Vector3(0.25, 0, 0.35))
	_mi(spine, _torus(2.2, 3.4, 14, 6), Vector3(-15.6, -4.4, 15.6), m["jade"],
		Vector3(PI * 0.5, 0.0, 0.35))
	for i in 3:
		_mi(spine, _capsule(1.1, 11.0, 6), Vector3(-15.9 + 0.9 * float(i), -12.0 - float(i) * 1.2, 15.8),
			m["red"], Vector3(0.08, 0, 0.10 * float(i - 1)))


## 头部：椭圆脸 + 下颌收尖；发型为高马尾，发带用红缎
static func _build_head(rig: Dictionary, m: Dictionary, head: Node3D) -> void:
	# 颅骨 / 下巴 / 脸颊：三层体块拼出瓜子脸
	_mi(head, _sphere(22.0, 32, 18), Vector3(0, 20, 0), m["skin"],
		Vector3.ZERO, Vector3(1.0, 1.08, 0.96))
	_mi(head, _sphere(14.6, 26, 14), Vector3(0, 7.0, 4.0), m["skin"],
		Vector3.ZERO, Vector3(1.03, 0.86, 0.92))
	for sd in [-1.0, 1.0]:
		_mi(head, _sphere(7.4, 18, 9), Vector3(10.8 * sd, 11.0, 15.0), m["skin"],
			Vector3.ZERO, Vector3(1.0, 0.82, 0.8))
		# 耳朵
		_mi(head, _sphere(4.2, 14, 7), Vector3(21.0 * sd, 18.0, 1.0), m["skin_shade"],
			Vector3.ZERO, Vector3(0.55, 1.0, 0.85))
	_build_face(rig, m, head)
	_build_hair(rig, m, head)


static func _build_face(rig: Dictionary, m: Dictionary, head: Node3D) -> void:
	for sd in [-1.0, 1.0]:
		# 眼白：大而略上挑；虹膜靠上，留出下眼白
		_mi(head, _sphere(6.4, 22, 11), Vector3(8.8 * sd, 21.6, 18.9),
			m["eye_white"], Vector3.ZERO, Vector3(1.0, 1.22, 0.34))
		_mi(head, _sphere(4.5, 20, 10), Vector3(8.8 * sd, 21.2, 20.9),
			m["iris"], Vector3.ZERO, Vector3(1.0, 1.12, 0.42))
		_mi(head, _sphere(2.15, 14, 7), Vector3(8.8 * sd, 21.0, 21.9),
			m["pupil"], Vector3.ZERO, Vector3(1.0, 1.12, 0.36))
		# 上下两个高光，眼睛更通透
		_mi(head, _sphere(1.55, 10, 5), Vector3(8.8 * sd - 1.6 * sd, 23.2, 22.4),
			m["highlight"])
		_mi(head, _sphere(0.8, 8, 4), Vector3(8.8 * sd + 1.7 * sd, 19.8, 22.3),
			m["highlight"])
		# 上眼线：粗一点、尾端上挑
		_mi(head, _box(Vector3(12.6, 1.7, 1.3)), Vector3(8.8 * sd, 26.6, 20.0),
			m["lash"], Vector3(0, 0, 0.13 * sd))
		_mi(head, _box(Vector3(2.6, 1.0, 1.1)), Vector3(14.6 * sd, 27.3, 19.7),
			m["lash"], Vector3(0, 0, 0.34 * sd))
		# 眉：细长、眉尾略下压
		_mi(head, _box(Vector3(8.6, 1.35, 1.2)), Vector3(8.8 * sd, 31.6, 19.6),
			m["hair"], Vector3(0, 0, -0.06 * sd))
		# 腮红
		_mi(head, _sphere(3.4, 14, 7), Vector3(15.6 * sd, 12.2, 17.6),
			m["blush"], Vector3.ZERO, Vector3(1.25, 0.5, 0.28))
		# 鬓发：贴脸垂下一缕
		_mi(head, _cyl(3.6, 1.6, 26.0, 10), Vector3(19.2 * sd, 10.0, 10.5),
			m["hair"], Vector3(0.10, 0, 0.06 * sd))
	# 鼻尖
	_mi(head, _sphere(1.35, 10, 5), Vector3(0, 14.6, 21.3), m["skin_shade"])
	# 嘴：中线 + 上挑嘴角
	_mi(head, _box(Vector3(4.4, 1.15, 0.9)), Vector3(0, 8.9, 20.9), m["mouth"])
	_mi(head, _box(Vector3(2.0, 0.95, 0.9)), Vector3(-3.0, 9.5, 20.8),
		m["mouth"], Vector3(0, 0, 0.45))
	_mi(head, _box(Vector3(2.0, 0.95, 0.9)), Vector3(3.0, 9.5, 20.8),
		m["mouth"], Vector3(0, 0, -0.45))


static func _build_hair(rig: Dictionary, m: Dictionary, head: Node3D) -> void:
	# 后脑发团：略往后压，不遮脸
	_mi(head, _sphere(23.4, 28, 14), Vector3(0, 22.0, -4.5), m["hair"],
		Vector3.ZERO, Vector3(1.02, 1.02, 0.92))
	# 头顶发盖：形成额前发际线
	_mi(head, _sphere(23.0, 28, 14), Vector3(0, 33.5, -1.0), m["hair"],
		Vector3.ZERO, Vector3(1.02, 0.60, 1.0))
	# 刘海：五缕错落，收在眉上
	for i in 5:
		var x := -15.0 + float(i) * 7.5
		_mi(head, _sphere(5.6, 16, 8), Vector3(x, 34.5 - absf(x) * 0.06, 17.6),
			m["hair"], Vector3(0.18, 0.0, -0.10 + 0.05 * float(i)),
			Vector3(1.0, 1.25, 0.62))
	# 两侧鬓发束：从耳前绕到肩
	for sd in [-1.0, 1.0]:
		_mi(head, _cyl(4.6, 2.2, 34.0, 12), Vector3(20.4 * sd, 4.0, 5.0),
			m["hair"], Vector3(0.06, 0.0, 0.10 * sd))
	# 高马尾：红发带 + 四节发束，向后上扬再垂落
	var tie := _pivot(head, Vector3(0, 32.0, -18.0), "PonytailRoot")
	tie.rotation = Vector3(-0.55, 0.0, 0.0)
	rig["pivots"]["ponytail"] = tie
	_mi(tie, _torus(4.4, 6.2, 20, 6), Vector3.ZERO, m["red"],
		Vector3(PI * 0.5, 0, 0))
	_mi(tie, _sphere(5.0, 14, 7), Vector3(0, -2.0, -1.0), m["hair"])
	var seg := tie
	var lengths := [17.0, 16.0, 14.0, 12.0]
	var radii := [6.6, 5.4, 4.2, 2.8]
	for i in lengths.size():
		var next := _pivot(seg, Vector3(0, -float(lengths[i]) + 2.0, -2.0),
			"Pony_%d" % i)
		next.rotation = Vector3(0.16 - 0.05 * float(i), 0.0, 0.06 * float(i - 1))
		_mi(next, _cyl(float(radii[i]), float(radii[i]) - 1.2, float(lengths[i]), 12),
			Vector3(0, -float(lengths[i]) * 0.5 + 2.0, 0), m["hair"])
		_mi(next, _sphere(float(radii[i]) - 0.4, 14, 7), Vector3(0, 2.0, 0),
			m["hair"], Vector3.ZERO, Vector3(1.0, 0.75, 1.0))
		if i == 1:
			_mi(next, _torus(radii[i] - 0.6, radii[i] + 1.2, 18, 6),
				Vector3(0, -2.0, 0), m["red"], Vector3(PI * 0.5, 0, 0))
		seg = next


## 外袍：交领上衣已在上半身，这里补下摆、腰封下的层叠裙摆与飘带
static func _build_robe(rig: Dictionary, m: Dictionary, body: Node3D,
		hips: Node3D, spine: Node3D) -> void:
	# 内裙：整圈白绸，给裙摆体积
	_mi(hips, _cyl(19.0, 31.0, 46.0, 28), Vector3(0, -22.0, 0), m["white_shade"])
	# 外层裙片：八片留出前中开衩，每片有厚度和红缘
	var angles := [-2.75, -1.95, -1.15, 1.15, 1.95, 2.75]
	for a in angles:
		var r := 21.0
		var px := sin(a) * r
		var pz := cos(a) * r
		var panel := Node3D.new()
		panel.name = "SkirtPanel"
		panel.position = Vector3(px, -20.0, pz)
		panel.rotation = Vector3(0.10, a, 0.0)
		hips.add_child(panel)
		# 上窄下宽：用两层薄板叠出布面与厚度
		_mi(panel, _box(Vector3(15.6, 46.0, 2.0)), Vector3(0, -6.0, 1.7), m["white"])
		_mi(panel, _box(Vector3(16.8, 45.4, 1.2)), Vector3(0, -6.2, 2.9), m["white"])
		_mi(panel, _box(Vector3(16.6, 3.2, 2.6)), Vector3(0, -28.6, 2.0), m["red"])
		# 外扩：下摆稍微向外翻
		panel.rotation.x = 0.14
	# 前中两片短摆，露出裤腿，走动感更强
	for sd in [-1.0, 1.0]:
		var panel := Node3D.new()
		panel.name = "SkirtFront"
		panel.position = Vector3(9.0 * sd, -18.0, 16.0)
		panel.rotation = Vector3(0.10, 0.34 * sd, 0.0)
		hips.add_child(panel)
		_mi(panel, _box(Vector3(13.0, 34.0, 2.0)), Vector3(0, -10.0, 0.0), m["white"])
		_mi(panel, _box(Vector3(13.6, 3.0, 2.4)), Vector3(0, -26.0, 0.3), m["red"])
	# 背后长摆：加一片，让背面不是平板
	var back := Node3D.new()
	back.name = "SkirtBack"
	back.position = Vector3(0, -18.0, -20.0)
	hips.add_child(back)
	_mi(back, _box(Vector3(30.0, 48.0, 2.2)), Vector3(0, -8.0, -1.0), m["white"])
	_mi(back, _box(Vector3(30.4, 3.2, 2.6)), Vector3(0, -30.0, -1.2), m["red"])
	# 红色飘带：从腰封后侧垂下
	for sd in [-1.0, 1.0]:
		var ribbon := _pivot(spine, Vector3(8.0 * sd, 4.0, -17.0), "Ribbon")
		ribbon.rotation = Vector3(0.10, 0.0, 0.06 * sd)
		_mi(ribbon, _box(Vector3(3.0, 34.0, 1.2)), Vector3(0, -17.0, 0), m["red_dark"])
		_mi(ribbon, _box(Vector3(2.2, 8.0, 1.0)), Vector3(0, -36.0, 0.2), m["red"])


## 长剑：右手持，剑尖斜指后下；剑身有中脊与护手，穗子为红
static func _build_sword(rig: Dictionary, m: Dictionary) -> void:
	var hand: Node3D = rig["pivots"]["hand_r"]
	var sword := _pivot(hand, Vector3(0, -1.0, 2.0), "Sword")
	rig["pivots"]["sword"] = sword
	sword.rotation = Vector3(0.38, 0.12, 0.52)
	# 剑柄（红绳缠绕）+ 金护手 + 剑首
	_mi(sword, _cyl(2.5, 2.5, 13.0, 10), Vector3(0, -6.0, 0), m["leather"])
	for i in 5:
		_mi(sword, _torus(2.3, 3.1, 12, 5), Vector3(0, -1.0 - float(i) * 2.4, 0),
			m["red_dark"], Vector3(PI * 0.5, 0, 0))
	_mi(sword, _box(Vector3(13.6, 2.2, 3.0)), Vector3(0, -13.0, 0), m["gold"])
	_mi(sword, _sphere(2.9, 14, 7), Vector3(0, 1.4, 0), m["gold"],
		Vector3.ZERO, Vector3(1.0, 0.8, 1.0))
	# 剑身：中脊 + 双刃 + 剑尖
	_mi(sword, _box(Vector3(4.2, 68.0, 1.5)), Vector3(0, -47.0, 0), m["steel"])
	_mi(sword, _box(Vector3(1.2, 68.0, 2.2)), Vector3(0, -47.0, 0), m["steel_edge"])
	_mi(sword, _box(Vector3(3.0, 5.0, 1.2)), Vector3(0, -83.0, 0), m["steel_edge"],
		Vector3.ZERO, Vector3(1.0, 1.0, 0.7))
	# 红剑穗
	for i in 3:
		_mi(sword, _capsule(1.2, 15.0 + float(i) * 3.0, 6),
			Vector3(1.8 + 0.9 * float(i), -2.0 - float(i) * 2.0, 1.4),
			m["red"], Vector3(0.10 * float(i - 1), 0.0, 0.16))
