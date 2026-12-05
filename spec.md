# 12 职业棋子引擎接入 / 双系列 / 语音 / 技能表现 Spec

## 目标
把已完成的 12 职业 Q 版棋子（国风 + 黏土 Q 版两系列）真正接入棋盘，补齐每个角色的语音与技能表现，并在 60px 格子的实战视角下校验可读性，不改变任何玩法数值。

## 已确认现状（代码事实）
- `src/PieceRig.gd`
  - `build(team, kind, tc, series := "guofeng", with_base := true)` 已支持 12 职业与两系列；`SERIES=["guofeng","clay"]`、`SERIES_NAMES=["国风","黏土Q版"]`。
  - `SKILLS` 12 条（名称/元素色/简述），`skill_meta(kind)`；`apply_pose(rig, action, t)` 支持 idle/run/attack/hit，8-11 有独立攻击关键帧，0-7 共用挥击。
  - 尺寸：底座半径 46-48、基础盘高 8；身体枢轴 y=52，头顶约 y=152，与旧程序化棋子（gem y≈146-152、底座 47-49）同量级。
  - 脚部最低约 y=9（body 52 → knee -24 → boot -19），与底座顶面 y=8 对齐，`with_base=false` 时 holder 放在 y=0 即可“踩”在底座上。
- `src/Arena.gd`
  - `make_piece(team, style)`（L2433）仍用旧程序化积木棋子；`PIECE_STYLE_NAMES`（L517）只有 8 项；`KILL_STYLE`（L2826）只有 8 项。
  - `_process`（L561）对 `_actors` 直接索引 `cape/plume/banner/gem/orbit`；`a["anim"]>0` 时让位给 tween。
  - `piece_lunge`（L2750）/`piece_hit`（L2763）/`piece_celebrate`（L2810）/`capture_stomp`（L2837）通过 body（holder）做 tween。
  - 已有 `fx_sound`、`event_ring`、`_shockwave`、`_fx_shards`、`_fx_meshes` 等表现原语可复用。
- `src/Hud.gd`
  - `CHAR_NAMES`（L78）8 项；角色选择 `for i in 8`（L1916），`char_grid.columns = 4`（L1912）；`_char_styles` 默认 `[0,1,2,3]`；`clampi` 已按 `CHAR_NAMES.size()`。
- `src/Main.gd`
  - `_spawn_pieces`（L1300）`clampi(..., 0, 7)`；`_start_match`（L3674）`clampi(s, 0, 7)`；`char_styles` 默认 `[0,1,2,3]`。
- 语音：`G:\AI\麻将\tools\sfx\minimax_mcp_server.py` 的 `synthesize_speech(text, voice_id, language, out_path=...)` 可用，密钥 `G:\AI\minimax.local`，解释器 `C:\Python314\python.exe`。

## 方案

### A. 语音资源（先产出）
1. 用 MiniMax 生成 12 条普通话台词到 `assets/voice/`，Godot 启动自动导入：
   `00_jianke` 剑出如风，谁敢挡我！ / male-qn-badao
   `01_daoshi` 天地无极，乾坤借法。 / male-qn-qingse
   `02_gongshou` 看箭！ / female-shaonv
   `03_diwang` 朕言即天命。 / male-qn-jingying
   `04_anqi` 出手，从不落空。 / clever_boy
   `05_biaoshi` 镖在人在，镖亡人亡！ / male-qn-jingying
   `06_nvjiang` 随我破阵！ / female-yujie
   `07_jiguan` 机关启动，碾碎他们。 / male-qn-badao
   `08_danshi` 丹火既成，百病皆除。 / female-chengshu
   `09_yueshi` 一曲清音，送君上路。 / female-tianmei
   `10_yingwei` 影随形，命随刃。 / male-qn-daxuesheng
   `11_yulong` 龙吟九天，听我号令！ / male-qn-jingying
2. 失败音色立即用 `list_voices` 结果替换，文件名不变。
3. `PieceRig.gd` 新增 `const VOICE_FILES := [...]` 与 `static func voice_path(kind) -> String`（`res://assets/voice/%02d_%s.wav`）。

