# 三端 CI 构建与发布说明

工作流：[.github/workflows/build-mobile.yml](../.github/workflows/build-mobile.yml)
目标仓库：`udokw/knightchess`（默认分支 `main`）
引擎：Godot **4.3**（`4.3-stable`，导出模板 `4.3.stable`）

## 1. 怎么触发

| 方式 | 操作 | 结果 |
| --- | --- | --- |
| 推送 tag | `git tag v1.2.3 && git push origin v1.2.3` | 三端构建 → 自动创建/更新 GitHub Release |
| 手动 | Actions → Build & Release → Run workflow | 只构建；勾选 `create_release` 才发 Release |

手动触发可填 `version` / `version_code`；留空则读 `project.godot` 的 `config/version`。
**版本号由 tag 或输入决定，CI 会自动写入工程文件**，打 tag 前不必手改 `export_presets.cfg`。

构建号规则：`主*10000 + 次*100 + 修订`（如 v1.2.3 → `10203`），也可用 `version_code` 覆盖。

## 2. 产物怎么拿

构建完成后两种入口：

- **Actions → 对应运行 → Artifacts**（每个平台一个 artifact）
- **Releases**（tag 触发或勾选创建时）

命名格式统一为 `KnightChess-<版本>-<7位短哈希>-...`：

| 平台 | 文件名 |
| --- | --- |
| Windows | `KnightChess-<ver>-<sha>-win-4096-full.zip`（exe + pck） |
| Windows | `KnightChess-<ver>-<sha>-win-2048-standard.zip` |
| Windows | `KnightChess-<ver>-<sha>-win-1024-lite.zip` |
| Android | `KnightChess-<ver>-<sha>-android.apk`（release 签名）或 `...-android-debug.apk` |
| iOS | `KnightChess-<ver>-<sha>-ios-unsigned.ipa`（未签名） |
| iOS | `KnightChess-<ver>-<sha>-ios-xcodeproj.zip`（可自行重签的 Xcode 工程） |

短哈希便于回滚：出问题时按 `git log` 找到对应提交即可重建。

## 3. 签名怎么配

### Android

在仓库 **Settings → Secrets and variables → Actions** 配置（缺任意一项即降级为 debug 包，日志里会有 `::warning::`）：

| Secret | 含义 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | release keystore 的 base64（`base64 -w0 release.keystore`） |
| `ANDROID_STORE_PASSWORD` | keystore 口令 |
| `ANDROID_KEY_ALIAS` | 密钥别名 |
| `ANDROID_KEY_PASSWORD` | 密钥口令 |

- keystore 只在流水线内解码到 `build/`，构建结束即删除，**不写入仓库**。
- 没有任何 Secrets 时：CI 用临时生成的 debug keystore 打 debug 包，可安装测试，但**不能上架**。

### iOS

- 本工作流只产出**未签名**的 `.ipa` 与 Xcode 工程 zip，不做签名。
- 签名所需的 Apple 证书、描述文件、Team ID 由使用者自备；CI **不接触任何 Apple 账号凭据**。
- 侧载：用 Sideloadly / AltStore / Xcode 打开 `*-ios-xcodeproj.zip`，用你自己的证书重签后再安装。

## 4. 缓存

每次构建会缓存，命中后跳过下载/重复导入：

- Godot 导出模板（按 OS + 版本做 key）
- 工程 `.godot` 导入缓存（按 `project.godot`/`export_presets.cfg` 等哈希做 key，带 `restore-keys` 回退）

缓存由 `actions/cache` 自动管理，无需手动清理；如需失效可改 key 前缀或删除仓库 Actions 缓存。

## 5. 失败怎么排查

1. 在 Actions 运行页看**具体 job**（`Android APK` / `iOS Unsigned` / `Windows PC`）与第一个红色步骤。
2. 常见原因：
   - **资源导入 ERROR**：日志里 `grep '^ERROR:'`，多为缺少贴图/字体/`.import` 文件；本地跑 `python .github/scripts/ci_validate.py --tier standard` 可复现。
   - **Android 无 Secrets**：只会出 debug 包，属预期；要正式包请补 Secrets。
   - **APK 插件校验失败**：确认 `android/plugins/*.aar` 与 `.gdap` 已入库。
   - **iOS archive 失败**：看 `xcodebuild` 输出；本流程是 `CODE_SIGNING_ALLOWED=NO`，不涉及证书。
   - **版本不一致**：检查 tag 是否为 `vX.Y.Z`；CI 会把版本写进 `project.godot` 与 `export_presets.cfg`。
3. 本地产物目录 `build/`、导入缓存 `.godot/`、临时目录均已在 `.gitignore` 中，不会进入版本管理。

## 6. 推送工作流（如尚未推送）

```bash
git add .github/workflows/build-mobile.yml .github/scripts/apply_version.py .gitignore docs/CI_BUILD.md
git commit -m "ci: 三端构建与发布（tag 触发 / 缓存 / 版本注入 / debug 回退）"
git push origin main
```

推送后到 Actions 页面手动 Run 一次验证；确认 Windows 与 Android 通过、iOS 导出步骤通过即可。
