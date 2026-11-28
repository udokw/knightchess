class_name UpdateFeed
extends Node

## 更新检查：直接走小飞机网盘（feijipan）分享目录的公开接口。
## 分享目录结构：根 → 「骑士飞行棋」→「安卓」/「ios」/「PC」→ 安装包
##   · 列表：POST /ws/share/list，公共参数里的 timestamp 由 AES-128-ECB 加密
##   · 直链：GET /ws/file/redirect 返回 302，Location 即带签名的下载地址
## 接口来自分享页前端 JS，非官方文档；任何一步失败都返回可读错误给 UI 兜底。

signal check_finished(result: Dictionary)

const SHARE_ID := "S7zlQG68"
const SHARE_URL := "https://share.feijipan.com/s/S7zlQG68"
const API_HOST := "https://api.feijipan.com"
const APP_PREFIX := "骑士飞行棋"
const AES_KEY := "dingHao-disk-app"
const LIST_LIMIT := 100

## 形如「骑士飞行棋-1.0.2.apk」/「骑士飞行棋-v1.0.2.ipa」；容忍空格、破折号与 (1) 后缀
const FILE_PATTERN := "^骑士飞行棋[-_－— ]*[vV]?(\\d+(?:\\.\\d+){1,3})(?:\\(\\d+\\))?\\.(apk|ipa)$"
## PC 发布包形如「骑士飞行棋-PC-1.0.7.zip」，容忍大小写、空格、破折号与 (1) 后缀
const PC_FILE_PATTERN := "^骑士飞行棋[-_－— ]*[pP][cC][-_－— ]*[vV]?(\\d+(?:\\.\\d+){1,3})(?:\\(\\d+\\))?\\.zip$"

const DESKTOP_TAGS := ["windows", "macos", "linuxbsd"]


func _ready() -> void:
	set_process(false)


static func is_desktop() -> bool:
	for tag in DESKTOP_TAGS:
		if OS.has_feature(tag):
			return true
	return false


## 平台对应的子目录名：安卓读「安卓」，iOS 读「ios」，桌面读「PC」
static func platform_folder() -> String:
	if OS.has_feature("ios"):
		return "ios"
	if is_desktop():
		return "PC"
	return "安卓"


static func package_ext() -> String:
	if OS.has_feature("ios"):
		return "ipa"
	if is_desktop():
		return "zip"
	return "apk"


static func current_version() -> String:
	return String(ProjectSettings.get_setting("application/config/version", "1.0.0"))


## 版本号比较：a > b 返回 true
static func version_greater(a: String, b: String) -> bool:
	var pa: PackedStringArray = a.split(".")
	var pb: PackedStringArray = b.split(".")
	var n: int = maxi(pa.size(), pb.size())
	for i in n:
		var va: int = int(pa[i]) if i < pa.size() else 0
		var vb: int = int(pb[i]) if i < pb.size() else 0
		if va != vb:
			return va > vb
	return false


## 在文件名里解析出版本号；不匹配返回空串
static func parse_version(file_name: String, want_ext: String) -> String:
	var name := file_name.strip_edges()
	if want_ext == "zip":
		var re_pc := RegEx.new()
		re_pc.compile(PC_FILE_PATTERN)
		var m_pc := re_pc.search(name)
		return "" if m_pc == null else m_pc.get_string(1)
	var re := RegEx.new()
	re.compile(FILE_PATTERN)
	var m := re.search(name)
	if m == null:
		return ""
	if m.get_string(2).to_lower() != want_ext:
		return ""
	return m.get_string(1)


