# 骑士飞行棋 3 · Godot 4 复刻（Scene1 / 经典布局 / 经典模式）

原版是 2010 年 Mike Dogan / X-PRESSIVE 的 Blitz3D 游戏（32 位 PE + DirectDraw/D3D9），
**无法直接打包成 iOS 应用**。本工程用 Godot 4 重写玩法，并复用从原版 `DATA.BOX`
（ZipCrypto，口令 `7512FBD2123AEF3DFAD42FAB4FCCE`）解包出的关卡与棋子素材。

## 运行

1. 安装 Godot 4.3（标准版，非 .NET）。
2. 打开 `KnightChessGodot/project.godot`，按 F5。
3. 命令行方式：

```
godot --path KnightChessGodot
```

4. Windows 上可直接双击 `run.bat`（脚本里写死了本机 Godot 路径，换机器需修改 `GODOT` 变量）。

首次打开会自动导入 `assets/` 下的 glTF 与贴图。效果预览见 `preview.png`。

## 操作

- 底部「掷骰子」：当前队伍行动，掷 6 点才能把棋子从基地送上棋盘，且掷 6 点可再掷一次。
- 起始格与路径由 `assets/data/board.json`（由原版 `layout1.3ds` + `layout1.dat` 生成）驱动。
- 多枚棋子可走时，底部会出现「棋子 N」按钮供选择。
- 右键/中键拖动旋转视角，滚轮缩放；触屏拖动旋转，底部按钮也可转视角/缩放。

## 已实现的规则

- 4 队 × 4 枚，各自 40 格独立路径（共用棋盘格点）。
- 掷 6 出基地；走满 40 格且点数精确才能抵达终点；点数超出则不能移动。
- 落在对手棋子的格子上将其吃回基地（并可再掷一次）。
- 每队 4 枚全部到达终点即获胜。

## iOS 导出（需要 macOS）

Godot 的 iOS 导出器依赖 Xcode，Windows 上无法生成 ipa。两种方式：

### 方式 A：GitHub Actions（无需 Mac）

仓库里已带 `.github/workflows/ios.yml`，push 到 `main` 或手动 `workflow_dispatch`
就会在 GitHub 的 macOS 运行器上：下载 Godot 4.3 + iOS 导出模板 → 导入资源 →
导出 Xcode 工程 → `xcodebuild` 构建 → 上传 `KnightChess3-unsigned-ipa` 产物。

产物是**未签名 ipa**，下载后用 Sideloadly / AltStore 以自己的 Apple ID 重签安装
（免费账号 7 天）。想要签名版可在 workflow 里加证书与描述文件 Secrets
（`BUILD_CERTIFICATE_BASE64`、`P12_PASSWORD`、`PROVISIONING_PROFILE_BASE64`、`APPLE_TEAM_ID`），
改用 `xcodebuild -exportArchive`。

> 私有仓库的 macOS 运行器按 10 倍系数消耗 Actions 分钟；公开仓库免费。

### 方式 B：本机 macOS + Xcode

1. 在 macOS 安装 Xcode（含命令行工具）与 Godot 4.3，并在 Godot 里
   `编辑器 → 管理导出模板` 下载 4.3 模板。
2. 打开本工程，`项目 → 导出` 已经存在 `iOS` 预设（`export_presets.cfg`）。
   先改 `application/bundle_identifier`，再填 Apple Team ID。
3. 点「导出项目」，生成 Xcode 工程；在 Xcode 里选择真机或模拟器运行。
4. 自用侧载：Xcode 用免费 Apple ID 签名的 App 有效期 7 天；
   用付费开发者账号可签名 1 年，或走 TestFlight / 越狱设备 AltStore 等方式。

> 说明：App Store 上架需要开发者账号、隐私清单与原创美术，原版素材仅适合自用。

## 素材管线

```
python tools/build_assets.py            # 默认读取 %TEMP%\knight_extract
python tools/build_assets.py --src 解包目录 --dst .
```

- `B3D → glTF`：解析 Blitz3D 二进制（NODE/MESH/VRTS/TRIS/TEXS），Z 轴翻转为右手系、
  反转绕序、贴图映射到 `assets/textures/*.png`。
- `3DS → board.json`：读取 72 个命名对象（PT01–PT40、HM1..4_x、GL1..4_x）作为棋盘点位，
  并按原版 `layout1.dat` 的 `[TEAMPATH1..4]` 生成四条 40 格路径。
- `MD2 → glTF`：取第一帧作为静态棋子模型。
- `BMP → PNG`：带缩放，保留透明通道。

## 目录

```
KnightChessGodot/
├─ project.godot          # 主场景 main.tscn → src/Main.gd
├─ export_presets.cfg     # iOS / Windows 导出预设
├─ src/Main.gd            # 场景、棋子、规则、相机、HUD 全部逻辑
├─ tools/build_assets.py  # 素材转换管线
└─ assets/
   ├─ levels/scene1.gltf  # 原版 layout1.b3d 转出的整张关卡（含贴图）
   ├─ figures/fig1..4.gltf# 四队棋子（原版 Figures/*.md2）
   ├─ textures/           # 由 BMP 转出的 PNG
   ├─ data/board.json     # 棋盘格点 + 四条路径
   └─ sounds/             # 环境音与骰子音效
```

## 棋子闸门（qa_piece）changelog

