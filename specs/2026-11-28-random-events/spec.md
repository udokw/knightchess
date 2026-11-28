# 1.1.0 随机掉落 / 主题天灾 / 弹簧陷阱 / 吃棋小游戏 / 胜负演出 · 方案定版

> 项目：`g:\AI\app逆向\KnightChessGodot`（Godot 4.3 / GDScript / Forward Mobile）
> 范围：只改玩法事件层、表现层与对应联机/存档字段；不改棋盘路径、棋子建模、相机基础取景、局域网帧格式。
> 约束：房主权威、客机只发意图；单机 / 热座 / 局域网同一套规则；旧存档可载入。

---

## 0. 现状核对（读代码确认）

| 事实 | 位置 |
|---|---|
| 宝箱格 / 安全格 / 传送格 / 荆棘格 / 道具格全部按 `cell % step` 固定在环道上 | [Arena.gd#L951-L961](file:///g:/AI/app逆向/KnightChessGodot/src/Arena.gd#L951-L961) |
| 固定格判定同样是取模写死 | [Main.gd#L2975-L2998](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L2975-L2998) |
| 落点结算顺序：随机掉落 → 随机事件格 → 固定道具格 → 固定秘宝/传送/荆棘 → 安全格 | [Main.gd#L3433-L3477](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L3433-L3477) |
| 荆棘固定后退 2 格 | [Main.gd#L3548-L3576](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L3548-L3576) |
| 随机掉落/事件格每回合按概率补 1 个，上限 4 / 5 | [Main.gd#L3581-L3638](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L3581-L3638) |
| 回合切换在 `_finish_turn`，非额外回合时递增 `turn_count` | [Main.gd#L3640-L3669](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L3640-L3669) |
| 事件池共 11 个通用 + 6 个主题独占，全部是「踩格触发」 | [Main.gd#L51-L86](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L51-L86)、[Main.gd#L4807-L5054](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L4807-L5054) |
| 吃棋对决只有石头剪刀布 3 键 | [Main.gd#L2838-L2904](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L2838-L2904)、[Hud.gd#L1357-L1498](file:///g:/AI/app逆向/KnightChessGodot/src/Hud.gd#L1357-L1498) |
| 胜负只有一张静态结算卡，没有胜负演出 | [Main.gd#L3221-L3237](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L3221-L3237)、[Hud.gd#L1674-L1712](file:///g:/AI/app逆向/KnightChessGodot/src/Hud.gd#L1674-L1712) |
| 客机每次快照都会清空并重建全部随机标记，无法播掉落动画 | [Main.gd#L1422-L1447](file:///g:/AI/app逆向/KnightChessGodot/src/Main.gd#L1422-L1447) |

结论：需要把「固定地形 + 概率补点」改造成**一条统一的回合补给流水线**，再在流水线末端挂主题天灾；吃棋对决升级为**多玩法小游戏**；胜负结算升级为**胜负演出**。

---

## 1. 总体架构

```
_finish_turn（非额外回合）
└─ _begin_turn_phase()                     ← 新增，busy=true 期间播放
   ├─ 1. 掉落阶段 _spawn_drop_batch()
   │     ├─ 3~4 个空投点（道具 / 未知事件 / 弹簧）
   │     ├─ 房主广播 fx "drop_batch"；两端同播下落 → 弹跳 → 落地环
   │     └─ 逻辑落点写入 drops / event_cells（快照可恢复）
   ├─ 2. 天灾阶段 _run_turn_weather()
   │     ├─ 1~2 个主题允许的天灾
   │     ├─ 房主先算「哪些棋子 → 去哪一格」，再广播 fx "weather"
   │     └─ 两端按同一 moves 列表逐枚播放位移
   └─ 3. busy=false → 允许掷骰 / AI 回合
```

- 没有掉落批次的回合不触发天灾，形成「空投回合 → 天灾 → 平静回合」的节奏。
- 掉落批次间隔：`_drop_gap = randi_range(0, 1)`，即**每 1~2 回合一次**，首回合必定空投。
- 棋盘上最多保留 8 个空投点；超出时按生成顺序移除最旧的一个（淡出），避免越堆越乱。

### 1.1 空投点类型

| 类型 | 视觉 | 落点结算 | 占比 |
|---|---|---|---|
| 道具 `item` | 青色宝晶 + 光柱 | 开道具轮盘（沿用现有强制抽取） | 35% |
| 未知事件 `event` | 主题色符印 + 「?」 | 开事件轮盘（沿用现有强制抽取） | 45% |
| 弹簧 `spring` | 紫金弹簧盘 + 「弹」 | 向前或向后随机弹 1~5 格 | 20% |

每批保证：**至少 1 个道具、至少 1 个未知事件**，第 3/4 个按上表权重随机。这样玩家每批都能看到补给，也一定存在未知事件。

### 1.2 与旧规则的关系（统一，不打架）

- 删除固定宝箱格 / 传送格 / 荆棘格 / 道具格；只保留固定安全格（每 1/4 圈）。
- 原「秘宝 / 传送 / 陷阱 / 顺风 / 祝福」等全部只从**未知事件轮盘**出现，不再有踩固定格触发。
- 荆棘机制整体改造成弹簧：原 `_thorn_punish` 删除，落点只走 `_spring_launch`。
- 原随机掉落/事件格的「踩中后补 1 个」删除，补给只由回合空投统一产生。
- 落点最多连锁一次：弹簧弹出后重新结算落点，但第二次落点不再触发弹簧（防止无限弹）。

---

## 2. 主题天灾（全局随机效果）

### 2.1 天灾清单与机制

所有位移都 `clampi(cell, 0, FIELDS - 2)`：天灾不会直接把棋子送进终点，也不会把基地棋子拖出来。

| id | 名称 | 效果 | 演出 |
|---|---|---|---|
| `storm` | 雷暴 | 随机 2~3 枚在场棋子后退 2 格并失去护盾 | 多道天雷落到棋子头上、白闪、震屏 |
| `tornado` | 龙卷风 | 随机 3 枚在场棋子随机前后 1~3 格 | 漏斗云卷过棋盘、碎屑绕柱 |
| `flood` | 洪水 | 所有在场棋子后退 2 格 | 水墙横扫 + 水花 + 浮沫 |
| `sandstorm` | 沙尘暴 | 所有在场棋子后退 1 格并失去护盾 | 横向沙带、能见度压暗 |
| `meteor` | 流星雨 | 随机 2~3 枚棋子后退 2 格 | 复用陨石落点 + 焦痕 |
| `blizzard` | 暴风雪 | 所有在场棋子后退 1 格 | 复用暴风雪粒子 + 霜环 |
| `eruption` | 熔岩喷发 | 随机 2~3 枚棋子后退 2 格 | 复用火山喷发 + 火柱 |
| `quicksand` | 流沙 | 随机 2~3 枚棋子后退 3 格 | 地面旋涡下陷、沙粒下漏 |
| `geyser` | 热泉喷涌 | 随机 2 枚己方以外棋子前进 2 格 | 水柱从踏石缝隙喷起 |
| `aurora` | 极光庇护 | 所有在场棋子获得护盾 | 极光帘 + 全场护盾拼装 |
| `starlight` | 星辉祝福 | 所有在场棋子前进 1 格 | 星辉雨 + 光环 |
| `clockwork` | 齿轮倒转 | 所有在场棋子后退 `step/2` 格（取整） | 巨型齿轮阴影转半圈 |
| `voidstorm` | 虚空风暴 | 随机 3 枚棋子传送到随机格 | 裂隙 + 紫色乱流 |
| `goldwind` | 金风 | 4 队各抽 1 张道具（卡槽满则跳过） | 金色风带 + 卡牌飞入 |

> 天灾只做位移/护盾/抽卡，不做「冻结、跳过回合」，避免和 `_skip_frozen`、轮盘、AI 回合互相打断。

### 2.2 主题允许表（冲突项直接停用）

| 主题 | 允许天灾 |
|---|---|
| `cozy` 晴日牧野 | storm, tornado, flood, geyser, aurora, starlight, meteor, goldwind |
| `dusk` 暮色浮岛 | storm, tornado, meteor, starlight, aurora, goldwind |
| `frost` 霜封冰湖 | blizzard, storm, tornado, flood, aurora, starlight, meteor |
| `ember` 熔火裂谷 | eruption, meteor, storm, tornado, sandstorm, quicksand |
| `jade` 翠玉雨林 | flood, storm, tornado, geyser, aurora, starlight, meteor |
| `void` 虚空星海 | voidstorm, meteor, starlight, aurora, tornado, storm |
| `dune` 沙海神庙 | sandstorm, quicksand, storm, meteor, tornado, starlight |
| `clock` 齿轮高塔 | clockwork, storm, tornado, geyser, meteor |

硬性禁用（自测会断言）：
- `flood` 不出现在 `dune / ember / void / clock`。
- `blizzard` 只在 `frost`。
- `sandstorm / quicksand` 不出现在 `frost / jade / void / clock`。
- `voidstorm` 只在 `void`；`clockwork` 只在 `clock`；`eruption` 只在 `ember`。
- `geyser` 不出现在 `dune / ember / void`；`aurora` 不出现在 `dune / ember / clock`。

### 2.3 触发规则

- 每次空投批次落地后，抽 1~2 个**不重复**的允许天灾（50% 1 个 / 50% 2 个），依次播放，中间间隔 0.45s。
- 天灾结果由房主计算并写入棋子 `cell`，随后广播 `fx "weather"`：
  `{"id": "...", "moves": [{"i": 0, "c": 12, "shield": false}], "roll": 0}`。
- 两端都只按 `moves` 播放位移，不各自随机，保证状态一致。
- 天灾不触发吃棋、不触发落点事件（只改位置），避免链式反应。

---

## 3. 弹簧陷阱

- 固定荆棘格删除；弹簧只作为空投点 `spring` 出现。
- 落点踩中：
  1. 弹簧盘下压 → 蓄力音效；
  2. 棋子沿抛物线弹飞（复用 `arena.piece_launch`）；
  3. 方向与距离：`dir = 前进/后退` 随机，`dist = randi_range(1, 5)`；前进越界则改后退，后退越界则改前进；
  4. 落地后重新跑一次落点结算（`depth+1`），但弹簧最多弹一次。
- 文案：「弹簧陷阱 · 被弹飞 N 格（前进/后退）」。
- 帮助页、事件符号、主题规则说明同步更新，不再出现「荆棘」。
- 视觉：紫金弹簧盘 + 「弹」招牌；触发时弹簧压缩、地面环、棋子翻滚飞出。

---

## 4. 吃棋小游戏（多玩法）

### 4.1 设计原则（参考 card-game 技能）

- **小游戏是数据**：`MINIGAMES` 只描述名称、提示、输入形态、比较函数；结果统一由 `_resolve_minigame(game, a, d, roll)` 判定。
- **房主唯一判定**：双方只提交「输入值」，不提交胜负；AI / 超时用固定兜底值。
- **无隐藏状态**：小游戏开始、开奖点数、结果都广播，客机复现同一结果。
- **短局**：单局 3~5 秒，不阻塞回合节奏；动画结束才回到吃棋慢动作。

### 4.2 四种小游戏

| id | 名称 | 双方操作 | 判定 | 平局 |
|---|---|---|---|---|
| `rps` | 猜拳对决 | 选 石头/剪刀/布 | 沿用现有规则 | 守方守住 |
| `dice` | 点数博弈 | 各选 1~6 | 房主开 1 颗骰；`abs(pick-roll)` 小者胜 | 守方守住 |
| `timing` | 时机对决 | 指针来回扫，按「停」锁定 | `abs(value-50)` 小者胜 | 守方守住 |
| `tug` | 拔河对决 | 3 秒内快速点击 | 点击数多者胜 | 守方守住 |

- 每局随机抽 1 种；`duel_enabled=false` 时保持现状（直接吃棋，不弹小游戏）。
- 攻方胜 = 吃棋成功；守方胜 = 攻方退回吃棋前格子（沿用 `_resolve_capture` 现有分支）。
- 小游戏只替换「对决」这一段，吃棋慢动作、镜头、残魂、抽卡奖励全部不变。

### 4.3 联机流程

- 房主抽到 `gid` 后写 `_duel_game`，快照 `net.duel` 增加 `game / prompt / options / seconds`。
- 房主广播 `fx "minigame"`（双方同时弹面板，含 `delay=220ms`）。
- 客机输入通过 intent `{"a":"duel","v":<value>}` 回传；热座按攻方 → 守方依次弹面板。
- 开奖（`dice` 的 roll、结果文案）由房主广播 `fx "duel_result"`，客机只显示。
- 超时：`rps/dice` 随机一个合法值，`timing` 取 50，`tug` 取 6；保证不卡死。

---

## 5. 胜负演出

### 5.1 触发

- `_check_win` 改为：清理输入 → `_play_victory(winner)`（房主/单机执行）。
- 房主广播 `fx "victory" {"team": winner}`；客机只播本地演出，不重复改状态。
- `_victory_shown` 防止每次快照重复播放。

### 5.2 分镜

| 阶段 | 胜利（本机队伍获胜） | 失败（本机队伍未获胜） |
|---|---|---|
| 0.0s | 时间放慢到 0.55，镜头推向获胜方基地 | 时间放慢到 0.7，镜头缓慢拉远 |
| 0.3s | 获胜方 4 枚棋子依次跃起庆祝，脚下队伍色光环 | 失败方棋子低头，环境光压暗 |
| 0.6s | 4 道队伍色光柱从终点门拱射向天空 | 细雨/灰烬粒子落下 |
| 0.9s | 全盘彩色纸屑 + 烟花（3 轮） | 屏幕轻微去饱和 + 一层冷灰闪 |
| 1.4s | HUD 结算卡：金色「胜 利」大字 + 放射光 + 战报 | HUD 结算卡：冷色「惜 败」+ 战报 |
| 2.2s | 音效 `victory`，棋子继续庆祝 | 音效 `defeat`，镜头停住 |

- 观战/热座（本机没有参赛队伍）：统一按「获胜方庆祝」播放，标题写「X 队 胜利」。
- HUD 结算卡保留「再来一局 / 返回主菜单」，新增淡入、标题弹跳、光带扫过。

---

## 6. 文件改动

### `src/Main.gd`

1. 新增常量：`DROP_KINDS`、`WEATHER`、`THEME_WEATHER`、`MINIGAMES`。
2. 新增状态：`_drop_gap`、`_board_sig`、`_victory_shown`、`_duel_game`、`_duel_values`、`_duel_roll`。
3. 删除固定格判定与固定格落点分支；`_on_land` 只处理 drops / event_cells / 安全格。
4. 新增 `_begin_turn_phase`、`_spawn_drop_batch`、`_drop_in_anim`、`_run_turn_weather`、`_apply_weather`、`_weather_moves`。
5. `_thorn_punish` → `_spring_launch`。
6. `_duel_attack` 改为多小游戏入口（保留同名函数给现有自测），新增 `_pick_minigame`、`_resolve_minigame`、`_minigame_prompt`。
7. `_check_win` → `_play_victory`；新增 `_local_result_kind`。
8. 存档/快照：`drops` 行写 `{r, kind, id}`，`event_cells` 保持 `{r, id}`；新增 `board.next_drop`；`_apply_sections` 用 `_board_sig` 做差量重建。
9. 联机：`_net_payload` 增加 `duel.game/options/prompt`；`_on_lan_fx` 增加 `drop_batch / weather / minigame / victory`；`_on_lan_intent` 的 `duel` 支持 `v`。
10. 新增 `--selftest-events`。

### `src/Arena.gd`

1. `_build_track` 只保留安全格，删除宝箱/道具/传送/荆棘固定盘。
2. `spawn_drop` 增加 `kind` 参数；新增 `spawn_spring`、`drop_in(node, delay)`、`drop_land(node)`。
3. 掉落物 `_process` 待机浮动增加 `is_falling` 判断。
4. 新增 `spring_fx(pos, color)`。
5. 新增 `weather_fx(id, color)` 与子特效：`_fx_lightning / _fx_rain / _fx_flood_wave / _fx_funnel / _fx_sand / _fx_geyser / _fx_gear_shadow / _fx_confetti`。
6. 新增 `victory_fx(team, local_won)`、`defeat_fx()`。

### `src/Hud.gd`

1. 对决面板改为动态容器：`show_minigame(cfg, atk, def, idx, seconds, viewer)`，保留 `show_duel` 兼容包装。
2. 新增时机指针、拔河计数控件；信号仍走 `duel_chosen(value)`，另加 `minigame_done`。
3. `duel_result` 支持任意文案（`atk_txt/def_txt`），保留旧签名包装。
4. 新增 `show_result(kind, title, subtitle, color, stats)`，保留 `show_win` 包装。
5. 新增 `VictoryRays` 自绘控件（放射光/纸屑）。
6. 帮助页更新：删除荆棘，加入弹簧、空投、天灾、小游戏说明。

### `src/Sfx.gd`

新增程序化音色：`spring`、`drop_fall`、`drop_land`、`w_storm`、`w_tornado`、`w_flood`、`w_sand`、`w_geyser`、`w_clock`、`w_void`、`victory`、`defeat`、`mg_start`、`mg_tick`。其余复用已有 `ev_*` / `it_*`。

---

## 7. 自测（headless）

新增 `--selftest-events`，断言：

1. 每个主题的天气池都满足 2.2 的硬性禁用表。
2. 空投批次：数量 3~4、落点互不重复、避开安全格、至少 1 道具 + 1 事件。
3. 弹簧：100 次随机，位移 ∈ [1,5]，落点始终在 `[0, FIELDS-1]`。
4. 小游戏判定：
   - `rps` 沿用旧结果；
   - `dice`：roll=4 时 pick 4 胜、pick 1 负、平局守方胜；
   - `timing`：|v-50| 小者胜；
   - `tug`：点击数多者胜；
   - 超时兜底值合法。
5. 存档/快照：drops 的 `kind/id` 写读一致；旧格式（纯数字）按 `item` 兼容。
6. `_board_sig` 相同则不重建节点（客机掉落动画不被快照打断）。

回归：`--selftest-rules / --selftest-duel / --selftest-pounce / --selftest-stack / --selftest-lanfix / --selftest-save` 全绿；`--auto --shot` 能出图。

---

## 8. 影响面

- **存档**：`board.drops` 由数字数组升级为对象数组，读取兼容旧格式；新增 `board.next_drop`。旧档可载入。
- **联机**：新增 fx `drop_batch / weather / minigame / victory`；intent `duel` 增加 `v`；`net.duel` 增加 `game/options/prompt`。新旧版本不互通（双端同包发布）。
- **平衡**：固定秘宝/传送/荆棘消失，改为空投 + 天灾；单局随机性上升，但每批保底 1 道具 + 1 事件，可预期性不下降。
- **性能**：每批 3~4 个低面数空投物；天灾特效为短时一次性 Mesh，不复用常驻粒子，移动端不新增阴影光源。
- **版本**：实现完成并验证后统一升 `1.0.8 / build 9`（Android versionName/versionCode 与 iOS short_version/version 同步），本阶段不构建、不打 tag。