## 检查更新。current 为空时读 ProjectSettings。
func check(current := "") -> Dictionary:
	var want := current if current.strip_edges() != "" else current_version()
	var trace: Array = []
	var result := {
		"ok": false, "latest": "", "file": {}, "error": "",
		"trace": trace, "current": want, "platform": platform_folder(),
	}
	if not is_inside_tree():
		# 未入树时 HTTPRequest 的 request() 会被引擎判成 ERR_UNCONFIGURED，
		# 这里直接给出原因，不再执行后面的网络流程
		result["error"] = "更新模块尚未加入场景树，无法发起网络请求。"
		check_finished.emit(result)
		return result
	var root := await _list("")
	trace.append("root:%s" % _brief(root))
	if not root["ok"]:
		result["error"] = String(root["error"])
		check_finished.emit(result)
		return result

	# 根目录优先找「骑士飞行棋」文件夹；找不到就把根目录当文件列表（兼容旧分享结构）
	var app_id := _find_folder(root["list"], [APP_PREFIX])
	var entries: Array = root["list"]
	if app_id != "":
		trace.append("app_folder=%s" % app_id)
		var app := await _list(app_id)
		trace.append("app:%s" % _brief(app))
		if not app["ok"]:
			result["error"] = String(app["error"])
			check_finished.emit(result)
			return result
		var plat_name := platform_folder()
		# 桌面只认「PC」，移动端保持原有目录名，互不串台
		var plat_keys: Array = ["PC"] if is_desktop() else (["ios"] if plat_name == "ios" else ["安卓", "android"])
		var plat_id := _find_folder(app["list"], plat_keys)
		entries = app["list"]
		if plat_id != "":
			trace.append("platform_folder=%s" % plat_id)
			var sub := await _list(plat_id)
			trace.append("%s:%s" % [plat_name, _brief(sub)])
			if not sub["ok"]:
				result["error"] = String(sub["error"])
				check_finished.emit(result)
				return result
			entries = sub["list"]
		else:
			result["error"] = "分享目录里没有找到「%s」子文件夹，请确认分享结构。" % plat_name
			check_finished.emit(result)
			return result
	else:
		trace.append("no_app_folder:use_root")

	# 只认对应平台的扩展名；取版本号最大且大于当前版本
	var want_ext := package_ext()
	var best: Dictionary = {}
	var best_ver := ""
	for it in entries:
		if _is_folder(it):
			continue
		var name := _name_of(it)
		var ver := parse_version(name, want_ext)
		if ver == "" or not version_greater(ver, want):
			continue
		if best_ver == "" or version_greater(ver, best_ver):
			best_ver = ver
			best = it
	result["entries"] = entries.size()
	if best_ver == "":
		result["ok"] = true
		result["error"] = "" if entries.size() > 0 else "分享目录里还没有安装包。"
		check_finished.emit(result)
		return result
	result["ok"] = true
	result["latest"] = best_ver
	result["file"] = {
		"fileId": _text(_id_of(best)),
		"name": _name_of(best),
		# 接口的 fileSize 单位是 KB，这里统一换算成字节
		"size": int(best.get("fileSize", 0)) * 1024,
		"version": best_ver,
	}
	check_finished.emit(result)
	return result


## 自测用：把分享目录逐层打印出来（名称 / folderId / fileId / 类型 / 可解析版本）
func debug_dump() -> void:
	var root := await _list("")
	print("UPDATE_DIR root ok=%s total=%d" % [bool(root["ok"]), int(root.get("total", 0))])
	_dump(root["list"], "  ")
	var app_id := _find_folder(root["list"], [APP_PREFIX])
	if app_id == "":
		print("UPDATE_DIR app_folder=NOT_FOUND")
		return
	print("UPDATE_DIR app_folder folderId=%s" % app_id)
	var app := await _list(app_id)
	print("UPDATE_DIR app ok=%s total=%d" % [bool(app["ok"]), int(app.get("total", 0))])
	_dump(app["list"], "  ")
	for plat in (["PC", "安卓", "ios"] if is_desktop() else ["安卓", "ios"]):
		var pid := _find_folder(app["list"], [plat])
		if pid == "":
			print("UPDATE_DIR platform %s=NOT_FOUND" % plat)
			continue
		print("UPDATE_DIR platform %s folderId=%s" % [plat, pid])
		var sub := await _list(pid)
		print("UPDATE_DIR %s ok=%s total=%d entries=%d" % [
			plat, bool(sub["ok"]), int(sub.get("total", 0)), (sub["list"] as Array).size()])
		_dump(sub["list"], "    ")


func _dump(list: Array, indent: String) -> void:
	for it in list:
		var n := _name_of(it)
		print("%s- %s | fileType=%s folderId=%s fileId=%s size=%s | apk=%s ipa=%s zip=%s" % [
			indent, n, _text(it.get("fileType", "")),
			_text(it.get("folderId", "")), _text(it.get("fileId", "")),
			_text(it.get("fileSize", "")),
			parse_version(n, "apk"), parse_version(n, "ipa"), parse_version(n, "zip")])