### B. Arena 接入（src/Arena.gd）
1. 顶部新增 `const PR := preload("res://src/PieceRig.gd")`。
2. `PIECE_STYLE_NAMES` 扩到 12：骑士/法师/弓手/国王/刺客/守卫/女武神/机械兵/炼金术士/吟游诗人/忍者/龙骑士。
3. `KILL_STYLE` 增加 8-11：丹师 lift1.10/fly1.05/squash0.95/fx"rune"；乐师 lift1.15/fly1.10/squash0.90/fx"star"；影卫 lift0.75/fly0.80/squash0.82/fx"slash"；御龙 lift1.20/fly1.18/squash1.30/fx"dome"。
4. `make_piece` 重写人物部分（保留底座/队伍光环/接触阴影）：
   - 删除旧程序化 body 及其专用 helper（`_add_cape_sheet`/`_add_banner`，如无其他调用点；`_build_pawn_mesh` 同查）。
   - 新增 holder：
     ```gdscript
     var holder := Node3D.new()
     holder.name = "Body"
     holder.scale = Vector3(1.12, 1.12, 1.12)
     root.add_child(holder)
     var rig := PR.build(team, style, _team_color(team), "guofeng", false)
     holder.add_child(rig["root"])
     ```
   - `_actors.append({"root": root, "body": holder, "cape": null, "plume": null, "banner": null, "gem": null, "orbit": null, "phase": randf()*TAU, "style": style, "rig": rig})`。
5. `_process`：在 `anim` 判断后新增
   ```gdscript
   if a.has("rig"):
       if int(a.get("anim", 0)) > 0:
           continue
       PR.apply_pose(a["rig"], "idle", _time + ph)
       continue
   ```
6. 新增协程 `_rig_action(node, action, dur)`：`_anim_begin` → `create_tween().tween_method(func(v): PR.apply_pose(rig, action, v), 0, 1, dur)` → 结束回 idle → `_anim_end`。
   - `piece_lunge` → attack 0.55s；`piece_hit` → hit 0.5s；`piece_celebrate` → attack 0.9s；`capture_stomp` 在砸落命中帧后 → attack 0.9s。
7. 语音：`build()` 里创建单例 `AudioStreamPlayer`（`_voice_player`）；`play_voice(style)` 先 `stop()` 再播 `PR.voice_path(style)`；`capture_stomp` 蓄力阶段调用，`piece_lunge` 不去重叠加。
8. 技能表现：新增 `skill_burst(pos, style)`：
   - 取 `PR.skill_meta(style)` 颜色 → `event_ring` + 两圈 `_shockwave` + `_fx_shards`；
   - `Label3D` 显示技能名，billboard、描边、上浮 40u 并淡出 0.9s 后 `queue_free`；
   - 在 `capture_stomp` 溅开阶段与 `piece_lunge` 各调用一次（冷却 0.35s 防刷屏）。
9. 黏土/国风切换：Arena 默认国风；新增 `set_piece_series(name)`，重建现有棋子的 `rig` 材质即可（不重建位置/状态），供 HUD 设置项选用；至少保证两套 series 都能通过 `PR.build` 正常构建。

### C. 12 职业扩面
1. `src/Hud.gd`：`CHAR_NAMES` 追加 4 项；L1916 `for i in 8` → `for i in CHAR_NAMES.size()`；`char_grid.columns` 改 6（2 行 ×6）；检查角色面板高度/滚动容器可容纳。
2. `src/Main.gd`：`_spawn_pieces` 与 `_start_match` 的 `clampi(..., 0, 7)` 全部改为 `clampi(..., 0, Arena.PIECE_STYLE_NAMES.size() - 1)`；确认局域网/存档路径只按数组 size 处理，无写死 8。
3. `src/PiecePreview.gd`：`V` 键试听当前职业语音；切系列/切职业时停止当前语音；攻击时触发技能表现与语音，供棋盘复用同一表现参数。

### D. 60px 视角校验
- 生成主场景实战截图（1280×720，棋盘 40 格），核对：棋子高度约 1.4-1.7 格、武器/头饰剪影可辨、与设定图配色一致、无穿插底座。
- 如偏大/偏小，只调 `holder.scale`（初值 1.12，允许 0.95-1.25）。
- 截图输出到 `.screenshots/piece_preview/` 与现有主场景截图目录，不新增文档。

## 影响面
- 玩法数值、规则、联机协议、存档字段：无变化。
- 渲染：Arena 棋子从程序化积木替换为 PieceRig；棋子节点数上升，需确认 24 枚棋子下帧率无明显下降。
- 语音为新增可选资源，缺失时静默跳过，不阻塞开局。

## 验收
1. 12 个职业在主场景 60px 棋盘上均能正确显示国风/黏土两系列，外观与 `cn_*.jpg` 设定图对应，不再是方块/塑料/纸皮感。
2. 棋子待机呼吸、跑动/攻击/受击姿态正常；吃子时触发出招姿态、技能光圈 + 技能名、对应职业语音，且同一时间只有一条语音。
3. 主菜单可选中 12 个职业并带入对局；局内存档/读档/局域网同步后职业不丢失。
4. `--check-only` 对 PieceRig/PiecePreview/Arena/Hud/Main 全通过；主场景 headless 启动无 SCRIPT ERROR；截图核对通过。
