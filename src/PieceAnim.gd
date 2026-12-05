class_name PieceAnim
extends Node
## 统一程序化动作驱动（混元 GLB 无骨骼，全部靠整体位移 + squash & stretch）
##  - 所有棋子共用同一套参数与曲线，职业差异只允许技能二选一（起跳旋转 / 蓄势举武器）
##  - 动作只由 Main 的走棋 / 吃棋 / 技能 / 胜负 / 道具 / 天灾 / 重生钩子显式调用
##  - 本节点挂在棋子根节点下，只操作 Body（holder）与棋子根节点的局部位移

# ---- 全局参数（按身高 175u 标定，改口径只动这里） ----
const IDLE_CYCLE := 2.0          # 待机循环 2s
const IDLE_BOB_RATIO := 0.015    # 呼吸位移 ≤ 身高 1.5%
const IDLE_SWAY := 0.018         # 左右摆幅（弧度）
const STEP_TIME := 0.20          # 走一格 0.18~0.22
const STEP_HEIGHT := 54.0        # 小跳高度（只抬身体，底座/影子留在地面）
const STEP_SQUASH := 0.16        # 落地压扁幅度
const ATTACK_TIME := 0.40        # 吃棋：蓄力→前冲→下压
const EATEN_TIME := 0.50         # 被吃：后仰 + 上抛 + 缩小淡出
const SKILL_TIME := 0.80         # 技能
const VICTORY_TIME := 1.70       # 三次小跳 + 挥手
const HIT_TIME := 0.25           # 道具 / 陷阱受击
const BLAST_TIME := 0.60         # 天灾 / 事件击飞
const PUSHED_TIME := 0.20        # 被推 / 后退一格
const TURN_TIME := 0.40          # 原地转身（root 偏航由调用方补间）
const RESPAWN_TIME := 0.40       # 回基地重生
const STUN_TIME := 0.30          # 道具命中未死的短硬直

var root: Node3D
var body: Node3D
var style := 0
var phase := 0.0
var busy := false
var hidden := false

var _tw: Tween
var _mats: Array = []
var _mat_ids: Array = []
var _base_y := 0.0


func setup(p_root: Node3D, p_body: Node3D, p_style: int, p_phase := 0.0) -> void:
	root = p_root
	body = p_body
	style = p_style
	phase = p_phase


func invalidate() -> void:
	_mats.clear()
	_mat_ids.clear()


## 每帧待机：呼吸起伏 + 极轻左右摆（只在无动作时生效）
func tick(t: float) -> void:
	if busy or hidden or body == null or not is_instance_valid(body):
		return
	var h := _height()
	body.position.y = sin(t * TAU / IDLE_CYCLE + phase) * h * IDLE_BOB_RATIO
	body.rotation.z = sin(t * TAU / IDLE_CYCLE + phase) * IDLE_SWAY


# ---------------------------------------------------------------- 动作