## 解析直链：返回 {ok, url, error}
func resolve_link(file: Dictionary) -> Dictionary:
	var file_id := _text(file.get("fileId", ""))
	if file_id == "":
		return {"ok": false, "url": "", "error": "安装包信息缺失，请重新检查更新。"}
	var ms := int(Time.get_unix_time_from_system() * 1000.0)
	var ts := str(ms)
	var query := "downloadId=%s&enable=1&devType=3&uuid=%s&timestamp=%s&auth=%s&shareId=%s" % [
		_encrypt(file_id + "|"),
		_random_hex(32),
		_encrypt(ts),
		_encrypt(file_id + "|" + ts),
		SHARE_ID,
	]
	var res := await _redirect_location(API_HOST + "/ws/file/redirect?" + query)
	if not bool(res["ok"]):
		return {"ok": false, "url": "", "error": String(res["error"]) + "\n可改用浏览器打开分享页。"}
	var code := int(res["code"])
	var location := String(res["location"])
	if code not in [301, 302, 303, 307, 308]:
		# 接口直接回 JSON/HTML 时不会有 Location，必须显式失败，别把错误页当安装包
		return {"ok": false, "url": "", "error": "接口没有返回下载跳转（HTTP %d），实际地址：%s\n可改用浏览器打开分享页。" % [
			code, location if location != "" else "（无）"]}
	if not is_direct_link(location):
		return {"ok": false, "url": "", "error": "拿到的不是安装包直链：%s\n可改用浏览器打开分享页。" % location.substr(0, 160)}
	return {"ok": true, "url": location, "error": ""}


## 直链识别（模板第 14 节）：share/api 域一律不算，必须是带签名的 CDN 地址
static func is_direct_link(url: String) -> bool:
	var u := url.strip_edges().to_lower()
	if u == "":
		return false
	var host := u.trim_prefix("https://").trim_prefix("http://").split("/")[0]
	if host == "share.feijipan.com" or host.begins_with("api.feijipan") or host.begins_with("api.feijix"):
		return false
	if u.contains("download_name="):
		return true
	return host.ends_with("feejii.com") or host.ends_with("feijipan.com")


## 读取直链接口的 302 跳转地址。
## 不能用 HTTPRequest：max_redirects=0 会被引擎判成 RESULT_TOO_MANY_REDIRECTS(12)，
## 而跟随跳转又会把整个安装包读进内存，所以用 HTTPClient 只看响应头。
func _redirect_location(url: String) -> Dictionary:
	if not is_inside_tree():
		return {"ok": false, "code": 0, "location": "", "error": "更新模块尚未加入场景树，无法发起网络请求。"}
	var rest := url.trim_prefix("https://")
	var host := rest.split("/")[0]
	var path := rest.substr(host.length())
	var http := HTTPClient.new()
	var err := http.connect_to_host(host, 443, TLSOptions.client())
	if err != OK:
		return {"ok": false, "code": 0, "location": "", "error": "无法连接更新服务器。"}
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		http.poll()
		var st := http.get_status()
		if st == HTTPClient.STATUS_CONNECTED:
			break
		if st in [HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE,
				HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR]:
			http.close()
			return {"ok": false, "code": 0, "location": "", "error": "连接更新服务器失败，请检查网络。"}
		await get_tree().process_frame
	if http.get_status() != HTTPClient.STATUS_CONNECTED:
		http.close()
		return {"ok": false, "code": 0, "location": "", "error": "连接更新服务器超时。"}
	if http.request(HTTPClient.METHOD_GET, path, _headers()) != OK:
		http.close()
		return {"ok": false, "code": 0, "location": "", "error": "请求更新服务器失败。"}
	while Time.get_ticks_msec() < deadline:
		http.poll()
		if http.has_response():
			break
		var st2 := http.get_status()
		if st2 in [HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CANT_RESOLVE,
				HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR]:
			http.close()
			return {"ok": false, "code": 0, "location": "", "error": "获取下载地址失败，请稍后重试。"}
		await get_tree().process_frame
	if not http.has_response():
		http.close()
		return {"ok": false, "code": 0, "location": "", "error": "获取下载地址超时。"}
	var code := http.get_response_code()
	var location := ""
	for h in http.get_response_headers():
		if String(h).to_lower().begins_with("location:"):
			location = String(h).substr(9).strip_edges()
			break
	http.close()
	print("UPDATE_LINK http=%d location=%s" % [code, location.substr(0, 80)])
	return {"ok": true, "code": code, "location": location, "error": ""}


func open_share_page() -> void:
	OS.shell_open(SHARE_URL)


# ---------------------------------------------------------------- PC 下载