> 规则：闸门文件按版本命名，任何指标定义或阈值调整都必须升版本，禁止原地修改。
> 当前唯一入口：`tools/piecepipe/qa_piece_v3.py`。
> **QA 全 PASS 只是入场券，最终由督办人肉眼验收四视图 / 近景 / 60px / 整盘。**

### v1（`qa_piece.py`，已冻结）

- D3 头身比：按 y 分行统计 x 宽度，最窄行为脖子；阈值 `0.13 ~ 0.32`。
- 其余闸门：A1 单网格、A2 属性齐（POSITION/NORMAL/TEXCOORD_0）、A3 单材质 PBR、
  A4 贴图 ≥ 1024、A5 面数 8k~40k、B1 开口边 ≤ 20、B2 退化面 = 0、
  D1 高度 156±1.5、D2 水平居中、D4 无底部圆盘。
- 2026-12-02 02:35 该文件被**原地修改**（督办线执行）：D3 改为深度剖面并把阈值
  放宽到 `0.24 ~ 0.48`，用于压同族模型的抖动。结果同一角色 0.326 判超限、
  0.389 判全 PASS，口径在迭代中悄悄变宽。属流程错误，`0.24 ~ 0.48` 已废止；
  该文件自此冻结为历史文件，不再作为任何入口。

### v3（`qa_piece_v3.py`，当前）

- 只修 D3/D4 两类误判，A/B/D1/D2/E1 与 v2 完全一致；v2 冻结不再作为入口。
- D3 改为正视剪影宽度法：网格投影 256×256 剪影 → 头顶取“连续两行 ≥ 25% 全身
  最大宽度”（跳过发梢/枪尖）→ 头部最宽行往下 22% 身高内取最宽行 → 在它下方
  20% 身高窗口内取**最后一个**局部极小行作脖子（跳过宽檐冕冠紧下方的假脖子）
  → `hr = (脖子行-头顶行)/身高`。
  阈值改为 `0.12 ~ 0.48`。依据：v2 的深度剖面会被帽檐/前伸胡须抢先触发，
  24 件里 15 件误报（旧 hy3d 件同值）；v3 在 24 件定版产物上实测
  0.196~0.412（v2 为 0.316~0.632）。概念图参考值（2D 肤色下巴）对蒙面/戴冠
  角色不可靠（如 ref=0.075），v3 只打印供参考，不参与判定。
- D4 改为“薄片台阶”判据：`step = 底部 1.5% 高度 r95 / 3%~7% 高度 r95`，
  `cov = 底部 1.5% 高度顶点的 36 向角覆盖`；仅当 `step > 1.6 且 cov ≥ 0.9`
  判为圆盘。依据：袍摆/披风贴地绕身一圈时 v2 比值 0.81~1.00 被误判，
  但它们 `step≈1.0`（连续收拢），真展示底座会在脚踝上方骤缩。
- 附带的非生成式资产微调：`lift_albedo.py` 对 8 件深色职业（anqi/biaoshi/
  nvjiang/yingwei/yulong/clay_assassin/clay_guard/clay_ninja）的 baseColor
  贴图做 `gamma=0.85` 提亮（均值亮度 +0.04~0.05），只改 PNG 字节，不动网格/
  UV/法线/金属粗糙图，原件备份在仓库外 `G:\AI\albedo_backup\`。

### v2（`qa_piece_v2.py`，已冻结）

- D3 定义：正脸深度剖面。按 y 分 96 行取 z 的 95 分位；从峰顶向下找第一行
  `< 0.65 × 平台值` 记为脖子；头身比 = `1 - 脖子行/(rows-1)`。
- D3 阈值：有概念图参考时 `|hr - ref| ≤ 0.06`，且 hr 必须落在硬包络
  `0.10 ~ 0.45`；无参考时退回 `0.13 ~ 0.32`。
- 新增 E1 剪影碎块：四正交投影中，除主块外的孤立连通块数 ≤ 2，且碎块总面积 /
  主块面积 ≤ 1%（只统计 ≥ 主块 0.05% 的块）。
- 依据——概念图头身比实测分布（`skin_chin_v` 法，7 个角色）：
  anqi 0.219、biaoshi 0.143、daoshi 0.134、diwang 0.196、gongshou 0.155、
  jiguan 0.203、swordsman 0.361；均值 0.202、中位 0.196、min 0.134、max 0.361。
  模型侧同族实测 0.389（剑客 rt16/rt17）；旧宽度法在同一模型上给出
  0.147 / 0.326 / 0.421，不可用。
- 为什么按角色对齐：概念图跨度 0.134~0.361，任何单一全局区间都会误杀 Q 版或
  放过瘦长版，故以角色自身概念图为基准。±0.06 覆盖当前唯一配对样本
  （剑客 +0.029）并留 2 倍余量；该值属暂定，商业接口样本 ≥ 10 件后重估，
  重估只能升 v3。
- 为什么加 E1：用户肉眼判定的“边缘碎白片 / 四视图重影”在原五条闸门里没有
  可判定指标，导致全 PASS 仍被肉眼否决。E1 只约束几何剪影，贴图白边问题
  仍需肉眼复核。

## 与原版的差异 / 待办

- 只做了场景 1、布局 1（经典）；另外 2 个场景、3 种布局、3 种额外模式未实现。
- 未实现道具卡、小游戏、联机（原版为 ENet）与 AI。
- 棋盘的「黑底草地贴花」用自定义 shader 把黑色转透明，颜色比原版偏暗一些。
- 原版 B3D 顶点里多出的 4 个浮点（疑似光照贴图 UV）未使用，场景没有烘焙光影。
