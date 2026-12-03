#!/usr/bin/env python3
"""CI 运行资源校验：缺文件直接失败并点名。"""
import os
import re
import sys

ROOT = os.path.abspath(os.getcwd())
errors = []


def fail(msg):
    errors.append(msg)
    print("::error::" + msg)


def rel(path):
    return os.path.relpath(path, ROOT).replace("\\", "/")


# 1) 关键文件
for p in (
    "assets/fonts/NotoSansSC-Regular.otf",
    "assets/fonts/NotoSansSC-Regular.otf.import",
    "assets/theme/app_theme.tres",
):
    if not os.path.isfile(p):
        fail("缺少关键文件: " + p)

# 2) 24 个棋子 glb + 导入配置
glbs = []
for dirpath, _, filenames in os.walk("assets/pieces"):
    for name in filenames:
        if name.startswith("final_") and name.endswith(".glb"):
            glbs.append(os.path.join(dirpath, name))
glbs.sort()
if len(glbs) != 24:
    fail(f"棋子 glb 数量应为 24，实际 {len(glbs)}")
for g in glbs:
    if not os.path.isfile(g + ".import"):
        fail("缺少 glb 导入配置: " + rel(g) + ".import")

# 3) 24 张 LOD albedo，并逐一与 glb 对应
albedo_dir = "assets/pieces_lod"
albedos = []
if os.path.isdir(albedo_dir):
    albedos = sorted(f for f in os.listdir(albedo_dir) if f.endswith("_albedo.png"))
else:
    fail("缺少目录: assets/pieces_lod")
if len(albedos) != 24:
    fail(f"LOD albedo 数量应为 24，实际 {len(albedos)}")
albedo_bases = {f[: -len("_albedo.png")] for f in albedos}
for g in glbs:
    base = os.path.basename(g)[:-4]
    if base not in albedo_bases:
        fail(f"缺少对应 albedo: assets/pieces_lod/{base}_albedo.png")

# 4) 静态 res:// 引用扫描
SKIP_DIRS = {
    ".git", ".godot", "build", "_staging", "_asset_backup", ".trae",
    ".trae-html-share-packages", "screenshots", ".screenshots", "shots",
    "design-demos", "specs", "node_modules", "android/build",
}
TEXT_EXT = {".gd", ".tscn", ".tres", ".cfg", ".godot", ".json", ".gdshader", ".shader"}
REF = re.compile(r'res://([^"\'\s\),]+)')
scanned = 0
for dirpath, dirnames, filenames in os.walk(ROOT):
    dirnames[:] = [d for d in dirnames if d not in SKIP_DIRS]
    for name in filenames:
        if os.path.splitext(name)[1].lower() not in TEXT_EXT:
            continue
        path = os.path.join(dirpath, name)
        try:
            text = open(path, encoding="utf-8", errors="ignore").read()
        except OSError:
            continue
        for match in REF.finditer(text):
            ref = match.group(1).rstrip(".")
            if "%" in ref or "*" in ref or ref.startswith(".godot/"):
                continue
            if ref.startswith((".screenshots/", "build/")):
                # 调试截图与本地构建产物不是运行时资源
                continue
            if ref.endswith("/"):
                continue
            scanned += 1
            if not os.path.exists(os.path.join(ROOT, ref)):
                fail(f"{rel(path)} 引用了不存在的资源: res://{ref}")

if errors:
    print(f"资源校验失败，共 {len(errors)} 项")
    sys.exit(1)
print(f"资源校验通过：字体/主题/24 glb/24 albedo 齐全，静态引用 {scanned} 条全部存在")