## 桌面下载：落到 exe 同级的 downloads/（写不了就退 user://downloads）
## 返回 {ok, path, size, error}
func download_desktop(file: Dictionary, url: String) -> Dictionary:
	if not is_desktop():
		return {"ok": false, "path": "", "size": 0, "error": "当前平台不支持直接下载。"}
	if url.strip_edges() == "":
		return {"ok": false, "path": "", "size": 0, "error": "下载地址为空。"}
	var dir := _download_dir()
	if dir == "":
		return {"ok": false, "path": "", "size": 0, "error": "找不到可写的下载目录。"}
	var file_name := _text(file.get("name", "骑士飞行棋-PC.zip"))
	if file_name.strip_edges() == "":
		file_name = "骑士飞行棋-PC.zip"
	var target := dir.path_join(file_name)
	var part := target + ".part"
	if FileAccess.file_exists(part):
		DirAccess.remove_absolute(part)
	var http := HTTPRequest.new()
	http.timeout = 300.0
	http.download_file = part
	add_child(http)
	var err := http.request(url, _download_headers())
	if err != OK:
		http.queue_free()
		return {"ok": false, "path": "", "size": 0, "error": "无法发起下载（err=%d）。" % err}
	var done: Array = await http.request_completed
	http.queue_free()
	var result := int(done[0])
	var code := int(done[1])
	if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
		DirAccess.remove_absolute(part)
		return {"ok": false, "path": "", "size": 0, "error": "下载失败（result=%d http=%d）。" % [result, code]}
	if FileAccess.file_exists(target):
		DirAccess.remove_absolute(target)
	if DirAccess.rename_absolute(part, target) != OK:
		return {"ok": false, "path": part, "size": local_file_size(part), "error": "下载完成但改名失败：%s" % part}
	var size := local_file_size(target)
	if size <= 0:
		return {"ok": false, "path": target, "size": 0, "error": "下载文件为空：%s" % target}
	print("UPDATE_DOWNLOAD ok path=%s size=%d" % [target, size])
	return {"ok": true, "path": target, "size": size, "error": ""}


## 在资源管理器里定位文件（Windows 选中文件，macOS 用访达显示）
## 注意：/select, 必须与绝对路径拼成【同一个参数】。拆成 "/select," 和路径两个参数时，
## explorer 会把 "/select," 当目标、静默回落到「我的文档」，表现为“定位打开了文档目录”。
func reveal_local_file(path: String) -> void:
	var abs := _absolute_path(path)
	if abs == "":
		return
	var dir := abs.get_base_dir()
	if not FileAccess.file_exists(abs):
		# 文件不在了就只打开所在目录，也绝不落回资源管理器默认目录
		print("UPDATE_REVEAL missing path=%s open_dir=%s" % [abs, dir])
		OS.shell_open(dir)
		return
	if OS.has_feature("windows"):
		# 1) /select, 与绝对路径必须是同一个参数；2) 路径含空格时必须整体加引号，
		# 否则 explorer 会在空格处截断、静默回落到「我的文档」。
		# 3) create_process 非阻塞：explorer 可能要等窗口关闭才退出，用 execute 会卡死游戏。
		var arg := "\"/select,%s\"" % abs
		var pid := OS.create_process("explorer.exe", [arg], false)
		print("UPDATE_REVEAL arg=%s pid=%d" % [arg, pid])
		if pid <= 0:
			OS.shell_open(dir)
	elif OS.has_feature("macos"):
		var mac_pid := OS.create_process("open", ["-R", abs], false)
		if mac_pid <= 0:
			OS.shell_open(dir)
	else:
		OS.shell_open(dir)


## 规整成资源管理器可识别的绝对路径：正斜杠换反斜杠，去掉 . / .. 冗余
func _absolute_path(path: String) -> String:
	var p := path.strip_edges()
	if p == "":
		return ""
	if p.begins_with("user://") or p.begins_with("res://"):
		p = ProjectSettings.globalize_path(p)
	p = p.simplify_path()
	if OS.has_feature("windows"):
		p = p.replace("/", "\\")
	return p


