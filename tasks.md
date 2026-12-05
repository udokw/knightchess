# 12 职业接入 / 语音 / 技能表现实施任务

## T1 语音资源
- [ ] T1.1 用 MiniMax 生成 12 条普通话台词到 `assets/voice/00_jianke.wav` … `11_yulong.wav`（音色见 spec A 表）。
- [ ] T1.2 `PieceRig.gd` 增加 `VOICE_FILES` 与 `voice_path(kind)`。
- [ ] T1.3 Godot 导入后逐个试听，确认无静音/截断/爆音。

## T2 PieceRig 表现补齐
- [ ] T2.1 12 职业 attack 关键帧回归（0-7 挥击、8-11 独立动作）无错位。
- [ ] T2.2 国风/黏土两系列均能 build 且在 60px 视角可读。

## T3 Arena 接入
- [ ] T3.1 顶部 preload PieceRig；`PIECE_STYLE_NAMES` 扩到 12；`KILL_STYLE` 扩到 12。
- [ ] T3.2 `make_piece` 换成 rig holder（保留底座/光环/接触阴影），清理旧积木 body 与专用 helper。
- [ ] T3.3 `_process` 按 `rig` 分支播放 idle，其余 actor 字段置 null 不报错。
- [ ] T3.4 `_rig_action` 协程；lunge/hit/celebrate/capture_stomp 触发 attack/hit 姿态。
- [ ] T3.5 单例 `AudioStreamPlayer` + `play_voice(style)`；吃子蓄力帧播放，停止上一条。
- [ ] T3.6 `skill_burst(pos, style)`：技能色光环 + 冲击波 + 碎屑 + Label3D 技能名上浮淡出；吃子/出剑触发，0.35s 冷却。
- [ ] T3.7 `set_piece_series(name)` 支持国风/黏土切换且不丢棋子状态。

## T4 12 职业扩面
- [ ] T4.1 Hud `CHAR_NAMES` 12 项、角色网格 2×6、面板高度校验。
- [ ] T4.2 Main `_spawn_pieces` / `_start_match` 的 0..7 clamp 改为按 `Arena.PIECE_STYLE_NAMES.size()`。
- [ ] T4.3 存档/读档/局域网同步回归 8-11 职业。
- [ ] T4.4 PiecePreview 增加 `V` 试听、攻击时触发技能表现与语音。

## T5 验证
- [ ] T5.1 `--check-only`：PieceRig / PiecePreview / Arena / Hud / Main。
- [ ] T5.2 主场景 headless 启动 300 帧，无 SCRIPT ERROR / 无 push_error。
- [ ] T5.3 PiecePreview `--shots` 重新生成两系列 12 职业截图并核对。
- [ ] T5.4 主场景 60px 棋盘实战截图：棋子比例/剪影/配色对得上设定图；必要时只调 holder.scale。
- [ ] T5.5 24 枚棋子同屏帧率抽查（无 headless 报错、无卡顿证据）。
