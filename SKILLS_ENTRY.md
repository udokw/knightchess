# 二十四棋子 · 职业主动/被动技能入口

24 枚棋子 = 国风十二侠 12 种职业 + 黏土十二职按同一职业下标映射。技能口径直接取自
`design-demos/pieces/a-cn-kit.html`，数据集中在 `src/SkillKit.gd`。

## 1. 在哪里点

- 开局后看**左下角**「【职业】技能名 · 可用/待机/已发动」按钮。
- 按钮可用时点击即可发动；发动后同局不再可用（每队 1 次）。
- 联机时客机点按钮只发 `{"a":"skill"}` intent，房主校验时机后权威结算并广播。
- 掷骰后、选棋前的阶段也能点（青锋/红缨/机关/龙吟/天子诏令）。
- 弓手/暗器使走棋落定后会保留约 3.6 秒补发窗口，期间按钮仍可用。

入口代码：
- 数据：[src/SkillKit.gd](src/SkillKit.gd)
- 技能校验与结算：[src/Main.gd](src/Main.gd) `_skill_available` / `_skill_apply` / `_use_skill`
- HUD 按钮：[src/Hud.gd](src/Hud.gd) `_build_skill` / `set_skill`
- 客机 intent / 快照：[src/Main.gd](src/Main.gd) `_on_lan_intent` / `_net_payload` / `_apply_net`

## 2. 十二职业技能表

| style | 职业 | 主动 | 时机 | 落到的现有原语 | 被动 |
|---|---|---|---|---|---|
| 0 | 剑客 | 青锋破阵 | 掷骰后 | 本回合点数 +2 | 掷出 6 本次 +1 |
| 1 | 道士 | 玄门符箓 | 掷骰前 | 冻结 `frozen[队]` / 击退 2 | 每轮首次负面事件改护盾 |
| 2 | 弓手 | 百步穿杨 | 移动后 | 6 格内破盾或击退 2 | 每轮首次击退后最前棋子 +1 |
| 3 | 帝王 | 天子诏令 | 掷骰后 | 本回合额外掷骰 | 每局首次被吃改退 2 格 |
| 4 | 影卫 | 墨影潜行 | 掷骰前 | 与敌子交换格位 | 弹簧距离 -1 |
| 5 | 镖师 | 铁壁押镖 | 任意 | 本队在场棋子加盾 | 破盾时攻击者退 1 |
| 6 | 女将 | 红缨陷阵 | 掷骰后 | 本回合点数 +3 | 每次吃棋胜利 +1 格 |
| 7 | 机关傀 | 机关逆转 | 掷骰后 | 点数翻转为 7-点数 | 每轮首次掷 1 重掷 |
| 8 | 丹师 | 九转还魂 | 掷骰前 | 基地棋子回起点并锁一回合 | 每轮首次抽卡额外 +1 张 |
| 9 | 乐师 | 十面埋伏 | 任意 | 对手全体退 1 并破盾 | 每轮首次掷 6 抽 1 张 |
| 10 | 暗器使 | 袖里乾坤 | 移动后 | 4 格内最多 2 敌退 1 并破盾 | 被吃时先破攻击者护盾 |
| 11 | 御龙使 | 龙吟九霄 | 掷骰后 | 本回合 +3 且跳过落点 | 掷出 6 获得护盾 |

被动实现落在现有流程钩子：`_do_roll`、`_resolve_capture`、`_spring_launch`、
`_draw_card`、`_trigger_event`，没有新造独立结算管线。

## 3. 状态与同步

新增持久状态全部是**每队整数**，已进存档与局域网快照：

```
skill_used    [4] 主动已用次数
skill_boost   [4] 预留加步（当前技能直接在 pending_total 上加）
skill_flag    [4] 位：1=跳过落点 4=额外掷骰
skill_locked  [4] 本回合禁走的棋子下标
passive_state [4] 位：1=本轮一次被动已用 2=每局一次被动已用
turn_stage    0/1/2 掷骰前 / 掷骰后 / 移动后窗口
```