func local_file_size(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	var n := f.get_length()
	f.close()
	return n


func _download_dir() -> String:
	var candidates: Array = []
	var base := OS.get_executable_path().get_base_dir()
	if base != "":
		candidates.append(base.path_join("downloads"))
	candidates.append("user://downloads")
	for d in candidates:
		if not DirAccess.dir_exists_absolute(d):
			if DirAccess.make_dir_recursive_absolute(d) != OK:
				continue
		var probe: String = String(d).path_join(".write_probe")
		var f := FileAccess.open(probe, FileAccess.WRITE)
		if f == null:
			continue
		f.store_string("probe")
		f.close()
		DirAccess.remove_absolute(probe)
		return d
	return ""


func _download_headers() -> PackedStringArray:
	return PackedStringArray([
		"User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
		"Referer: https://share.feijipan.com/",
		"Accept: */*",
	])


# ---------------------------------------------------------------- 网络

func _headers() -> PackedStringArray:
	return PackedStringArray([
		"User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
		"Accept: application/json, text/plain, */*",
		"Origin: https://share.feijipan.com",
		"Referer: https://share.feijipan.com/",
		"Content-Type: application/json",
	])


func _request(url: String, method: int, body := "", max_redirects := 8) -> Dictionary:
	var http := HTTPRequest.new()
	http.timeout = 12.0
	# 模板硬性要求：列表请求必须声明 Accept-Encoding（gzip/deflate），否则接口按无效请求回空列表。
	# Godot 在 accept_gzip 为 true 时自动带上 "Accept-Encoding: gzip, deflate" 并解压响应。
	http.accept_gzip = true
	if max_redirects >= 0:
		http.max_redirects = max_redirects
	add_child(http)
	var err := http.request(url, _headers(), method, body)
	if err != OK:
		http.queue_free()
		return {"result": HTTPRequest.RESULT_CANT_CONNECT, "code": 0, "headers": PackedStringArray(), "body": PackedByteArray()}
	var done: Array = await http.request_completed
	http.queue_free()
	return {
		"result": int(done[0]), "code": int(done[1]),
		"headers": done[2], "body": done[3],
	}


func _list(folder_id: String) -> Dictionary:
	var query := "devType=3&devModel=Windows&uuid=%s&extra=2&timestamp=%s&shareId=%s&offset=1&limit=%d" % [
		_random_hex(32), _encrypt(str(int(Time.get_unix_time_from_system() * 1000.0))),
		SHARE_ID, LIST_LIMIT,
	]
	if folder_id != "":
		query += "&folderId=" + folder_id
	var res := await _request(API_HOST + "/ws/share/list?" + query, HTTPClient.METHOD_POST)
	if int(res["result"]) != HTTPRequest.RESULT_SUCCESS:
		return {"ok": false, "list": [], "error": "网络异常（%d），请检查网络后重试。" % int(res["result"])}
	var text := (res["body"] as PackedByteArray).get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(text)
	if not (parsed is Dictionary):
		return {"ok": false, "list": [], "error": "接口返回格式异常，可能已改版。"}
	var dict: Dictionary = parsed
	var list: Array = dict.get("list", []) if dict.get("list") is Array else []
	var msg := _text(dict.get("msg", ""))
	var ok_msg := msg == "" or msg == "成功" or msg.to_lower() == "success" or msg.to_lower() == "ok"
	if not ok_msg and list.is_empty():
		return {"ok": false, "list": [], "error": "接口提示：%s" % msg}
	return {"ok": true, "list": list, "total": int(dict.get("total", list.size())), "error": ""}


# ---------------------------------------------------------------- 工具

func _brief(r: Dictionary) -> String:
	if not bool(r["ok"]):
		return "ERR(%s)" % _text(r["error"])
	return "ok total=%d" % int(r.get("total", 0))


func _name_of(it: Dictionary) -> String:
	return _text(it.get("fileName", it.get("name", "")))


func _id_of(it: Dictionary) -> String:
	var v: Variant = it.get("folderId", it.get("fileId", ""))
	return _text(v)


func _is_folder(it: Dictionary) -> bool:
	if int(it.get("fileType", 0)) == 2:
		return true
	var name := _name_of(it)
	return _text(it.get("folderId", "")) != "" and not (name.ends_with(".apk") or name.ends_with(".ipa") or name.ends_with(".zip"))


## JSON 里的字段可能是 null，直接 String(null) 会报错
func _text(v: Variant) -> String:
	if v == null:
		return ""
	return str(v)


## names 任一命中即返回 folderId（大小写不敏感，支持 contains）
func _find_folder(list: Array, names: Array) -> String:
	for it in list:
		if not _is_folder(it):
			continue
		var n := _name_of(it).to_lower()
		for key in names:
			if n.contains(String(key).to_lower()):
				return _id_of(it)
	return ""


func _random_hex(n: int) -> String:
	var s := ""
	for i in n:
		s += "%x" % randi_range(0, 15)
	return s


## AES-128-ECB + PKCS7，输出大写 hex（与网页端 encryptHex 一致）
func _encrypt(text: String) -> String:
	var data := text.to_utf8_buffer()
	var pad := 16 - (data.size() % 16)
	for i in pad:
		data.append(pad)
	var ctx := AESContext.new()
	if ctx.start(AESContext.MODE_ECB_ENCRYPT, AES_KEY.to_utf8_buffer()) != OK:
		return ""
	var out: PackedByteArray = ctx.update(data)
	ctx.finish()
	return out.hex_encode().to_upper()
