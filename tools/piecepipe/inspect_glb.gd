extends SceneTree
## 诊断：打印 glb 导入后的材质/贴图绑定情况
## 用法：godot --headless --path . --script res://tools/piecepipe/inspect_glb.gd -- <glb...>

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	for p in args:
		var ps: PackedScene = load(p)
		if ps == null:
			print("LOAD FAIL ", p)
			continue
		var n: Node = ps.instantiate()
		print("== ", p)
		_dump(n, "  ")
		n.free()
	quit()

func _dump(n: Node, ind: String) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.get_active_material(s)
			var tex = null
			var col := Color.MAGENTA
			if m is BaseMaterial3D:
				tex = (m as BaseMaterial3D).albedo_texture
				col = (m as BaseMaterial3D).albedo_color
			print(ind, "surface ", s, " mat=", m.get_class() if m else "null",
				" tex=", tex.resource_path if tex else "NULL", " color=", col)
	for c in n.get_children():
		_dump(c, ind + "  ")
