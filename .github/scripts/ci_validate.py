#!/usr/bin/env python3
"""CI 运行资源校验：按预设档位检查贴图，并校验导出的 pck。缺文件直接失败并点名。"""
import argparse
import os
import re
import struct
import sys

ROOT = os.path.abspath(os.getcwd())
errors = []


def fail(msg):
    errors.append(msg)
    print("::error::" + msg)


def rel(path):
    return os.path.relpath(path, ROOT).replace("\\", "/")


def png_size(path):
    with open(path, "rb") as f:
        if f.read(8) != b"\x89PNG\r\n\x1a\n":
            return None
        f.read(4)
        if f.read(4) != b"IHDR":
            return None
        return struct.unpack(">II", f.read(8))


def pck_entries(path):
    with open(path, "rb") as f:
        magic, version = struct.unpack("<II", f.read(8))
        if magic != 0x43504447:
            raise ValueError(f"{path} 不是 Godot pck")
        f.read(16)  # godot version
        f.read(8)   # file base
        f.read(64)  # reserved
        count = struct.unpack("<I", f.read(4))[0]
        entries = []
        for _ in range(count):
            plen = struct.unpack("<I", f.read(4))[0]
            entries.append(f.read(plen).rstrip(b"\x00").decode("utf-8", "replace"))
            pad = (4 - plen % 4) % 4
            if pad:
                f.read(pad)
            f.read(16 + 16 + 4)  # offset, size, md5, flags
        return entries


parser = argparse.ArgumentParser()
parser.add_argument("--tier", choices=["full", "standard", "lite"], default="standard")
parser.add_argument("--pck", default="")
parser.add_argument("--skip-refs", action="store_true")
args = parser.parse_args()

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

# 3) 按档位检查角色 albedo
albedo_by_base = {}
if args.tier == "full":
    albedo_dir = "assets/pieces"
    expected_size = 4096
    candidates = []
    for dirpath, _, filenames in os.walk(albedo_dir):
        for name in filenames:
            if name.startswith("final_") and name.endswith("_albedo.png"):
                candidates.append(os.path.join(dirpath, name))
    for p in candidates:
        albedo_by_base[os.path.basename(p)[: -len("_albedo.png")]] = p
    tier_label = "4096 full"
else:
    albedo_dir = "assets/pieces_lod"
    expected_size = 2048
    tier_label = f"{expected_size} {args.tier}"
    if os.path.isdir(albedo_dir):
        for name in os.listdir(albedo_dir):
            if name.endswith("_albedo.png"):
                albedo_by_base[name[: -len("_albedo.png")]] = os.path.join(albedo_dir, name)

for g in glbs:
    base = os.path.basename(g)[:-4]
    p = albedo_by_base.get(base)
    if not p:
        fail(f"[{tier_label}] 缺少对应 albedo: {base}_albedo.png")
        continue
    if not os.path.isfile(p + ".import"):
        fail(f"[{tier_label}] 缺少 albedo 导入配置: " + rel(p) + ".import")
    size = png_size(p)
    if size != (expected_size, expected_size):
        fail(f"[{tier_label}] albedo 尺寸应为 {expected_size}x{expected_size}，实际 {size}: {rel(p)}")

# 4) 静态 res:// 引用扫描
if not args.skip_refs:
    SKIP_DIRS = {
        ".git", ".godot", "build", "_staging", "_asset_backup", ".trae",
        ".trae-html-share-packages", "screenshots", ".screenshots", "shots",
        "design-demos", "specs", "node_modules", "android/build", "tools",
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
                if ref.startswith((".screenshots/", "build/", "tools/")):
                    continue
                if ref.endswith("/"):
                    continue
                scanned += 1
                if not os.path.exists(os.path.join(ROOT, ref)):
                    fail(f"{rel(path)} 引用了不存在的资源: res://{ref}")
else:
    scanned = -1

# 5) 导出的 pck 校验：角色 albedo 必须真的打进去
if args.pck:
    if not os.path.isfile(args.pck):
        fail("pck 不存在: " + args.pck)
    else:
        try:
            entries = pck_entries(args.pck)
        except Exception as exc:
            fail(f"pck 解析失败: {exc}")
            entries = []
        if entries:
            ctex = [e for e in entries if re.search(r"\.godot/imported/final_.+_albedo\.png-[0-9a-f]+\.ctex$", e)]
            if args.tier == "full":
                tier_imports = [e for e in entries if re.match(r"^res://assets/pieces/[^/]+/gen/final_.+_albedo\.png\.import$", e)]
            else:
                tier_imports = [e for e in entries if re.match(r"^res://assets/pieces_lod/final_.+_albedo\.png\.import$", e)]
            if not ctex:
                fail(f"[{tier_label}] pck 内角色 albedo 条目数为 0")
            elif len(ctex) < 24:
                fail(f"[{tier_label}] pck 内角色 albedo 条目数为 {len(ctex)}，少于 24")
            if len(tier_imports) < 24:
                fail(f"[{tier_label}] pck 内本档位 albedo 导入条目数为 {len(tier_imports)}，少于 24")
            fonts = [e for e in entries if re.search(r"\.godot/imported/NotoSansSC-Regular\.otf-[0-9a-f]+\.fontdata$", e)]
            if not fonts:
                fail(f"[{tier_label}] pck 内缺少中文字体 fontdata（NotoSansSC-Regular.otf）")
            print(f"pck 校验 [{tier_label}]: albedo ctex={len(ctex)}, tier imports={len(tier_imports)}, fonts={len(fonts)}, files={len(entries)}")

if errors:
    print(f"资源校验失败，共 {len(errors)} 项")
    sys.exit(1)
print(
    f"资源校验通过 [{tier_label}]：24 glb / 24 albedo 齐全，"
    + ("pck albedo 已校验，" if args.pck else "")
    + (f"静态引用 {scanned} 条全部存在" if scanned >= 0 else "跳过静态引用扫描")
)