- 存档：`_capture_state()` 的 `teams` 段；读档 `_apply_sections()`。
- 局域网：`_net_payload()` → `net.sections.teams` + `net.stage`；客机 `_apply_net()` 恢复。
- 房主权威、客机 intent 的架构未改动。

## 4. 动作差异化

[src/PieceActionKit.gd](src/PieceActionKit.gd) 用同一套曲线采样器 + 12 组参数表，
没有为角色写类：

- 待机：呼吸幅度/频率、侧摆、前倾、扭转、机关傀的阶梯量化。
- 攻击：挥剑弧线、掐诀画符、拉弓、抬手号令、低身突进、横盾、枪挑、关节顿挫、抛丹、拨弦、甩腕、抬手引龙。
- 技能：每个职业一套更长、更夸张的关键帧。

接入点：[src/Arena.gd](src/Arena.gd) 的 GLB 待机、`_rig_action`、`piece_skill`、
`capture_stomp` 里的职业 attack 曲线。未改 `tools/piecepipe`，未覆盖 `assets/pieces` 的定版模型。

## 5. 运行与自检

```powershell
$G = 'Godot_v4.3-stable_win64_console.exe'

# 技能自检：12 主动 + 额外掷骰 + 存档落盘 + 局域网快照恢复
& $G --headless --path . -- --selftest-skills

# 真实对局自动跑，日志里看【技能】
& $G --headless --path . -- --auto

# 重新生成动作 / 技能截图
& $G --path . -- --skillshot=shots/skills
```

自检输出见 [AUTO_SKILL_LOG.txt](shots/skills/AUTO_SKILL_LOG.txt)；
截图共 24 张，在 `shots/skills/skill_*.png` 与 `shots/skills/attack_*.png`。

## 6. 截图索引

| 职业 | 技能触发 | 攻击动作 |
|---|---|---|
| 剑客 | [skill_jianke.png](shots/skills/skill_jianke.png) | [attack_jianke.png](shots/skills/attack_jianke.png) |
| 道士 | [skill_daoshi.png](shots/skills/skill_daoshi.png) | [attack_daoshi.png](shots/skills/attack_daoshi.png) |
| 弓手 | [skill_gongshou.png](shots/skills/skill_gongshou.png) | [attack_gongshou.png](shots/skills/attack_gongshou.png) |
| 帝王 | [skill_diwang.png](shots/skills/skill_diwang.png) | [attack_diwang.png](shots/skills/attack_diwang.png) |
| 影卫 | [skill_yingwei.png](shots/skills/skill_yingwei.png) | [attack_yingwei.png](shots/skills/attack_yingwei.png) |
| 镖师 | [skill_biaoshi.png](shots/skills/skill_biaoshi.png) | [attack_biaoshi.png](shots/skills/attack_biaoshi.png) |
| 女将 | [skill_nvjiang.png](shots/skills/skill_nvjiang.png) | [attack_nvjiang.png](shots/skills/attack_nvjiang.png) |
| 机关傀 | [skill_jiguan.png](shots/skills/skill_jiguan.png) | [attack_jiguan.png](shots/skills/attack_jiguan.png) |
| 丹师 | [skill_danshi.png](shots/skills/skill_danshi.png) | [attack_danshi.png](shots/skills/attack_danshi.png) |
| 乐师 | [skill_yueshi.png](shots/skills/skill_yueshi.png) | [attack_yueshi.png](shots/skills/attack_yueshi.png) |
| 暗器使 | [skill_anqi.png](shots/skills/skill_anqi.png) | [attack_anqi.png](shots/skills/attack_anqi.png) |
| 御龙使 | [skill_yulong.png](shots/skills/skill_yulong.png) | [attack_yulong.png](shots/skills/attack_yulong.png) |
