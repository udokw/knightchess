#!/usr/bin/env python3
"""把 CI 解析出的版本号写入 project.godot 与 export_presets.cfg。

版本号来自 tag（如 v1.2.3 -> 1.2.3）或手动输入；构建号由 workflow 计算。
这样打任何 tag 都不需要先手动改工程文件，产物与 tag 始终一致。
"""
import argparse
import re
import sys


def replace_all(text, pattern, repl, label, minimum=1):
    new, count = re.subn(pattern, repl, text)
    print(f"  {label}: 替换 {count} 处")
    if count < minimum:
        raise SystemExit(f"未找到足够的 {label} 字段（期望 >= {minimum}，实际 {count}）")
    return new


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True, help="语义化版本，如 1.2.3")
    parser.add_argument("--code", required=True, help="整数构建号 / Android versionCode")
    parser.add_argument("--project", default="project.godot")
    parser.add_argument("--presets", default="export_presets.cfg")
    args = parser.parse_args()

    version = args.version.strip()
    code = str(args.code).strip()

    if not re.fullmatch(r"\d+\.\d+\.\d+", version):
        raise SystemExit(f"版本号必须形如 1.2.3，收到: {version!r}")
    if not re.fullmatch(r"\d+", code):
        raise SystemExit(f"构建号必须是整数，收到: {code!r}")

    print(f"应用版本 {version}（构建号 {code}）")

    # project.godot
    with open(args.project, encoding="utf-8-sig") as f:
        text = f.read()
    text = replace_all(
        text,
        r'(?m)^config/version="[^"]*"\r?$',
        f'config/version="{version}"',
        "project.godot config/version",
    )
    with open(args.project, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)

    # export_presets.cfg
    with open(args.presets, encoding="utf-8-sig") as f:
        text = f.read()
    text = replace_all(text, r'(?m)^application/short_version="[^"]*"\r?$',
                       f'application/short_version="{version}"', "iOS short_version")
    text = replace_all(text, r'(?m)^application/version="[^"]*"\r?$',
                       f'application/version="{code}"', "iOS build number")
    text = replace_all(text, r'(?m)^version/name="[^"]*"\r?$',
                       f'version/name="{version}"', "Android version/name")
    text = replace_all(text, r'(?m)^version/code=\d+\r?$',
                       f'version/code={code}', "Android version/code")
    text = replace_all(text, r'(?m)^application/file_version="[^"]*"\r?$',
                       f'application/file_version="{version}.0"', "Windows file_version")
    text = replace_all(text, r'(?m)^application/product_version="[^"]*"\r?$',
                       f'application/product_version="{version}.0"', "Windows product_version")
    with open(args.presets, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)

    print("版本号写入完成")


if __name__ == "__main__":
    main()