## 走棋：起跳 - 滞空 - 落地压扁回弹（只抬身体，底座与影子留在地面，脚离地一眼可见）
func play_step(heavy := false) -> void:
	_begin()
	var k := 1.12 if heavy else 1.0
	var t := _tw
	# 0.20s 总时长：起跳压 → 上升 → 下落 → 落地压扁 → 回弹
	t.tween_property(body, "scale", Vector3(1.0 + STEP_SQUASH * 0.5, 1.0 - STEP_SQUASH * 0.7, 1.0 + STEP_SQUASH * 0.5), 0.02)
	t.parallel().tween_property(body, "position:y", -5.0, 0.02)
	t.tween_property(body, "position:y", STEP_HEIGHT * k, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "scale", Vector3(1.0 - STEP_SQUASH * 0.45, 1.0 + STEP_SQUASH, 1.0 - STEP_SQUASH * 0.45), 0.07)
	t.tween_property(body, "position:y", 0.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(body, "scale", Vector3(1.0 + STEP_SQUASH, 1.0 - STEP_SQUASH, 1.0 + STEP_SQUASH), 0.02)
	t.tween_property(body, "scale", Vector3.ONE, 0.02).set_trans(Tween.TRANS_SINE)
	t.tween_callback(_end)


## 吃棋：蓄力下沉 → 前冲 → 下压命中（0.4s，命中回调由调用方传入）
func play_attack(target: Vector3, on_impact := Callable()) -> void:
	_begin()
	var start := root.position
	var t := _tw
	t.tween_property(body, "position:y", -16.0, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "scale", Vector3(1.16, 0.80, 1.16), 0.08)
	t.tween_method(_arc_to.bind(start, target, 48.0), 0.0, 1.0, 0.14)
	t.parallel().tween_property(body, "rotation:x", 0.42, 0.14)
	t.parallel().tween_property(body, "scale", Vector3(0.92, 1.16, 0.92), 0.14)
	t.tween_property(body, "position:y", 0.0, 0.06)
	t.parallel().tween_property(body, "rotation:x", -0.18, 0.06)
	t.parallel().tween_property(body, "scale", Vector3(1.30, 0.70, 1.30), 0.06)
	if on_impact.is_valid():
		t.tween_callback(on_impact)
	t.tween_property(body, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "rotation:x", 0.0, 0.12)
	t.tween_callback(_end)


## 被吃：后仰 + 轻微上抛 + 缩小淡出（0.5s），结束时保持隐藏
func play_eaten() -> void:
	_begin()
	var t := _tw
	t.tween_property(body, "rotation:x", -0.60, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "position:z", -18.0, 0.12)
	t.tween_property(body, "position:y", 48.0, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "rotation:x", -0.25, 0.12)
	t.tween_property(body, "scale", Vector3(0.30, 0.14, 0.30), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(body, "position:y", -10.0, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_method(_set_alpha, 1.0, 0.0, 0.26)
	t.tween_callback(_end_hidden)


## 遭雷劈：整体白闪 + 高频抽搐，随后塌缩消散（约 0.5s），由 Main 送回基地
func play_electrocute() -> void:
	_begin()
	_flash(4.6)
	var t := _tw
	for i in 5:
		var sgn := 1.0 if i % 2 == 0 else -1.0
		t.tween_property(body, "rotation:z", 0.24 * sgn, 0.035)
		t.parallel().tween_property(body, "position:x", 9.0 * sgn, 0.035)
		t.parallel().tween_property(body, "scale", Vector3(1.12, 0.90, 1.12), 0.035)
	t.tween_property(body, "rotation:z", 0.0, 0.05)
	t.parallel().tween_property(body, "position", Vector3(0, -10.0, 0), 0.08)
	t.parallel().tween_property(body, "scale", Vector3(0.18, 0.04, 0.18), 0.18)
	t.parallel().tween_method(_set_alpha, 1.0, 0.0, 0.18)
	t.tween_callback(_end_hidden)


## 技能：variant 0 = 起跳旋转，variant 1 = 蓄势举武器（统一 0.8s，只分两种变体）
func play_skill(variant := 0) -> void:
	_begin()
	var t := _tw
	_flash(2.2)
	if posmod(variant, 2) == 0:
		t.tween_property(body, "position:y", -14.0, 0.12).set_trans(Tween.TRANS_QUAD)
		t.parallel().tween_property(body, "scale", Vector3(1.16, 0.80, 1.16), 0.12)
		t.tween_property(body, "position:y", 80.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(body, "rotation:y", body.rotation.y + TAU, 0.34)
		t.parallel().tween_property(body, "scale", Vector3(0.88, 1.22, 0.88), 0.20)
		t.tween_property(body, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(body, "scale", Vector3(1.30, 0.68, 1.30), 0.14)
		t.tween_property(body, "scale", Vector3.ONE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		t.tween_property(body, "position:y", -14.0, 0.12).set_trans(Tween.TRANS_QUAD)
		t.parallel().tween_property(body, "rotation:x", -0.42, 0.12)
		t.parallel().tween_property(body, "scale", Vector3(0.92, 1.10, 0.92), 0.12)
		t.tween_property(body, "position:y", 26.0, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(body, "rotation:x", 0.55, 0.18)
		t.parallel().tween_property(body, "scale", Vector3(0.88, 1.22, 0.88), 0.18)
		t.tween_interval(0.18)
		t.tween_property(body, "position:y", 0.0, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(body, "rotation:x", 0.0, 0.32)
		t.parallel().tween_property(body, "scale", Vector3.ONE, 0.32)
	t.tween_callback(_end)


## 胜利：连续三次小跳 + 大幅左右挥手（整体网格无骨骼，用侧倾+抬身模拟挥手）
func play_victory() -> void:
	_begin()
	var t := _tw
	for _i in 3:
		t.tween_property(body, "position:y", 58.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(body, "scale", Vector3(0.92, 1.14, 0.92), 0.07)
		t.tween_property(body, "position:y", 0.0, 0.07).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(body, "scale", Vector3(1.14, 0.86, 1.14), 0.05)
		t.tween_property(body, "scale", Vector3.ONE, 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for _k in 3:
		t.tween_property(body, "position:y", 12.0, 0.06)
		t.parallel().tween_property(body, "rotation:z", 0.55, 0.08)
		t.parallel().tween_property(body, "rotation:y", 0.35, 0.08)
		t.tween_property(body, "rotation:z", -0.55, 0.10)
		t.parallel().tween_property(body, "rotation:y", -0.35, 0.10)
		t.parallel().tween_property(body, "position:y", 0.0, 0.10)
	t.tween_property(body, "rotation:z", 0.0, 0.10)
	t.parallel().tween_property(body, "rotation:y", 0.0, 0.10)
	t.tween_callback(_end)


## 受击（道具 / 陷阱）：短促后仰 + 整体闪一下，不位移（0.25s）
func play_hit() -> void:
	_begin()
	_flash(3.0)
	var t := _tw
	t.tween_property(body, "position:z", -22.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "rotation:x", -0.55, 0.06)
	t.parallel().tween_property(body, "scale", Vector3(1.06, 0.92, 1.06), 0.06)
	t.tween_property(body, "position:z", 6.0, 0.06).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(body, "rotation:x", 0.18, 0.06)
	t.tween_property(body, "position:z", 0.0, 0.13).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(body, "rotation:x", 0.0, 0.13)
	t.parallel().tween_property(body, "scale", Vector3.ONE, 0.13)
	t.tween_callback(_end)


## 天灾 / 事件击飞：上抛 + 旋转，落地压扁比普通落地更重（0.6s）
func play_blast() -> void:
	_begin()
	_flash(2.6)
	var t := _tw
	t.tween_property(body, "position:y", 110.0, 0.20).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "rotation:y", body.rotation.y + TAU, 0.20)
	t.parallel().tween_property(body, "rotation:x", 0.95, 0.20)
	t.parallel().tween_property(body, "scale", Vector3(0.86, 1.24, 0.86), 0.20)
	t.tween_property(body, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(body, "rotation:x", 0.0, 0.14)
	t.tween_property(body, "scale", Vector3(1.34, 0.64, 1.34), 0.06)
	t.tween_property(body, "scale", Vector3(0.94, 1.06, 0.94), 0.08).set_trans(Tween.TRANS_SINE)
	t.tween_property(body, "scale", Vector3.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(_end)


## 被推格 / 后退：面向不变、身体后倾倒退，每格 0.2s（区别于跳跃走棋）
func play_pushed() -> void:
	_begin()
	var t := _tw
	t.tween_property(body, "position:z", -22.0, 0.06).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "rotation:x", -0.50, 0.06)
	t.parallel().tween_property(body, "scale", Vector3(1.06, 0.92, 1.06), 0.06)
	t.tween_property(body, "position:z", 0.0, 0.08).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(body, "rotation:x", 0.0, 0.08)
	t.tween_property(body, "scale", Vector3.ONE, 0.06)
	t.tween_callback(_end)


## 原地转身：重心下沉 → 旋身 → 站稳（0.4s，root 偏航由 Arena 同步补间，这里只演身体）
func play_turn() -> void:
	_begin()
	var t := _tw
	t.tween_property(body, "position:y", -10.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "rotation:x", -0.28, 0.10)
	t.parallel().tween_property(body, "scale", Vector3(1.12, 0.86, 1.12), 0.10)
	t.parallel().tween_property(body, "rotation:z", 0.24, 0.10)
	t.tween_property(body, "rotation:z", -0.24, 0.14).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(body, "rotation:x", 0.10, 0.14)
	t.tween_property(body, "rotation:z", 0.0, 0.10)
	t.parallel().tween_property(body, "rotation:x", 0.0, 0.10)
	t.parallel().tween_property(body, "position:y", 0.0, 0.10).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "scale", Vector3.ONE, 0.10)
	t.tween_callback(_end)


## 定身：被锁住的挣扎（左右小幅扭动后僵住，0.5s）
func play_bind() -> void:
	_begin()
	_flash(2.0)
	var t := _tw
	t.tween_property(body, "scale", Vector3(0.94, 1.08, 0.94), 0.08)
	t.parallel().tween_property(body, "position:y", -6.0, 0.08)
	for _k in 3:
		t.tween_property(body, "rotation:z", 0.14, 0.05)
		t.tween_property(body, "rotation:z", -0.14, 0.05)
	t.tween_property(body, "rotation:z", 0.0, 0.06)
	t.parallel().tween_property(body, "position:y", 0.0, 0.06).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "scale", Vector3.ONE, 0.06)
	t.tween_callback(_end)


## 回基地重生：淡入 + 从蹲到站（0.4s）
func play_respawn() -> void:
	reset_visual()
	busy = true
	hidden = false
	_set_alpha(0.0)
	body.position = Vector3(0.0, -28.0, 0.0)
	body.rotation = Vector3.ZERO
	body.scale = Vector3(1.24, 0.42, 1.24)
	_tw = create_tween()
	var t := _tw
	t.tween_method(_set_alpha, 0.0, 1.0, 0.22)
	t.parallel().tween_property(body, "position:y", 0.0, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(body, "scale", Vector3.ONE, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(RESPAWN_TIME - 0.30)
	t.tween_callback(_end)


## 被道具命中但没死：短硬直，和「被吃」区分（不缩小、不淡出、不倒地）
func play_stun() -> void:
	_begin()
	var t := _tw
	t.tween_property(body, "scale", Vector3(0.96, 0.94, 0.96), 0.04)
	for _k in 3:
		t.tween_property(body, "rotation:z", 0.12, 0.05)
		t.tween_property(body, "rotation:z", -0.12, 0.05)
	t.tween_property(body, "rotation:z", 0.0, 0.05)
	t.parallel().tween_property(body, "scale", Vector3.ONE, 0.05)
	t.tween_callback(_end)


## 清掉所有残留姿态（新对局 / 瞬移落位时用）
func reset_visual() -> void:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	busy = false
	hidden = false
	if body != null and is_instance_valid(body):
		body.position = Vector3.ZERO
		body.rotation = Vector3.ZERO
		body.scale = Vector3.ONE
	_set_alpha(1.0)
	_clear_emission()


# ---------------------------------------------------------------- 内部

func _begin() -> Tween:
	if _tw != null and _tw.is_valid():
		_tw.kill()
	busy = true
	hidden = false
	if root != null and is_instance_valid(root):
		_base_y = root.position.y
	_clear_emission()
	if body != null and is_instance_valid(body):
		body.position = Vector3.ZERO
		body.rotation = Vector3.ZERO
		body.scale = Vector3.ONE
	_set_alpha(1.0)
	_tw = create_tween()
	return _tw


func _end() -> void:
	if root != null and is_instance_valid(root):
		root.position.y = _base_y
	if body != null and is_instance_valid(body):
		body.position = Vector3.ZERO
		body.rotation = Vector3.ZERO
		body.scale = Vector3.ONE
	_set_alpha(1.0)
	_clear_emission()
	busy = false


func _end_hidden() -> void:
	busy = false
	hidden = true


func _height() -> float:
	return 156.0 * 1.12


func _arc_to(p: float, from: Vector3, to: Vector3, lift: float) -> void:
	if root == null or not is_instance_valid(root):
		return
	var x := lerpf(from.x, to.x, p)
	var z := lerpf(from.z, to.z, p)
	var y := lerpf(from.y, to.y, p) + sin(p * PI) * lift
	root.position = Vector3(x, y, z)


func _collect_mats() -> void:
	_mats.clear()
	_mat_ids.clear()
	if body == null:
		return
	var stack: Array[Node] = [body]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mat := (n as MeshInstance3D).material_override as StandardMaterial3D
		if mat == null:
			continue
		var id := mat.get_instance_id()
		if _mat_ids.has(id):
			continue
		_mat_ids.append(id)
		_mats.append(mat)


func _set_alpha(a: float) -> void:
	if _mats.is_empty():
		_collect_mats()
	for m in _mats:
		var mat := m as StandardMaterial3D
		if mat == null:
			continue
		var c := mat.albedo_color
		c.a = a
		mat.albedo_color = c
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if a < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED


var _flash_tw: Tween


func _flash(energy: float) -> void:
	if _mats.is_empty():
		_collect_mats()
	for m in _mats:
		var mat := m as StandardMaterial3D
		if mat == null:
			continue
		mat.emission_enabled = true
		mat.emission = Color.WHITE
		mat.emission_energy_multiplier = energy
	if _flash_tw != null and _flash_tw.is_valid():
		_flash_tw.kill()
	_flash_tw = create_tween()
	_flash_tw.tween_method(_apply_emission, energy, 0.0, 0.14)
	_flash_tw.tween_callback(_clear_emission)


func _apply_emission(v: float) -> void:
	for m in _mats:
		var mat := m as StandardMaterial3D
		if mat != null:
			mat.emission_energy_multiplier = v


func _clear_emission() -> void:
	if _flash_tw != null and _flash_tw.is_valid():
		_flash_tw.kill()
	for m in _mats:
		var mat := m as StandardMaterial3D
		if mat != null:
			mat.emission_enabled = false
			mat.emission_energy_multiplier = 1.0
