extends Node3D
## 骑士飞行棋 3 · 2026 重制版
## 场景：程序化天空竞技场（Arena.gd） / 界面：Hud.gd
## 规则：40 格环道 · 掷 6 出基地 · 精确终点 · 安全格 · 宝箱随机事件
##       8 种道具 · 三套主题 · 三档 AI · 1v3 人机 / 4 人热座

const TEAM_NAMES := ["红队", "蓝队", "绿队", "黄队"]
const TEAM_COLORS := [Color("e0503f"), Color("3d8ae0"), Color("3fb96a"), Color("e0a92f")]
const BASE_FIELDS := 40
var FIELDS := 40
const PIECES_PER_TEAM := 4
const BOARD_Y := 8.0
## 全局节奏：整体动画放慢约 10%，吃棋慢动作结束后回到这个基准
const BASE_TIME_SCALE := 0.9

const ITEM_NAMES := {
	"boost": "加速", "shield": "护盾", "warp": "跃迁", "snipe": "狙击",
	"swap": "换位", "freeze": "冰冻", "double": "双倍", "teleport": "传送",
	"moonstep": "月影跃步", "frostlock": "极寒锁链", "inferno": "熔火冲锋",
	"vortex": "漩涡", "steal": "窃取", "bomb": "炸弹", "gale": "疾风",
	"jadeguard": "玉灵护体", "voidstep": "虚空牵引",
}
const ITEM_DESC := {
	"boost": "本回合点数 +2", "shield": "免疫一次吃子", "warp": "前进 3 格",
	"snipe": "击退对手 3 格", "swap": "与对手交换位置", "freeze": "指定对手队伍停一轮",
	"double": "本回合点数 ×2", "teleport": "前进 5 格",
	"moonstep": "前进 2 格并获得护盾", "frostlock": "对手后退 2 格并冻结",
	"inferno": "前进 4 格，落点附近对手全被炸退",
	"vortex": "所有对手棋子后退 1 格", "steal": "指定对手队伍，随机抢一张",
	"bomb": "把一名对手棋子炸回基地", "gale": "前进 2 格并再掷一次",
	"jadeguard": "己方在场棋子全部获得护盾", "voidstep": "随机放逐一枚对手棋子回基地",
}
const ITEM_COLORS := {
	"boost": Color("ff9a3c"), "shield": Color("6cc6ff"), "warp": Color("b484ff"),
	"snipe": Color("ff5566"), "swap": Color("ffd166"), "freeze": Color("7fe6ff"),
	"double": Color("ffe066"), "teleport": Color("7cf0a8"),
	"moonstep": Color("cfd8ff"), "frostlock": Color("a8e6ff"), "inferno": Color("ff7a3c"),
	"vortex": Color("9a7bff"), "steal": Color("ffb84a"), "bomb": Color("ff6a3c"),
	"gale": Color("8ff0c0"), "jadeguard": Color("8ff0c0"), "voidstep": Color("c8b8ff"),
}
## 共同道具池 + 每个主题的独占道具
const ITEM_POOL := [
	"boost", "shield", "warp", "snipe", "swap", "freeze", "double", "teleport",
	"vortex", "steal", "bomb",
]
const THEME_ITEM := {
	"dusk": "moonstep", "frost": "frostlock", "ember": "inferno",
	"jade": "jadeguard", "void": "voidstep", "cozy": "gale",
}
## 道具抽取权重：未列出的默认 1.0。换位 / 传送过强，权重下调到 0.4。
## 同时作用于两条获取途径：_draw_card（道具卡）与 _roulette_item_pool（道具轮盘）。
const ITEM_WEIGHTS := {
	"swap": 0.4, "teleport": 0.4,
}

const EVENT_TITLES := {
	"treasure": "秘 宝", "meteor": "陨 石", "tailwind": "顺 风", "trap": "陷 阱",
	"portal": "传送门", "chaos": "混 沌", "bless": "祝 福",
	"starlight": "星辉之赐", "blizzard": "暴风雪", "eruption": "火山喷发",
	"ambush": "伏 击", "goldrain": "金 雨", "earthquake": "地 震", "curse": "诅 咒",
	"jadeserpent": "翠 蛇 缠 绕", "voidrift": "虚 空 裂 隙",
	"god_hand": "上 帝 之 手", "buddha_palm": "如 来 神 掌",
	"wanfo_chao": "万 佛 朝 宗", "xianglong_youhui": "降 龙 有 悔",
	"lotus_drift": "荷 风 送 香", "dragon_roar": "龙 吟 九 霄",
	"rain_lantern": "雨 打 灯 笼", "neon_surge": "霓 虹 脉 冲",
	"tide_call": "潮 汐 召 唤", "basalt_echo": "玄 武 回 响",
	"firefly_guide": "萤 火 引 路",
	"turn_about": "斗 转 星 移", "horse_back": "回 马 枪",
	"magnet_spin": "磁 极 倒 转", "time_reverse": "时 光 倒 流",
	"vine_bind": "盘 根 定 身", "chrono_lock": "时 之 枷 锁",
}
const EVENT_COLORS := {
	"treasure": Color("ffd166"), "meteor": Color("ff6a3c"), "tailwind": Color("7cf0a8"),
	"trap": Color("ff5566"), "portal": Color("b484ff"), "chaos": Color("ff8ce0"),
	"bless": Color("6cc6ff"),
	"starlight": Color("e8ecff"), "blizzard": Color("a8e6ff"), "eruption": Color("ff8a3c"),
	"ambush": Color("ff7a92"), "goldrain": Color("ffd166"), "earthquake": Color("c9a06a"),
	"curse": Color("b98cff"), "jadeserpent": Color("8ff0c0"), "voidrift": Color("c8b8ff"),
	"god_hand": Color("f0ecff"), "buddha_palm": Color("ffd166"),
	"wanfo_chao": Color("ffcf6b"), "xianglong_youhui": Color("ff9a4a"),
	"lotus_drift": Color("9fe0b8"), "dragon_roar": Color("ffd166"),
	"rain_lantern": Color("ffb066"), "neon_surge": Color("66e0ff"),
	"tide_call": Color("7fd8d0"), "basalt_echo": Color("b8c8d8"),
	"firefly_guide": Color("bff0a0"),
	"turn_about": Color("ffe07a"), "horse_back": Color("ff9a6a"),
	"magnet_spin": Color("8fd0ff"), "time_reverse": Color("c9b8ff"),
	"vine_bind": Color("7fe0a8"), "chrono_lock": Color("a8c8ff"),
}
const EVENT_SYMBOLS := {
	"treasure": "宝", "meteor": "陨", "tailwind": "风", "trap": "陷",
	"portal": "门", "chaos": "混", "bless": "福",
	"starlight": "星", "blizzard": "雪", "eruption": "火",
	"ambush": "伏", "goldrain": "金", "earthquake": "震", "curse": "咒",
	"jadeserpent": "蛇", "voidrift": "裂",
	"god_hand": "神", "buddha_palm": "佛",
	"wanfo_chao": "梵", "xianglong_youhui": "龙",
	"lotus_drift": "荷", "dragon_roar": "龙", "rain_lantern": "灯",
	"neon_surge": "霓", "tide_call": "潮", "basalt_echo": "玄",
	"firefly_guide": "萤",
	"turn_about": "转", "horse_back": "回",
	"magnet_spin": "磁", "time_reverse": "溯",
	"vine_bind": "缚", "chrono_lock": "锁",
}
const EVENT_POOL := [
	"treasure", "meteor", "tailwind", "trap", "portal", "chaos", "bless",
	"ambush", "earthquake", "curse",
	# 转向类：触发方靠转身/倒退扭转局势
	"turn_about", "horse_back", "magnet_spin", "time_reverse",
	# 定身类：中式盘根 / 西式时之枷锁
	"vine_bind", "chrono_lock",
]
## 每个主题额外加入的独占事件
const THEME_EVENT := {
	"dusk": "starlight", "frost": "blizzard", "ember": "eruption",
	"jade": "jadeserpent", "void": "voidrift", "cozy": "goldrain",
	"suzhou": "lotus_drift", "taihe": "dragon_roar", "pingyao": "rain_lantern",
	"lujiazui": "neon_surge", "venice": "tide_call", "iceland": "basalt_echo",
	"camp": "firefly_guide",
}
## 天罚事件：全局进入事件轮盘，不属于任何主题独占（因此不写进 THEME_EVENT）
const SMITE_EVENTS := ["god_hand", "buddha_palm", "wanfo_chao", "xianglong_youhui"]
const THEME_LABELS := {
	"dusk": "暮色浮岛", "frost": "霜封冰湖", "ember": "熔火裂谷",
	"jade": "翠玉雨林", "void": "虚空星海", "cozy": "晴日牧野",
	"dune": "沙海神庙", "clock": "齿轮高塔",
	"suzhou": "拙政园·曲廊",
	"taihe": "太和殿·金砖广场",
	"pingyao": "平遥古城·雨街",
	"lujiazui": "陆家嘴·滨江夜色",
	"venice": "威尼斯·晨运河",
	"iceland": "冰岛·黑沙滩",
	"camp": "星辉营地",
	"leiyu": "雷域",
}

## 空投类型：道具 / 未知事件 / 弹簧陷阱
const DROP_KIND_NAMES := {
	"item": "道具空投", "event": "未知事件", "spring": "弹簧陷阱",
}
const DROP_KIND_COLORS := {
	"item": Color("8ff0c0"), "event": Color("ffd166"), "spring": Color("c8a8ff"),
}
const DROP_WEIGHTS := {"item": 45, "event": 55}

## 主题天灾：全局随机效果（位移类，不冻结、不跳回合）
const WEATHER := {
	"storm": {"name": "雷 暴", "symbol": "雷", "color": Color("9fd0ff")},
	"tornado": {"name": "龙 卷 风", "symbol": "卷", "color": Color("a8e6d0")},
	"flood": {"name": "洪 水", "symbol": "洪", "color": Color("7fc8ff")},
	"sandstorm": {"name": "沙 尘 暴", "symbol": "沙", "color": Color("e0b070")},
	"meteor": {"name": "流 星 雨", "symbol": "陨", "color": Color("ff8a5c")},
	"blizzard": {"name": "暴 风 雪", "symbol": "雪", "color": Color("c8e8ff")},
	"eruption": {"name": "熔 岩 喷 发", "symbol": "火", "color": Color("ff8a3c")},
	"quicksand": {"name": "流 沙", "symbol": "陷", "color": Color("d8b070")},
	"geyser": {"name": "热 泉 喷 涌", "symbol": "泉", "color": Color("bff0ff")},
	"aurora": {"name": "极 光 庇 护", "symbol": "光", "color": Color("b8f0e0")},
	"starlight": {"name": "星 辉 祝 福", "symbol": "星", "color": Color("e8ecff")},
	"clockwork": {"name": "齿 轮 倒 转", "symbol": "轮", "color": Color("ffbe66")},
	"voidstorm": {"name": "虚 空 风 暴", "symbol": "虚", "color": Color("b8a0ff")},
	"goldwind": {"name": "金 风", "symbol": "金", "color": Color("ffd166")},
}
## 每个主题允许的天灾；与主题相冲的（沙海洪水、熔火暴雪等）直接停用
const THEME_WEATHER := {
	"cozy": ["storm", "tornado", "flood", "geyser", "aurora", "starlight", "meteor", "goldwind"],
	"dusk": ["storm", "tornado", "meteor", "starlight", "aurora", "goldwind"],
	"frost": ["blizzard", "storm", "tornado", "flood", "aurora", "starlight", "meteor"],
	"ember": ["eruption", "meteor", "storm", "tornado", "sandstorm", "quicksand"],
	"jade": ["flood", "storm", "tornado", "geyser", "aurora", "starlight", "meteor"],
	"void": ["voidstorm", "meteor", "starlight", "aurora", "tornado", "storm"],
	"dune": ["sandstorm", "quicksand", "storm", "meteor", "tornado", "starlight"],
	"clock": ["clockwork", "storm", "tornado", "geyser", "meteor"],
	"suzhou": ["storm", "tornado", "flood", "geyser", "aurora", "starlight", "meteor"],
	"taihe": ["storm", "sandstorm", "meteor", "tornado", "starlight", "aurora"],
	"pingyao": ["storm", "tornado", "flood", "geyser", "aurora", "starlight"],
	# 滨江夜色：江面狂风、暴雨、流星与城市霓虹共存，不出现沙尘/熔岩
	"lujiazui": ["storm", "tornado", "flood", "meteor", "starlight", "aurora"],
	# 晨运河：水城多雾多潮，洪水/热泉/风暴都合理
	"venice": ["flood", "storm", "geyser", "aurora", "starlight", "tornado", "meteor"],
	# 黑沙滩：风暴海岸，暴风雪/狂风/极光/地热并存
	"iceland": ["blizzard", "storm", "tornado", "aurora", "starlight", "meteor", "geyser"],
	# 星辉营地：夜空下的林地，星辉/极光/流星/雷雨/热泉
	"camp": ["starlight", "aurora", "meteor", "storm", "tornado", "geyser"],
	# 雷域：雷暴高原，雷暴/龙卷/流星/虚空风暴/极光
	"leiyu": ["storm", "tornado", "meteor", "voidstorm", "aurora", "starlight"],
}

## 吃棋小游戏：数据驱动，房主唯一判定
const MINIGAMES := {
	"rps": {
		"name": "猜 拳 对 决", "prompt": "选择你的出拳",
		"kind": "pick", "options": ["石头", "剪刀", "布"],
	},
	"dice": {
		"name": "点 数 博 弈", "prompt": "选一个点数，越接近开奖点数越强",
		"kind": "pick", "options": ["1", "2", "3", "4", "5", "6"],
	},
	"timing": {
		"name": "时 机 对 决", "prompt": "指针扫过金区时按下",
		"kind": "timing", "options": [],
	},
	"tug": {
		"name": "拔 河 对 决", "prompt": "3 秒内快速点击，次数多者胜",
		"kind": "tug", "options": [],
	},
}


var base_points: Dictionary = {}
var board_cells := 40
var char_styles: Array = [0, 1, 2, 3]
var drops: Dictionary = {}
var event_cells: Dictionary = {}
var turn_count := 0
## 空投节奏：一轮 = 所有活跃队伍都轮到过一次；每 5 轮刷新一波（4 队 = 每 20 个行动回合）
const DROP_ROUNDS := 5
## 本轮已经轮到过的队伍（被冰冻跳过的也算轮到）
var _wave_seen: Array = []
## 已经走完的轮数
var _wave_round := 0
## 凑满 5轮、下一回合开始时要刷新空投
var _wave_pending := false
## 雷域天劫：每 3 轮劈落 3 道雷；雷坑持续 3 轮；麻痹禁止行动 2 个己方回合
const THUNDER_THEME := "leiyu"
const THUNDER_PERIOD := 3
const THUNDER_BOLTS := 3
const THUNDER_CRATER_ROUNDS := 3
const THUNDER_STUN_TURNS := 2
const THUNDER_ION_RANGE := 3
## ring index → 剩余雷坑轮数
var thunder_craters: Dictionary = {}
var _thunder_round := 0
var _thunder_pending := false
## 客机快照的棋盘签名：相同则不要重建空投节点，避免打断掉落动画
var _board_sig := ""
## 天灾位移期间暂停状态推送，避免客机被快照瞬移打断
var _net_hold := false
## 空投生成序号，用于淘汰最早的点
var _drop_seq := 0
var roulette_open := false
var _roulette_segments: Array = []
var six_streak := 0

var data: Dictionary = {}
var pts: Dictionary = {}
var paths: Array = []
var ring_index: Dictionary = {}
var pieces: Array = []

var arena: Arena
var hud: Hud

var current_team := 0
var busy := false
var awaiting_pick := false
var game_over := false
var winner := -1
var auto_mode := false
var shot_path := ""
var _shot_delay := 0.0
## 动作关键帧演示：--animdemo=<目录>，配合 --shot=<占位> 进入截图流程
var _anim_demo_dir := ""
## 动态动作片：--animclip=1|2|3，配合 --write-movie 录固定帧率视频
var _anim_clip := 0
## 朝向探针：--yawprobe=<目录>，24 个资产 × 4 个方向各出一张
var _yaw_probe_dir := ""
## 截图调试：--camzoom=距离:俯角 / --camlook=x:y:z 覆盖默认取景（只影响截图，不改玩法）
var _shot_cam_custom := false
var _shot_cam_dist := 0.0
var _shot_cam_pitch := 0.0
var _shot_cam_look := Vector3.ZERO
var _shot_cam_yaw := 0.0
var _shot_cam_yaw_set := false
## 截图前等待帧数：特效抓拍时调小，避免雷柱/爆炸已经淡出
var _shot_frames := 30
## 性能探针：--perf，打印启动/建场耗时与稳定后 draw call、帧时
var _perf := false
## 场景截图模式：压掉居中事件横幅，避免遮挡构图
var _shot_suppress_banner := false
## 真实拖拽验证：--drag-shot=目录，注入右键按下/移动/抬起事件，走玩家 _unhandled_input 路径
var _drag_shot_dir := ""
var _drag_yaws: Array = [0.0, 90.0, 180.0, 270.0]
var _drag_dist := 0.0
## 演出镜头：吃棋特写 / 换场景重铸时临时接管取景，结束后回到原来的取景
var _cine_active := false
var _cine_t := 0.0
var _cine_dur := 0.0
var _cam_home: Dictionary = {}
var _cine_ft := Vector3.ZERO
var _cine_tt := Vector3.ZERO
var _cine_fy := 0.0
var _cine_ty := 0.0
var _cine_fp := 0.0
var _cine_tp := 0.0
var _cine_fd := 0.0
var _cine_td := 0.0
var _theme_swapping := false
## 各场景重铸时的高光色，用于屏幕闪光与地面涟漪
const THEME_ACCENT := {
	"cozy": Color("a7d97a"), "dusk": Color("ffb26b"), "frost": Color("a8e6ff"),
	"ember": Color("ff7a3c"), "jade": Color("8ff0c0"), "void": Color("c8b8ff"),
	"dune": Color("ffd166"), "clock": Color("e8c070"),
	"suzhou": Color("9fe0b8"),
	"taihe": Color("ffd36a"),
	"pingyao": Color("e8a070"),
	"lujiazui": Color("66e0ff"),
	"venice": Color("f0d0a0"),
	"iceland": Color("b8c8d8"),
	"camp": Color("bff0a0"),
	"leiyu": Color("9b8cff"),
}
## 场景规则：每套场景一条独有、对双方一致的规则（M 批）
const THEME_RULE_TEXT := {
	"cozy": "牧野微风：掷骰点数 +1",
	"dusk": "云梯：出基地直接落在第 2 格",
	"frost": "冰面滑行：停稳后再滑 1 格",
	"ember": "灼热地面：停在 3 的倍数格会被烫退 1 格",
	"jade": "丛林捷径：点数最低按 3 算",
	"void": "虚空裂隙：20% 概率再前进 1 格",
	"dune": "流沙陷足：掷骰点数 -1",
	"clock": "齿轮咬合：停在 4 的倍数格再前进 1 格",
	"suzhou": "曲廊回环：停稳在 3 的倍数格再前进 1 格",
	"taihe": "殿前御道：停稳在 5 的倍数格再前进 1 格",
	"pingyao": "雨街湿滑：停稳在 6 的倍数格再滑 1 格",
	"lujiazui": "江潮推送：停稳在 5 的倍数格再前进 2 格",
	"venice": "运河顺流：停稳在 2 的倍数格再前进 1 格",
	"iceland": "玄武岩脊：停稳在 7 的倍数格后退 1 格",
	"camp": "篝火庇护：停稳在 6 的倍数格获得护盾",
	"leiyu": "雷域天劫：每 3 回合随机劈落 3 道天雷，雷坑持续 3 回合",
}
var showcase := false
var menu_mode := false

var match_started := false
## 空闲省电：仅在正式运行时启用（截图/自测/命令行调试保持完整渲染）
var _idle_allowed := false
## App 是否在后台（iOS/Android 切后台后停止 3D 渲染与音频硬件唤醒）
var _app_background := false
## 对局中应恢复的帧率（移动端 30 / PC 60）
var _match_fps := 60
var game_mode := 0
var ai_level := 1
var theme_id := "dusk"
var human_teams: Array = [0]
## 参与轮转的队伍：单机 4 队，局域网对局只用红/蓝两队
var active_teams: Array = [0, 1, 2, 3]
var cards: Array = [[], [], [], []]
var captures: Array = [0, 0, 0, 0]
var rolls: Array = [0, 0, 0, 0]
var frozen: Array = [0, 0, 0, 0]
var boost_pending := -1
var double_team := -1
var last_dice := 0
var pending_total := 0
# ---------------------------------------------------------------- 职业技能状态
# 只新增「每队整数」字段，全部进存档与局域网快照：
#   skill_used   每队主动技能已用次数（每局 1 次）
#   skill_boost  每队下一次掷骰的额外步数（青锋 +2 / 红缨 +3 / 龙吟 +3）
#   skill_flag   每队位标记：1=跳过落点（龙吟） 4=额外掷骰（天子诏令）
#   skill_locked 每队本回合禁止移动的棋子下标（九转还魂）
#   passive_state 每队位标记：1=本轮一次被动已用 2=每局一次被动已用
var skill_used := [0, 0, 0, 0]
var skill_boost := [0, 0, 0, 0]
var skill_flag := [0, 0, 0, 0]
var skill_locked := [-1, -1, -1, -1]
var passive_state := [0, 0, 0, 0]
## 0=掷骰前 1=掷骰后移动前 2=移动后技能窗口
var turn_stage := 0
var _skill_window := false
var _skill_casting := false
var _selftest_skills := false
var _skill_shot_dir := ""
var _mugshot_dir := ""
var _orient_shot_dir := ""
var _piece24_dir := ""
var _audit_dir := ""
var _calib_dir := ""
var _calib_theme := ""
var _cli_glb_swordsman := ""
const PB_TURN := 1
const PB_GAME := 2
var card_mode := ""
var card_slot := -1
var card_stage := 0
var card_self := -1
var _pick_pool: Array = []
var _pick_options: Array = []
## 客机行动标记的绘制签名：同一轮选择不重复重建箭头，避免 120ms 快照把动画打断
var _pick_fx_sig := ""
## 走棋世界拾取：按住 450ms 只预览该棋子的落点，短按松开才确认移动
const PIECE_LONG_PRESS_MS := 450
const PIECE_PRESS_CANCEL_PX := 24.0
var _piece_press: Dictionary = {}
var _piece_preview_idx := -1

# 相机
var cam_yaw := deg_to_rad(34.0)
var cam_pitch := deg_to_rad(52.0)
var cam_dist := 2780.0
var cam_target := Vector3(0, -60, 0)
## 玩家可操作的距离范围：下限避免镜头钻进棋盘/场景模型，上限保证棋盘始终留在画面里
const CAM_DIST_MIN := 900.0
const CAM_DIST_MAX := 4600.0
## 平移锚点范围，与双指拖动共用，防止把棋盘拖出视野
const CAM_PAN_LIMIT := 1600.0
## 方向键 / 手柄平移速度（像素/秒，按双指拖动的同一换算系数作用到世界坐标）
const CAM_KEY_PAN_SPEED := 620.0
var camera: Camera3D
var dragging := false
var _touches: Dictionary = {}
## 触摸与鼠标模拟事件会对同一次点击各派发一次，骰子点击做短节流去重
var _last_roll_tap_ms := 0
var _pinch_dist := 0.0
var _pinch_mid := Vector2.ZERO
var _using_touch := false

var dice_player: AudioStreamPlayer
var click_player: AudioStreamPlayer
var nope_player: AudioStreamPlayer
var theme_amb: AudioStreamPlayer
var sfx_event: AudioStreamPlayer
var sfx_boom: AudioStreamPlayer
var sfx_tick: AudioStreamPlayer
var sfx_win: AudioStreamPlayer
var sfx_drop: AudioStreamPlayer
var _amb_streams: Dictionary = {}
## 程序化合成音效：吃棋 / 道具 / 事件全部自带独立音色
const SfxScript := preload("res://src/Sfx.gd")
const SaveStoreScript := preload("res://src/SaveStore.gd")
const LanScript := preload("res://src/Lan.gd")
const UpdateFeedScript := preload("res://src/Update.gd")
const SkillKitScript := preload("res://src/SkillKit.gd")
var sfx: Node = null
var _sfx_on := true
var _music_on := true
## 战斗语音语言：zh 普通话 / yue 粤语（随设置持久化）
var voice_lang := "zh"
## 棋子外观系列：guofeng 国风 / clay 黏土 Q 版
var piece_series := "guofeng"
## 画质档位：auto 自动 / hd 高清 2048 / std 标准 1024（随设置持久化）
var piece_quality := "auto"
## 场景规则（M 批）总开关：关闭后所有场景回到纯掷骰走格
var rules_enabled := true
## 玩家名：局域网大厅与房主房间名共用，随设置一起持久化
var player_name := "骑士"
var _cli_theme := false
var _cli_cells := false
var _cli_series := false
var _cli_quality := false
## 截图调试：把所有队伍强制成同一职业样式（-1 表示不覆盖）
var _cli_style := -1
## 截图调试：优先从 _staging/pieces 加载督办线候选资产
var _cli_staging := false
var _saved_prefs: Dictionary = {}
var saves: RefCounted = SaveStoreScript.new()
var net_role := ""          # "" 单机 / "host" 房主 / "guest" 客机
var net_guest_team := 1     # 局域网客机使用的队伍
var _restoring := false
var _debug_page := ""       # 截图调试：--page=start|load|settings|lan
var _debug_settings_tab := -1
var _debug_start_tab := -1
var _debug_char_tab := ""    # 截图调试：--char-tab=guofeng|clay
var _debug_char_style := -1  # 截图调试：--char-style=0..23
## 发布体检：统计事件 / 天灾 / 场景规则的触发次数，用于自动对局摘要
var _qa_events := 0
var _qa_weather := 0
var _qa_rules := 0
var _auto_quit := false
var _qa_fast := false
var _selftest_save := false
var _selftest_swap := false
var _selftest_items := false
var _selftest_save_slots := false
var _selftest_duel := false
var _selftest_input := false
var _selftest_cam := false
var _selftest_rules := false
## 自测专用：0 正常随机，1 强制胜，2 强制负
var _duel_force := 0
var _debug_load := -1
var _cli_lan_host := false
var _cli_lan_join := ""
var _cli_lan_ip := ""
var _cli_lan_autoquit := false
var _cli_lan_nostart := false
var _cli_lan_start_delay := 0.0
var lan: Node = null
var update_feed: Node = null
## 更新检查：开关持久化；进入设置时若开启则检查一次（60 秒内不重复）
var update_enabled := true
var _update_busy := false
var _manual_check := false
var _update_last_ms := 0
var _update_latest := ""
var _update_file: Dictionary = {}
var _update_demo := ""
var _selftest_update := false
var _selftest_download := false
var _selftest_pounce := false
var _selftest_stack := false
var _selftest_lanfix := false
var _selftest_events := false
var _selftest_thunder := false
var _selftest_lan_duel := false
var _dump_sfx := false
var _selftest_audio := false
var _test_divine := ""
var _lan_duel_prompts: Array = []
var _lan_duel_done := false
var _plugin_wired := false
var _net_dirty := false
var _net_push_ms := 0
var _net_pick_hint := ""
## LAN 音频镜像：房主端发送序号/会话纪元；客机按 (epoch, seq) 去重，重连或中途加入都不会重播旧声
var _lan_sfx_seq := 0
var _lan_in_sfx_seq := -1
var _lan_in_sfx_epoch := ""
## 客机回放 @file 音频时用的独立播放器（按文件名缓存）
var _lan_file_players: Dictionary = {}
const LAN_AUDIO_FILES := {
	"dice_move": "res://assets/sounds/dice_move.wav",
	"cant_move": "res://assets/sounds/cant_move.wav",
	"sfx_drop": "res://assets/sounds/sfx_drop.wav",
	"roulette_tick": "res://assets/sounds/sfx_roulette.wav",
}
var _lan_testplay := -1
var _lan_last_sig := ""
## 当前回合玩家是否已发出“转轮盘”指令（本地点击或客机 intent）
var _roulette_spin_pending := false
## 吃棋对决：开启后先玩一局石头剪刀布，输/平则攻击方退回吃棋前的格子
var duel_enabled := false
var _duel_active := false
var _duel_pick := -1
var _duel_defender_pick := -1
var _duel_until := 0
var _duel_team := 0
var _duel_target_team := 0
var _duel_target_idx := 0
var _duel_local_team := -1
var _duel_shown := false
## 本轮小游戏：id / 双方提交值 / 开奖点数；_duel_force_game 供自测强制玩法
var _duel_game := "rps"
var _duel_values: Dictionary = {}
var _duel_roll := 0
var _duel_force_game := ""
## 胜负演出只播一次
var _victory_shown := false


func _ready() -> void:
	var perf_t0 := Time.get_ticks_msec()
	Engine.time_scale = BASE_TIME_SCALE
	var mobile := OS.has_feature("mobile")
	# 移动端省电：锁 30 帧，配合关闭实时阴影与减半粒子，长时间对局也不烫手
	_match_fps = 30 if mobile else 60
	Engine.max_fps = _match_fps
	# PC 端直接跑满画质：渲染比例 1.0 + 2x MSAA。移动端用 FXAA 抗锯齿，边缘更干净
	if not mobile:
		var vp := get_viewport()
		vp.scaling_3d_scale = 1.0
		vp.msaa_3d = Viewport.MSAA_2X
	else:
		get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
	var all_args: Array = []
	all_args.append_array(OS.get_cmdline_args())
	all_args.append_array(OS.get_cmdline_user_args())
	print("args: ", all_args)
	for a in all_args:
		if a.begins_with("--shot="):
			shot_path = a.substr(7)
		elif a.begins_with("--animdemo="):
			_anim_demo_dir = a.substr(11)
			if shot_path == "":
				shot_path = _anim_demo_dir + "/_anim_demo.png"
		elif a.begins_with("--animclip="):
			_anim_clip = int(a.substr(11))
			if shot_path == "":
				shot_path = "screenshots/clips/_anim_clip.png"
		elif a.begins_with("--yawprobe="):
			_yaw_probe_dir = a.substr(11)
			if shot_path == "":
				shot_path = _yaw_probe_dir + "/_probe.png"
		elif a.begins_with("--shot-delay="):
			_shot_delay = float(a.substr(13))
		elif a.begins_with("--shot-frames="):
			_shot_frames = clampi(int(a.substr(14)), 1, 120)
		elif a.begins_with("--drag-shot="):
			_drag_shot_dir = a.substr(12)
		elif a.begins_with("--drag-yaws="):
			_drag_yaws.clear()
			for s in a.substr(12).split(","):
				_drag_yaws.append(float(s))
		elif a.begins_with("--drag-dist="):
			_drag_dist = float(a.substr(12))
		elif a.begins_with("--theme="):
			theme_id = a.substr(8)
			_cli_theme = true
		elif a.begins_with("--cells="):
			board_cells = clampi(int(a.substr(8)), 20, 64)
			_cli_cells = true
		elif a.begins_with("--series="):
			piece_series = "clay" if String(a).substr(9) == "clay" else "guofeng"
			_cli_series = true
		elif a.begins_with("--quality="):
			var q := String(a).substr(10).strip_edges()
			if q in ["2048", "hd", "high"]:
				piece_quality = "hd"
			elif q in ["1024", "std", "low"]:
				piece_quality = "std"
			else:
				piece_quality = "auto"
			_cli_quality = true
		elif a.begins_with("--style="):
			_cli_style = clampi(int(a.substr(8)), 0, Arena.PIECE_STYLE_COUNT - 1)
		elif a == "--staging":
			_cli_staging = true
		elif a.begins_with("--camzoom="):
			var zs: PackedStringArray = String(a).substr(10).split(":")
			_shot_cam_dist = float(zs[0])
			_shot_cam_pitch = deg_to_rad(float(zs[1]))
			_shot_cam_custom = true
		elif a.begins_with("--camlook="):
			var ls: PackedStringArray = String(a).substr(10).split(":")
			_shot_cam_look = Vector3(float(ls[0]), float(ls[1]), float(ls[2]))
		elif a.begins_with("--yaw="):
			_shot_cam_yaw = deg_to_rad(float(a.substr(6)))
			_shot_cam_yaw_set = true
		elif a == "--auto":
			auto_mode = true
		elif a == "--perf":
			_perf = true
			auto_mode = true
		elif a == "--auto-quit":
			_auto_quit = true
		elif a == "--fast":
			_qa_fast = true
		elif a == "--showcase":
			showcase = true
		elif a == "--menu":
			menu_mode = true
		elif a.begins_with("--page="):
			_debug_page = a.substr(7)
		elif a == "--selftest-save":
			_selftest_save = true
		elif a == "--selftest-swap":
			_selftest_swap = true
		elif a == "--selftest-items":
			_selftest_items = true
		elif a == "--selftest-save-slots":
			_selftest_save_slots = true
		elif a == "--selftest-duel":
			_selftest_duel = true
		elif a == "--selftest-input":
			_selftest_input = true
		elif a == "--selftest-camera":
			_selftest_cam = true
		elif a == "--selftest-rules":
			_selftest_rules = true
		elif a == "--selftest-update":
			_selftest_update = true
		elif a == "--selftest-download":
			_selftest_download = true
		elif a == "--selftest-pounce":
			_selftest_pounce = true
		elif a == "--selftest-stack":
			_selftest_stack = true
		elif a == "--selftest-lanfix":
			_selftest_lanfix = true
		elif a == "--selftest-events":
			_selftest_events = true
		elif a == "--selftest-thunder":
			_selftest_thunder = true
		elif a == "--selftest-skills":
			_selftest_skills = true
		elif a.begins_with("--skillshot="):
			_skill_shot_dir = a.substr(12)
		elif a.begins_with("--mugshot="):
			_mugshot_dir = a.substr(10)
		elif a.begins_with("--orientshot="):
			_orient_shot_dir = a.substr(13)
			if shot_path == "":
				shot_path = _orient_shot_dir + "/_orient.png"
		elif a.begins_with("--pieceshot="):
			_piece24_dir = a.substr(12)
			if shot_path == "":
				shot_path = _piece24_dir + "/_pieces.png"
		elif a.begins_with("--orientaudit="):
			_audit_dir = a.substr(14)
			if shot_path == "":
				shot_path = _audit_dir + "/_audit.png"
		elif a.begins_with("--calib="):
			_calib_dir = a.substr(8)
		elif a.begins_with("--calib-theme="):
			_calib_theme = a.substr(14)
		elif a.begins_with("--gain="):
			# 调色试验：--gain=swordsman:0.9,clay_king:1.0（不写 settings.cfg）
			for pair in a.substr(7).split(","):
				var kv := String(pair).split(":")
				if kv.size() == 2:
					Arena.debug_gain[String(kv[0]).strip_edges()] = float(kv[1])
		elif a.begins_with("--glb-swordsman="):
			_cli_glb_swordsman = a.substr(16)
		elif a == "--dump-sfx":
			_dump_sfx = true
		elif a == "--selftest-audio":
			_selftest_audio = true
		elif a.begins_with("--test-divine="):
			_test_divine = a.substr(14)
		elif a == "--selftest-lan-duel":
			_selftest_lan_duel = true
		elif a.begins_with("--update-demo="):
			_update_demo = a.substr(14)
		elif a.begins_with("--settings-tab="):
			_debug_settings_tab = int(a.substr(15))
		elif a.begins_with("--start-tab="):
			_debug_start_tab = int(a.substr(12))
		elif a.begins_with("--char-tab="):
			_debug_char_tab = a.substr(11).strip_edges()
		elif a.begins_with("--char-style="):
			_debug_char_style = int(a.substr(13))
		elif a.begins_with("--load="):
			_debug_load = int(a.substr(7))
		elif a == "--lan-host":
			_cli_lan_host = true
		elif a.begins_with("--lan-join="):
			_cli_lan_join = a.substr(11)
		elif a.begins_with("--lan-ip="):
			_cli_lan_ip = a.substr(9)
		elif a == "--lan-autoquit":
			_cli_lan_autoquit = true
		elif a == "--lan-nostart":
			_cli_lan_nostart = true
		elif a.begins_with("--lan-start-delay="):
			_cli_lan_start_delay = float(a.substr(18))
		elif a.begins_with("--lan-testplay="):
			_lan_testplay = int(a.substr(14))

	# 正式启动（无截图/自测参数）才启用空闲省电，避免影响验收截图与 CLI 检查
	_idle_allowed = all_args.is_empty()
	# 先读本地设定，主题/棋盘/角色要在建场之前生效
	_saved_prefs = _load_prefs()
	if _cli_style >= 0:
		char_styles = [_cli_style, _cli_style, _cli_style, _cli_style]
	_load_data()
	_apply_board_size(FIELDS)
	_setup_world()
	if _perf:
		print("PERF main.world_ms=", Time.get_ticks_msec() - perf_t0)
	if all_args.has("--matdump"):
		_dump_big_meshes(arena)
		get_tree().quit()
		return
	_setup_camera()
	_setup_audio()
	lan = LanScript.new()
	lan.name = "Lan"
	add_child(lan)
	update_feed = UpdateFeedScript.new()
	update_feed.name = "UpdateFeed"
	add_child(update_feed)
	update_feed.check_finished.connect(_on_update_checked)
	var hud_t0 := Time.get_ticks_msec()
	_setup_hud()
	if _perf:
		print("PERF main.hud_ms=", Time.get_ticks_msec() - hud_t0)
	_lan_wire()
	if _perf:
		print("PERF build_ms=", Time.get_ticks_msec() - perf_t0)

	if _debug_load >= 0:
		_load_slot(_debug_load)
	elif (auto_mode or shot_path != "" or _drag_shot_dir != "" or _skill_shot_dir != "" or _selftest_cam) and not menu_mode and _debug_page == "" \
			and not _cli_lan_host and _cli_lan_join == "":
		_start_match(0, 1, theme_id, board_cells, char_styles)
		# 验收截图默认不抓自动远景闪电（只有 --fxdemo-storm 手动触发），
		# 否则慢启动时残留的雷柱会横穿画面，看起来像一条离面白条
		if shot_path != "" and not all_args.has("--fxdemo-storm") and is_instance_valid(arena):
			arena._storm_flash_t = 99999.0
		hud.hide_start()
		if showcase:
			_setup_showcase()
	else:
		hud.show_home()
		match _debug_page:
			"start":
				hud.show_start()
				if _debug_start_tab >= 0:
					hud.select_start_tab(_debug_start_tab)
				if _debug_char_tab != "":
					hud.select_char_series(_debug_char_tab)
				if _debug_char_style >= 0:
					hud.select_char_style(_debug_char_style)
			"load":
				hud.show_load(_save_records())
			"settings":
				hud.show_settings()
				if _debug_settings_tab >= 0:
					hud.select_settings_tab(_debug_settings_tab)
				if _update_demo != "":
					hud.show_update_found(_update_demo)
				elif _debug_settings_tab < 0:
					_maybe_check_update()
			"help":
				hud.show_help()
			"lan":
				hud.show_lan()
	# 菜单/标题页不跑 3D：等玩家真正开局时再恢复完整渲染
	_apply_power_state()

	if _perf:
		print("PERF ready_ms=", Time.get_ticks_msec() - perf_t0)
		await _run_perf_probe()
		return

	if _drag_shot_dir != "":
		_run_drag_test()
		return

	if _dump_sfx:
		sfx.dump_all()
		get_tree().quit()
		return

	if _selftest_audio:
		_run_audio_selftest()
		return

	if _test_divine != "":
		_run_divine_test()
		return

	if _selftest_save:
		_run_save_selftest()
		return

	if _selftest_swap:
		_run_swap_selftest()
		return

	if _selftest_items:
		_run_items_selftest()
		return

	if _selftest_save_slots:
		_run_save_slots_selftest()
		return

	if _selftest_duel:
		_run_duel_selftest()
		return

	if _selftest_input:
		_run_input_selftest()
		return

	if _selftest_cam:
		_run_camera_selftest()
		return

	if _selftest_rules:
		_run_rules_selftest()
		return

	if _selftest_update:
		_run_update_selftest()
		return

	if _selftest_pounce:
		_run_pounce_selftest()
		return

	if _selftest_stack:
		_run_stack_selftest()
		return
	if _selftest_lanfix:
		_run_lanfix_selftest()
		return
	if _selftest_events:
		_run_events_selftest()
		return
	if _selftest_thunder:
		_run_thunder_selftest()
		return
	if _selftest_skills:
		_run_skills_selftest()
		return
	if _mugshot_dir != "":
		_run_mugshots()
		return
	if _orient_shot_dir != "":
		_run_orient_shots()
		return
	if _piece24_dir != "":
		_run_piece24_shot()
		return
	if _calib_dir != "":
		_run_calibration()
		return
	if _audit_dir != "":
		_run_orient_audit()
		return
	if _skill_shot_dir != "":
		_run_skill_shots()
		return

	if _cli_lan_host:
		hud.show_lan()
		_lan_host_clicked()
		if _cli_lan_start_delay > 0.0:
			await get_tree().create_timer(_cli_lan_start_delay).timeout
			if not match_started:
				_lan_start_clicked()
	elif _cli_lan_join != "":
		hud.show_lan()
		_lan_join_clicked(_cli_lan_ip, _cli_lan_join)

	if auto_mode:
		_auto_play()
	if shot_path != "":
		# 截图调试：--menuopen 展开左上角控制台
		if all_args.has("--printpieces"):
			for p in pieces:
				print("PIECE_POS ", p["node"].name, " ", p["node"].position,
					" yaw=", rad_to_deg(p["node"].rotation.y))
		if all_args.has("--menuopen"):
			hud._toggle_menu()
		if all_args.has("--logopen"):
			hud._toggle_log()
		if all_args.has("--wheel"):
			roulette_open = true
			_roulette_segments = _build_roulette_segments("item")
			hud.show_roulette(_roulette_segments, "item")
			await get_tree().create_timer(0.9).timeout
		if all_args.has("--blast"):
			var bc: Color = arena.theme_accent()
			arena.roulette_blast(Vector3(0, BOARD_Y, 0), bc)
			hud.screen_flash(bc, 0.5)
			await get_tree().create_timer(0.4).timeout
		if all_args.has("--reforge"):
			# 截图调试：触发一次场景切换重铸演出，拍中段
			_theme_swap(theme_id)
			await get_tree().create_timer(0.30).timeout
		if all_args.has("--fxdemo-pounce"):
			# 截图调试：把攻守摆成「隔 4 格」并走一步，连拍跳杀全过程
			var ba: Dictionary = pieces[0]
			var bd: Dictionary = pieces[4]
			for i in range(2, FIELDS - 4):
				if _is_safe_cell(i) or _is_safe_cell(i + 4):
					continue
				var pt: Vector3 = _pt_pos(_path_point(0, i + 4))
				var found := -1
				for j in range(4, FIELDS):
					if not _is_safe_cell(j) and _pt_pos(_path_point(1, j)) == pt:
						found = j
						break
				if found >= 0:
					ba["cell"] = i
					bd["cell"] = found
					break
			ba["node"].position = _piece_cell_pos(ba)
			bd["node"].position = _piece_cell_pos(bd)
			ba["node"].rotation.y = arena.piece_face_yaw(bd["node"].position - ba["node"].position)
			_advance(ba, 4)
			await _fx_frame_burst(shot_path, 10, 0.20)
			return
		if all_args.has("--fxdemo-capture"):
			# 截图调试：把两枚棋子摆到一起，连拍吃棋动画
			var na: Node3D = pieces[0]["node"]
			var nb: Node3D = pieces[4]["node"]
			var base: Vector3 = _pt_pos(paths[0][clampi(10, 0, FIELDS - 1)])
			na.position = base
			nb.position = base + Vector3(26, 0, 8)
			_cine_aim(na.position, nb.position)
			var kst := 0
			var kvr := 0
			for ka in all_args:
				if String(ka).begins_with("--kill-style="):
					kst = int(String(ka).substr(13))
				elif String(ka).begins_with("--kill-variant="):
					kvr = int(String(ka).substr(15))
			arena.capture_stomp(na, nb, TEAM_COLORS[0], Callable(), kst, kvr)
			await _fx_frame_burst(shot_path, 8, 0.22)
			return
		var fxid := ""
		for a in all_args:
			if String(a).begins_with("--fxdemo-item="):
				fxid = String(a).substr(14)
		if fxid != "":
			# 截图调试：播放指定道具的 3D 演出
			var p0: Dictionary = pieces[0]
			var p1: Dictionary = pieces[4]
			p0["cell"] = 10
			p1["cell"] = 22
			p0["node"].position = _piece_cell_pos(p0)
			p1["node"].position = _piece_cell_pos(p1)
			_play_item_fx(p0, fxid, p1, {})
			await _fx_frame_burst(shot_path, 8, 0.22)
			return
		if all_args.has("--fxdemo-terrain"):
			# 截图调试：把镜头贴近某个固定地形，核验实体模型
			_setup_showcase()
			var tkind := ""
			for ak in all_args:
				if String(ak).begins_with("--terrain-kind="):
					tkind = String(ak).substr(15)
			var fixed2 := _fixed_terrain()
			var target_ri := -1
			for fri in fixed2.keys():
				if tkind == "" or String(fixed2[fri]) == tkind:
					target_ri = int(fri)
					break
			if target_ri >= 0:
				var tpos := _pt_pos(paths[0][target_ri])
				_shot_cam_custom = true
				_shot_cam_look = tpos + Vector3(0, 18, 0)
				_shot_cam_dist = 560.0
				_shot_cam_pitch = deg_to_rad(40.0)
				cam_target = _shot_cam_look
				cam_dist = _shot_cam_dist
				cam_pitch = _shot_cam_pitch
				_update_camera()
			await get_tree().create_timer(0.35).timeout
			await _take_screenshot()
			return
		if all_args.has("--fxdemo-thunder"):
			# 截图调试：摆好「直接击杀 + 电离传导 + 空地震出雷坑」的既定落雷
			_setup_showcase()
			var strike_ri := -1
			var fixed3 := _fixed_terrain()
			for ri4 in range(4, FIELDS - 4):
				if not _is_safe_cell(ri4) and not fixed3.has(ri4):
					strike_ri = ri4
					break
			if strike_ri < 0:
				strike_ri = 6
			var crater_ri := (strike_ri + 7) % FIELDS
			while (crater_ri == strike_ri or _is_safe_cell(crater_ri) or fixed3.has(crater_ri)) \
					and crater_ri != strike_ri:
				crater_ri = (crater_ri + 1) % FIELDS
			var c0 := _cell_for_ring(0, strike_ri)
			var c1 := _cell_for_ring(1, (strike_ri + 2) % FIELDS)
			if c0 >= 0:
				pieces[0]["cell"] = c0
				pieces[0]["node"].position = _piece_cell_pos(pieces[0])
			if c1 >= 0:
				pieces[4]["cell"] = c1
				pieces[4]["node"].position = _piece_cell_pos(pieces[4])
			# 另外两枚棋子分开站，避免干扰镜头
			for kk in [1, 5]:
				pieces[kk]["cell"] = 15 + kk
				pieces[kk]["node"].position = _piece_cell_pos(pieces[kk])
			_shot_cam_custom = true
			_shot_cam_look = _pt_pos(paths[0][strike_ri]) + Vector3(0, 50, 0)
			_shot_cam_dist = 1450.0
			_shot_cam_pitch = deg_to_rad(32.0)
			cam_target = _shot_cam_look
			cam_dist = _shot_cam_dist
			cam_pitch = _shot_cam_pitch
			_update_camera()
			arena.stun_piece(pieces[4]["node"], THUNDER_STUN_TURNS)
			arena.show_crater(crater_ri, THUNDER_CRATER_ROUNDS)
			var demo_strikes := [
				{"r": strike_ri, "kill": [0], "stun": [4], "crater": false},
				{"r": crater_ri, "kill": [], "stun": [], "crater": true},
			]
			_thunder_play(demo_strikes)
			if all_args.has("--thunder-after"):
				# 抓拍落雷结束后的雷坑与麻痹残留
				_shot_frames = 8
				await get_tree().create_timer(2.4).timeout
				_shot_cam_look = _pt_pos(paths[0][crater_ri]) + Vector3(0, 24, 0)
				cam_target = _shot_cam_look
				cam_dist = 820.0
				cam_pitch = deg_to_rad(38.0)
				_update_camera()
				await get_tree().create_timer(0.15).timeout
			else:
				Engine.time_scale = 0.3
				_shot_frames = 3
				await get_tree().create_timer(1.75, true, false, true).timeout
			await _take_screenshot()
			return
		if all_args.has("--close-column") or all_args.has("--close-deck") or all_args.has("--close-wide") \
				or all_args.has("--close-far") or all_args.has("--close-rim") or all_args.has("--close-plinth") \
				or all_args.has("--close-water") or all_args.has("--close-inner"):
			# 验收特写：柱顶断口 / 台面符文与湿石 / 全局俯视核对
			_shot_suppress_banner = true
			_setup_showcase()
			_shot_cam_custom = true
			_shot_frames = 20
			if all_args.has("--close-column"):
				_shot_cam_look = Vector3(-1594.0, 560.0, 1540.0)
				_shot_cam_dist = 660.0
				_shot_cam_pitch = deg_to_rad(4.0)
			elif all_args.has("--close-rim"):
				# 平台斜俯视：镜头压到近侧台沿外，三级退台、倒角与铺装同框
				var rim_a := deg_to_rad(34.0)
				if hud != null:
					hud.visible = false
				_shot_cam_look = Vector3(cos(rim_a) * 2120.0, -20.0, sin(rim_a) * 2120.0)
				_shot_cam_dist = 820.0
				_shot_cam_pitch = deg_to_rad(12.0)
			elif all_args.has("--close-far"):
				# 远景特写：几乎平视，台沿压在画面下缘，四层山脊与雾带占满画面
				_shot_cam_look = Vector3(0.0, 620.0, 0.0)
				_shot_cam_dist = 2100.0
				_shot_cam_pitch = deg_to_rad(1.0)
			elif all_args.has("--close-plinth"):
				# 柱础特写：最近那座矮断柱的两级方形础石嵌进铺装、柱脚压础顶
				var pl: Vector3 = arena.leiyu_plinth_pos
				if pl == Vector3.ZERO:
					pl = Vector3(cos(deg_to_rad(45.0)) * (1982.0 + 300.0), -10.0,
						sin(deg_to_rad(45.0)) * (1982.0 + 300.0))
				_shot_cam_look = pl + Vector3(0.0, 6.0, 0.0)
				_shot_cam_dist = 470.0
				_shot_cam_pitch = deg_to_rad(34.0)
			elif all_args.has("--close-water"):
				# 水面特写：俯视湿润台面，看水洼轮廓、浸润带与波纹
				if hud != null:
					hud.visible = false
				_shot_cam_look = Vector3(2040.0, -33.0, 824.0)
				_shot_cam_dist = 520.0
				_shot_cam_pitch = deg_to_rad(70.0)
			elif all_args.has("--close-wide"):
				_shot_cam_look = Vector3(0.0, 0.0, 0.0)
				_shot_cam_dist = 2600.0
				_shot_cam_pitch = deg_to_rad(68.0)
			elif all_args.has("--close-inner"):
				# 圆盘内部地面特写：低角度俯视，看砖缝宽度、受光边与石块厚度
				if hud != null:
					hud.visible = false
				_shot_cam_look = Vector3(420.0, 3.0, 140.0)
				_shot_cam_dist = 760.0
				_shot_cam_pitch = deg_to_rad(31.0)
			else:
				_shot_cam_look = Vector3(1540.5, 16.0, 306.4)
				_shot_cam_dist = 430.0
				_shot_cam_pitch = deg_to_rad(38.0)
			cam_target = _shot_cam_look
			cam_dist = _shot_cam_dist
			cam_pitch = _shot_cam_pitch
			arena._storm_flash_t = 99999.0
			_update_camera()
			await get_tree().create_timer(0.9).timeout
			await _take_screenshot()
			return
		if all_args.has("--close-bolt"):
			# 落雷特写：只留天空与雷柱，专看光带中心到边缘的连续衰减有没有接缝
			_shot_suppress_banner = true
			_setup_showcase()
			if hud != null:
				hud.visible = false
			_shot_cam_custom = true
			_shot_cam_look = Vector3(0.0, 1500.0, 0.0)
			_shot_cam_dist = 3200.0
			_shot_cam_pitch = deg_to_rad(1.0)
			cam_target = _shot_cam_look
			cam_dist = _shot_cam_dist
			cam_pitch = _shot_cam_pitch
			arena._storm_flash_t = 99999.0
			_update_camera()
			await get_tree().create_timer(0.12).timeout
			arena._storm_remote_bolt(true, 1250.0, 0.80)
			_shot_frames = 6
			await get_tree().create_timer(0.16).timeout
			await _take_screenshot()
			return
		if all_args.has("--close-bolt-ground"):
			# 雷击瞬间俯瞰：看落雷照亮整片铺装时，地面是否还会成片反光
			_shot_suppress_banner = true
			_setup_showcase()
			if hud != null:
				hud.visible = false
			_shot_cam_custom = true
			_shot_cam_look = Vector3(0.0, -20.0, 0.0)
			_shot_cam_dist = 3200.0
			_shot_cam_pitch = deg_to_rad(30.0)
			cam_target = _shot_cam_look
			cam_dist = _shot_cam_dist
			cam_pitch = _shot_cam_pitch
			arena._storm_flash_t = 99999.0
			_update_camera()
			await get_tree().create_timer(0.5).timeout
			arena._storm_remote_bolt(true, 2400.0, 0.90)
			_shot_frames = 4
			await get_tree().create_timer(0.12).timeout
			await _take_screenshot()
			return
		if all_args.has("--fxdemo-storm"):
			# 截图调试：不上台面，只强制触发几道远景闪电，抓拍雷域风暴氛围
			_shot_suppress_banner = true
			_setup_showcase()
			_shot_cam_custom = true
			_shot_cam_look = Vector3(0, 200, 0)
			_shot_cam_dist = 3550.0
			_shot_cam_pitch = deg_to_rad(11.5)
			cam_target = _shot_cam_look
			cam_dist = _shot_cam_dist
			cam_pitch = _shot_cam_pitch
			_update_camera()
			await get_tree().create_timer(0.15).timeout
			if not all_args.has("--storm-calm"):
				for k in 3:
					arena._storm_remote_bolt(true)
					await get_tree().create_timer(0.13).timeout
				_shot_frames = 5
				# 等闪光衰减、雷线仍在的半衰时刻抓拍，避免整屏被闪白
				await get_tree().create_timer(0.36).timeout
			else:
				# 无闪电瞬间：拍常态雨幕/云层，方便对比画风底色
				_shot_frames = 20
				# 关掉自动环境落雷，避免抓拍时被一根雷柱挡住平台
				arena._storm_flash_t = 99999.0
				await get_tree().create_timer(0.9).timeout
				# 抓拍常态时藏掉自动演示弹出的居中事件横幅，避免挡住平台
				if hud != null and hud._event_overlay != null:
					hud._event_overlay.visible = false
			await _take_screenshot()
			return
		if all_args.has("--fxdemo-drop"):
			_setup_showcase()
			arena.clear_random_marks()
			drops.clear()
			event_cells.clear()
			_spawn_drop_batch(true)
			await get_tree().create_timer(0.62).timeout
			await _take_screenshot()
			return
		if all_args.has("--fxdemo-spring"):
			_setup_showcase()
			arena.clear_random_marks()
			drops.clear()
			event_cells.clear()
			var ri := int(_cell_step() * 0.4)
			var sp: Dictionary = pieces[1]
			sp["cell"] = ri
			sp["node"].position = _piece_cell_pos(sp)
			await get_tree().create_timer(0.25).timeout
			_spring_launch(sp, ri)
			await _fx_frame_burst(shot_path, 8, 0.14)
			return
		if all_args.has("--fxdemo-trap"):
			_setup_showcase()
			var tri := int(_cell_step() * 0.9)
			var tp: Dictionary = pieces[0]
			tp["cell"] = tri
			tp["node"].position = _piece_cell_pos(tp)
			# 截图特写：镜头对准捕兽夹，便于核验夹板造型
			_shot_cam_custom = true
			_shot_cam_look = _piece_cell_pos(tp)
			_shot_cam_dist = 620.0
			_shot_cam_pitch = deg_to_rad(46.0)
			await get_tree().create_timer(0.25).timeout
			_trap_snap(tp, tri)
			await get_tree().create_timer(0.32).timeout
			await _take_screenshot()
			return
		if all_args.has("--fxdemo-smite"):
			_setup_showcase()
			var skind2 := "buddha_palm"
			for a3 in all_args:
				if a3.begins_with("--smite-kind="):
					skind2 = a3.substr(13)
			for k2 in 4:
				pieces[k2]["cell"] = 5 + k2 * 3
				_snap_piece(pieces[k2])
			_trigger_event(pieces[0], skind2, true)
			await get_tree().create_timer(0.52).timeout
			await _snap_now()
			return
		if all_args.has("--fxdemo-weather"):
			_setup_showcase()
			var wid := "storm"
			for a2 in all_args:
				if a2.begins_with("--weather-id="):
					wid = a2.substr(13)
			await _weather_present(wid)
			_weather_apply_moves(_weather_moves_for(wid))
			await get_tree().create_timer(0.1).timeout
			await _snap_now()
			return
		if all_args.has("--fxdemo-minigame"):
			_setup_showcase()
			var gid := "dice"
			for a2 in all_args:
				if a2.begins_with("--mg="):
					gid = a2.substr(5)
			hud.show_minigame(gid, 0, 1, 2, 6.0, 0)
			await get_tree().create_timer(0.45).timeout
			await _take_screenshot()
			return
		if all_args.has("--fxdemo-victory") or all_args.has("--fxdemo-defeat"):
			_setup_showcase()
			await get_tree().create_timer(0.2).timeout
			await _show_victory_local(1 if all_args.has("--fxdemo-defeat") else 0, true)
			await get_tree().create_timer(0.45).timeout
			await _take_screenshot()
			return
		if _anim_clip > 0:
			await _run_anim_clip(_anim_clip)
			return
		if _yaw_probe_dir != "":
			await _run_yaw_probe(_yaw_probe_dir)
			return
		if _anim_demo_dir != "":
			await _run_anim_demo(_anim_demo_dir)
			return
		if _shot_delay > 0.0:
			await get_tree().create_timer(_shot_delay).timeout
		# 常规验收图不抢拍自动远景闪电：雷暴氛围只在 --fxdemo-storm 里抓
		if is_instance_valid(arena):
			arena._storm_flash_t = 99999.0
		await _take_screenshot()


# ---------------------------------------------------------------- 数据 / 世界

func _load_data() -> void:
	var f := FileAccess.open("res://assets/data/board.json", FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed == null:
		push_error("board.json 解析失败")
		return
	data = parsed
	base_points = data["points"]
	_apply_board_size(board_cells)


## 在 40 格原始环线上按弧长重采样出任意格数的棋盘
func _apply_board_size(n: int) -> void:
	n = clampi(n, 40, 64)
	board_cells = n
	FIELDS = n
	if base_points.is_empty():
		return
	# 格数增加时棋盘整体外扩：坐标按 n/40 放大，格子世界尺寸保持 100 不变
	var grow := float(n) / float(BASE_FIELDS)
	pts = {}
	# 环道：正圆均匀分布（参照原作），半径随格数增大，格子间距恒定
	var ring_r := 940.0 * grow
	# 起始角由格数反推：让每队路径末格正好落在对应终点跑道轴（180/270/0/90°）上。
	# 末格索引 = (t*n/4 + n-1) mod n，角度 = a0 + 90t + 360 - 360/n；取 a0 = 360/n - 180 即得 180+90t。
	var a0 := deg_to_rad(360.0 / float(n) - 180.0)
	for k in n:
		var ang := a0 + TAU * float(k) / float(n)
		pts["BS%02d" % k] = [cos(ang) * ring_r, 1.0, sin(ang) * ring_r]
	# 终点跑道：从中心指向环内侧，始终贴到新的环道上
	for k in base_points.keys():
		var key := String(k)
		if not key.begins_with("GL"):
			continue
		var bp: Array = base_points[key]
		var fg := grow * 2.04
		pts[key] = [float(bp[0]) * fg, float(bp[1]), float(bp[2]) * fg]
	# 四角基地：两行 1+3 的紧凑弧形。前排那颗正对各队起始格的方位，
	# 后排三颗沿环等弧距排开，整块基地贴着环道外沿
	var front_r := ring_r + 118.0
	var back_r := ring_r + 228.0
	for t in 4:
		var ba: float = a0 + TAU * float(t) / 4.0
		var bd := Vector3(cos(ba), 0.0, sin(ba))
		var bt := Vector3(-bd.z, 0.0, bd.x)
		var front := bd * front_r
		pts["HM%d_1" % (t + 1)] = [front.x, 1.0, front.z]
		for i in 3:
			var off := (float(i) - 1.0) * 0.108
			var back := bd * back_r + bt * (sin(off) * back_r)
			pts["HM%d_%d" % [t + 1, i + 2]] = [back.x, 1.0, back.z]
	paths = []
	var step := n / 4
	for t in 4:
		var path: Array = []
		for k in n:
			path.append("BS%02d" % ((k + t * step) % n))
		paths.append(path)
	ring_index = {}
	var ring: Array = paths[0]
	for i in ring.size():
		ring_index[ring[i]] = i


## 棋盘整体缩放：格数越多竞技台越大（28 → 0.7 倍，52 → 1.3 倍）
func _board_scale() -> float:
	return float(FIELDS) / float(BASE_FIELDS)


func _setup_world() -> void:
	_make_arena()


## 统一电源状态：只有「对局中且在前台」才跑完整 3D。
## 菜单/标题页、切后台一律关闭 3D 渲染并停掉棋盘/场景的逐帧动画；
## 2D HUD 与输入仍按低帧率运行，返回对局时即时恢复。
func _apply_power_state() -> void:
	if not _idle_allowed:
		return
	var active := match_started and not _app_background
	if _app_background:
		Engine.max_fps = 1
	elif match_started:
		Engine.max_fps = _match_fps
	else:
		Engine.max_fps = 15
	var vp := get_viewport()
	if vp != null:
		vp.disable_3d = not active
	if is_instance_valid(arena):
		arena.set_idle(not active)


func _set_app_background(bg: bool) -> void:
	if _app_background == bg:
		return
	_app_background = bg
	# 切后台时静音：iOS 音频会话常驻会阻止系统彻底挂起，静音后不再唤醒音频硬件
	var master := AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, bg)
	_apply_power_state()


func _rebuild_arena() -> void:
	_make_arena()


## 统一建场：首次进入、换棋盘、换场景都只走这里。
## 建场需要的外部依赖（音频、当前队、棋子）在此一次接好，避免某条路径漏接。
func _make_arena() -> void:
	if is_instance_valid(arena):
		remove_child(arena)
		arena.queue_free()
	for p in pieces:
		if is_instance_valid(p["node"]):
			p["node"].queue_free()
	pieces = []
	arena = Arena.new()
	arena.name = "Arena"
	add_child(arena)
	# build 内部会按 theme_id 建环境并套好材质主题
	var arena_t0 := Time.get_ticks_msec()
	arena.build(pts, paths[0], TEAM_COLORS, theme_id, 100.0, _board_scale())
	if _perf:
		print("PERF main.arena_build_ms=", Time.get_ticks_msec() - arena_t0)
	arena.use_staging = _cli_staging
	arena.sfx = sfx
	# 音频镜像：本机真正发声时由 Main 转发给客机；客机只回放广播，不本地重复发声
	arena.sfx_played.connect(_on_arena_sfx_played)
	arena.voice_played.connect(_on_arena_voice_played)
	arena.local_sfx_enabled = net_role != "guest"
	arena.set_voice_lang(voice_lang)
	arena.set_piece_series(piece_series)
	arena.set_quality(piece_quality)
	arena.set_active_team(current_team)
	var pieces_t0 := Time.get_ticks_msec()
	_spawn_pieces(char_styles)
	if _perf:
		print("PERF main.pieces_ms=", Time.get_ticks_msec() - pieces_t0)


func _rebuild_pieces() -> void:
	for p in pieces:
		if is_instance_valid(p["node"]):
			p["node"].queue_free()
	pieces = []
	_spawn_pieces(char_styles)


func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 34.0
	camera.near = 2.0
	camera.far = 14000.0
	add_child(camera)
	_fit_camera()


## 相机默认取景：按可玩区外接半径取景，让环道/基地尽量占满屏幕且不出屏
## 取景俯角随场景变化：开阔场景压低镜头露出天空/云海，封闭场景压低镜头看见墙与洞顶
const THEME_PITCH := {
	"cozy": 44.0, "dusk": 46.0, "frost": 43.0, "ember": 45.0,
	"jade": 42.0, "void": 47.0, "dune": 41.0, "clock": 44.0,
	"suzhou": 15.0,
	"taihe": 18.0,
	"pingyao": 19.5,
	"lujiazui": 12.0,
	"venice": 18.0,
	"iceland": 11.0,
	"camp": 27.0,
	"leiyu": 20.0,
}


func _fit_camera() -> void:
	_cine_active = false
	_cam_home.clear()
	cam_yaw = deg_to_rad(34.0)
	cam_pitch = deg_to_rad(float(THEME_PITCH.get(theme_id, 50.0)))
	if camera:
		camera.fov = 34.0
		camera.far = 14000.0
	var grow := float(FIELDS) / float(BASE_FIELDS)
	# 取景公式：可见竖向世界高度 = 2*d*tan(fov/2)；棋盘投影竖向高度 ≈ 2*R*sin(pitch)。
	# R≈1250（环道 940 + 基地外沿），fov 34° 时留约 8% 安全边，d 取 3040 起随格数放大。
	cam_dist = 3040.0 * (1.0 + 0.55 * (grow - 1.0))
	# 目标点向相机侧平移，整体画面上移，避开底部道具栏与骰子提示
	cam_target = Vector3(0, 40.0, 0) + Vector3(sin(cam_yaw), 0.0, cos(cam_yaw)) * 85.0
	# 拙政园：抬一点取景中心，让棋盘压在画面下半部，上半部留给白墙/月洞门/树冠
	if theme_id == "suzhou":
		# 25° 俯角 + 拉远：整圈环道与四角座位完整可见，骰子不压中心
		cam_dist = 2700.0 * grow
		cam_pitch = deg_to_rad(25.0)
		cam_target.y = 60.0
	if theme_id == "taihe":
		# 太和殿：16.5° 低俯角 + 拉远，环道完整且金瓦重檐不被上缘裁掉
		cam_dist = 3050.0 * grow + 2000.0 * maxf(0.0, 1.3 - grow)
		cam_pitch = deg_to_rad(15.5)
		cam_target.y = 90.0
	if theme_id == "pingyao":
		# 平遥雨街：机位略偏 6°，让街轴线从骰子侧边露出来；压低视角保住天空
		cam_dist = 3000.0 * grow
		cam_pitch = deg_to_rad(15.5)
		cam_target.y = 55.0
		cam_yaw = deg_to_rad(40.0)
	if theme_id == "lujiazui":
		# 滨江夜景：略广的镜头 + 低俯角，让江对岸灯带、江面与陆家嘴塔楼同框
		if camera:
			camera.fov = 44.0
			camera.far = 90000.0
		cam_dist = 3300.0 * grow
		cam_pitch = deg_to_rad(12.0)
		cam_target.y = 120.0
		cam_yaw = 0.0
	if theme_id == "venice":
		# 晨运河：广一点的镜头 + 低俯角，棋盘、运河、对岸立面同框
		if camera:
			camera.fov = 40.0
			camera.far = 80000.0
		cam_dist = 3400.0 * grow
		cam_pitch = deg_to_rad(18.0)
		cam_target.y = 70.0
		cam_yaw = 0.0
	if theme_id == "iceland":
		# 黑沙滩：广镜头 + 低俯角，棋盘压在下半部，上半部留给风暴云与海天雾
		if camera:
			camera.fov = 42.0
			camera.far = 90000.0
		cam_dist = 3500.0 * grow
		cam_pitch = deg_to_rad(11.0)
		cam_target.y = 110.0
		cam_yaw = 0.0
	if theme_id == "leiyu":
		# 雷域：低俯角 + 广镜头，棋盘压在下半部，上半部留给风暴云墙、雷暴漏斗与远景闪电
		if camera:
			camera.fov = 46.0
			# near 抬高 + far 收短：避免 1~2 单位间距的台面/台沿在远景深度里互相穿插
			camera.near = 20.0
			camera.far = 30000.0
		cam_dist = 3550.0 * grow
		cam_pitch = deg_to_rad(11.5)
		cam_target.y = 200.0
	if theme_id == "camp":
		# 星辉营地：略高一点看全帐篷与篝火，同时把星空留在画面上缘
		if camera:
			camera.fov = 40.0
			camera.far = 60000.0
		cam_dist = 3400.0 * grow
		cam_pitch = deg_to_rad(27.0)
		cam_target.y = 100.0
	if _shot_cam_custom:
		cam_dist = _shot_cam_dist
		cam_pitch = _shot_cam_pitch
		if _shot_cam_look != Vector3.ZERO:
			cam_target = _shot_cam_look
	if _shot_cam_yaw_set:
		cam_yaw = _shot_cam_yaw
	# 侧向抬角不在取景函数里直接改 cam_pitch，统一由 _lifted_cam() 在 _update_camera() 里算，
	# 保证玩家拖拽与自动取景走同一条公式（此前只在 _fit_camera 里抬角，拖拽到 90° 会穿模）。
	# 写实场景给相机挂一层克制的景深：远处园林轻虚化，棋盘主体保持实焦
	if camera:
		if theme_id == "suzhou":
			var attrs := CameraAttributesPractical.new()
			attrs.dof_blur_far_enabled = true
			attrs.dof_blur_far_distance = 4200.0
			attrs.dof_blur_far_transition = 2000.0
			attrs.dof_blur_amount = 0.02
			camera.attributes = attrs
		elif theme_id == "taihe":
			var attrs2 := CameraAttributesPractical.new()
			attrs2.dof_blur_far_enabled = true
			attrs2.dof_blur_far_distance = 6800.0
			attrs2.dof_blur_far_transition = 2600.0
			attrs2.dof_blur_amount = 0.015
			camera.attributes = attrs2
		elif theme_id == "pingyao":
			# 雨雾里的街尾轻虚化，棋盘与近处湿石保持实焦
			var attrs3 := CameraAttributesPractical.new()
			attrs3.dof_blur_far_enabled = true
			attrs3.dof_blur_far_distance = 5200.0
			attrs3.dof_blur_far_transition = 2400.0
			attrs3.dof_blur_amount = 0.012
			camera.attributes = attrs3
		else:
			camera.attributes = null
	_update_camera()


## 侧向抬角：玩家拖拽与自动取景共用同一套公式。
## 方位越接近 90°/270°，俯角至少抬到该主题的下限（太和殿 26°、平遥 24°），
## 避免东西配殿金瓦 / 近侧商铺檐口压住棋盘；用户自己抬得更高时不往下拉。
## 手动 --camzoom 的取证机位不再叠加抬角，否则 45° 牌坊特写会被抬成俯视。
func _lifted_cam() -> Array:
	var p := cam_pitch
	var d := cam_dist
	if _shot_cam_custom:
		return [p, d]
	var side := pow(absf(sin(cam_yaw)), 6.0)
	if theme_id == "taihe":
		p = lerpf(p, maxf(p, deg_to_rad(26.0)), side)
		d *= 1.0 + 0.06 * side
	elif theme_id == "pingyao":
		p = lerpf(p, maxf(p, deg_to_rad(24.0)), side)
	return [p, d]


func _update_camera() -> void:
	var lp := _lifted_cam()
	var p: float = lp[0]
	var d: float = lp[1]
	var offset := Vector3(
		cos(p) * sin(cam_yaw),
		sin(p),
		cos(p) * cos(cam_yaw)
	) * d
	camera.position = cam_target + offset
	camera.look_at(cam_target, Vector3.UP)
	# 冰岛：补光跟着相机朝向，柱子正面永远有受光面（0° 背光时也不成黑纸板）
	if (theme_id == "iceland" or theme_id == "lujiazui") and arena != null and arena._cam_fill != null:
		var fb := camera.global_transform.basis
		fb = fb.rotated(Vector3.UP, deg_to_rad(-34.0 if theme_id == "iceland" else -18.0))
		fb = fb.rotated(fb.x, deg_to_rad(-12.0 if theme_id == "iceland" else -7.0))
		arena._cam_fill.global_transform.basis = fb


# ---------------------------------------------------------------- 演出镜头

## 从当前位置平滑推到目标取景（目标点 / 偏航 / 俯角 / 距离）
func _cine_to(to_target: Vector3, to_yaw: float, to_pitch: float, to_dist: float, dur: float) -> void:
	_cine_ft = cam_target
	_cine_tt = to_target
	_cine_fy = cam_yaw
	_cine_ty = to_yaw
	_cine_fp = cam_pitch
	_cine_tp = to_pitch
	_cine_fd = cam_dist
	_cine_td = to_dist
	_cine_t = 0.0
	_cine_dur = maxf(dur, 0.01)
	_cine_active = true


func _cine_advance(delta: float) -> void:
	_cine_t = minf(_cine_t + delta, _cine_dur)
	var k := smoothstep(0.0, 1.0, _cine_t / _cine_dur)
	cam_target = _cine_ft.lerp(_cine_tt, k)
	cam_yaw = lerpf(_cine_fy, _cine_ty, k)
	cam_pitch = lerpf(_cine_fp, _cine_tp, k)
	cam_dist = lerpf(_cine_fd, _cine_td, k)
	_update_camera()
	if _cine_t >= _cine_dur:
		_cine_active = false


## 吃棋特写：对准攻守双方中点，拉近并压低视线，让踩踏动作占住画面
func _cine_aim(a_pos: Vector3, b_pos: Vector3, dur := 0.30) -> void:
	if _cam_home.is_empty():
		_cam_home = {"target": cam_target, "yaw": cam_yaw, "pitch": cam_pitch, "dist": cam_dist}
	var mid := (a_pos + b_pos) * 0.5
	# 跳杀可能横跨小半张棋盘：镜头按攻守间距拉远一点，保证起跳点和落点都在画面里
	var span := Vector2(a_pos.x - b_pos.x, a_pos.z - b_pos.z).length()
	# 跨度越大，机位越高越远，免得镜头钻进中央高台、也保证起跳点与落点同框
	_cine_to(mid + Vector3(0, 76.0 + span * 0.08, 0), cam_yaw,
		deg_to_rad(clampf(22.0 + span / 60.0, 22.0, 46.0)),
		clampf(cam_dist * 0.30 + span * 0.55, 700.0, 1900.0), dur)


## 特写结束，回到特写前的取景
func _cine_restore(dur := 0.45) -> void:
	if _cam_home.is_empty():
		return
	_cine_to(_cam_home["target"], _cam_home["yaw"], _cam_home["pitch"], _cam_home["dist"], dur)
	_cam_home.clear()


## 开始页预览场景：顺带写回 authority，否则联机开局下发的是旧场景
func _on_theme_previewed(id: String) -> void:
	if net_role == "guest":
		hud.set_theme_id(theme_id)
		arena.set_theme(theme_id)
		return
	theme_id = id
	arena.set_theme(id)
	_refresh_rule_hint()
	# 开始页切换预览主题时同步换环境音乐，避免试听场景与背景色/规则脱节
	_apply_theme_audio()


## 对局菜单里换场景：客机只读，房主切换后随快照同步
func _on_theme_selected(id: String) -> void:
	if net_role == "guest":
		hud.set_theme_id(theme_id)
		arena.set_theme(theme_id)
		return
	_theme_swap(id)


## 场景切换：世界重铸 —— 高光闪 + 地面涟漪 + 镜头轻推远再回位
func _theme_swap(id: String) -> void:
	if _theme_swapping:
		return
	_theme_swapping = true
	var accent: Color = THEME_ACCENT.get(id, Color("f6ecd2"))
	theme_id = id
	arena.set_theme(id)
	_fit_camera()
	_refresh_rule_hint()
	_apply_theme_audio()
	hud.screen_flash(accent.lightened(0.55), 0.16)
	_shake(0.16, 5.0)
	arena.pulse(Vector3(0, BOARD_Y, 0), accent)
	arena.pulse(Vector3(0, BOARD_Y, 0), accent.lightened(0.35))
	arena.fx_sound("ui_reforge", 0.0, 1.0)
	hud.show_item_toast("场景规则", String(THEME_RULE_TEXT.get(id, "")), accent)
	# 镜头往外呼一口再回来，交代“整块场地被换掉”
	var base := cam_dist
	_cine_to(cam_target, cam_yaw, cam_pitch, clampf(base * 1.10, 900.0, 4600.0), 0.32)
	await get_tree().create_timer(0.34).timeout
	_cine_to(cam_target, cam_yaw, cam_pitch, base, 0.62)
	await get_tree().create_timer(0.86).timeout
	_theme_swapping = false


## 左上角规则提示：跟随当前场景与规则开关（联机客机由房主下发的 theme/rules 驱动）
func _refresh_rule_hint() -> void:
	if hud == null:
		return
	hud.set_rule_hint(String(THEME_RULE_TEXT.get(theme_id, "")) if rules_enabled else "")


func _setup_audio() -> void:
	sfx = SfxScript.new()
	sfx.name = "Sfx"
	sfx.enabled = _sfx_on
	add_child(sfx)
	if arena != null:
		arena.sfx = sfx
	dice_player = _make_player("res://assets/sounds/dice_move.wav", -3.0)
	click_player = _make_player("res://assets/sounds/button_click.wav", -8.0)
	nope_player = _make_player("res://assets/sounds/cant_move.wav", -8.0)
	sfx_event = _make_player("res://assets/sounds/sfx_event.wav", -6.0)
	sfx_boom = _make_player("res://assets/sounds/sfx_bigboom.wav", -5.0)
	sfx_tick = _make_player("res://assets/sounds/sfx_roulette.wav", -4.0)
	sfx_win = _make_player("res://assets/sounds/sfx_win.wav", -6.0)
	sfx_drop = _make_player("res://assets/sounds/sfx_drop.wav", -7.0)
	_amb_streams = {
		"cozy": load("res://assets/sounds/amb_cozy.wav"),
		"dusk": load("res://assets/sounds/amb_dusk.wav"),
		"frost": load("res://assets/sounds/amb_frost.wav"),
		"ember": load("res://assets/sounds/amb_ember.wav"),
		"jade": load("res://assets/sounds/amb_jade.wav"),
		"void": load("res://assets/sounds/amb_void.wav"),
		"dune": load("res://assets/sounds/amb_dune.wav"),
		"clock": load("res://assets/sounds/amb_clock.wav"),
		"suzhou": load("res://assets/sounds/amb_suzhou.wav"),
		"taihe": load("res://assets/sounds/amb_taihe.wav"),
		"pingyao": load("res://assets/sounds/amb_pingyao.wav"),
		"lujiazui": load("res://assets/sounds/amb_lujiazui.wav"),
		"venice": load("res://assets/sounds/amb_venice.wav"),
		"iceland": load("res://assets/sounds/amb_iceland.wav"),
		"camp": load("res://assets/sounds/amb_camp.wav"),
		"leiyu": load("res://assets/sounds/amb_leiyu.wav"),
	}
	for k in _amb_streams.keys():
		_prepare_loop(_amb_streams[k])
	theme_amb = _make_player("res://assets/sounds/amb_dusk.wav", -19.0)
	_apply_theme_audio()


func _prepare_loop(s: AudioStream) -> void:
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * float(w.mix_rate))
	elif s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true


## 每个主题切换专属环境音
func _apply_theme_audio() -> void:
	if theme_amb == null:
		return
	if not _music_on:
		theme_amb.stop()
		return
	var s: AudioStream = _amb_streams.get(theme_id, null)
	if s == null:
		return
	if theme_amb.stream == s and theme_amb.playing:
		return
	theme_amb.stream = s
	theme_amb.play()


func _make_player(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = db
	add_child(p)
	return p


func _play(p: AudioStreamPlayer) -> void:
	if p == null or p.stream == null:
		return
	# 先镜像再响本地：房主静音只影响自己的扬声器，不能把客机的公共音效一起吞掉
	if net_role == "host" and lan != null:
		var key := _lan_file_key(p)
		if key != "":
			_lan_audio_send("sfx_file", {"k": key, "v": p.volume_db})
			if OS.get_cmdline_user_args().has("--lan-audio-log"):
				print("LAN_AUDIO_TX file ", key, " seq=", _lan_sfx_seq)
	if not _sfx_on:
		return
	p.play()


## 轮盘滴答是公共声音：房主本地播并广播，客机不本地播，只回放房主广播，避免双响
func _play_roulette_tick() -> void:
	if net_role == "guest" and lan != null and lan.is_guest_connected():
		return
	_play(sfx_tick)


func _lan_file_key(p: AudioStreamPlayer) -> String:
	if p == dice_player:
		return "dice_move"
	if p == nope_player:
		return "cant_move"
	if p == sfx_drop:
		return "sfx_drop"
	if p == sfx_tick:
		return "roulette_tick"
	return ""


func _spawn_pieces(styles: Array = []) -> void:
	for t in 4:
		var style := t
		if t < styles.size():
			style = clampi(int(styles[t]), 0, Arena.PIECE_STYLE_COUNT - 1)
		# 24 下标拆成「系列 + 系列内职业」，每队可各自选国风或黏土
		var series := Arena.style_series(style)
		var class_i := Arena.style_class(style)
		for i in PIECES_PER_TEAM:
			var node := arena.make_piece(t, class_i, series)
			node.name = "P%d_%d" % [t + 1, i + 1]
			arena.add_child(node)
			node.position = _pt_pos("HM%d_%d" % [t + 1, i + 1])
			pieces.append({
				"team": t, "idx": i, "cell": -1, "finished": false,
				"lane": -1, "lslot": 0,
				"shield": false, "style": style, "node": node,
				# 捕兽夹禁锢：>0 表示本方接下来这么多回合不能选中这枚棋子
				"jail": 0,
				# 雷域麻痹：>0 时这枚棋子接下来这么多己方回合不能行动
				"stun": 0,
			})
	# 基地棋子统一面朝棋盘圆心
	for p in pieces:
		_face_piece_default(p)


func _setup_hud() -> void:
	hud = Hud.new()
	add_child(hud)
	hud.roll_pressed.connect(_on_roll_pressed)
	hud.skill_pressed.connect(_on_skill_pressed)
	hud.restart_pressed.connect(func(): hud.show_confirm("重新开始？", "当前对局进度会丢失，确定重新开始吗？", "restart"))
	hud.home_pressed.connect(func(): hud.show_confirm("返回主菜单？", "当前对局进度会丢失，确定退出吗？", "home"))
	hud.confirm_action.connect(_on_confirm_action)
	hud.card_pressed.connect(_on_card_pressed)
	hud.piece_pressed.connect(_on_piece_pressed)
	hud.start_pressed.connect(_start_match)
	hud.roulette_tick.connect(_play_roulette_tick)
	hud.roulette_spin_request.connect(_on_roulette_spin_pressed)
	hud.theme_previewed.connect(_on_theme_previewed)
	hud.theme_selected.connect(_on_theme_selected)
	hud.sound_toggled.connect(func(on: bool):
		_sfx_on = on
		if sfx != null:
			sfx.enabled = on)
	hud.music_toggled.connect(func(on: bool):
		_music_on = on
		_apply_theme_audio())
	hud.voice_lang_changed.connect(func(lang: String):
		voice_lang = lang
		if is_instance_valid(arena):
			arena.set_voice_lang(lang))
	hud.piece_series_changed.connect(func(series: String):
		# 命令行 --series 优先：HUD 启动时回填存档会覆盖它，导致截图两套系列同帧
		if not _cli_series:
			piece_series = series
		if is_instance_valid(arena):
			arena.set_piece_series(piece_series))
	hud.quality_changed.connect(func(mode: String):
		if not _cli_quality:
			piece_quality = mode
		if is_instance_valid(arena):
			arena.set_quality(piece_quality)
		hud.refresh_preview()
		if not _cli_quality:
			_save_prefs())
	hud.prefs_changed.connect(_save_prefs)
	# 启动画面 → 四个入口
	hud.home_create.connect(func(): hud.show_start())
	hud.home_load.connect(func(): hud.show_load(_save_records()))
	hud.home_settings.connect(func():
		hud.show_settings()
		_maybe_check_update())
	hud.home_lan.connect(func(): hud.show_lan())
	hud.save_pressed.connect(_manual_save)
	hud.save_slot_pressed.connect(_on_save_slot)
	hud.load_slot_pressed.connect(_load_slot)
	hud.delete_slot_pressed.connect(_delete_slot)
	hud.duel_chosen.connect(_on_duel_chosen)
	hud.duel_toggled.connect(_on_duel_toggled)
	hud.rules_toggled.connect(func(on: bool):
		rules_enabled = on
		_refresh_rule_hint()
		_save_prefs())
	hud.update_toggled.connect(func(on: bool):
		update_enabled = on
		_save_prefs()
		if on:
			_maybe_check_update())
	hud.update_check_pressed.connect(func(): _check_update(true))
	hud.update_download_pressed.connect(_on_update_download)
	hud.update_browser_pressed.connect(func():
		if update_feed != null:
			update_feed.open_share_page()
		hud.hide_update_dialog())
	hud.set_update_enabled(update_enabled)
	hud.set_app_version(UpdateFeedScript.current_version())
	hud.lan_host_pressed.connect(_lan_host_clicked)
	hud.lan_join_pressed.connect(_lan_join_clicked)
	hud.lan_leave_pressed.connect(_lan_leave_clicked)
	hud.lan_refresh_pressed.connect(func():
		if lan != null:
			lan.refresh())
	hud.lan_start_pressed.connect(_lan_start_clicked)
	hud.lan_ready_pressed.connect(func(on: bool):
		if lan != null:
			lan.set_ready(on))
	hud.lan_seat_ai_pressed.connect(func(seat: int, on: bool):
		if lan != null:
			lan.set_seat_ai(seat, on))
	hud.lan_kick_pressed.connect(func(seat: int):
		if lan != null:
			lan.kick_seat(seat))
	hud.lan_name_changed.connect(func(n: String):
		player_name = n.strip_edges() if n.strip_edges() != "" else "骑士"
		if lan != null:
			lan.update_name(player_name)
		_save_prefs())
	# 套用上次保存的设定
	if not _saved_prefs.is_empty():
		var p := _saved_prefs.duplicate()
		if _cli_theme:
			p.erase("theme")
		if _cli_cells:
			p.erase("cells")
		if _cli_series:
			p.erase("piece_series")
		if _cli_quality:
			# 命令行画质只影响本次运行，不覆盖用户已保存的档位
			p["quality"] = piece_quality
		hud.apply_prefs(p)


# ---------------------------------------------------------------- 本地设定持久化

const SAVE_PATH := "user://settings.cfg"


func _load_prefs() -> Dictionary:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return {}
	var p := {
		"mode": cf.get_value("game", "mode", 0),
		"level": cf.get_value("game", "level", 1),
		"theme": cf.get_value("game", "theme", theme_id),
		"cells": cf.get_value("game", "cells", board_cells),
		"styles": cf.get_value("game", "styles", char_styles),
		"char_layout": cf.get_value("game", "char_layout", 0),
		"sound": cf.get_value("game", "sound", true),
		"music": cf.get_value("game", "music", true),
		"voice_lang": cf.get_value("game", "voice_lang", "zh"),
		"piece_series": cf.get_value("game", "piece_series", "guofeng"),
		"quality": cf.get_value("game", "quality", "auto"),
		"pick_visible": cf.get_value("game", "pick_visible", true),
		"items_open": cf.get_value("game", "items_open", true),
		"duel": cf.get_value("game", "duel", false),
		"rules": cf.get_value("game", "rules", true),
		"update": cf.get_value("game", "update", true),
		"player": cf.get_value("game", "player", "骑士"),
	}
	# 开局前就要用到的字段（主题、棋盘、角色）先落到内存
	if not _cli_theme and THEME_LABELS.has(String(p["theme"])):
		theme_id = String(p["theme"])
	if not _cli_cells:
		board_cells = clampi(int(p["cells"]), 40, 64)
	if p["styles"] is Array and p["styles"].size() == 4:
		# 旧存档：styles 只有 0-11，系列另存在 piece_series；新存档带 char_layout 标记
		var legacy_clay := int(p.get("char_layout", 0)) < 24 \
			and String(p.get("piece_series", "guofeng")) == "clay"
		var st: Array = []
		for s in p["styles"]:
			var v := clampi(int(s), 0, Arena.PIECE_STYLE_COUNT - 1)
			if legacy_clay and v < 12:
				v += 12
			st.append(v)
		char_styles = st
	_sfx_on = bool(p["sound"])
	_music_on = bool(p["music"])
	voice_lang = "yue" if String(p["voice_lang"]) == "yue" else "zh"
	if not _cli_series:
		piece_series = "clay" if String(p["piece_series"]) == "clay" else "guofeng"
	if not _cli_quality:
		piece_quality = String(p["quality"]) if Arena.QUALITY_MODES.has(String(p["quality"])) else "auto"
	duel_enabled = bool(p["duel"])
	rules_enabled = bool(p["rules"])
	update_enabled = bool(p["update"])
	player_name = String(p["player"])
	if player_name.strip_edges() == "":
		player_name = "骑士"
	return p


func _save_prefs() -> void:
	if hud == null:
		return
	var p: Dictionary = hud.prefs()
	var cf := ConfigFile.new()
	cf.set_value("game", "mode", p["mode"])
	cf.set_value("game", "level", p["level"])
	cf.set_value("game", "theme", p["theme"])
	cf.set_value("game", "cells", p["cells"])
	cf.set_value("game", "styles", p["styles"])
	cf.set_value("game", "char_layout", int(p.get("char_layout", 24)))
	cf.set_value("game", "sound", p["sound"])
	cf.set_value("game", "music", p["music"])
	cf.set_value("game", "voice_lang", p.get("voice_lang", voice_lang))
	cf.set_value("game", "piece_series", p.get("piece_series", piece_series))
	cf.set_value("game", "quality", piece_quality)
	cf.set_value("game", "pick_visible", p["pick_visible"])
	cf.set_value("game", "items_open", p["items_open"])
	cf.set_value("game", "duel", p["duel"])
	cf.set_value("game", "rules", p.get("rules", rules_enabled))
	cf.set_value("game", "update", p.get("update", update_enabled))
	cf.set_value("game", "player", p.get("player", player_name))
	cf.save(SAVE_PATH)


# ---------------------------------------------------------------- 更新检查

const UPDATE_MIN_INTERVAL_MS := 60000


## Time.get_ticks_msec() 是引擎启动后的毫秒数，刚启动时会让节流误判，这里用系统时间
func _now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)


## 进入设置时若开关为开则检查一次（60 秒内不重复）
func _maybe_check_update() -> void:
	if not update_enabled or _update_busy:
		return
	if _now_ms() - _update_last_ms < UPDATE_MIN_INTERVAL_MS:
		return
	_check_update()


func _check_update(manual := false) -> void:
	if (not manual and not update_enabled) or _update_busy or update_feed == null:
		return
	_manual_check = manual
	_update_busy = true
	if hud != null:
		hud.set_update_status("正在检查更新…", Color(1, 1, 1, 0.55))
	await update_feed.check()


func _on_update_checked(result: Dictionary) -> void:
	_update_busy = false
	_update_last_ms = _now_ms()
	var manual := _manual_check
	_manual_check = false
	var latest := String(result.get("latest", ""))
	var err := String(result.get("error", ""))
	if not bool(result.get("ok", false)):
		print("UPDATE_FAIL error=%s" % err)
		if hud != null:
			hud.set_update_status("检查失败：%s" % err, Color("e0503f"))
			hud.show_update_error("检查更新失败：\n%s\n\n可以稍后重试，或用浏览器打开分享页手动下载。" % err)
		return
	if latest != "":
		_update_latest = latest
		var f: Variant = result.get("file", {})
		_update_file = f if f is Dictionary else {}
		print("UPDATE_FOUND current=%s latest=%s file=%s size=%d entries=%d" % [
			String(result.get("current", "")), latest,
			String(_update_file.get("name", "")), int(_update_file.get("size", 0)),
			int(result.get("entries", 0))])
		if hud != null:
			hud.set_update_status("发现新版本 v%s" % latest, Color("7cf0a8"))
			hud.show_update_found(latest)
		return
	print("UPDATE_NONE current=%s entries=%d note=%s" % [
		String(result.get("current", "")), int(result.get("entries", 0)), err])
	if hud != null:
		if err != "":
			hud.set_update_status("未找到可用的安装包", Color("ffb84a"))
			hud.show_update_note(err + "\n\n也可以用浏览器打开分享页手动下载。", true)
		else:
			hud.set_update_status("已是最新版本 v%s" % UpdateFeedScript.current_version())
			if manual:
				hud.show_update_note("已是最新版本 v%s。" % UpdateFeedScript.current_version())


func _on_update_download() -> void:
	if _update_file.is_empty():
		hud.show_update_error("安装包信息缺失，请重新检查更新。")
		return
	hud.show_update_note("正在获取下载地址…")
	var res: Dictionary = await update_feed.resolve_link(_update_file)
	if not bool(res.get("ok", false)):
		hud.show_update_error(String(res.get("error", "获取下载地址失败。")))
		return
	var url := String(res.get("url", ""))
	var file_name := String(_update_file.get("name", "knight_update"))
	if UpdateFeedScript.is_desktop():
		# PC：下载到 exe 同级的 downloads/，完成后在资源管理器里定位；
		# 运行中的 exe 无法自我替换，只能提示用户退出后手动覆盖
		hud.show_update_note("正在下载 %s…" % file_name)
		var dl: Dictionary = await update_feed.download_desktop(_update_file, url)
		if not bool(dl.get("ok", false)):
			hud.show_update_error("下载失败：%s\n可点「打开发布页」用浏览器下载。" % String(dl.get("error", "")))
			return
		var saved := String(dl.get("path", ""))
		update_feed.reveal_local_file(saved)
		hud.show_update_note("已下载（%.1f MB）：\n%s\n\n已在资源管理器中定位该文件。PC 版无法自动替换正在运行的游戏，请先退出游戏，再解压新压缩包覆盖原目录。" % [
			int(dl.get("size", 0)) / 1048576.0, saved], true)
		return
	if OS.has_feature("ios"):
		OS.shell_open(url)
		hud.show_update_note("已在浏览器中打开下载。\n文件会保存到「文件」App →「下载」文件夹，点按文件即可安装。", true)
		return
	if OS.has_feature("android"):
		if Engine.has_singleton("KnightUpdate"):
			var plugin: Object = Engine.get_singleton("KnightUpdate")
			_wire_update_plugin(plugin)
			plugin.call("downloadAndInstall", url, file_name)
			hud.show_update_note("正在后台下载 %s…\n下载完成后会自动拉起系统安装器。" % file_name)
			return
		OS.shell_open(url)
		hud.show_update_note("当前安装包未包含下载插件，已用浏览器打开下载链接。", true)
		return
	OS.shell_open(url)
	hud.show_update_note("已在浏览器中打开下载链接。", true)


## 安装插件只接线一次；插件用 emitSignal 回传下载/安装状态
func _wire_update_plugin(plugin: Object) -> void:
	if _plugin_wired:
		return
	_plugin_wired = true
	plugin.connect("update_state", _on_plugin_update_state)


func _on_plugin_update_state(stage: String, message: String) -> void:
	if hud == null:
		return
	match stage:
		"downloading":
			hud.set_update_status(message, Color(1, 1, 1, 0.55))
			hud.show_update_note(message)
		"done", "install":
			hud.set_update_status(message, Color("7cf0a8"))
			hud.show_update_note(message, false)
		"permission":
			hud.set_update_status("等待「安装未知应用」授权", Color("ffb84a"))
			hud.show_update_permission(message)
		_:
			hud.show_update_error(message)


func _run_update_selftest() -> void:
	print("SELFTEST_UPDATE start current=%s platform=%s" % [
		UpdateFeedScript.current_version(), UpdateFeedScript.platform_folder()])
	print("SELFTEST_UPDATE pattern zip=%s apk=%s ipa=%s greater=%s" % [
		UpdateFeedScript.parse_version("骑士飞行棋-PC-1.0.7.zip", "zip"),
		UpdateFeedScript.parse_version("骑士飞行棋-1.0.6.apk", "apk"),
		UpdateFeedScript.parse_version("骑士飞行棋-1.0.6.ipa", "ipa"),
		UpdateFeedScript.version_greater("1.0.7", "1.0.6")])
	print("SELFTEST_UPDATE download_dir=%s" % update_feed._download_dir())
	await update_feed.debug_dump()
	var res: Dictionary = await update_feed.check()
	print("SELFTEST_UPDATE result=", res)
	if String(res.get("latest", "")) != "":
		var f: Dictionary = res.get("file", {})
		var link: Dictionary = await update_feed.resolve_link(f)
		print("SELFTEST_UPDATE link=", link)
		if _selftest_download and bool(link.get("ok", false)):
			var dl: Dictionary = await update_feed.download_desktop(f, String(link.get("url", "")))
			print("SELFTEST_UPDATE download=", dl)
			if bool(dl.get("ok", false)):
				update_feed.reveal_local_file(String(dl.get("path", "")))
	get_tree().quit()


# ---------------------------------------------------------------- 对局存档

## 存档列表给 UI 用的展示数据（UI 只负责渲染，不解析存档结构）
func _save_records() -> Array:
	var mode_names := ["人机 · 1v3", "4 人热座", "局域网对战"]
	var out: Array = []
	for rec in saves.list_slots():
		var g: Dictionary = rec.get("game", {})
		var s: Dictionary = rec.get("summary", {})
		var slot := int(rec.get("slot", 0))
		var mode := clampi(int(g.get("mode", 0)), 0, 2)
		var team := clampi(int(s.get("team", 0)), 0, 3)
		out.append({
			"slot": slot,
			"kind": String(rec.get("kind", "manual")),
			"title": ("自动存档" if slot == 0 else "手动存档 %02d" % slot),
			"detail": "%s · %d 格 · 第 %d 回合 · %s行动 · %d/16 子到终点" % [
				mode_names[mode], int(g.get("cells", 40)), int(s.get("turn", 0)),
				TEAM_NAMES[team], int(s.get("finished", 0))],
			"time_text": "保存于 " + SaveStoreScript.time_text(float(rec.get("updated", 0.0))),
		})
	return out


func _capture_state() -> Dictionary:
	var piece_rows: Array = []
	var finished := 0
	for p in pieces:
		var fin := bool(p["finished"])
		if fin:
			finished += 1
		piece_rows.append({
			"t": int(p["team"]), "i": int(p["idx"]), "c": int(p["cell"]),
			"f": fin, "s": bool(p["shield"]),
			"l": int(p.get("lane", -1)), "ls": int(p.get("lslot", 0)),
			"j": int(p.get("jail", 0)),
			"st": int(p.get("stun", 0)),
		})
	var drop_rows: Array = []
	for ri in drops.keys():
		drop_rows.append({
			"r": int(ri),
			"kind": String(drops[ri].get("kind", "item")),
			"id": String(drops[ri].get("id", "item")),
		})
	var event_rows: Array = []
	for ri in event_cells.keys():
		event_rows.append({"r": int(ri), "id": String(event_cells[ri].get("id", ""))})
	return {
		"game": {
			"mode": game_mode, "ai_level": ai_level, "theme": theme_id,
			"cells": board_cells, "styles": char_styles.duplicate(),
			"rules": rules_enabled,
			"human_teams": human_teams.duplicate(),
			"active_teams": active_teams.duplicate(),
		},
		"summary": {
			"turn": turn_count, "team": current_team, "finished": finished,
			"winner": winner, "game_over": game_over,
		},
		"sections": {
			"turn": {
				"current_team": current_team, "turn_count": turn_count,
				"six_streak": six_streak, "last_dice": last_dice,
				"game_over": game_over, "winner": winner,
			},
			"teams": {
				"cards": cards.duplicate(true), "captures": captures.duplicate(),
				"rolls": rolls.duplicate(), "frozen": frozen.duplicate(),
				"boost_pending": boost_pending, "double_team": double_team,
				"skill_used": skill_used.duplicate(), "skill_boost": skill_boost.duplicate(),
				"skill_flag": skill_flag.duplicate(), "skill_locked": skill_locked.duplicate(),
				"passive_state": passive_state.duplicate(), "turn_stage": turn_stage,
			},
			"pieces": piece_rows,
			"board": {"drops": drop_rows, "events": event_rows,
				"wave": {"seen": _wave_seen.duplicate(), "round": _wave_round, "pending": _wave_pending},
				"craters": _thunder_crater_rows(),
				"thunder": {"round": _thunder_round, "pending": _thunder_pending}},
		},
	}


func _auto_save() -> void:
	if not match_started or _restoring or net_role == "guest":
		return
	if auto_mode or shot_path != "":
		return
	saves.write_auto(_capture_state())


func _manual_save() -> void:
	if not match_started:
		hud.show_item_toast("无法保存", "先创建一局再保存", Color("ff9f68"))
		return
	if net_role == "guest":
		hud.show_item_toast("无法保存", "客机不落存档，由房主统一保存", Color("ff9f68"))
		return
	# 手动存档由玩家自己挑槽位，0 号自动槽不出现在选择页里
	hud.show_save_slots(_save_records())


## 手动写入指定槽位（保持 fmt/extra 结构不变，由 SaveStore 负责）
func _write_manual_slot(slot: int) -> bool:
	return saves.write_slot(slot, _capture_state())


## 存档槽选择页回传的槽号：只接受 1..19，0 号自动槽永远不写
func _on_save_slot(slot: int) -> void:
	if slot < 1 or slot > SaveStoreScript.MAX_SLOTS - 1:
		return
	if not match_started:
		hud.hide_save_slots()
		hud.show_item_toast("无法保存", "先创建一局再保存", Color("ff9f68"))
		return
	if _write_manual_slot(slot):
		hud.hide_save_slots()
		_log("进度已保存到存档 %02d" % slot)
		hud.show_item_toast("保存成功", "已保存到 %02d 号槽" % slot, Color("8fe6ff"))
		hud.refresh_load(_save_records())
	else:
		hud.show_item_toast("保存失败", "写入存档文件失败", Color("ff5566"))


func _delete_slot(slot: int) -> void:
	if slot == 0:
		return
	saves.delete_slot(slot)
	hud.show_load(_save_records())


func _load_slot(slot: int) -> void:
	var rec: Dictionary = saves.read_slot(slot)
	if rec.is_empty():
		hud.show_load(_save_records())
		return
	_apply_save(rec)
	hud.hide_start()
	_log("已载入%s" % ("自动存档" if slot == 0 else "存档 %02d" % slot))


func _int_array(v: Variant, n: int, def: int) -> Array:
	var out: Array = []
	for i in n:
		out.append(def)
	if v is Array:
		for i in mini(n, v.size()):
			out[i] = int(v[i])
	return out


## 读档：对缺字段逐个给默认值，旧版本存档也能直接载入
func _apply_save(rec: Dictionary) -> void:
	var g: Dictionary = rec.get("game", {})
	var sec: Dictionary = rec.get("sections", {})
	_restoring = true
	if g.has("rules"):
		rules_enabled = bool(g["rules"])
	_start_match(
		clampi(int(g.get("mode", 0)), 0, 2),
		clampi(int(g.get("ai_level", 1)), 0, 2),
		String(g.get("theme", theme_id)),
		clampi(int(g.get("cells", 40)), 40, 64),
		g.get("styles", char_styles))
	var ht: Variant = g.get("human_teams", [])
	if ht is Array and not ht.is_empty():
		human_teams = []
		for t in ht:
			human_teams.append(clampi(int(t), 0, 3))
	var at: Variant = g.get("active_teams", [])
	if at is Array and not at.is_empty():
		active_teams = []
		for t in at:
			active_teams.append(clampi(int(t), 0, 3))

	# 棋子
	_apply_sections(sec)
	_restoring = false
	_update_all()
	if game_over and winner >= 0 and winner < 4:
		_show_victory_local(winner, false)
	else:
		_log("载入进度：第 %d 回合 · %s行动" % [turn_count, _team_display(current_team)])
		_maybe_ai_turn()


## 把存档/联机快照里的对局分区落到内存与场景上（不负责开局参数）
func _apply_sections(sec: Dictionary) -> void:
	var turn: Dictionary = sec.get("turn", {})
	var teams: Dictionary = sec.get("teams", {})
	var rows: Variant = sec.get("pieces", [])
	if rows is Array:
		for row in rows:
			if not (row is Dictionary):
				continue
			var t := int(row.get("t", -1))
			var i := int(row.get("i", -1))
			if t < 0 or t > 3 or i < 0 or i > 3:
				continue
			var idx := t * PIECES_PER_TEAM + i
			if idx >= pieces.size():
				continue
			var p: Dictionary = pieces[idx]
			p["cell"] = clampi(int(row.get("c", -1)), -1, FIELDS - 1)
			p["finished"] = bool(row.get("f", false))
			p["shield"] = bool(row.get("s", false))
			p["lane"] = clampi(int(row.get("l", -1)), -1, 3)
			p["lslot"] = clampi(int(row.get("ls", 0)), 0, PIECES_PER_TEAM)
			p["jail"] = clampi(int(row.get("j", 0)), 0, 9)
			p["stun"] = clampi(int(row.get("st", 0)), 0, 9)
			# 旧存档没有 lane 字段：按 finished 推断回本方通道并分配空槽
			if p["finished"] and int(p["lane"]) < 0:
				p["lane"] = int(p["team"])
				p["lslot"] = _free_goal_slot(int(p["team"]))
			p["finished"] = int(p["lane"]) == int(p["team"])

	# 队伍数据
	var card_rows: Variant = teams.get("cards", [])
	for t in 4:
		cards[t] = []
		if card_rows is Array and t < card_rows.size() and card_rows[t] is Array:
			for id in card_rows[t]:
				cards[t].append(String(id))
	captures = _int_array(teams.get("captures", []), 4, 0)
	rolls = _int_array(teams.get("rolls", []), 4, 0)
	frozen = _int_array(teams.get("frozen", []), 4, 0)
	boost_pending = int(teams.get("boost_pending", -1))
	double_team = int(teams.get("double_team", -1))
	skill_used = _int_array(teams.get("skill_used", []), 4, 0)
	skill_boost = _int_array(teams.get("skill_boost", []), 4, 0)
	skill_flag = _int_array(teams.get("skill_flag", []), 4, 0)
	skill_locked = _int_array(teams.get("skill_locked", []), 4, -1)
	passive_state = _int_array(teams.get("passive_state", []), 4, 0)
	turn_stage = clampi(int(teams.get("turn_stage", 0)), 0, 2)

	# 回合状态
	current_team = clampi(int(turn.get("current_team", 0)), 0, 3)
	turn_count = maxi(0, int(turn.get("turn_count", 0)))
	six_streak = maxi(0, int(turn.get("six_streak", 0)))
	last_dice = clampi(int(turn.get("last_dice", 0)), 0, 6)
	game_over = bool(turn.get("game_over", false))
	winner = int(turn.get("winner", -1))

	# 棋盘随机标记：签名未变就不重建，避免快照打断掉落动画
	var board: Dictionary = sec.get("board", {})
	var ring_path: Array = paths[0] if not paths.is_empty() else []
	var drop_rows: Variant = board.get("drops", [])
	var event_rows: Variant = board.get("events", [])
	var sig_parts: Array = []
	if drop_rows is Array:
		for row in drop_rows:
			if row is Dictionary:
				sig_parts.append("d%d:%s" % [int(row.get("r", -1)), String(row.get("kind", "item"))])
			else:
				sig_parts.append("d%d:item" % int(row))
	if event_rows is Array:
		for row in event_rows:
			if row is Dictionary:
				sig_parts.append("e%d:%s" % [int(row.get("r", -1)), String(row.get("id", ""))])
	sig_parts.sort()
	var sig := "|".join(sig_parts)
	if sig != _board_sig:
		_board_sig = sig
		arena.clear_random_marks()
		drops.clear()
		event_cells.clear()
		if drop_rows is Array:
			for row in drop_rows:
				var ri := -1
				var kind := "item"
				if row is Dictionary:
					ri = int(row.get("r", -1))
					kind = String(row.get("kind", "item"))
				else:
					ri = int(row)
				if ri < 0 or ri >= ring_path.size():
					continue
				# 旧存档/旧房主的弹簧空投点直接丢弃：弹簧已改为固定地形
				if kind == "spring":
					continue
				var col: Color = DROP_KIND_COLORS.get(kind, arena.theme_accent())
				var node: Node3D = arena.spawn_drop(_pt_pos(String(ring_path[ri])), col)
				_drop_seq += 1
				drops[ri] = {"node": node, "kind": kind, "id": kind, "seq": _drop_seq}
		if event_rows is Array:
			for row in event_rows:
				if not (row is Dictionary):
					continue
				var ri2 := int(row.get("r", -1))
				if ri2 < 0 or ri2 >= ring_path.size():
					continue
				var id := String(row.get("id", ""))
				var node2 := arena.spawn_event_cell(_pt_pos(String(ring_path[ri2])),
					_event_color(id), _event_symbol(id))
				_drop_seq += 1
				event_cells[ri2] = {"node": node2, "id": id, "seq": _drop_seq}
	var wave: Variant = board.get("wave", {})
	if wave is Dictionary:
		var seen: Variant = wave.get("seen", [])
		_wave_seen = seen.duplicate() if seen is Array else []
		_wave_round = clampi(int(wave.get("round", 0)), 0, DROP_ROUNDS - 1)
		_wave_pending = bool(wave.get("pending", false))
	var thunder: Variant = board.get("thunder", {})
	if thunder is Dictionary:
		_thunder_round = maxi(0, int(thunder.get("round", _thunder_round)))
		_thunder_pending = bool(thunder.get("pending", false))
	var crater_rows: Variant = board.get("craters", [])
	if crater_rows is Array:
		var want: Dictionary = {}
		for row in crater_rows:
			if row is Dictionary:
				var cri := int(row.get("r", -1))
				var crn := int(row.get("n", 0))
				if cri >= 0 and cri < ring_path.size() and crn > 0:
					want[cri] = crn
		# 客机/读档：只保留差异更新，避免重建整个棋盘
		for cri2 in thunder_craters.keys():
			if not want.has(cri2):
				arena.hide_crater(int(cri2))
		for cri3 in want.keys():
			if int(thunder_craters.get(cri3, -1)) != int(want[cri3]):
				arena.show_crater(int(cri3), int(want[cri3]))
		thunder_craters = want

	# 棋子外观与位置
	for p in pieces:
		var node: Node3D = p["node"]
		arena.remove_shield(node)
		if p["shield"]:
			arena.add_shield(node)
		# 禁锢标牌按值变化重建，避免每次快照都重建节点
		var jn := int(p.get("jail", 0))
		if int(node.get_meta("jail_n", 0)) != jn:
			arena.unjail_piece(node)
			if jn > 0:
				arena.jail_piece(node, jn)
		var sn := int(p.get("stun", 0))
		if int(node.get_meta("stun_n", 0)) != sn:
			arena.unstun_piece(node)
			if sn > 0:
				arena.stun_piece(node, sn)
		node.scale = Vector3.ONE
		if int(p.get("lane", -1)) >= 0:
			node.position = _goal_pos(int(p["lane"]), int(p.get("lslot", 1)))
		elif int(p["cell"]) >= 0:
			node.position = _piece_cell_pos(p)
		else:
			node.position = _pt_pos("HM%d_%d" % [p["team"] + 1, p["idx"] + 1])
		# 读档 / 快照恢复后按规范重置朝向：基地内朝圆心，场上朝前进方向
		_face_piece_default(p)

	busy = false
	awaiting_pick = false
	card_mode = ""
	card_stage = 0
	card_slot = -1
	card_self = -1
	_pick_pool = []
	arena.clear_marks()
	arena.clear_piece_marks()
	arena.clear_movable()
	arena.clear_selection()
	hud.hide_pick()
	if not game_over:
		hud.hide_win()
	hud.hide_roulette()
	hud.set_dice(0)


# ---------------------------------------------------------------- 局域网联机

func _lan_wire() -> void:
	if lan == null:
		return
	lan.rooms_changed.connect(func(rooms: Array): hud.set_lan_rooms(rooms))
	lan.status.connect(func(text: String, color: Color): hud.set_lan_status(text, color))
	lan.lobby_changed.connect(_on_lan_lobby)
	lan.guest_joined.connect(_on_lan_guest_joined)
	lan.guest_left.connect(_on_lan_guest_left)
	lan.match_started.connect(_on_lan_match_start)
	lan.state_received.connect(_on_lan_state)
	lan.intent_received.connect(_on_lan_intent)
	lan.fx_received.connect(_on_lan_fx)
	lan.log_received.connect(func(text: String): hud.log(text))
	lan.connected_to_host.connect(func(_info: Dictionary):
		hud.set_lan_status("已连上房主，正在同步对局…", Color("8fe6ff")))
	lan.link_lost.connect(_on_lan_link_lost)
	# 进入局域网界面就开始发现房间，不必先输房号触发一次
	hud.lan_opened.connect(func():
		if lan != null:
			lan.start_browse())
	hud.lan_closed.connect(func():
		if lan != null:
			lan.stop_browse())


func _lan_host_clicked(_name := "") -> void:
	if lan == null:
		return
	if lan.role == "host":
		hud.set_lan_hosting("房号 %s · %s:%d" % [lan.room_code, lan.local_ipv4(), lan.tcp_port])
		return
	var cfg := {
		"mode": 2, "theme": theme_id, "cells": board_cells,
		"styles": char_styles.duplicate(), "rules": rules_enabled,
		"host": player_name,
	}
	if lan.start_host(cfg, player_name):
		hud.set_lan_hosting("房号 %s · %s:%d" % [lan.room_code, lan.local_ipv4(), lan.tcp_port])
		hud.set_lan_status("房间已创建，等待玩家加入（房号 %s）" % lan.room_code, Color("8fe6ff"))
		hud.set_lan_lobby(lan.lobby_snapshot(), true, 0)
		print("LAN_HOST room=%s port=%d" % [lan.room_code, lan.tcp_port])


func _lan_join_clicked(ip: String, room: String) -> void:
	if lan == null:
		return
	# 调试/直连：只填了 IP 时把它当房主地址，房号留空由发现补齐
	if ip == "" and room.contains("."):
		ip = room
		room = ""
	if ip == "" and room == "":
		hud.set_lan_status("先选择一个附近房间，或填写房主 IP 与房号", Color("ffb86b"))
		return
	lan.join(ip, room, player_name)


func _lan_leave_clicked() -> void:
	if lan != null:
		lan.stop()
	net_role = ""
	if is_instance_valid(arena):
		arena.local_sfx_enabled = true
	match_started = false
	_apply_power_state()
	game_over = false
	busy = false
	hud.set_theme_locked(false)
	hud.set_lan_idle()
	hud.set_lan_status("已离开联机", Color(1, 1, 1, 0.55))
	hud.set_dice(0)
	hud.show_lan()


## 大厅快照：房主/客机共用同一份座位表，成员一入座立刻可见
func _on_lan_lobby(lb: Dictionary) -> void:
	if hud == null or match_started:
		return
	var is_host: bool = String(lb.get("role", lan.role if lan != null else "")) == "host"
	hud.set_lan_lobby(lb, is_host, int(lb.get("you", 0)))
	if _cli_lan_host:
		var parts: Array = []
		for st in lb.get("seats", []):
			parts.append("%d:%s%s" % [int(st.get("seat", 0)) + 1, String(st.get("name", "")),
				"*" if bool(st.get("ready", false)) else ""])
		print("LAN_LOBBY ", " | ".join(parts), " can_start=", bool(lb.get("can_start", false)))
	if is_host:
		hud.set_lan_hosting("房号 %s · %s:%d" % [lan.room_code, lan.local_ipv4(), lan.tcp_port])


func _on_lan_guest_joined(info: Dictionary) -> void:
	if net_role == "guest":
		return
	var nm := String(info.get("name", "玩家"))
	if bool(info.get("reconnect", false)):
		hud.show_item_toast("玩家回座", nm, Color("8fe6ff"))
		if match_started:
			lan.send_resume(int(info.get("seat", 1)), _net_payload())
	else:
		hud.show_item_toast("玩家加入", "%s 已入座 %d 号位" % [nm, int(info.get("seat", 1)) + 1], Color("8fe6ff"))
	_log("%s %s" % [nm, "回到房间" if bool(info.get("reconnect", false)) else "加入了房间"])
	# 联机自测：房主收到客机后自动开局，无需手动点开始
	if _cli_lan_host and not _cli_lan_nostart and not match_started:
		_lan_start_clicked()


## 房主点「开始对局」：按座位表组装人类队伍，空位 AI 补位
func _lan_start_clicked() -> void:
	if lan == null or lan.role != "host":
		return
	var humans: Array = [0]
	var act: Array = []
	for s in 4:
		if s == 0:
			act.append(0)
			continue
		var st: Dictionary = lan.seats[s] if s < lan.seats.size() else {}
		if bool(st.get("connected", false)):
			humans.append(s)
			act.append(s)
		elif bool(st.get("ai", true)):
			act.append(s)
	if act.is_empty():
		act = [0]
	net_role = "host"
	_start_match(2, 1, theme_id, board_cells, char_styles)
	human_teams = humans
	active_teams = act
	net_role = "host"
	hud.set_theme_locked(false)
	_net_dirty = false
	lan.start_match(_net_payload())
	hud.hide_start()
	_log("局域网对局开始 · %d 名玩家 · %d 席 AI" % [humans.size(), act.size() - humans.size()])
	hud.show_item_toast("联机开始", "你执红队 · %d 人 + %d AI" % [humans.size(), act.size() - humans.size()],
		TEAM_COLORS[0])
	if _selftest_lan_duel:
		_run_lan_duel_selftest_host()
	elif _lan_testplay > 0:
		_lan_testplay_loop()


## 双进程对决自测：两端各点自己的真实面板，验证红攻蓝守、蓝攻红守
func _run_lan_duel_selftest_host() -> void:
	_duel_force_game = "rps"
	await get_tree().create_timer(0.8).timeout
	var first: bool = await _duel_attack(pieces[0], pieces[4])
	await get_tree().create_timer(0.25).timeout
	var second: bool = await _duel_attack(pieces[4], pieces[0])
	await get_tree().create_timer(0.4).timeout
	var ok: bool = first and second and _lan_duel_prompts == ["attack", "defense"]
	_lan_duel_done = true
	print("SELFTEST_LAN_DUEL_HOST ", "OK" if ok else "FAIL", " prompts=", _lan_duel_prompts,
		" results=", [first, second])
	get_tree().quit(0 if ok else 1)


func _lan_duel_selftest_tick() -> void:
	if _lan_duel_done or not match_started:
		return
	if hud._duel_overlay.visible and not hud._duel_locked:
		var role := "defense" if hud._duel_defending else "attack"
		_lan_duel_prompts.append(role)
		print("LAN_DUEL_PROMPT ", net_role, " ", role)
		# 攻方石头、守方剪刀：修正后的标准规则应判攻方胜
		hud._choose_duel(0 if role == "attack" else 1)
	if net_role == "guest" and _lan_duel_prompts.size() >= 2 and not _duel_shown:
		var ok := _lan_duel_prompts == ["defense", "attack"]
		_lan_duel_done = true
		print("SELFTEST_LAN_DUEL_GUEST ", "OK" if ok else "FAIL", " prompts=", _lan_duel_prompts)
		get_tree().quit(0 if ok else 1)


## 联机自测：按回合轮流自动行动，打印两端状态签名用于对拍
func _lan_testplay_loop() -> void:
	var acts := 0
	# 联机自测时客机跟随房主一直行动到房主收尾，避免客机先达到次数后停手把房主卡在客机回合
	var guest_follow := _cli_lan_autoquit and net_role == "guest"
	while guest_follow or acts < _lan_testplay:
		await get_tree().create_timer(1.4).timeout
		if not match_started or game_over:
			break
		if awaiting_pick and not _pick_pool.is_empty():
			_on_piece_pressed(_pick_pool[0])
			acts += 1
			continue
		if card_mode == "" and _is_local_actor(current_team) and not busy:
			# 联机对拍也要覆盖技能：先发主动技能，再掷骰
			if _skill_available(current_team):
				await _use_skill(current_team)
			if not busy and _is_local_actor(current_team):
				_on_roll_pressed()
				acts += 1
	if _cli_lan_autoquit and not guest_follow:
		await get_tree().create_timer(1.0).timeout
		if lan != null:
			lan.stop()
		print("LAN_TEST_DONE ", net_role)
		get_tree().quit()


func _state_signature() -> String:
	var s := "t%d/%d:" % [turn_count, current_team]
	for p in pieces:
		s += "%d%s%s," % [int(p["cell"]), "F" if p["finished"] else "", "S" if p["shield"] else ""]
	return s.md5_text().substr(0, 10)


func _on_lan_guest_left(info: Dictionary) -> void:
	if net_role != "host":
		return
	var nm := String(info.get("name", "玩家"))
	var s := int(info.get("seat", 1))
	hud.show_item_toast("%s 断开" % nm, "%d 号座由 AI 接管，60 秒内可回座" % (s + 1), Color("ffb86b"))
	# 如果正好轮到他且停在选棋阶段，立刻替他走完，避免对局卡死
	if match_started and not game_over and current_team == s:
		if awaiting_pick and not _pick_pool.is_empty():
			var pick := int(_pick_pool[0])
			awaiting_pick = false
			_pick_pool = []
			_pick_options = []
			hud.hide_pick()
			arena.clear_piece_marks()
			arena.clear_marks()
			arena.clear_movable()
			await _move_piece(pick, pending_total)
		elif not busy:
			_maybe_ai_turn()


func _on_lan_match_start(payload: Dictionary) -> void:
	net_role = "guest"
	net_guest_team = int(lan.seat)
	if is_instance_valid(arena):
		arena.local_sfx_enabled = false
	_apply_net(payload)
	hud.hide_start()
	var seat_label: String = TEAM_NAMES[clampi(net_guest_team, 0, 3)]
	hud.show_item_toast("联机开始", "你执%s，等待轮到你行动" % seat_label,
		TEAM_COLORS[clampi(net_guest_team, 0, 3)])
	print("LAN_JOINED seat=", net_guest_team, " cells=", board_cells)
	if _lan_testplay > 0:
		_lan_testplay_loop()
	elif _cli_lan_autoquit and shot_path == "":
		await get_tree().create_timer(0.2).timeout
		get_tree().quit()


func _on_lan_state(payload: Dictionary) -> void:
	if net_role != "guest":
		return
	_apply_net(payload)


func _on_lan_intent(p: Dictionary) -> void:
	if net_role != "host":
		return
	var actor := int(p.get("seat", -1))
	# 对决出拳要抢在 busy 判定之前：攻守各自出拳，房主只负责收集与权威判定
	if String(p.get("a", "")) == "duel":
		var dv := int(p.get("v", p.get("pick", 0)))
		dv = _clamp_minigame(_duel_game, dv)
		if _duel_active and actor == _duel_team:
			_duel_pick = dv
			_duel_values[actor] = dv
		elif _duel_active and actor == _duel_target_team:
			_duel_defender_pick = dv
			_duel_values[actor] = dv
		return
	if current_team != actor or game_over or not match_started:
		return
	var a := String(p.get("a", ""))
	if a == "roll":
		if busy or awaiting_pick or card_mode != "":
			return
		_do_roll()
	elif a == "pick":
		# 出发/走子选择期间 busy 仍为 true，不能因此丢掉客机送来的选择
		if awaiting_pick or card_mode != "":
			_do_pick(int(p.get("i", -1)))
	elif a == "card":
		if card_mode == "":
			_do_card(int(p.get("s", -1)))
	elif a == "spin":
		# 客机轮盘：只有当前回合玩家能发；具体点数由房主抽取
		if roulette_open and not _roulette_spin_pending:
			_roulette_spin_pending = true
	elif a == "skill":
		# 客机只发意图，房主校验时机/次数后权威结算
		if card_mode == "":
			_use_skill(actor)


func _on_lan_link_lost(final: bool) -> void:
	if not final or net_role != "guest":
		return
	if _cli_lan_autoquit:
		print("LAN_TEST_DONE guest")
		get_tree().quit()
		return
	net_role = ""
	match_started = false
	_apply_power_state()
	game_over = false
	busy = false
	if is_instance_valid(arena):
		arena.local_sfx_enabled = true
	_duel_active = false
	_duel_local_team = -1
	_duel_shown = false
	hud.hide_duel()
	hud.set_theme_locked(false)
	hud.set_lan_idle()
	hud.show_lan()
	hud.set_lan_status("与房主的连接已断开，请重新加入", Color("ff6b6b"))


## 房主下行快照：对局分区 + 客机可操作项
func _net_payload() -> Dictionary:
	var st := _capture_state()
	var pick: Array = []
	for o in _pick_options:
		if not (o is Dictionary):
			continue
		var col: Color = o.get("color", Color.WHITE) if o.get("color") is Color else Color.WHITE
		pick.append({
			"index": int(o.get("index", -1)),
			"label": String(o.get("label", "")),
			"color": col.to_html(false),
			"dest": int(o.get("dest", 0)),
		})
	st["net"] = {
		"team": current_team, "awaiting": awaiting_pick, "card_mode": card_mode,
		"pick": pick, "hint": _net_pick_hint, "dice": last_dice, "busy": busy,
		"guest_team": net_guest_team, "stage": turn_stage,
		"skill_window": _skill_window,
		"skill_ready": _skill_available(current_team),
		"duel": {
			"active": _duel_active, "team": _duel_team,
			"target_team": _duel_target_team, "target_idx": _duel_target_idx,
			"until": _duel_until, "game": _duel_game,
			"prompt": String(MINIGAMES.get(_duel_game, {}).get("prompt", "")),
			"options": MINIGAMES.get(_duel_game, {}).get("options", []),
		},
	}
	# human_teams 里可能残留断线保留的座位，按当前实际托管状态下发真人座次
	var humans_now: Array = []
	for t in 4:
		if not _is_ai(t):
			humans_now.append(t)
	st["game"]["human_teams"] = humans_now
	return st


## 客机应用房主快照：只显示，不自行计算
func _apply_net(st: Dictionary) -> void:
	var g: Dictionary = st.get("game", {})
	# 规则开关跟随房主，双方看到的规则说明一致
	if g.has("rules"):
		rules_enabled = bool(g["rules"])
	var need_rebuild := (not match_started) or int(g.get("cells", board_cells)) != board_cells \
		or String(g.get("theme", theme_id)) != theme_id
	_restoring = true
	if need_rebuild:
		_start_match(2, 1, String(g.get("theme", theme_id)),
			clampi(int(g.get("cells", 40)), 40, 64), g.get("styles", char_styles))
		human_teams = [net_guest_team]
		net_role = "guest"
		hud.set_theme_locked(true)
	# 房主下发的真人座次（含房主自己），客机照此显示
	var humans_net: Variant = g.get("human_teams", null)
	if humans_net is Array:
		human_teams = []
		for t in humans_net:
			human_teams.append(int(t))
		if not (net_guest_team in human_teams):
			human_teams.append(net_guest_team)
	_refresh_rule_hint()
	var at: Variant = g.get("active_teams", [])
	if at is Array and not at.is_empty():
		active_teams = []
		for t in at:
			active_teams.append(clampi(int(t), 0, 3))
	_apply_sections(st.get("sections", {}))
	var net: Dictionary = st.get("net", {})
	current_team = clampi(int(net.get("team", current_team)), 0, 3)
	awaiting_pick = bool(net.get("awaiting", false))
	card_mode = String(net.get("card_mode", ""))
	_net_pick_hint = String(net.get("hint", ""))
	turn_stage = clampi(int(net.get("stage", turn_stage)), 0, 2)
	_skill_window = bool(net.get("skill_window", false))
	_pick_pool = []
	_pick_options = []
	var opts: Array = []
	var pick_nodes: Array = []
	var pick_dests: Array = []
	for o in net.get("pick", []):
		if not (o is Dictionary):
			continue
		var idx := int(o.get("index", -1))
		if idx < 0 or idx >= pieces.size():
			continue
		var p: Dictionary = pieces[idx]
		# 普通走子只列当前队；冰冻/窃取是队伍目标，必须保留对手队伍选项。
		var team_target_card := card_mode == "freeze" or card_mode == "steal"
		if int(p["team"]) != current_team and not team_target_card:
			continue
		_pick_pool.append(idx)
		var col := Color.from_string(String(o.get("color", "")), TEAM_COLORS[0])
		opts.append({"index": idx, "label": String(o.get("label", "")), "color": col,
			"dest": int(o.get("dest", 0))})
		pick_nodes.append(p["node"])
		pick_dests.append(_pt_pos(_path_point(current_team, int(o.get("dest", 0)))))
	_pick_options = opts
	# 对决：攻守任一方是本机座位，都弹出对应身份的出拳面板
	var duel: Dictionary = net.get("duel", {})
	var atk_team := clampi(int(duel.get("team", 0)), 0, 3)
	var def_team := clampi(int(duel.get("target_team", 0)), 0, 3)
	var dactive := bool(duel.get("active", false)) \
		and (net_guest_team == atk_team or net_guest_team == def_team)
	if dactive:
		var involved := net_guest_team == atk_team or net_guest_team == def_team
		if involved and not _duel_shown:
			_duel_shown = true
			_duel_game = String(duel.get("game", "rps"))
			# 两台设备的 Time ticks 不同源，不下发绝对时间；每次新对决本地计时
			hud.show_minigame(_duel_game, atk_team, def_team,
				clampi(int(duel.get("target_idx", 0)), 0, 3), 6.0, net_guest_team)
		elif not involved and _duel_shown:
			_duel_shown = false
			hud.hide_duel()
	elif _duel_shown:
		_duel_shown = false
		hud.hide_duel()
	var guest_can_pick := current_team == net_guest_team and not opts.is_empty()
	if guest_can_pick:
		hud.show_pick(opts, _net_pick_hint)
	else:
		_cancel_piece_pointer(false)
		hud.hide_pick()
	# 客机补绘“当前行动棋子”的头顶箭头与落点；非走子选择状态及时清理，避免标记残留到别队
	if guest_can_pick and awaiting_pick and card_mode == "" and not pick_nodes.is_empty():
		var sig := "%d|%s|%s" % [current_team, _net_pick_hint, str(_pick_pool)]
		if sig != _pick_fx_sig:
			_pick_fx_sig = sig
			arena.show_movable(pick_nodes, TEAM_COLORS[current_team])
			arena.mark_tiles(pick_dests, TEAM_COLORS[current_team])
	elif _pick_fx_sig != "":
		_pick_fx_sig = ""
		arena.clear_movable()
		arena.clear_marks()
	_restoring = false
	hud.set_dice(int(net.get("dice", 0)))
	_update_all()
	if game_over and winner >= 0 and winner < 4:
		_show_victory_local(winner, false)


func _process(delta: float) -> void:
	if _cine_active:
		_cine_advance(delta)
	elif camera != null and _camera_input_allowed():
		# 方向键 / 手柄方向键 = 双指拖动：按住时按帧连续平移相机锚点
		var pan := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
		if pan != Vector2.ZERO:
			_pan_camera_by_pixels(pan * CAM_KEY_PAN_SPEED * delta)
			_update_camera()
	if not _piece_press.is_empty():
		if not awaiting_pick or card_mode != "" or not match_started or game_over:
			_cancel_piece_pointer(false)
		elif _piece_preview_idx < 0 and Time.get_ticks_msec() - int(_piece_press.get("started", 0)) >= PIECE_LONG_PRESS_MS:
			_show_piece_preview(int(_piece_press.get("idx", -1)))
	if _selftest_lan_duel:
		_lan_duel_selftest_tick()
	if net_role != "host" or lan == null or not _net_dirty or _net_hold:
		return
	var now := Time.get_ticks_msec()
	if now - _net_push_ms < 120:
		return
	_net_push_ms = now
	_net_dirty = false
	lan.send_state(_net_payload())


## 立即推送一次状态（对决等需要即时同步的场合）
func _net_push_now() -> void:
	if net_role != "host" or lan == null:
		return
	_net_push_ms = Time.get_ticks_msec()
	_net_dirty = false
	lan.send_state(_net_payload())


## 房主 → 客机的过程演出；只走表现，不改变权威状态
func _net_fx(kind: String, data: Dictionary) -> void:
	if net_role == "host" and lan != null:
		lan.send_fx(kind, data)


## 音频镜像统一出口：所有音效/语音都带自适应序号，客机按 (epoch, seq) 去重。
## 客机重连或中途加入时不会重播旧声；房主换房后 epoch 变化会重置序号。
func _lan_audio_send(kind: String, data: Dictionary) -> void:
	if net_role != "host" or lan == null or not lan.is_guest_connected():
		return
	_lan_sfx_seq += 1
	data["epoch"] = lan.iid
	data["seq"] = _lan_sfx_seq
	_net_fx(kind, data)


func _on_arena_sfx_played(kind: String, vol_db: float, pitch: float) -> void:
	if net_role != "host" or lan == null:
		return
	# 胜负音效按各端自己的视角播放，不镜像，避免客机听成“自己赢了”
	if Arena.LOCAL_ONLY_SFX.has(kind):
		return
	_lan_audio_send("sfx", {"k": kind, "v": vol_db, "p": pitch})
	if OS.get_cmdline_user_args().has("--lan-audio-log"):
		print("LAN_AUDIO_TX sfx ", kind, " vol=", vol_db, " pitch=", pitch, " seq=", _lan_sfx_seq)


func _on_arena_voice_played(style: int, event: String, vol_db: float) -> void:
	if net_role != "host" or lan == null:
		return
	_lan_audio_send("voice", {"s": style, "e": event, "v": vol_db})
	if OS.get_cmdline_user_args().has("--lan-audio-log"):
		print("LAN_AUDIO_TX voice style=", style, " event=", event, " seq=", _lan_sfx_seq)


func _lan_audio_accept(d: Dictionary) -> bool:
	var sq := int(d.get("seq", -1))
	if sq < 0:
		return true
	var ep := String(d.get("epoch", ""))
	if ep != _lan_in_sfx_epoch:
		_lan_in_sfx_epoch = ep
		_lan_in_sfx_seq = -1
	if sq <= _lan_in_sfx_seq:
		return false
	_lan_in_sfx_seq = sq
	return true


## 客机回放房主用独立播放器播的短音效（骰子/不能走/空投）
func _lan_play_file(key: String, vol_db: float) -> void:
	var path := String(LAN_AUDIO_FILES.get(key, ""))
	if path == "":
		return
	var p: AudioStreamPlayer = _lan_file_players.get(key, null)
	if p == null or not is_instance_valid(p):
		p = _make_player(path, vol_db)
		p.name = "LanSfx_" + key
		_lan_file_players[key] = p
	p.volume_db = vol_db
	if _sfx_on:
		p.play()


## 棋子每次移动后同步一次落点，客机据此补间，而不是等最终快照瞬移
func _net_piece_sync(p: Dictionary) -> void:
	if net_role != "host" or lan == null:
		return
	lan.send_fx("hop", {
		"i": int(p["team"]) * PIECES_PER_TEAM + int(p["idx"]),
		"cell": int(p.get("cell", -1)),
		"lane": int(p.get("lane", -1)),
		"lslot": int(p.get("lslot", 0)),
		"fin": bool(p.get("finished", false)),
	})


func _toast(title: String, desc: String, color: Color) -> void:
	hud.show_item_toast(title, desc, color)
	_net_fx("toast", {"title": title, "desc": desc, "color": color.to_html(false)})


func _event_banner(title: String, desc: String, color: Color) -> void:
	if _shot_suppress_banner:
		return
	hud.show_event(title, desc, color)
	_net_fx("event", {"title": title, "desc": desc, "color": color.to_html(false)})


## 客机收到房主演出：只操作本地表现层，不参与任何判定
func _on_lan_fx(kind: String, d: Dictionary) -> void:
	if net_role != "guest":
		return
	if _lan_testplay > 0:
		print("LAN_FX ", kind)
	match kind:
		"sfx":
			if not _lan_audio_accept(d):
				return
			arena.fx_sound_remote(String(d.get("k", "")), float(d.get("v", 0.0)),
				float(d.get("p", 1.0)))
			if OS.get_cmdline_user_args().has("--lan-audio-log"):
				print("LAN_AUDIO_RX sfx ", String(d.get("k", "")), " seq=", int(d.get("seq", -1)))
		"voice":
			if not _lan_audio_accept(d):
				return
			arena.play_voice_remote(int(d.get("s", 0)), String(d.get("e", "skill")),
				float(d.get("v", -3.0)))
			if OS.get_cmdline_user_args().has("--lan-audio-log"):
				print("LAN_AUDIO_RX voice style=", int(d.get("s", 0)), " event=",
					String(d.get("e", "skill")), " seq=", int(d.get("seq", -1)))
		"sfx_file":
			if not _lan_audio_accept(d):
				return
			_lan_play_file(String(d.get("k", "")), float(d.get("v", 0.0)))
			if OS.get_cmdline_user_args().has("--lan-audio-log"):
				print("LAN_AUDIO_RX file ", String(d.get("k", "")), " seq=", int(d.get("seq", -1)))
		"dice":
			var raw := clampi(int(d.get("raw", 0)), 0, 6)
			var total := clampi(int(d.get("total", raw)), 0, 12)
			last_dice = raw
			pending_total = total
			hud.set_dice(raw, total)
			arena.roll_dice(raw)
		"move":
			var mi := int(d.get("i", -1))
			if mi >= 0 and mi < pieces.size():
				arena.select_piece(pieces[mi]["node"])
		"hop":
			var gi := int(d.get("i", -1))
			if gi < 0 or gi >= pieces.size():
				return
			var p: Dictionary = pieces[gi]
			p["cell"] = int(d.get("cell", -1))
			p["lane"] = int(d.get("lane", -1))
			p["lslot"] = int(d.get("lslot", 0))
			p["finished"] = bool(d.get("fin", false))
			var to := Vector3.ZERO
			if int(p["lane"]) >= 0:
				to = _goal_pos(int(p["lane"]), int(p["lslot"]))
			elif int(p["cell"]) >= 0:
				to = _piece_cell_pos(p)
			else:
				to = _pt_pos("HM%d_%d" % [int(p["team"]) + 1, int(p["idx"]) + 1])
			var node: Node3D = p["node"]
			# 先朝移动方向（后退事件即为背身），落定后再回默认朝向
			arena.piece_face_dir(node, to - node.position)
			var tw := create_tween()
			tw.set_trans(Tween.TRANS_SINE)
			tw.tween_property(node, "position", to, 0.18)
			tw.tween_callback(_face_piece_default.bind(p))
		"skill":
			var st := int(d.get("style", 0))
			var tn := int(d.get("team", 0))
			var sli := _lead_piece(tn)
			if sli >= 0:
				var sp: Dictionary = pieces[sli]
				arena.piece_skill(sp["node"], st % 2)
				arena.skill_burst(sp["node"].position, st)
			hud.show_item_toast(String(d.get("name", "技能")), String(d.get("desc", "")),
				SkillKitScript.color(st))
		"toast":
			hud.show_item_toast(String(d.get("title", "")), String(d.get("desc", "")),
				Color.from_string(String(d.get("color", "")), Color.WHITE))
		"event":
			hud.show_event(String(d.get("title", "")), String(d.get("desc", "")),
				Color.from_string(String(d.get("color", "")), Color.WHITE))
		"roulette":
			var segs: Array = []
			for s in d.get("segs", []):
				if s is Dictionary:
					segs.append({
						"label": String(s.get("label", "?")),
						"color": Color.from_string(String(s.get("color", "")), Color.WHITE),
					})
			if not segs.is_empty():
				var actor := int(d.get("actor", -1))
				var aname: String = TEAM_NAMES[clampi(actor, 0, 3)] if actor >= 0 else "对手"
				# 只有当前回合座位（客机自己）可点，另一端纯展示
				var can := actor == net_guest_team
				hud.show_roulette(segs, String(d.get("kind", "item")), can, aname)
				if not can:
					hud.lock_roulette("等待 %s 转动命运之轮…" % aname)
		"roulette_result":
			# 与房主对齐起播：收到结果后按同一起播延迟起转。
			# 不能用绝对 ticks：两个进程各自从启动计时，时间戳不同源（会等成几十秒）。
			var wait_ms := int(d.get("delay", 260))
			if wait_ms > 0:
				await get_tree().create_timer(float(wait_ms) / 1000.0).timeout
			hud.spin_roulette(int(d.get("idx", 0)))
		"roulette_hide":
			# 旋转中不硬切，等亮相播完再收，避免把刚起播的动画吞掉
			hud.request_hide_roulette()
		"capture":
			_shake(0.22, 9.0)
			hud.screen_flash(Color.from_string(String(d.get("color", "")), Color.WHITE), 0.2)
		"duel_result":
			# 只有本轮已弹出面板的攻守参与者会展示结果，其他座位不受影响
			hud.minigame_result(
				String(d.get("game", "rps")),
				String(d.get("atk_txt", str(d.get("atk", 0)))),
				String(d.get("def_txt", str(d.get("def", 0)))),
				bool(d.get("win", false)),
				int(d.get("roll", 0)))
		"drop_batch":
			var rows: Variant = d.get("drops", [])
			if rows is Array:
				for i in rows.size():
					var row: Dictionary = rows[i]
					var ri := int(row.get("r", -1))
					var mkind := String(row.get("kind", "item"))
					var eid := String(row.get("id", mkind))
					if ri < 0 or ri >= FIELDS:
						continue
					if mkind == "event" and not event_cells.has(ri):
						var node := arena.spawn_event_cell(_pt_pos(paths[0][ri]), _event_color(eid), _event_symbol(eid))
						_drop_seq += 1
						event_cells[ri] = {"node": node, "id": eid, "seq": _drop_seq}
					elif mkind != "event" and mkind != "spring" and not drops.has(ri):
						var col: Color = DROP_KIND_COLORS.get(mkind, arena.theme_accent())
						var node2: Node3D = arena.spawn_drop(_pt_pos(paths[0][ri]), col)
						_drop_seq += 1
						drops[ri] = {"node": node2, "kind": mkind, "id": mkind, "seq": _drop_seq}
					var info: Dictionary = {}
					if mkind == "event":
						info = event_cells.get(ri, {})
					else:
						info = drops.get(ri, {})
					if info.has("node"):
						arena.drop_in(info["node"], 0.1 * float(i))
				_board_sig = _mark_sig()
		"weather":
			var wid := String(d.get("id", ""))
			if wid != "":
				await _weather_present(wid)
				var moves: Variant = d.get("moves", [])
				if moves is Array:
					await _weather_apply_moves(moves)
		"thunder":
			var strikes: Variant = d.get("strikes", [])
			if strikes is Array:
				await _thunder_play(strikes)
		"smite":
			# 天罚：客机只播演出；目标棋子回基地由随后的状态快照同步
			var si := int(d.get("i", -1))
			var skind := String(d.get("kind", "god_hand"))
			if si >= 0 and si < pieces.size():
				var sp: Dictionary = pieces[si]
				var spos: Vector3 = sp["node"].position
				# 天罚音效由房主的 event_fx/smite_fx 统一镜像，这里只走视觉
				arena.smite_fx(skind, spos, _event_color(skind))
				await get_tree().create_timer(0.62).timeout
				arena.piece_soul(spos, _pt_pos("HM%d_%d" % [int(sp["team"]) + 1, int(sp["idx"]) + 1]),
					TEAM_COLORS[int(sp["team"])])
		"victory":
			_show_victory_local(int(d.get("team", 0)))
		"block":
			# 客机只补一次破盾表现，房主那边已经播过；不会再触发第二次吃子
			var bi := int(d.get("i", -1))
			if bi >= 0 and bi < pieces.size():
				arena.pulse(pieces[bi]["node"].position, Color.from_string(String(d.get("color", "")), Color("8fe6ff")))


# ---------------------------------------------------------------- 对局管理

## 存档自测：写入 → 打乱内存 → 读回 → 校验（headless 可跑）
func _run_save_selftest() -> void:
	_start_match(0, 1, theme_id, board_cells, char_styles)
	pieces[0]["cell"] = 5
	pieces[1]["cell"] = 9
	pieces[1]["shield"] = true
	pieces[2]["finished"] = true
	cards[0] = ["boost", "warp"]
	captures = [2, 1, 0, 3]
	current_team = 2
	turn_count = 7
	var auto_ok: bool = saves.write_auto(_capture_state())
	var slot: int = saves.next_manual_slot()
	var man_ok: bool = saves.write_slot(slot, _capture_state())
	for p in pieces:
		p["cell"] = -1
		p["finished"] = false
		p["shield"] = false
	cards = [[], [], [], []]
	captures = [0, 0, 0, 0]
	current_team = 0
	turn_count = 0
	var rec: Dictionary = saves.read_slot(slot)
	_apply_save(rec)
	var ok: bool = int(pieces[0]["cell"]) == 5 and int(pieces[1]["cell"]) == 9 \
		and bool(pieces[1]["shield"]) and bool(pieces[2]["finished"]) \
		and cards[0].size() == 2 and String(cards[0][0]) == "boost" \
		and captures[0] == 2 and current_team == 2 and turn_count == 7 \
		and int(rec.get("fmt", 0)) == SaveStoreScript.FMT
	print("SELFTEST ", "OK" if ok else "FAIL", " auto=", auto_ok, " manual=", man_ok,
		" slots=", saves.count(), " cell=", int(pieces[0]["cell"]),
		" team=", current_team, " turn=", turn_count)
	saves.delete_slot(slot)
	saves.delete_slot(0)
	get_tree().quit()


## 换位自测：占位试算 + 实际占用格断言（需要真实 paths，故先开局）
func _run_swap_selftest() -> void:
	_start_match(0, 1, "cozy", board_cells, char_styles)
	var all_ok := true
	# 1. 环道 ↔ 环道：索引按各自路径换算，落点是对方的实际占用格
	var a1 := {"team": 0, "idx": 0, "cell": 5, "lane": -1, "lslot": 0}
	var b1 := {"team": 1, "idx": 0, "cell": 22, "lane": -1, "lslot": 0}
	var r1 := _swap_plan(a1, b1)
	var ok1: bool = String(r1["mode"]) == "full" \
		and int(r1["a"]["lane"]) == -1 and int(r1["b"]["lane"]) == -1 \
		and _same_tile(0, int(r1["a"]["cell"]), 1, 22) \
		and _same_tile(1, int(r1["b"]["cell"]), 0, 5)
	all_ok = _report_swap_case("plain", ok1) and all_ok
	# 2. 对方在自己通道：只能把对方拽出到我这格（实际占用格）
	var a2 := {"team": 0, "idx": 0, "cell": 12, "lane": -1, "lslot": 0}
	var b2 := {"team": 1, "idx": 0, "cell": 39, "lane": 1, "lslot": 2}
	var r2 := _swap_plan(a2, b2)
	var ok2: bool = String(r2["mode"]) == "pull" \
		and int(r2["a"]["cell"]) == 12 and int(r2["a"]["lane"]) == -1 \
		and int(r2["b"]["lane"]) == -1 and _same_tile(1, int(r2["b"]["cell"]), 0, 12)
	all_ok = _report_swap_case("enemy_lane", ok2) and all_ok
	# 3. 对方在我方通道：双方都能落到合法占位，真换
	var a3 := {"team": 0, "idx": 0, "cell": 12, "lane": -1, "lslot": 0}
	var b3 := {"team": 1, "idx": 0, "cell": 30, "lane": 0, "lslot": 3}
	var r3 := _swap_plan(a3, b3)
	var ok3: bool = String(r3["mode"]) == "full" \
		and int(r3["a"]["cell"]) == 30 and int(r3["a"]["lane"]) == 0 and int(r3["a"]["lslot"]) == 3 \
		and int(r3["b"]["lane"]) == -1 and _same_tile(1, int(r3["b"]["cell"]), 0, 12)
	all_ok = _report_swap_case("my_lane", ok3) and all_ok
	# 4. 我方在对方通道：真换，我方回环道（实际占用格）、对方回自己的通道
	var a4 := {"team": 0, "idx": 0, "cell": 30, "lane": 1, "lslot": 1}
	var b4 := {"team": 1, "idx": 0, "cell": 12, "lane": -1, "lslot": 0}
	var r4 := _swap_plan(a4, b4)
	var ok4: bool = String(r4["mode"]) == "full" \
		and int(r4["a"]["lane"]) == -1 and _same_tile(0, int(r4["a"]["cell"]), 1, 12) \
		and int(r4["b"]["cell"]) == 30 and int(r4["b"]["lane"]) == 1 and int(r4["b"]["lslot"]) == 1
	all_ok = _report_swap_case("other_lane", ok4) and all_ok
	# 5. 用户实测场景：红队出基地后的 1 号位，黄队在我方终点通道前 6-7 格
	#    期望：两枚落在对方的实际占用格，而不是「各走一段」
	var red_ring := 32  # 我方终点通道（39）前 7 格的物理环位
	var yellow_cell := _swap_target_cell(0, red_ring, 3)
	var a5 := {"team": 0, "idx": 0, "cell": 1, "lane": -1, "lslot": 0}
	var b5 := {"team": 3, "idx": 0, "cell": yellow_cell, "lane": -1, "lslot": 0}
	var r5 := _swap_plan(a5, b5)
	var ok5: bool = String(r5["mode"]) == "full" and yellow_cell >= 0 \
		and _same_tile(0, int(r5["a"]["cell"]), 3, yellow_cell) \
		and _same_tile(3, int(r5["b"]["cell"]), 0, 1)
	all_ok = _report_swap_case("user_case", ok5) and all_ok
	# 6. 降级：对方待在自己的终点通道里（不可进入）→ 只把对方拽出，我方不动，
	#    不能出现「双方各走一段」
	var a6 := {"team": 0, "idx": 0, "cell": 20, "lane": -1, "lslot": 0}
	var b6 := {"team": 3, "idx": 0, "cell": 39, "lane": 3, "lslot": 2}
	var r6 := _swap_plan(a6, b6)
	var ok6: bool = String(r6["mode"]) == "pull" \
		and int(r6["a"]["cell"]) == 20 and int(r6["a"]["lane"]) == -1 \
		and int(r6["b"]["lane"]) == -1 and _same_tile(3, int(r6["b"]["cell"]), 0, 20)
	all_ok = _report_swap_case("enemy_in_own_lane", ok6) and all_ok
	# 7. 双方各在自己的通道：谁也进不去 → 不移动，战报说明失败
	var a7 := {"team": 0, "idx": 0, "cell": 39, "lane": 0, "lslot": 0}
	var b7 := {"team": 1, "idx": 0, "cell": 39, "lane": 1, "lslot": 0}
	var r7 := _swap_plan(a7, b7)
	var ok7: bool = String(r7["mode"]) == "none"
	all_ok = _report_swap_case("both_in_lanes", ok7) and all_ok
	# 8. 真实结算：换位把我方棋子送到终点入口格（cell=FIELDS-1），
	#    必须判定进入终点通道并触发胜利，不能停在入口格导致后续无法走棋。
	var goal_i := -1
	var goal_j := -1
	for j in range(0, FIELDS):
		var sb := {"team": 1, "idx": 0, "cell": j, "lane": -1, "lslot": 0}
		for i in range(0, FIELDS - 1):
			var sa := {"team": 0, "idx": 0, "cell": i, "lane": -1, "lslot": 0}
			var rp := _swap_plan(sa, sb)
			if String(rp["mode"]) == "full" and int(rp["a"]["lane"]) < 0 \
					and int(rp["a"]["cell"]) == FIELDS - 1:
				goal_i = i
				goal_j = j
				break
		if goal_i >= 0:
			break
	var ok8 := false
	if goal_i >= 0 and goal_j >= 0:
		game_over = false
		winner = -1
		human_teams = [0, 1, 2, 3]
		current_team = 0
		turn_stage = 0
		busy = false
		awaiting_pick = false
		card_mode = ""
		var mine: Dictionary = pieces[0]
		var foe: Dictionary = pieces[4]
		mine["cell"] = goal_i
		mine["lane"] = -1
		mine["lslot"] = 0
		mine["finished"] = false
		foe["cell"] = goal_j
		foe["lane"] = -1
		foe["lslot"] = 0
		foe["finished"] = false
		for k in range(1, PIECES_PER_TEAM):
			var q: Dictionary = pieces[k]
			q["lane"] = 0
			q["lslot"] = k
			q["cell"] = FIELDS - 1
			q["finished"] = true
			q["node"].position = _piece_cell_pos(q)
		mine["node"].position = _piece_cell_pos(mine)
		foe["node"].position = _piece_cell_pos(foe)
		cards[0] = ["swap"]
		card_slot = 0
		card_mode = "swap"
		card_stage = 1
		card_self = 0
		await _apply_card(4)
		ok8 = game_over and winner == 0 and int(mine["lane"]) == 0 and bool(mine["finished"])
		print("SWAP_GOAL_FINISH from=", goal_i, " swap_with=", goal_j,
			" cell=", int(mine["cell"]), " lane=", int(mine["lane"]),
			" finished=", bool(mine["finished"]), " game_over=", game_over, " winner=", winner)
	all_ok = _report_swap_case("goalfinish", ok8) and all_ok
	if not all_ok:
		push_error("SWAP_SELFTEST FAIL")
	print("SWAP_SELFTEST ", "OK" if all_ok else "FAIL")
	get_tree().quit()


## 两个(队伍,索引)是否指向同一块实际格子
func _same_tile(t1: int, c1: int, t2: int, c2: int) -> bool:
	if t1 < 0 or t2 < 0 or t1 >= paths.size() or t2 >= paths.size():
		return false
	if c1 < 0 or c2 < 0 or c1 >= paths[t1].size() or c2 >= paths[t2].size():
		return false
	return String(paths[t1][c1]) == String(paths[t2][c2])


func _report_swap_case(case_name: String, ok: bool) -> bool:
	print("SWAP_CASE ", case_name, " ", "OK" if ok else "FAIL")
	if not ok:
		push_error("SWAP_CASE %s FAIL" % case_name)
	return ok


## 道具权重自测：验证 ITEM_WEIGHTS 同时作用于「道具卡抽取」和「道具轮盘 8 格」
func _run_items_selftest() -> void:
	var ok := true
	ok = _report_item_case("weight_values",
		is_equal_approx(_item_weight("swap"), 0.4) \
		and is_equal_approx(_item_weight("teleport"), 0.4) \
		and is_equal_approx(_item_weight("boost"), 1.0)) and ok
	theme_id = "cozy"
	var pool: Array = ITEM_POOL.duplicate()
	pool.append(String(THEME_ITEM.get(theme_id, "")))
	var n := 20000
	var cnt := {}
	for _i in n:
		var id := _weighted_item_pick(pool)
		cnt[id] = int(cnt.get(id, 0)) + 1
	var swap_rate := float(cnt.get("swap", 0)) / float(n)
	var tele_rate := float(cnt.get("teleport", 0)) / float(n)
	var boost_rate := float(cnt.get("boost", 0)) / float(n)
	# 权重 0.4 / 总量 10.8 ≈ 3.70%；普通道具 1 / 10.8 ≈ 9.26%
	ok = _report_item_case("card_swap", swap_rate > 0.025 and swap_rate < 0.050) and ok
	ok = _report_item_case("card_teleport", tele_rate > 0.025 and tele_rate < 0.050) and ok
	ok = _report_item_case("card_normal", boost_rate > 0.080 and boost_rate < 0.110) and ok
	# 轮盘：每次 8 格互不相同；换位/传送进入轮盘的概率约 39%
	var rounds := 2000
	var seg_ok := true
	var swap_in := 0
	var tele_in := 0
	for _i in rounds:
		var segs: Array = _build_roulette_segments("item")
		if segs.size() != 8:
			seg_ok = false
			break
		var seen := {}
		for s in segs:
			var sid := String(s.get("id", ""))
			if seen.has(sid):
				seg_ok = false
			seen[sid] = true
		if seen.has("swap"):
			swap_in += 1
		if seen.has("teleport"):
			tele_in += 1
	var inc_swap := float(swap_in) / float(rounds)
	var inc_tele := float(tele_in) / float(rounds)
	ok = _report_item_case("roulette_unique_8", seg_ok) and ok
	ok = _report_item_case("roulette_swap_in", inc_swap > 0.28 and inc_swap < 0.52) and ok
	ok = _report_item_case("roulette_teleport_in", inc_tele > 0.28 and inc_tele < 0.52) and ok
	print("SELFTEST_ITEMS card swap=%.3f teleport=%.3f normal=%.3f wheel_in swap=%.3f teleport=%.3f" % [
		swap_rate, tele_rate, boost_rate, inc_swap, inc_tele])
	print("SELFTEST_ITEMS ", "OK" if ok else "FAIL")
	if not ok:
		push_error("SELFTEST_ITEMS FAIL")
	get_tree().quit()


func _report_item_case(case_name: String, ok: bool) -> bool:
	print("ITEM_CASE ", case_name, " ", "OK" if ok else "FAIL")
	if not ok:
		push_error("ITEM_CASE %s FAIL" % case_name)
	return ok


## 手动选槽自测：验证任意槽可写、自动槽 0 不被手动占用、多槽互不影响
func _run_save_slots_selftest() -> void:
	_start_match(0, 1, theme_id, board_cells, char_styles)
	for s in [0, 3, 4]:
		saves.delete_slot(s)
	var ok_auto: bool = saves.write_auto(_capture_state())
	var ok_man: bool = saves.write_slot(3, _capture_state())
	var kind3 := String(saves.read_slot(3).get("kind", ""))
	var kind0 := String(saves.read_slot(0).get("kind", ""))
	var ok_pick: bool = saves.exists(3) and saves.exists(0) \
		and kind3 == "manual" and kind0 == "auto"
	# 再存 4 号，3 号必须还在：证明可选任意槽且互不覆盖
	saves.write_slot(4, _capture_state())
	var ok_both: bool = saves.exists(3) and saves.exists(4) \
		and String(saves.read_slot(4).get("kind", "")) == "manual"
	# 自动存档必须落在 0 号，不能跑去手动槽
	var ok: bool = ok_auto and ok_man and ok_pick and ok_both
	print("SELFTEST_SLOTS ", "OK" if ok else "FAIL", " auto=", ok_auto, " manual=", ok_man,
		" slot3=", kind3, " slot0=", kind0, " both=", ok_both)
	for s in [0, 3, 4]:
		saves.delete_slot(s)
	get_tree().quit()


## 对决自测：强制胜/负两条路径，验证失败退回吃棋前格、胜利才真正吃子
func _run_duel_selftest() -> void:
	_start_match(0, 1, theme_id, board_cells, char_styles)
	_duel_force_game = "rps"
	duel_enabled = true
	var atk: Dictionary = pieces[0]
	var def: Dictionary = pieces[4]
	var red_cell := -1
	var blue_cell := -1
	for i in range(2, FIELDS):
		if _is_safe_cell(i):
			continue
		var pt: Vector3 = _pt_pos(_path_point(0, i))
		for j in FIELDS:
			if _pt_pos(_path_point(1, j)) == pt:
				red_cell = i
				blue_cell = j
				break
		if red_cell >= 0:
			break
	var ok_pos: bool = red_cell >= 2 and blue_cell >= 0
	# 强制失败：攻击方退回 from_cell，守方原地
	_duel_force = 2
	atk["cell"] = red_cell
	def["cell"] = blue_cell
	await _resolve_capture(atk, red_cell - 1)
	var ok_lose: bool = int(atk["cell"]) == red_cell - 1 and int(def["cell"]) == blue_cell
	# 强制胜利：守方回基地
	_duel_force = 1
	atk["cell"] = red_cell
	def["cell"] = blue_cell
	await _resolve_capture(atk, red_cell - 1)
	var ok_win: bool = int(def["cell"]) == -1 and int(atk["cell"]) == red_cell
	_duel_force = 0

	# AI 攻击真人：本机必须弹出守方面板，并保存真人防守出拳
	net_role = ""
	human_teams = [0]
	var ai_done := [false]
	var run_ai := func() -> void:
		await _duel_attack(def, atk)
		ai_done[0] = true
	run_ai.call()
	await get_tree().process_frame
	var ok_def_prompt: bool = hud._duel_overlay.visible and hud._duel_defending \
		and _duel_local_team == 0 and _duel_pick >= 0 and _duel_defender_pick < 0
	hud._choose_duel(2)
	await get_tree().create_timer(1.35).timeout
	var ok_def_pick: bool = ai_done[0] and _duel_defender_pick == 2 and not _duel_active

	# 热座真人互相吃棋：同一设备先请攻方，再切换到守方，不能复用同一拳
	human_teams = [0, 1]
	var hotseat_done := [false]
	var hotseat_result: Array = []
	var run_hotseat := func() -> void:
		var won: bool = await _duel_attack(atk, def)
		hotseat_result.append(won)
		hotseat_done[0] = true
	run_hotseat.call()
	await get_tree().process_frame
	var ok_atk_prompt: bool = hud._duel_overlay.visible and not hud._duel_defending \
		and _duel_local_team == 0
	hud._choose_duel(0)
	await get_tree().process_frame
	var ok_second_prompt: bool = hud._duel_overlay.visible and hud._duel_defending \
		and _duel_local_team == 1 and _duel_pick == 0 and _duel_defender_pick < 0
	hud._choose_duel(1)
	await get_tree().create_timer(1.35).timeout
	var ok_hotseat: bool = hotseat_done[0] and _duel_pick == 0 and _duel_defender_pick == 1 \
		and hotseat_result == [true]

	# 房主意图路由：同一对决允许攻方与守方两个座位分别回拳
	net_role = "host"
	_duel_active = true
	_duel_team = 1
	_duel_target_team = 2
	_duel_pick = -1
	_duel_defender_pick = -1
	_on_lan_intent({"a": "duel", "seat": 1, "pick": 2})
	_on_lan_intent({"a": "duel", "seat": 2, "pick": 0})
	var ok_lan_intents: bool = _duel_pick == 2 and _duel_defender_pick == 0
	_duel_active = false
	net_role = ""
	duel_enabled = false
	var ok: bool = ok_pos and ok_lose and ok_win and ok_def_prompt and ok_def_pick \
		and ok_atk_prompt and ok_second_prompt and ok_hotseat and ok_lan_intents
	print("SELFTEST_DUEL ", "OK" if ok else "FAIL", " pos=", ok_pos,
		" lose=", ok_lose, " win=", ok_win, " ai_vs_human=", ok_def_prompt and ok_def_pick,
		" hotseat=", ok_atk_prompt and ok_second_prompt and ok_hotseat,
		" lan_intents=", ok_lan_intents)
	get_tree().quit()


## 相机输入自测：注入真实输入事件，验证 PC 滚轮 / 加减号 / 方向键 / 右键拖拽，
## 以及双指捏合回归和缩放上下限。配合 --theme=leiyu 可验证低俯角构图不被破坏。
func _run_camera_selftest() -> void:
	await get_tree().create_timer(2.6).timeout
	_cine_active = false
	_cam_home.clear()
	_update_camera()
	var ok := true
	var center := get_viewport().get_visible_rect().size * 0.5

	# 0) 先左键点击一次：emulate_touch_from_mouse 会置 _using_touch，复现旧版滚轮失效场景
	_mouse_btn(MOUSE_BUTTON_LEFT, true, center)
	await get_tree().process_frame
	_mouse_btn(MOUSE_BUTTON_LEFT, false, center)
	await get_tree().process_frame
	var touch_flag := _using_touch

	# 1) 滚轮缩放（旧版会被 _using_touch 挡掉）
	var d0 := cam_dist
	_mouse_btn(MOUSE_BUTTON_WHEEL_UP, true, center)
	await get_tree().process_frame
	var wheel_in := cam_dist < d0 - 0.5
	ok = ok and wheel_in
	var wheel_desc := "%.1f->%.1f" % [d0, cam_dist]

	# 2) 减号 / 加号
	var d1 := cam_dist
	_key_ev(KEY_MINUS)
	await get_tree().process_frame
	var minus_ok := cam_dist > d1 + 0.5
	var d2 := cam_dist
	_key_ev(KEY_EQUAL)
	await get_tree().process_frame
	var plus_ok := cam_dist < d2 - 0.5
	ok = ok and minus_ok and plus_ok

	# 3) 缩放上下限
	for _i in 60:
		_zoom_camera(0.90)
	var min_ok := is_equal_approx(cam_dist, CAM_DIST_MIN)
	for _i in 80:
		_zoom_camera(1.10)
	var max_ok := is_equal_approx(cam_dist, CAM_DIST_MAX)
	ok = ok and min_ok and max_ok

	# 4) 方向键 = 按住持续平移
	cam_dist = 2780.0
	_update_camera()
	var target0 := cam_target
	Input.action_press("ui_right")
	for _i in 12:
		await get_tree().process_frame
	Input.action_release("ui_right")
	await get_tree().process_frame
	var arrow_dx := cam_target.distance_to(target0)
	var arrow_ok := arrow_dx > 1.0
	var pan_clamped := absf(cam_target.x) <= CAM_PAN_LIMIT + 0.01 \
		and absf(cam_target.z) <= CAM_PAN_LIMIT + 0.01
	ok = ok and arrow_ok and pan_clamped

	# 5) 左键点击之后右键拖拽仍要能转视角（旧版被 _using_touch 挡掉）
	var yaw0 := cam_yaw
	_mouse_btn(MOUSE_BUTTON_RIGHT, true, center)
	await get_tree().process_frame
	var mm: InputEventMouseMotion = InputEventMouseMotion.new()
	mm.position = center + Vector2(60, 0)
	mm.relative = Vector2(60, 0)
	mm.button_mask = MOUSE_BUTTON_MASK_RIGHT
	Input.parse_input_event(mm)
	await get_tree().process_frame
	_mouse_btn(MOUSE_BUTTON_RIGHT, false, center)
	await get_tree().process_frame
	var drag_ok := absf(wrapf(cam_yaw - yaw0, -PI, PI)) > 0.02
	ok = ok and drag_ok
	# 右键拖拽本身允许用户改俯角；从这之后只做缩放/平移，记录俯角作为构图基准
	var pitch_ref: float = cam_pitch
	var eff_ref: float = _lifted_cam()[0]

	# 6) 移动端双指回归：两指分开 -> 拉近；两指同向 -> 平移
	cam_dist = 2780.0
	cam_target = Vector3(0, -60, 0)
	_update_camera()
	var pinch_before := cam_dist
	_touch_ev(0, true, center + Vector2(-40, 0))
	_touch_ev(1, true, center + Vector2(40, 0))
	await get_tree().process_frame
	_touch_ev_drag(0, center + Vector2(-80, 0))
	await get_tree().process_frame
	_touch_ev_drag(1, center + Vector2(80, 0))
	await get_tree().process_frame
	var pinch_ok := cam_dist < pinch_before - 1.0
	var target_before := cam_target
	_touch_ev_drag(0, center + Vector2(-40, 0))
	await get_tree().process_frame
	_touch_ev_drag(1, center + Vector2(120, 0))
	await get_tree().process_frame
	var pinch_pan_ok := cam_target.distance_to(target_before) > 1.0
	_touch_ev(0, false, center)
	_touch_ev(1, false, center)
	await get_tree().process_frame
	ok = ok and pinch_ok and pinch_pan_ok

	# 7) 构图约束：缩放/平移不改俯角，雷域仍保持原有低俯角与抬角规则
	var pitch_keep := is_equal_approx(cam_pitch, pitch_ref)
	var eff_keep := is_equal_approx(_lifted_cam()[0], eff_ref)
	ok = ok and pitch_keep and eff_keep

	print("SELFTEST_CAMERA ", "OK" if ok else "FAIL",
		" theme=", theme_id, " touch_flag=", touch_flag,
		" wheel_in=", wheel_in, "(", wheel_desc, ")",
		" minus=", minus_ok, " plus=", plus_ok,
		" dist_min=", min_ok, " dist_max=", max_ok,
		" arrow=", arrow_ok, "(dx=%.1f)" % arrow_dx, " pan_clamp=", pan_clamped,
		" right_drag=", drag_ok,
		" pinch_zoom=", pinch_ok, " pinch_pan=", pinch_pan_ok,
		" pitch_keep=", pitch_keep, " lifted_keep=", eff_keep,
		" pitch=%.1f eff=%.1f dist=%.0f" % [rad_to_deg(cam_pitch), rad_to_deg(_lifted_cam()[0]), cam_dist])
	get_tree().quit()


func _mouse_btn(idx: MouseButton, pressed: bool, pos: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.pressed = pressed
	e.position = pos
	Input.parse_input_event(e)


func _key_ev(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	Input.parse_input_event(e)


func _touch_ev(idx: int, pressed: bool, pos: Vector2) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.pressed = pressed
	e.position = pos
	Input.parse_input_event(e)


func _touch_ev_drag(idx: int, pos: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = idx
	e.position = pos
	Input.parse_input_event(e)


## 走棋输入自测：短按确认、长按只预览、拖动取消；鼠标与触屏共用同一判定
func _run_input_selftest() -> void:
	_start_match(1, 1, "cozy", board_cells, char_styles)
	busy = true
	current_team = 0
	pending_total = 3
	var legal: Array = [0, 1]
	drops = {}
	event_cells = {}
	arena.clear_random_marks()
	for i in legal:
		var p: Dictionary = pieces[i]
		p["cell"] = 8 + i * 10
		p["lane"] = -1
		p["node"].position = _piece_cell_pos(p)
	awaiting_pick = true
	_show_move_pick(legal, pending_total)
	var p0: Dictionary = pieces[0]
	var p1: Dictionary = pieces[1]
	var sp0 := camera.unproject_position(p0["node"].global_position + Vector3(0, 78, 0))
	var sp1 := camera.unproject_position(p1["node"].global_position + Vector3(0, 78, 0))
	var ok_setup: bool = _world_pick_index(sp0) == 0 and _world_pick_index(sp1) == 1 \
		and arena._marks.size() == 2

	# 鼠标长按：只剩该棋子的一个落点；松开后恢复全落点且不移动
	_begin_piece_pointer(sp0, -1)
	var ok_press_wait: bool = awaiting_pick and int(_piece_press.get("idx", -1)) == 0
	_piece_press["started"] = Time.get_ticks_msec() - PIECE_LONG_PRESS_MS
	_process(0.0)
	var ok_mouse_preview: bool = _piece_preview_idx == 0 and arena._marks.size() == 1 \
		and arena._movable_fx.size() == 1 and awaiting_pick
	if shot_path != "" and DisplayServer.get_name() != "headless":
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shot_path)
		print("INPUT_PREVIEW_SHOT ", shot_path)
	_end_piece_pointer(sp0, -1)
	var ok_preview_release: bool = awaiting_pick and _piece_preview_idx < 0 \
		and _piece_press.is_empty() and arena._marks.size() == 2

	# 触屏拖动取消，以及触屏长按松开都不允许误走棋
	_begin_piece_pointer(sp1, 7)
	_move_piece_pointer(sp1 + Vector2(PIECE_PRESS_CANCEL_PX + 4, 0), 7)
	_end_piece_pointer(sp1 + Vector2(PIECE_PRESS_CANCEL_PX + 4, 0), 7)
	var ok_touch_drag: bool = awaiting_pick and _piece_press.is_empty()
	_begin_piece_pointer(sp1, 7)
	_piece_press["started"] = Time.get_ticks_msec() - PIECE_LONG_PRESS_MS
	_process(0.0)
	var ok_touch_preview: bool = _piece_preview_idx == 1 and arena._marks.size() == 1
	_end_piece_pointer(sp1, 7)
	ok_touch_preview = ok_touch_preview and awaiting_pick and arena._marks.size() == 2

	# 最后才测短按：应立即退出选棋并进入真实移动流程
	_begin_piece_pointer(sp0, -1)
	_end_piece_pointer(sp0, -1)
	var ok_tap: bool = not awaiting_pick and _pick_pool.is_empty() and _piece_press.is_empty()
	# 让真实移动与回合结算完成再退出，避免自测自身留下协程或节点泄漏
	var wait_until := Time.get_ticks_msec() + 8000
	var t_move := Time.get_ticks_msec()
	while busy and Time.get_ticks_msec() < wait_until:
		await get_tree().process_frame
	var move_ms := Time.get_ticks_msec() - t_move
	# 落点可能被固定地形（弹簧/加速带）继续带远，因此只断言“至少走完 pending_total”
	var ok_move_done := not busy and current_team == 1 and int(p0["cell"]) >= 11

	# 道具目标不被走棋长按截获：世界单击冰冻绿队，再指定黄队窃取唯一卡牌
	current_team = 0
	human_teams = [0, 1, 2, 3]
	active_teams = [0, 1, 2, 3]
	cards = [["freeze", "steal"], ["boost"], [], ["warp"]]
	frozen = [0, 0, 0, 0]
	busy = false
	awaiting_pick = false
	card_mode = ""
	_do_card(0)
	var freeze_teams: Array = []
	var freeze_idx := -1
	for idx in _pick_pool:
		var team := int(pieces[idx]["team"])
		freeze_teams.append(team)
		if team == 2:
			freeze_idx = idx
	var ok_freeze_options := card_mode == "freeze" and freeze_teams == [1, 2, 3]
	if freeze_idx >= 0:
		var fp: Dictionary = pieces[freeze_idx]
		_try_world_pick(camera.unproject_position(fp["node"].global_position + Vector3(0, 78, 0)))
		var freeze_deadline := Time.get_ticks_msec() + 8000
		while frozen[2] == 0 and Time.get_ticks_msec() < freeze_deadline:
			await get_tree().process_frame
	var ok_freeze: bool = ok_freeze_options and frozen[2] == 1 and cards[0] == ["steal"]
	await get_tree().process_frame
	busy = false
	card_mode = ""
	_do_card(0)
	var steal_teams: Array = []
	var steal_idx := -1
	for idx in _pick_pool:
		var team := int(pieces[idx]["team"])
		steal_teams.append(team)
		if team == 3:
			steal_idx = idx
	var ok_steal_options := card_mode == "steal" and steal_teams == [1, 3]
	if steal_idx >= 0:
		_on_piece_pressed(steal_idx)
		var steal_deadline := Time.get_ticks_msec() + 8000
		while not cards[3].is_empty() and Time.get_ticks_msec() < steal_deadline:
			await get_tree().process_frame
	var ok_steal: bool = ok_steal_options and cards[3].is_empty() and cards[0] == ["warp"]
	# 骰子自动投掷：单机 AI 回合内误触骰子不得替 AI 掷骰（否则玩家没点就进走棋阶段）
	game_mode = 0
	net_role = ""
	human_teams = [0]
	current_team = 1
	turn_stage = 0
	busy = false
	awaiting_pick = false
	card_mode = ""
	var ai_before: int = rolls[1]
	_on_roll_pressed()
	var ok_ai_tap: bool = rolls[1] == ai_before and not busy
	# 同一回合重复派发只允许一次掷骰（触摸 + 鼠标模拟事件）
	var ok_dup := false
	if ok_ai_tap:
		game_mode = 1
		human_teams = [0, 1, 2, 3]
		current_team = 0
		turn_stage = 0
		busy = false
		awaiting_pick = false
		card_mode = ""
		var human_before: int = rolls[0]
		_on_roll_pressed()
		_on_roll_pressed()
		ok_dup = rolls[0] == human_before + 1
		var roll_deadline := Time.get_ticks_msec() + 6000
		while busy and not awaiting_pick and Time.get_ticks_msec() < roll_deadline:
			await get_tree().process_frame
		await get_tree().process_frame
	var ok: bool = ok_setup and ok_press_wait and ok_mouse_preview and ok_preview_release \
		and ok_touch_drag and ok_touch_preview and ok_tap and ok_move_done and ok_freeze and ok_steal \
		and ok_ai_tap and ok_dup
	print("SELFTEST_INPUT ", "OK" if ok else "FAIL", " setup=", ok_setup,
		" press_wait=", ok_press_wait, " mouse_long=", ok_mouse_preview and ok_preview_release,
		" touch_drag=", ok_touch_drag, " touch_long=", ok_touch_preview,
		" tap=", ok_tap, " move_done=", ok_move_done,
		" freeze_target=", ok_freeze, " steal_target=", ok_steal,
		" ai_tap=", ok_ai_tap, " dup_roll=", ok_dup,
		" detail=[busy=", busy, " team=", current_team, " cell=", int(p0["cell"]),
		" pending=", pending_total, "]")
	get_tree().quit()


## 自测辅助：逐帧采样，记录节点是否经过给定的世界坐标（阈值 12 单位）
func _watch_points(node: Node3D, pts: Array, seen: Dictionary) -> void:
	for _i in 400:
		await get_tree().process_frame
		if not is_instance_valid(node):
			return
		for k in pts.size():
			if node.position.distance_to(pts[k]) < 12.0:
				seen[k] = true


## 跳杀自测：落点压着敌子时不逐格走，直接从起跳点跃过去完成吃子
func _run_pounce_selftest() -> void:
	# 固定中性职业，避免女将「军威」等职业技能改变移动格数
	_start_match(0, 1, "cozy", board_cells, [0, 1, 2, 3])
	var atk: Dictionary = pieces[0]
	var def: Dictionary = pieces[4]
	var a_cell := -1
	var d_cell := -1
	for i in range(2, FIELDS - 4):
		if _is_safe_cell(i) or _is_safe_cell(i + 4):
			continue
		var pt: Vector3 = _pt_pos(_path_point(0, i + 4))
		for j in range(4, FIELDS):
			if _is_safe_cell(j):
				continue
			if _pt_pos(_path_point(1, j)) == pt:
				a_cell = i
				d_cell = j
				break
		if a_cell >= 0:
			break
	var ok_setup: bool = a_cell >= 0 and d_cell >= 0
	var ok_has := false
	var ok_walk := false
	var ok_cell := false
	var ok_captured := false
	var ok_skip := false
	var ok_node := false
	if ok_setup:
		atk["cell"] = a_cell
		def["cell"] = d_cell
		atk["node"].position = _piece_cell_pos(atk)
		def["node"].position = _piece_cell_pos(def)
		ok_has = _has_enemy_at(atk, a_cell + 4)
		# 落点没有敌子时仍走普通逐格
		def["cell"] = -1
		ok_walk = not _has_enemy_at(atk, a_cell + 4)
		def["cell"] = d_cell
		# 监看中间三格：跳杀不应经过它们
		var mids: Array = []
		for k in range(1, 4):
			mids.append(_pt_pos(_path_point(0, a_cell + k)))
		var touched := {}
		_watch_points(atk["node"], mids, touched)
		await _advance(atk, 4)
		ok_cell = int(atk["cell"]) == a_cell + 4
		ok_captured = int(def["cell"]) == -1 and captures[0] == 1
		ok_skip = touched.is_empty()
		# 视觉落点：击杀后本体必须补到落点，而不是留在起跳格（GLB 骨骼路径不会自动移动根节点）
		var node_gap: float = atk["node"].position.distance_to(_piece_cell_pos(atk))
		ok_node = node_gap < 8.0
		print("POUNCE_NODE from=", a_cell, " to=", int(atk["cell"]), " node_gap=", node_gap)
	# 冰面滑行场景：跳杀的那一格不再触发停稳位移，否则会被滑开、永远吃不到
	var ok_frost := false
	if ok_captured:
		theme_id = "frost"
		atk["cell"] = a_cell
		def["cell"] = d_cell
		atk["node"].position = _piece_cell_pos(atk)
		def["node"].position = _piece_cell_pos(def)
		await _advance(atk, 4)
		ok_frost = int(def["cell"]) == -1 and int(atk["cell"]) == a_cell + 4
	var ok: bool = ok_setup and ok_has and ok_walk and ok_cell and ok_captured and ok_skip and ok_frost and ok_node
	print("SELFTEST_POUNCE ", "OK" if ok else "FAIL", " setup=", ok_setup, " has=", ok_has,
		" walk=", ok_walk, " cell=", ok_cell, " cap=", ok_captured, " skip=", ok_skip,
		" frost=", ok_frost, " node=", ok_node)
	get_tree().quit()


## 同格自测：同一物理格叠着两枚敌子（其中一枚带护盾）被踩中
## 期望：只结算一次 —— 带盾的那枚只破盾留在原地，另一枚被吃，captures 只 +1
func _run_stack_selftest() -> void:
	_start_match(0, 1, "cozy", board_cells, [0, 1, 2, 3])
	var atk: Dictionary = pieces[0]
	var d1: Dictionary = pieces[4]
	var d2: Dictionary = pieces[8]
	var c := -1
	var d1c := -1
	var d2c := -1
	var pt := Vector3.ZERO
	for i in range(2, FIELDS - 1):
		if _is_safe_cell(i):
			continue
		var pnt: Vector3 = _pt_pos(_path_point(0, i))
		var j1 := -1
		var j2 := -1
		for j in range(1, FIELDS):
			if _pt_pos(_path_point(1, j)) == pnt:
				j1 = j
			if _pt_pos(_path_point(2, j)) == pnt:
				j2 = j
		if j1 >= 0 and j2 >= 0:
			c = i
			d1c = j1
			d2c = j2
			pt = pnt
			break
	var ok_setup: bool = c > 0 and d1c >= 0 and d2c >= 0
	var before: int = captures[0]
	var ok_atk := false
	var ok_shield := false
	var ok_one_dead := false
	var ok_count := false
	if ok_setup:
		atk["cell"] = c - 1
		atk["lane"] = -1
		atk["finished"] = false
		atk["node"].position = _piece_cell_pos(atk)
		d1["cell"] = d1c
		d1["lane"] = -1
		d1["shield"] = true
		d1["node"].position = pt
		d2["cell"] = d2c
		d2["lane"] = -1
		d2["shield"] = false
		d2["node"].position = pt
		await _advance(atk, 1)
		ok_atk = int(atk["cell"]) == c and int(atk.get("lane", -1)) < 0
		# 带盾方：盾被破，但人不死、仍占着这一格
		ok_shield = not bool(d1["shield"]) and int(d1["cell"]) == d1c
		# 同格另一枚：正常被吃，且只死这一枚
		ok_one_dead = int(d2["cell"]) < 0 and int(d1["cell"]) >= 0
		ok_count = captures[0] == before + 1
	# 追加：同格两枚都不带盾时，一次踩落也只能吃掉一枚（只结算一次）
	var ok_single := false
	var ok_single_count := false
	if ok_setup:
		var again: int = captures[0]
		atk["cell"] = c - 1
		atk["lane"] = -1
		atk["node"].position = _piece_cell_pos(atk)
		d1["cell"] = d1c
		d1["lane"] = -1
		d1["shield"] = false
		d1["node"].position = pt
		d1["node"].visible = true
		d2["cell"] = d2c
		d2["lane"] = -1
		d2["shield"] = false
		d2["node"].position = pt
		d2["node"].visible = true
		await _advance(atk, 1)
		var dead := 0
		if int(d1["cell"]) < 0:
			dead += 1
		if int(d2["cell"]) < 0:
			dead += 1
		ok_single = dead == 1
		ok_single_count = captures[0] == again + 1
	var ok: bool = (ok_setup and ok_atk and ok_shield and ok_one_dead and ok_count
		and ok_single and ok_single_count)
	print("SELFTEST_STACK ", "OK" if ok else "FAIL", " setup=", ok_setup,
		" atk=", ok_atk, " shield=", ok_shield, " one=", ok_one_dead,
		" count=", ok_count, " single=", ok_single, " count2=", ok_single_count,
		" caps=", captures[0] - before,
		" d1=", int(d1["cell"]), " d2=", int(d2["cell"]))
	get_tree().quit()


## 联机回归：房主显示、主题锁定、客机出发选棋意图
func _run_lanfix_selftest() -> void:
	var notes: Array = []
	# 房主那一席在客机看来必须是人类
	net_role = "guest"
	net_guest_team = 1
	human_teams = [0, 1]
	notes.append(["guest-ai", not _is_ai(0) and not _is_ai(1) and _is_ai(2)])
	# 客机改不了主题，房主可以
	_start_match(2, 1, "cozy", board_cells, char_styles)
	net_role = "guest"
	_on_theme_previewed("void")
	notes.append(["guest-theme", theme_id == "cozy"])
	net_role = "host"
	_on_theme_previewed("frost")
	notes.append(["host-theme", theme_id == "frost"])
	# 出发选择阶段 busy 仍为 true，客机 pick 意图必须能走完
	for probe in [[5, "cozy"], [6, "dune"]]:
		_start_match(2, 1, String(probe[1]), board_cells, char_styles)
		human_teams = [0, 1]
		net_role = "host"
		current_team = 1
		busy = true
		awaiting_pick = true
		pending_total = _theme_roll_total(int(probe[0]))
		var idx := -1
		for i in pieces.size():
			if int(pieces[i]["team"]) == 1 and int(pieces[i]["cell"]) < 0:
				idx = i
				break
		_on_lan_intent({"a": "pick", "i": idx, "seat": 1})
		var deadline := Time.get_ticks_msec() + 8000
		while Time.get_ticks_msec() < deadline and int(pieces[idx]["cell"]) < 0:
			await get_tree().create_timer(0.1).timeout
		notes.append(["pick-%d->%d" % [int(probe[0]), pending_total], idx >= 0 and int(pieces[idx]["cell"]) >= 0])
	# 行动标记/轮盘归属：只认快照当前座次，不按本地座位或固定索引
	net_role = "guest"
	net_guest_team = 1
	current_team = 1
	notes.append(["wheel-guest", _is_local_actor(1) and not _is_local_actor(0)])
	net_role = "host"
	current_team = 0
	notes.append(["wheel-host", not _is_local_actor(1) and _is_local_actor(0)])
	# 别队棋子不得进入行动选择池（防止头顶箭头挂错人）
	net_role = "host"
	current_team = 0
	var others: Array = []
	for i in pieces.size():
		if int(pieces[i]["team"]) == 1:
			others.append(i)
	_show_move_pick(others, 3)
	notes.append(["pick-team-filter", _pick_pool.is_empty()])
	arena.clear_movable()
	# 轮盘：旋转中收到 hide 不得提前收起（修复客机动画被吞）
	hud.show_roulette(_build_roulette_segments("item"), "item", true, "红队")
	hud.spin_roulette(1)
	hud.request_hide_roulette()
	await get_tree().create_timer(0.2).timeout
	notes.append(["wheel-keep-spin", hud._roulette_overlay.visible])
	await get_tree().create_timer(3.5).timeout
	notes.append(["wheel-hide-after", not hud._roulette_overlay.visible])
	# 权威流程：自动起转 → 抽值 → 两端可对齐的回放 → 收尾
	auto_mode = true
	await _run_roulette("item", pieces[0])
	auto_mode = false
	notes.append(["wheel-run-done", not roulette_open])
	var ok := true
	for n in notes:
		if not bool(n[1]):
			ok = false
	print("SELFTEST_LANFIX ", "OK" if ok else "FAIL", " ", notes)
	get_tree().quit()


## 随机事件层自测：主题天灾约束、空投批次、弹簧范围、小游戏判定、棋盘快照兼容
## 职业技能自检：走真实 intent→房主校验→结算路径，覆盖 12 主动 + 12 被动落点
func _run_skills_selftest() -> void:
	print("SELFTEST_SKILLS START")
	auto_mode = true
	_start_match(0, 1, theme_id, board_cells, [0, 1, 2, 3])
	auto_mode = true
	net_role = "host"
	var all_ok := true
	var placed := [[0, 0, 12], [0, 1, 6], [1, 0, 10], [1, 1, 9], [2, 0, 20]]
	for style in 12:
		char_styles[0] = style
		frozen = [0, 0, 0, 0]
		skill_used = [0, 0, 0, 0]
		skill_boost = [0, 0, 0, 0]
		skill_flag = [0, 0, 0, 0]
		skill_locked = [-1, -1, -1, -1]
		passive_state = [0, 0, 0, 0]
		_skill_casting = false
		for p in pieces:
			p["cell"] = -1
			p["lane"] = -1
			p["lslot"] = 0
			p["finished"] = false
			p["shield"] = false
			p["jail"] = 0
			p["stun"] = 0
			p["node"].position = _pt_pos("HM%d_%d" % [int(p["team"]) + 1, int(p["idx"]) + 1])
		for row in placed:
			var pp: Dictionary = pieces[int(row[0]) * PIECES_PER_TEAM + int(row[1])]
			pp["cell"] = int(row[2])
			pp["node"].position = _pt_pos(_path_point(int(pp["team"]), int(pp["cell"])))
		pieces[5]["shield"] = true
		if style == 8:
			pieces[1]["cell"] = -1
			pieces[1]["node"].position = _pt_pos("HM1_2")
		current_team = 0
		busy = false
		awaiting_pick = false
		game_over = false
		last_dice = 4
		pending_total = 4
		turn_stage = 0 if String(SkillKitScript.for_style(style)["timing"]) == "pre" else 1
		_on_lan_intent({"a": "skill", "seat": 0})
		var guard := 0
		while _skill_casting and guard < 400:
			await get_tree().process_frame
			guard += 1
		await get_tree().process_frame
		var used_ok: bool = int(skill_used[0]) == 1
		var ok_style := false
		match style:
			0: ok_style = pending_total == 6
			1: ok_style = int(frozen[1]) > 0
			2: ok_style = int(pieces[4]["cell"]) == 8
			3: ok_style = (int(skill_flag[0]) & 4) != 0
			4: ok_style = _same_tile(0, int(pieces[0]["cell"]), 2, 20) \
				and _same_tile(2, int(pieces[8]["cell"]), 0, 12)
			5: ok_style = bool(pieces[0]["shield"]) and bool(pieces[1]["shield"])
			6: ok_style = pending_total == 7
			7: ok_style = pending_total == 3
			8: ok_style = int(pieces[1]["cell"]) == 0 and int(skill_locked[0]) == 1
			9: ok_style = int(pieces[4]["cell"]) == 9 and int(pieces[5]["cell"]) == 8 and not bool(pieces[5]["shield"])
			10: ok_style = int(pieces[4]["cell"]) == 9 and int(pieces[5]["cell"]) == 8 and not bool(pieces[5]["shield"])
			11: ok_style = pending_total == 7 and (int(skill_flag[0]) & 1) != 0
		ok_style = ok_style and used_ok
		all_ok = all_ok and ok_style
		print("SELFTEST_SKILLS CASE ", style, " ", String(SkillKitScript.for_style(style)["name"]),
			" used=", int(skill_used[0]), " ok=", ok_style)
	# 天子诏令：额外掷骰不换队
	char_styles[0] = 3
	current_team = 0
	skill_flag[0] = 4
	turn_stage = 1
	_finish_turn(false)
	var extra_ok: bool = current_team == 0 and (int(skill_flag[0]) & 4) == 0
	all_ok = all_ok and extra_ok
	print("SELFTEST_SKILLS EXTRA_ROLL team=", current_team, " ok=", extra_ok)
	# 存档 / 局域网快照：新状态不丢
	skill_used = [1, 0, 1, 0]
	skill_flag = [5, 0, 0, 0]
	skill_locked = [-1, 2, -1, -1]
	passive_state = [3, 2, 0, 0]
	turn_stage = 1
	var snap: Dictionary = _capture_state()
	skill_used = [0, 0, 0, 0]
	skill_flag = [0, 0, 0, 0]
	skill_locked = [-1, -1, -1, -1]
	passive_state = [0, 0, 0, 0]
	_apply_sections(snap["sections"])
	var save_ok: bool = skill_used[0] == 1 and skill_flag[0] == 5 \
		and skill_locked[1] == 2 and passive_state[0] == 3
	# 真落盘：SaveStore 写入 / 读回 / 应用
	var slot: int = saves.next_manual_slot()
	var disk_written: bool = saves.write_slot(slot, _capture_state())
	skill_used = [0, 0, 0, 0]
	skill_flag = [0, 0, 0, 0]
	skill_locked = [-1, -1, -1, -1]
	passive_state = [0, 0, 0, 0]
	var disk_rec: Dictionary = saves.read_slot(slot)
	_apply_save(disk_rec)
	var disk_ok: bool = disk_written and skill_used[0] == 1 and skill_flag[0] == 5 \
		and skill_locked[1] == 2 and passive_state[0] == 3
	saves.delete_slot(slot)
	all_ok = all_ok and save_ok and disk_ok
	print("SELFTEST_SKILLS DISK ok=", disk_ok)
	skill_used = [1, 0, 1, 0]
	skill_flag = [5, 0, 0, 0]
	skill_locked = [-1, 2, -1, -1]
	passive_state = [3, 2, 0, 0]
	turn_stage = 1
	var net: Dictionary = _net_payload()
	var tsec: Dictionary = net["sections"]["teams"]
	var nnet: Dictionary = net["net"]
	# 模拟客机：清空后按房主快照恢复
	skill_used = [0, 0, 0, 0]
	skill_flag = [0, 0, 0, 0]
	skill_locked = [-1, -1, -1, -1]
	passive_state = [0, 0, 0, 0]
	_apply_net(net)
	var net_restore_ok: bool = skill_used[0] == 1 and skill_flag[0] == 5 \
		and skill_locked[1] == 2 and passive_state[0] == 3 and turn_stage == 1
	var net_ok: bool = tsec.has("skill_used") and tsec.has("skill_flag") \
		and tsec.has("passive_state") and tsec.has("skill_locked") \
		and int(nnet.get("stage", -1)) == 1 and nnet.has("skill_ready") and net_restore_ok
	all_ok = all_ok and net_ok
	print("SELFTEST_SKILLS SAVE ok=", save_ok, " NET ok=", net_ok,
		" stage=", int(nnet.get("stage", -1)))
	print("SELFTEST_SKILLS ", "OK" if all_ok else "FAIL")
	get_tree().quit()


## 棋子近景取证：正面 / 背面各一张，用于核对五官与背面白片
func _run_mugshots() -> void:
	DirAccess.make_dir_recursive_absolute(_mugshot_dir)
	auto_mode = true
	if _cli_glb_swordsman != "":
		arena.debug_glb_override["swordsman"] = _cli_glb_swordsman
		arena._piece_scene_cache.clear()
		arena._piece_path_cache.clear()
	_start_match(0, 1, theme_id, board_cells, [0, 1, 2, 3])
	auto_mode = true
	hud.hide_start()
	hud.visible = false
	for p in pieces:
		p["cell"] = -1
		p["node"].visible = false
	var sp: Dictionary = pieces[0]
	sp["node"].visible = true
	sp["cell"] = 10
	sp["lane"] = -1
	sp["node"].position = _piece_cell_pos(sp)
	sp["node"].rotation.y = 0.0
	await get_tree().process_frame
	print("MUGSHOT_LOADED ", String(arena._piece_path_cache.get("swordsman", "?")))
	print("MUGSHOT_POS ", sp["node"].position)
	_shot_cam_custom = true
	_shot_cam_yaw_set = true
	_shot_cam_look = sp["node"].position + Vector3(0, 122, 0)
	_shot_cam_dist = 235.0
	_shot_cam_pitch = deg_to_rad(2.0)
	_shot_cam_yaw = 0.0
	_fit_camera()
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_mugshot_dir + "/front.png")
	print("MUGSHOT front saved")
	_shot_cam_yaw = PI
	_fit_camera()
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_mugshot_dir + "/back.png")
	print("MUGSHOT back saved")
	get_tree().quit()


## 截图：三批职业（0-3 / 4-7 / 8-11），每个职业抓技能动作与攻击动作
func _run_skill_shots() -> void:
	var dir := _skill_shot_dir
	DirAccess.make_dir_recursive_absolute(dir)
	auto_mode = true
	_start_match(0, 1, theme_id, board_cells, [0, 1, 2, 3])
	auto_mode = true
	net_role = ""
	var batches := [[0, 1, 2, 3], [4, 5, 6, 7], [8, 9, 10, 11]]
	for batch in batches:
		char_styles = batch
		_rebuild_pieces()
		_setup_showcase()
		_fit_camera()
		for t in 4:
			var style := int(batch[t])
			var info := SkillKitScript.for_style(style)
			current_team = t
			skill_used = [0, 0, 0, 0]
			skill_flag = [0, 0, 0, 0]
			skill_boost = [0, 0, 0, 0]
			passive_state = [0, 0, 0, 0]
			frozen = [0, 0, 0, 0]
			busy = false
			_skill_casting = false
			turn_stage = 0 if String(info["timing"]) == "pre" else 1
			last_dice = 4
			pending_total = 4
			_update_all()
			# 镜头贴近当前队伍最前棋子
			var li := _lead_piece(t)
			if li >= 0:
				_shot_cam_custom = true
				_shot_cam_dist = 1550.0
				_shot_cam_pitch = deg_to_rad(34.0)
				_shot_cam_look = pieces[li]["node"].position + Vector3(0, 70, 0)
				cam_dist = 1550.0
				cam_pitch = deg_to_rad(34.0)
				cam_target = pieces[li]["node"].position + Vector3(0, 70, 0)
				_update_camera()
			await _use_skill(t)
			if int(skill_used[t]) == 0:
				print("skill shot skipped: ", String(info["id"]))
				continue
			await get_tree().create_timer(0.30).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/skill_%s.png" % [dir, String(info["id"])])
			print("skill shot: ", String(info["id"]))
			# 攻击动作：同职业 attack 曲线，抓中段
			if li >= 0:
				arena._rig_action(pieces[li]["node"], "attack", 0.8)
				await get_tree().create_timer(0.34).timeout
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("%s/attack_%s.png" % [dir, String(info["id"])])
				print("attack shot: ", String(info["id"]))
				await get_tree().create_timer(0.6).timeout
	print("SKILL_SHOTS DONE ", dir)
	get_tree().quit()


## 朝向验收截图：基地内 / 出基地行进 / 受转身效果 三态 + 新转向、定身效果实拍
## 同时校验三个状态的朝向点积，任一不符则退出码非 0。
func _run_orient_shots() -> void:
	var dir := _orient_shot_dir
	DirAccess.make_dir_recursive_absolute(dir)
	Engine.time_scale = 1.0
	auto_mode = true
	net_role = ""
	if not match_started:
		_start_match(0, 1, theme_id, board_cells, char_styles)
	auto_mode = true
	# 朝向验收统一用同一职业，避免各队底色不同影响判断
	char_styles = [0, 0, 0, 0]
	_rebuild_pieces()
	_setup_showcase()
	if hud:
		hud.hide_pick()
		hud.hide_roulette()
		hud.hide_duel()
		hud.visible = false
	_cine_active = false
	_cam_home.clear()
	arena.clear_movable()
	arena.clear_marks()
	arena.clear_selection()
	arena.clear_random_marks()
	if arena._dice != null:
		arena._dice.visible = false
	# 隐藏场景里的 3D 招牌文字，避免挡住棋子
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is Label3D:
			(nd as Label3D).visible = false
	var ok := true
	# ---------- ① 基地内：四枚棋子面朝棋盘圆心 ----------
	for i in 4:
		var p: Dictionary = pieces[i]
		p["cell"] = -1
		p["lane"] = -1
		p["finished"] = false
		p["node"].visible = true
		p["node"].position = _pt_pos("HM1_%d" % (i + 1))
		arena.reset_piece_visual(p["node"])
		_face_piece_default(p)
		_anim_unshaded(p["node"])
		ok = ok and _orient_check(p, "base", Vector3(-p["node"].position.x, 0.0, -p["node"].position.z))
	for i in range(4, pieces.size()):
		pieces[i]["node"].visible = false
	var bc := Vector3.ZERO
	for i in 4:
		bc += _pt_pos("HM1_%d" % (i + 1))
	bc /= 4.0
	var outward := Vector3(bc.x, 0.0, bc.z).normalized()
	_cam_at(bc + outward * 560.0 + Vector3(0, 460, 0),
		bc.lerp(Vector3.ZERO, 0.20) + Vector3(0, 92, 0))
	await _orient_snap(dir + "/01_base_face_center.png")
	# ---------- ② 出基地行进：面朝前进方向 ----------
	var rp: Dictionary = pieces[0]
	for q in pieces:
		q["node"].visible = q == rp
	rp["cell"] = 8
	rp["lane"] = -1
	rp["finished"] = false
	rp["node"].visible = true
	rp["node"].position = _pt_pos(_path_point(0, 8))
	_face_piece_default(rp)
	ok = ok and _orient_check(rp, "advance", _piece_default_dir(rp))
	var fwd := _piece_default_dir(rp).normalized()
	var right := Vector3(-fwd.z, 0.0, fwd.x)
	var look2: Vector3 = rp["node"].position + Vector3(0, 96, 0)
	var eye2: Vector3 = rp["node"].position + fwd * 430.0 + right * 240.0 + Vector3(0, 250, 0)
	_cam_at(eye2, look2)
	await _orient_snap(dir + "/02_advance_face_forward.png")
	# ---------- ③ 受转身效果：同一机位下转到背对前进方向 ----------
	await _turn_piece_around(rp, EVENT_COLORS["turn_about"])
	ok = ok and _orient_check(rp, "turned", _piece_back_dir(rp), 0.9)
	camera.v_offset = 0.0
	camera.h_offset = 0.0
	await _orient_snap(dir + "/03_turn_face_back.png")
	# ---------- ④ 转向类事件实拍：斗转星移 ----------
	_orient_stage_cells([[0, 20], [4, 22], [8, 24], [12, 26]])
	var ep: Dictionary = pieces[4]
	_cam_at(ep["node"].position + Vector3(330, 300, 330),
		ep["node"].position + Vector3(0, 88, 0))
	await _orient_run_event(dir + "/04_event_turn_about.png", "turn_about", ep, 0.22)
	# ---------- ⑤ 中式定身：盘根定身 ----------
	_orient_stage_cells([[0, 20], [4, 22], [8, 24], [12, 26]])
	var vy: Dictionary = pieces[12]
	_cam_at(vy["node"].position + Vector3(320, 250, 320),
		vy["node"].position + Vector3(0, 76, 0))
	await _orient_run_event(dir + "/05_event_vine_bind.png", "vine_bind", pieces[0], 0.10)
	# ---------- ⑥ 西式定身：时之枷锁 ----------
	_orient_stage_cells([[0, 20], [4, 22], [8, 24], [12, 26]])
	var ly: Dictionary = pieces[12]
	_cam_at(ly["node"].position + Vector3(300, 230, 300),
		ly["node"].position + Vector3(0, 80, 0))
	await _orient_run_event(dir + "/06_event_chrono_lock.png", "chrono_lock", pieces[0], 0.30)
	print("ORIENT_SHOTS ", "OK" if ok else "FAIL", " dir=", dir)
	get_tree().quit(0 if ok else 1)


## 24 件资产整盘图：12 国风 + 12 黏土同屏，无光照 albedo 直出，平涂件一眼可见
## 同时逐件校验 GLB 与贴图路径，任一不是最终资产则退出码非 0。
func _run_piece24_shot() -> void:
	var dir := _piece24_dir
	print("PIECE24_TEX quality=%s max=%d master=%d" % [
		piece_quality, Arena.texture_max, Arena.build_master_max()])
	DirAccess.make_dir_recursive_absolute(dir)
	Engine.time_scale = 1.0
	auto_mode = true
	net_role = ""
	if not match_started:
		_start_match(0, 1, theme_id, board_cells, char_styles)
	_setup_showcase()
	if hud:
		hud.hide_pick()
		hud.hide_roulette()
		hud.hide_duel()
		hud.visible = false
	_cine_active = false
	_cam_home.clear()
	arena.clear_movable()
	arena.clear_marks()
	arena.clear_selection()
	arena.clear_random_marks()
	if arena._dice != null:
		arena._dice.visible = false
	for p in pieces:
		p["node"].visible = false
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is Label3D:
			(nd as Label3D).visible = false
	var ok := true
	var made := 0
	var holders: Array = []
	for series in ["guofeng", "clay"]:
		arena._piece_series = series
		for si in 12:
			var slug: String = arena.piece_slug(si)
			var asset: String = arena.piece_asset_path(slug)
			var albedo_path := Arena.piece_albedo_path(slug, asset)
			var albedo_ok := asset != "" and ResourceLoader.exists(albedo_path)
			print("PIECE24 %02d %s %s <- %s albedo=%s(%s)" % [
				made + 1, series, slug, asset, albedo_ok, albedo_path.get_file()])
			ok = ok and albedo_ok
			var rig: Dictionary = arena._build_glb_rig(si)
			if rig.is_empty():
				ok = false
				continue
			var holder := Node3D.new()
			holder.scale = Vector3(1.12, 1.12, 1.12)
			# 沿整圈环道均匀铺开，和真实对局同一块地面、同一套光照
			var cell24 := int(round(float(made) * float(FIELDS) / 24.0)) % FIELDS
			var p24 := _pt_pos(_path_point(0, cell24))
			var p24n := _pt_pos(_path_point(0, mini(cell24 + 1, FIELDS - 1)))
			holder.position = Vector3(p24.x, 2.0, p24.z)
			holder.rotation.y = arena.piece_face_yaw(p24n - p24)
			holder.add_child(rig["root"])
			add_child(holder)
			holders.append(holder)
			var box := arena._glb_aabb(holder)
			print("PIECE24_SIZE %02d %s h=%.1f w=%.1f d=%.1f" % [
				made + 1, slug, box.size.y, box.size.x, box.size.z])
			var lab := Label3D.new()
			lab.text = "%02d" % (made + 1)
			lab.font_size = 64
			lab.pixel_size = 0.34
			lab.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lab.no_depth_test = true
			lab.modulate = Color(0.14, 0.11, 0.08)
			lab.outline_size = 14
			lab.outline_modulate = Color(1.0, 0.99, 0.94)
			lab.position = holder.position + Vector3(0, 4, 92)
			add_child(lab)
			made += 1
	print("PIECE24_COUNT ", made, " OK=", ok)
	# 与 board_guofeng 同机位：走主题默认取景（suzhou: yaw 34°/pitch 25°/dist 2700）
	_fit_camera()
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/24_pieces_theme.png")
	# 近景补一张，便于核对细节与尺寸协调
	var look24 := _pt_pos(_path_point(0, 22))
	_cam_at(look24 + Vector3(430, 470, 560), look24 + Vector3(0, 80, 0))
	await get_tree().create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/24_pieces_theme_close.png")
	# 另一侧近景：覆盖黏土系列
	var look24b := _pt_pos(_path_point(0, 36))
	_cam_at(look24b + Vector3(430, 470, 560), look24b + Vector3(0, 80, 0))
	await get_tree().create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/24_pieces_theme_close2.png")
	# 正面近景：从朝向一侧看浅色职业，确认不是“糊成一团”
	var vpos := _pt_pos(_path_point(0, 30))
	var vfwd := _pt_pos(_path_point(0, 31)) - vpos
	_cam_at(vpos + vfwd.normalized() * 520.0 + Vector3(0, 330, 0), vpos + Vector3(0, 90, 0))
	await get_tree().create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(dir + "/24_pieces_theme_front.png")
	print("PIECE24_SHOT ", dir + "/24_pieces_theme.png")
	get_tree().quit(0 if ok and made == 24 else 1)


## 调色/曝光量化入口：24 件在「棋盘标准光照」和「选择页预览台」各拍一张，
## 外加两张无棋子底板图，交给 tools/piecepipe/color_audit.py 出数值与对照表。
## 用法：--calib=shots/calib [--calib-theme=suzhou] [--gain=swordsman:0.9,...]
## 调色校准用：某节点的世界包围盒（只算 MeshInstance3D）
func _calib_aabb(root: Node) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var box: AABB = (n as MeshInstance3D).global_transform * (n as MeshInstance3D).mesh.get_aabb()
			out = box if first else out.merge(box)
			first = false
	return out


## 调色校准用：把包围盒投影到屏幕，返回像素矩形（外扩 6px）
func _calib_screen_rect(root: Node) -> Rect2i:
	var b := _calib_aabb(root)
	if b.size == Vector3.ZERO:
		return Rect2i()
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for i in 8:
		var c := b.position + Vector3(
			b.size.x * float(i & 1), b.size.y * float((i >> 1) & 1), b.size.z * float((i >> 2) & 1))
		var sp := camera.unproject_position(c)
		mn = Vector2(minf(mn.x, sp.x), minf(mn.y, sp.y))
		mx = Vector2(maxf(mx.x, sp.x), maxf(mx.y, sp.y))
	mn -= Vector2(6, 6)
	mx += Vector2(6, 6)
	return Rect2i(Vector2i(mn.floor()), Vector2i((mx - mn).ceil()))


## 调色校准用：等预览模型材质真正挂上 albedo（首次冷读盘偶发白模）
func _calib_wait_preview(style: int) -> bool:
	for i in 20:
		var m: Node3D = hud._preview_model
		if m != null and is_instance_valid(m):
			var ready := true
			var stack: Array[Node] = [m]
			while not stack.is_empty():
				var n: Node = stack.pop_back()
				for ch in n.get_children():
					stack.append(ch)
				var mi := n as MeshInstance3D
				if mi != null and mi.mesh != null:
					var mat := mi.material_override as StandardMaterial3D
					if mat == null or mat.albedo_texture == null:
						ready = false
			if ready:
				return true
		hud._show_preview(style)
		await get_tree().process_frame
		await get_tree().process_frame
	return false


func _run_calibration() -> void:
	var dir := _calib_dir
	var use_theme := _calib_theme if _calib_theme != "" else theme_id
	DirAccess.make_dir_recursive_absolute(dir + "/board")
	DirAccess.make_dir_recursive_absolute(dir + "/preview")
	Engine.time_scale = 1.0
	auto_mode = true
	net_role = ""
	_start_match(0, 1, use_theme, board_cells, [0, 0, 0, 0])
	hud.hide_pick()
	hud.hide_roulette()
	hud.hide_duel()
	hud.visible = false
	_cine_active = false
	_cam_home.clear()
	arena.clear_movable()
	arena.clear_marks()
	arena.clear_selection()
	arena.clear_random_marks()
	if arena._dice != null:
		arena._dice.visible = false
	for p in pieces:
		p["cell"] = -1
		p["node"].visible = false
	# 隐藏场景里的 3D 招牌/格子文字，否则近景会把它们拍进来污染测量
	var label_stack: Array[Node] = [self]
	while not label_stack.is_empty():
		var nd: Node = label_stack.pop_back()
		for ch in nd.get_children():
			label_stack.append(ch)
		if nd is Label3D:
			(nd as Label3D).visible = false
	# 棋盘机位：正脸全身（固定机位，前后对比必须同机位；保留完整场景，
	# 让建筑投影/环境光与真实对局一致）
	var anchor := _pt_pos(_path_point(0, 10))
	_shot_cam_custom = true
	_shot_cam_yaw_set = true
	_shot_cam_look = anchor + Vector3(0, 92, 0)
	_shot_cam_dist = 330.0
	_shot_cam_pitch = deg_to_rad(2.0)
	_shot_cam_yaw = 0.0
	_fit_camera()
	var vp := get_viewport()
	var vp_size := vp.get_visible_rect().size
	var roi := Rect2i(Vector2i(int(vp_size.x * 0.22), int(vp_size.y * 0.02)),
		Vector2i(int(vp_size.x * 0.56), int(vp_size.y * 0.96)))
	await get_tree().create_timer(0.5).timeout
	# _start_match 里可能有延迟的 HUD 显示，拍底板前再压一次
	hud.visible = false
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var plate_full := vp.get_texture().get_image()
	plate_full.save_png(dir + "/board/_plate.png")
	plate_full.get_region(roi).save_png(dir + "/board/_plate_roi.png")
	print("CALIB_PLATE ", vp_size, " roi=", roi)
	# 预览台：与选择页同一 SubViewport、同一套预览灯
	hud._preview_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	hud._preview_viewport.size = Vector2i(424, 412)
	if hud._preview_model != null and is_instance_valid(hud._preview_model):
		hud._preview_model.visible = false
	await get_tree().process_frame
	await get_tree().process_frame
	hud._preview_viewport.get_texture().get_image().save_png(dir + "/preview/_plate.png")
	var calib_rows: Array = []
	for series in ["guofeng", "clay"]:
		arena._piece_series = series
		for si in 12:
			var slug: String = arena.piece_slug(si)
			var rig: Dictionary = arena._build_glb_rig(si)
			if rig.is_empty():
				continue
			var holder := Node3D.new()
			holder.position = anchor
			holder.add_child(rig["root"])
			add_child(holder)
			await get_tree().process_frame
			hud.visible = false
			await RenderingServer.frame_post_draw
			var img := vp.get_texture().get_image()
			img.save_png("%s/board/%s.png" % [dir, slug])
			img.get_region(roi).save_png("%s/board/%s_roi.png" % [dir, slug])
			# 按模型包围盒在屏幕上的投影裁一张贴紧的图，省得 python 猜包围盒
			var prect := _calib_screen_rect(holder)
			if prect.size.x > 8 and prect.size.y > 8:
				prect = prect.intersection(Rect2i(Vector2i.ZERO, Vector2i(img.get_size())))
				if prect.size.x > 8 and prect.size.y > 8:
					img.get_region(prect).save_png("%s/board/%s_crop.png" % [dir, slug])
					plate_full.get_region(prect).save_png("%s/board/%s_crop_plate.png" % [dir, slug])
			holder.queue_free()
			await get_tree().process_frame
			# 预览台：直接抓 SubViewport（含预览灯光与预览增益）
			var gstyle := int(series == "clay") * 12 + si
			hud._show_preview(gstyle)
			var prev_ok := await _calib_wait_preview(gstyle)
			if not prev_ok:
				print("CALIB_WARN preview material not ready: ", slug)
			await RenderingServer.frame_post_draw
			hud._preview_viewport.get_texture().get_image().save_png(
				"%s/preview/%s.png" % [dir, slug])
			calib_rows.append({
				"slug": slug, "series": series, "style": gstyle,
				"gain": Arena.piece_gain(slug),
			})
			print("CALIB_PIECE ", slug, " series=", series, " gain=%.2f" % Arena.piece_gain(slug))
	# 清单交给 python 侧做数值与对照表
	var man := FileAccess.open(dir + "/manifest.json", FileAccess.WRITE)
	if man != null:
		man.store_string(JSON.stringify({
			"theme": use_theme,
			"quality": piece_quality,
			"tex_max": Arena.texture_max,
			"master": Arena.build_master_max(),
			"screen": [vp_size.x, vp_size.y],
			"roi": [roi.position.x, roi.position.y, roi.size.x, roi.size.y],
			"viewports": [vp_size.x, vp_size.y],
			"pieces": calib_rows,
		}, "  "))
		man.close()
	print("CALIB_DONE ", calib_rows.size(), " -> ", dir)
	get_tree().quit(0)


## 朝向审计：开局 / 回基地 / 读档 / 联机快照 / 道具落定 / hop 落定 / 效果中
## 逐项计算正面向量点积，违规项打印 FAIL，并出一张带方向箭头的整盘图。
func _run_orient_audit() -> void:
	var dir := _audit_dir
	DirAccess.make_dir_recursive_absolute(dir)
	Engine.time_scale = 1.0
	auto_mode = true
	net_role = ""
	if not match_started:
		_start_match(0, 1, theme_id, board_cells, char_styles)
	_setup_showcase()
	if hud:
		hud.hide_pick()
		hud.hide_roulette()
		hud.hide_duel()
		hud.visible = false
	_cine_active = false
	arena.clear_movable()
	arena.clear_marks()
	arena.clear_selection()
	arena.clear_random_marks()
	if arena._dice != null:
		arena._dice.visible = false
	var fails := [0]
	# ① 开局：16 枚全部在基地
	for p in pieces:
		p["cell"] = -1
		p["lane"] = -1
		p["finished"] = false
		p["node"].visible = true
		p["node"].position = _pt_pos("HM%d_%d" % [int(p["team"]) + 1, int(p["idx"]) + 1])
		_face_piece_default(p)
	for p in pieces:
		_audit_check(p, "开局·基地", "base", fails)
	# ② 场上行进：8 个不同格位
	for k in 8:
		var p: Dictionary = pieces[k * 2 % pieces.size()]
		p["cell"] = 2 + k * 4
		p["lane"] = -1
		p["finished"] = false
		p["node"].position = _pt_pos(_path_point(int(p["team"]), int(p["cell"])))
		_face_piece_default(p)
		_audit_check(p, "场上行进·cell%d" % int(p["cell"]), "forward", fails)
	# ③ 回基地：先把朝向弄脏，再走真实落点流程
	var q3: Dictionary = pieces[5]
	arena.piece_face_dir(q3["node"], Vector3(1, 0, 0))
	_home_piece_visual(q3)
	_audit_check(q3, "回基地", "base", fails)
	# ④ 读档 / 联机快照：同一恢复路径
	var st := _capture_state()
	var rows: Array = st["sections"]["pieces"]
	rows[6] = {"t": 1, "i": 2, "c": -1, "f": false, "s": false, "l": -1, "ls": 0, "j": 0}
	rows[7] = {"t": 1, "i": 3, "c": 14, "f": false, "s": false, "l": -1, "ls": 0, "j": 0}
	_apply_sections(st["sections"])
	_audit_check(pieces[6], "读档·基地", "base", fails)
	_audit_check(pieces[7], "联机快照·场上", "forward", fails)
	# ⑤ 道具落定：直接走 _snap_piece
	var p5: Dictionary = pieces[9]
	p5["cell"] = 18
	p5["lane"] = -1
	p5["node"].position = _piece_cell_pos(p5)
	_snap_piece(p5)
	_audit_check(p5, "道具落定", "forward", fails)
	# ⑥ hop 落定：逐格前进 + 被推后退
	var p6: Dictionary = pieces[10]
	p6["cell"] = 20
	p6["lane"] = -1
	p6["finished"] = false
	p6["node"].position = _piece_cell_pos(p6)
	await _hop_to(p6, _item_pos(p6, 21), false, "step")
	p6["cell"] = 21
	_audit_check(p6, "hop落定·前进", "forward", fails)
	p6["cell"] = 20
	await _hop_to(p6, _item_pos(p6, 20), false, "pushed")
	_audit_check(p6, "hop落定·后退回正", "forward", fails)
	# ⑦ 效果中：转身后背对前进方向，回正后朝前
	var p7: Dictionary = pieces[11]
	p7["cell"] = 22
	p7["lane"] = -1
	p7["finished"] = false
	p7["node"].position = _piece_cell_pos(p7)
	_face_piece_default(p7)
	await _turn_piece_around(p7, EVENT_COLORS["turn_about"])
	_audit_check(p7, "效果中·背身", "turned", fails)
	p7["cell"] = 21
	await _hop_to(p7, _item_pos(p7, 21), false, "pushed")
	_audit_check(p7, "效果落定·回正", "forward", fails)
	# ⑧ 道具施法者：狙击临时转向目标，落定必须回到前进方向
	var c8: Dictionary = pieces[12]
	var t8: Dictionary = pieces[13]
	c8["cell"] = 8
	c8["lane"] = -1
	c8["finished"] = false
	c8["node"].position = _piece_cell_pos(c8)
	_face_piece_default(c8)
	t8["cell"] = 20
	t8["lane"] = -1
	t8["finished"] = false
	t8["node"].position = _piece_cell_pos(t8)
	await _play_item_fx(c8, "snipe", t8, {"team": int(c8["team"]), "back": 1,
		"target_text": "审计", "effect": "审计"})
	_audit_check(c8, "道具落定·狙击施法者", "forward", fails)
	# ---- 箭头整盘图 ----
	for p in pieces:
		p["node"].visible = false
		_anim_unshaded(p["node"])
	for t in 4:
		var b: Dictionary = pieces[t * 4]
		b["cell"] = -1
		b["lane"] = -1
		b["finished"] = false
		b["node"].visible = true
		b["node"].position = _pt_pos("HM%d_%d" % [t + 1, 1])
		_face_piece_default(b)
		_audit_arrow(b)
		var f: Dictionary = pieces[t * 4 + 1]
		f["cell"] = 6 + t * 9
		f["lane"] = -1
		f["finished"] = false
		f["node"].visible = true
		f["node"].position = _pt_pos(_path_point(t, int(f["cell"])))
		_face_piece_default(f)
		_audit_arrow(f)
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is Label3D:
			(nd as Label3D).visible = false
	_cam_at(Vector3(0, 2050, 1250), Vector3(0, 40, 0))
	await _orient_snap(dir + "/orient_arrows.png")
	# 基地近景：四枚同队棋子，箭头全部指向圆心
	for old_arrow in get_tree().get_nodes_in_group("audit_arrow"):
		old_arrow.queue_free()
	for p in pieces:
		p["node"].visible = false
	var bc := Vector3.ZERO
	for i in 4:
		var b2: Dictionary = pieces[i]
		b2["cell"] = -1
		b2["lane"] = -1
		b2["finished"] = false
		b2["node"].visible = true
		b2["node"].position = _pt_pos("HM1_%d" % [i + 1])
		_face_piece_default(b2)
		_audit_arrow(b2)
		bc += b2["node"].position
	bc /= 4.0
	var outward := Vector3(bc.x, 0.0, bc.z).normalized()
	_cam_at(bc + outward * 560.0 + Vector3(0, 470, 0),
		bc.lerp(Vector3.ZERO, 0.18) + Vector3(0, 92, 0))
	await _orient_snap(dir + "/orient_base_arrows.png")
	print("AUDIT_RESULT fails=", fails[0])
	get_tree().quit(0 if fails[0] == 0 else 1)


func _audit_forward_dir(p: Dictionary) -> Vector3:
	var node: Node3D = p["node"]
	if int(p.get("cell", -1)) < 0 or int(p.get("lane", -1)) >= 0:
		return Vector3(-node.position.x, 0.0, -node.position.z)
	var c := int(p["cell"])
	var d := _item_pos(p, mini(c + 1, FIELDS - 1)) - node.position
	d.y = 0.0
	if d.length() < 1.0 and c > 0:
		d = node.position - _item_pos(p, c - 1)
		d.y = 0.0
	return d


func _audit_check(p: Dictionary, tag: String, mode: String, fails: Array) -> bool:
	var node: Node3D = p.get("node", null)
	if node == null or not is_instance_valid(node):
		fails[0] += 1
		return false
	var front := Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
	var want := Vector3.ZERO
	match mode:
		"base":
			want = Vector3(-node.position.x, 0.0, -node.position.z)
		"turned":
			want = _piece_back_dir(p)
		_:
			want = _audit_forward_dir(p)
	if want.length() < 0.001:
		fails[0] += 1
		print("AUDIT ", tag, " team=", int(p["team"]), " idx=", int(p["idx"]), " FAIL(no-dir)")
		return false
	var dv := front.dot(want.normalized())
	var good := dv >= 0.9
	if not good:
		fails[0] += 1
	print("AUDIT %-18s team=%d idx=%d yaw=%7.1f dot=%+.2f %s" % [
		tag, int(p["team"]), int(p["idx"]), rad_to_deg(node.rotation.y), dv,
		"OK" if good else "FAIL"])
	return good


## 箭头：绿=符合规则，红=违规；箭身+箭头沿棋子正面向量摆放
func _audit_arrow(p: Dictionary) -> void:
	var node: Node3D = p["node"]
	var front := Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y)).normalized()
	var bad := false
	if int(p.get("cell", -1)) < 0 or int(p.get("lane", -1)) >= 0:
		var want := Vector3(-node.position.x, 0.0, -node.position.z)
		bad = want.length() > 0.001 and front.dot(want.normalized()) < 0.9
	else:
		var want := _audit_forward_dir(p)
		bad = want.length() > 0.001 and front.dot(want.normalized()) < 0.9
	var col := Color("ff4d4d") if bad else Color("39d98a")
	var root := Node3D.new()
	root.position = node.position + Vector3(0, 150, 0)
	root.add_to_group("audit_arrow")
	add_child(root)
	var axis := Vector3.UP.cross(front)
	if axis.length() < 0.001:
		axis = Vector3.RIGHT
	var basis := Basis(axis.normalized(), Vector3.UP.angle_to(front))
	var cm := CylinderMesh.new()
	cm.top_radius = 6.0
	cm.bottom_radius = 6.0
	cm.height = 120.0
	cm.radial_segments = 8
	var shaft := MeshInstance3D.new()
	shaft.mesh = cm
	shaft.material_override = _audit_mat(col)
	shaft.transform = Transform3D(basis, front * 60.0)
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shaft)
	var tm := CylinderMesh.new()
	tm.top_radius = 0.0
	tm.bottom_radius = 18.0
	tm.height = 46.0
	tm.radial_segments = 10
	var tip := MeshInstance3D.new()
	tip.mesh = tm
	tip.material_override = _audit_mat(col)
	tip.transform = Transform3D(basis, front * 143.0)
	tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(tip)


func _audit_mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.2
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## 起播一次真实事件，在指定延迟后抓拍，再等事件收尾
func _orient_run_event(path: String, forced: String, trigger: Dictionary, delay: float) -> void:
	_orient_capture_after(path, delay)
	await _trigger_event(trigger, forced, true)


## 独立协程：延迟后抓拍（与事件演出并行）
func _orient_capture_after(path: String, delay: float) -> void:
	await get_tree().create_timer(delay).timeout
	if camera != null:
		camera.v_offset = 0.0
		camera.h_offset = 0.0
	await _orient_snap(path)


## 朝向点积校验：棋子正面向量与期望方向夹角（>0.85 视为朝向正确）
func _orient_check(p: Dictionary, tag: String, want: Vector3, min_dot := 0.85) -> bool:
	var node: Node3D = p.get("node", null)
	if node == null:
		return false
	var w := Vector3(want.x, 0.0, want.z)
	if w.length() < 0.001:
		return false
	var front := Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
	var dv := front.dot(w.normalized())
	var good := dv >= min_dot
	print("ORIENT %s team=%d idx=%d yaw=%.1f dot=%.2f %s" % [
		tag, int(p["team"]), int(p["idx"]), rad_to_deg(node.rotation.y), dv, "OK" if good else "FAIL"])
	return good


## 摆拍：清空所有棋子后，把四队各一枚棋子放到环道上
func _orient_stage_cells(rows: Array) -> void:
	for p in pieces:
		p["cell"] = -1
		p["lane"] = -1
		p["lslot"] = 0
		p["finished"] = false
		p["jail"] = 0
		p["stun"] = 0
		p["node"].visible = false
		arena.unjail_piece(p["node"])
		arena.unstun_piece(p["node"])
	for row in rows:
		var idx := int(row[0])
		var cell := int(row[1])
		var p: Dictionary = pieces[idx]
		p["cell"] = cell
		p["node"].visible = true
		p["node"].position = _pt_pos(_path_point(int(p["team"]), cell))
		_face_piece_default(p)
		_anim_unshaded(p["node"])


## 任意机位：eye → look，换算成 cam yaw/pitch/dist 后走现有取景
func _cam_at(eye: Vector3, look: Vector3) -> void:
	var off := eye - look
	var dist := maxf(off.length(), 1.0)
	_shot_cam_custom = true
	_shot_cam_yaw_set = true
	_shot_cam_look = look
	_shot_cam_dist = dist
	_shot_cam_pitch = asin(clampf(off.y / dist, -1.0, 1.0))
	_shot_cam_yaw = atan2(off.x, off.z)
	cam_target = look
	cam_dist = dist
	cam_pitch = _shot_cam_pitch
	cam_yaw = _shot_cam_yaw
	_fit_camera()


func _orient_snap(path: String) -> void:
	await get_tree().create_timer(0.18).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("ORIENT_SHOT ", path)


func _run_events_selftest() -> void:
	_start_match(0, 1, theme_id, board_cells, char_styles)
	var ok := true
	var notes: Array = []

	# 1. 主题天灾：每个主题的池子必须合法，且不会出现与主题相冲的天灾
	var hard_bans := {
		"dune": ["flood", "blizzard", "geyser", "aurora"],
		"ember": ["flood", "blizzard", "geyser", "aurora"],
		"void": ["flood", "blizzard", "sandstorm", "quicksand", "eruption", "geyser", "clockwork"],
		"clock": ["flood", "blizzard", "sandstorm", "quicksand", "eruption", "aurora", "voidstorm"],
		"frost": ["sandstorm", "quicksand", "eruption", "voidstorm", "clockwork"],
		"jade": ["sandstorm", "quicksand", "eruption", "voidstorm", "clockwork"],
		"cozy": ["blizzard", "eruption", "voidstorm", "clockwork", "quicksand"],
		"dusk": ["flood", "blizzard", "sandstorm", "quicksand", "eruption", "geyser", "voidstorm", "clockwork"],
	}
	var pool_ok := true
	for t in THEME_WEATHER:
		var pool: Array = THEME_WEATHER[t]
		for w in pool:
			if not WEATHER.has(String(w)):
				pool_ok = false
				notes.append("%s 出现未知天灾 %s" % [t, w])
		for bad in hard_bans.get(t, []):
			if pool.has(String(bad)):
				pool_ok = false
				notes.append("%s 不应出现 %s" % [t, bad])
		if pool.is_empty():
			pool_ok = false
			notes.append("%s 天灾池为空" % t)
	ok = ok and pool_ok
	notes.append("主题天灾池=%s" % ("OK" if pool_ok else "FAIL"))

	# 2. 空投批次：3~4 个、互不重复、避开安全格、保底 1 道具 + 1 事件
	var batch_ok := true
	for _i in 12:
		arena.clear_random_marks()
		drops.clear()
		event_cells.clear()
		_drop_seq = 0
		_spawn_drop_batch(false)
		var total := drops.size() + event_cells.size()
		if total < 3 or total > 4:
			batch_ok = false
			notes.append("批次数量异常 %d" % total)
		var n_item := 0
		for r in drops:
			if String(drops[r].get("kind", "")) == "item":
				n_item += 1
			if _is_safe_cell(int(r)):
				batch_ok = false
				notes.append("空投落在安全格 %d" % int(r))
		if n_item < 1 or event_cells.size() < 1:
			batch_ok = false
			notes.append("批次未保底道具/事件")
		if _mark_sig() != _board_sig:
			batch_ok = false
			notes.append("棋盘签名与盘面不一致")
	ok = ok and batch_ok
	notes.append("空投批次=%s" % ("OK" if batch_ok else "FAIL"))

	# 3. 弹簧：位移 1~5 且始终落在棋盘内
	var spring_ok := true
	for _i in 300:
		var from := randi_range(0, FIELDS - 1)
		var dist := randi_range(1, 5)
		for forward in [true, false]:
			var to := clampi(from + (dist if forward else -dist), 0, FIELDS - 1)
			if to == from:
				to = clampi(from - dist, 0, FIELDS - 1)
			if to < 0 or to >= FIELDS or absi(to - from) > 5:
				spring_ok = false
				notes.append("弹簧越界 %d→%d" % [from, to])
	ok = ok and spring_ok
	notes.append("弹簧范围=%s" % ("OK" if spring_ok else "FAIL"))

	# 4. 小游戏判定
	var mg_ok := true
	if not _resolve_minigame("rps", 0, 1, 0):
		mg_ok = false
	if _resolve_minigame("rps", 0, 2, 0):
		mg_ok = false
	if not _resolve_minigame("dice", 3, 0, 4) or _resolve_minigame("dice", 0, 3, 4):
		mg_ok = false
	if _resolve_minigame("dice", 3, 3, 4):
		mg_ok = false
	if not _resolve_minigame("timing", 50, 40, 0) or _resolve_minigame("timing", 50, 50, 0):
		mg_ok = false
	if not _resolve_minigame("tug", 10, 5, 0) or _resolve_minigame("tug", 5, 5, 0):
		mg_ok = false
	for gid in MINIGAMES:
		var dv := _minigame_default(String(gid))
		if dv < 0 or dv > _minigame_max(String(gid)):
			mg_ok = false
		if _minigame_text(String(gid), dv, 4) == "":
			mg_ok = false
	for _i in 30:
		if not MINIGAMES.has(_pick_minigame()):
			mg_ok = false
	ok = ok and mg_ok
	notes.append("小游戏判定=%s" % ("OK" if mg_ok else "FAIL"))

	# 5. 棋盘快照：新格式保留 kind/id，旧格式数字按道具兼容
	arena.clear_random_marks()
	drops.clear()
	event_cells.clear()
	_spawn_drop_batch(false)
	var st := _capture_state()
	var rows: Variant = st["sections"]["board"]["drops"]
	var snap_ok: bool = rows is Array and not rows.is_empty() and rows[0] is Dictionary \
		and rows[0].has("kind") and rows[0].has("id")
	# 棋子快照必须带禁锢字段 j（旧存档缺省 0）
	var prow: Variant = st["sections"]["pieces"]
	snap_ok = snap_ok and prow is Array and not prow.is_empty() and prow[0].has("j")
	if snap_ok:
		_apply_sections(st["sections"])
		snap_ok = drops.size() + event_cells.size() >= 3
	# 旧格式数字按道具兼容：选一个必定不是固定地形的格子，避免 64 格时 3 号位撞固定地形
	var legacy_cell := -1
	var fixed_now := _fixed_terrain()
	for li in range(1, FIELDS - 1):
		if not fixed_now.has(li) and not _is_safe_cell(li):
			legacy_cell = li
			break
	_apply_sections({"board": {"drops": [legacy_cell], "events": []}})
	snap_ok = snap_ok and legacy_cell > 0 and drops.has(legacy_cell) \
		and String(drops[legacy_cell].get("kind", "")) == "item"
	ok = ok and snap_ok
	notes.append("棋盘快照=%s" % ("OK" if snap_ok else "FAIL"))

	# 6. 天灾位移不越过终点：洪水/星辉都不能把棋子送进终点
	var move_ok := true
	var test_p: Dictionary = pieces[0]
	test_p["cell"] = 1
	test_p["finished"] = false
	for m in _weather_moves_for("flood"):
		if int(m.get("c", 0)) < 0 or int(m.get("c", 0)) > FIELDS - 2:
			move_ok = false
	test_p["cell"] = FIELDS - 2
	for m in _weather_moves_for("starlight"):
		if int(m.get("c", 0)) > FIELDS - 2:
			move_ok = false
	ok = ok and move_ok
	notes.append("天灾位移边界=%s" % ("OK" if move_ok else "FAIL"))

	# 7. 固定地形：六类地形数量、不落安全格、Arena 视觉与逻辑一致；空投不与固定地形重叠
	var fixed := _fixed_terrain()
	var want := {"spring": 4, "trap": 2, "boost": 2, "portal": 2, "cache": 2, "spike": 2}
	var got: Dictionary = {}
	var fixed_ok := true
	for r in fixed:
		if _is_safe_cell(int(r)):
			fixed_ok = false
			notes.append("固定地形落在安全格 %d" % int(r))
		var k := String(fixed[r])
		got[k] = int(got.get(k, 0)) + 1
	for k in want:
		if int(got.get(k, 0)) != int(want[k]):
			fixed_ok = false
			notes.append("固定地形 %s 数量 %d/%d" % [k, int(got.get(k, 0)), int(want[k])])
		if int(arena._fixed_visuals.get(k, 0)) != int(want[k]):
			fixed_ok = false
			notes.append("Arena %s 视觉数量 %d" % [k, int(arena._fixed_visuals.get(k, 0))])
	if arena._trap_pads.size() != 2:
		fixed_ok = false
		notes.append("Arena 捕兽夹视觉缺失 %d" % arena._trap_pads.size())
	if arena.FIXED_TERRAIN != FIXED_TERRAIN:
		fixed_ok = false
		notes.append("Arena/Main 地形表不一致")
	for r in drops:
		if String(drops[r].get("kind", "")) == "spring":
			fixed_ok = false
		if fixed.has(int(r)):
			fixed_ok = false
			notes.append("空投与固定地形重叠 %d" % int(r))
	# 旧存档的弹簧空投点加载时丢弃
	_apply_sections({"board": {"drops": [{"r": 6, "kind": "spring", "id": "spring"}], "events": []}})
	if not drops.is_empty():
		fixed_ok = false
		notes.append("旧弹簧空投未被丢弃")
	ok = ok and fixed_ok
	notes.append("固定地形=%s" % ("OK" if fixed_ok else "FAIL"))

	# 7b. 捕兽夹禁锢：被夹棋子不能选中，倒计时归零后恢复
	var jail_ok := true
	current_team = 0
	for q in pieces:
		q["cell"] = -1
		q["finished"] = false
		q["lane"] = -1
		q["jail"] = 0
	pieces[0]["cell"] = 5
	pieces[1]["cell"] = 6
	if not _legal_moves(3, true).has(0):
		jail_ok = false
	pieces[0]["jail"] = 2
	if _legal_moves(3, true).has(0):
		jail_ok = false
	_tick_jail(0)
	if int(pieces[0]["jail"]) != 1:
		jail_ok = false
	_tick_jail(0)
	if int(pieces[0]["jail"]) != 0:
		jail_ok = false
	if not _legal_moves(3, true).has(0):
		jail_ok = false
	pieces[0]["jail"] = 0
	ok = ok and jail_ok
	notes.append("捕兽夹禁锢=%s" % ("OK" if jail_ok else "FAIL"))

	# 8. 空投节奏：一轮 = 所有活跃队伍各轮到一次；每 5 轮（4 队 = 20 次行动）刷新一波
	_reset_wave_counter()
	var cadence_ok := true
	var n_teams := maxi(1, active_teams.size())
	var period := n_teams * DROP_ROUNDS
	for i2 in period * 2:
		_wave_advance(i2 % n_teams)
		var should := (i2 == period - 1) or (i2 == period * 2 - 1)
		if _wave_pending != should:
			cadence_ok = false
			notes.append("节奏第 %d 次行动 pending=%s" % [i2 + 1, _wave_pending])
		if _wave_pending:
			_wave_pending = false
	_reset_wave_counter()
	ok = ok and cadence_ok
	notes.append("空投节奏=%s" % ("OK" if cadence_ok else "FAIL"))

	# 9. 事件轮盘池：包含主题天灾与两个天罚；与主题相冲的天灾不进池
	var keep_theme := theme_id
	var roulette_ok := true
	for t in THEME_WEATHER:
		theme_id = String(t)
		var pool2 := _roulette_event_pool()
		for w in THEME_WEATHER[t]:
			if not pool2.has(String(w)):
				roulette_ok = false
				notes.append("%s 轮盘缺天灾 %s" % [t, w])
		for bad in hard_bans.get(t, []):
			if pool2.has(String(bad)):
				roulette_ok = false
				notes.append("%s 轮盘混入禁用天灾 %s" % [t, bad])
		for sid in SMITE_EVENTS:
			if not pool2.has(String(sid)):
				roulette_ok = false
				notes.append("%s 轮盘缺天罚 %s" % [t, sid])
			if not EVENT_TITLES.has(String(sid)) or not EVENT_COLORS.has(String(sid)) \
					or not EVENT_SYMBOLS.has(String(sid)):
				roulette_ok = false
				notes.append("%s 天罚元数据缺失 %s" % [t, sid])
		# 主题独占事件：必须进本主题轮盘，且有完整元数据与专属音效
		var ex_id := String(THEME_EVENT.get(t, ""))
		if ex_id != "":
			if not pool2.has(ex_id):
				roulette_ok = false
				notes.append("%s 轮盘缺独占事件 %s" % [t, ex_id])
			if not EVENT_TITLES.has(ex_id) or not EVENT_COLORS.has(ex_id) \
					or not EVENT_SYMBOLS.has(ex_id):
				roulette_ok = false
				notes.append("%s 独占事件元数据缺失 %s" % [t, ex_id])
			if sfx == null or not sfx.has_kind("ev_" + ex_id):
				roulette_ok = false
				notes.append("%s 独占事件音效缺失 %s" % [t, ex_id])
		if _build_roulette_segments("event").size() != 8:
			roulette_ok = false
	theme_id = keep_theme
	ok = ok and roulette_ok
	notes.append("事件轮盘池=%s" % ("OK" if roulette_ok else "FAIL"))

	# 10. 天罚：只选已出基地棋子；触发队 ≈50%，触发棋子在队内 ≈60%；只剩触发棋子时必中
	var saved: Array = []
	for q in pieces:
		saved.append([q["cell"], q["finished"]])
		q["cell"] = -1
		q["finished"] = false
	for cfg in [[0, 5], [1, 8], [4, 6], [8, 7], [12, 9]]:
		pieces[int(cfg[0])]["cell"] = int(cfg[1])
	var samples := 4000
	var hit_team := 0
	var hit_trigger := 0
	var smite_ok := true
	for _i in samples:
		var vi := _pick_smite_target(pieces[0])
		if vi < 0 or int(pieces[vi]["cell"]) < 0:
			smite_ok = false
			continue
		if int(pieces[vi]["team"]) == 0:
			hit_team += 1
			if vi == 0:
				hit_trigger += 1
	var p_team := float(hit_team) / float(samples)
	var p_piece := float(hit_trigger) / float(maxi(1, hit_team))
	if absf(p_team - 0.5) > 0.03 or absf(p_piece - 0.6) > 0.04:
		smite_ok = false
	for q in pieces:
		q["cell"] = -1
	pieces[0]["cell"] = 5
	if _pick_smite_target(pieces[0]) != 0:
		smite_ok = false
	for i3 in pieces.size():
		pieces[i3]["cell"] = saved[i3][0]
		pieces[i3]["finished"] = saved[i3][1]
	ok = ok and smite_ok
	notes.append("天罚概率=%s(队%.3f/子%.3f)" % ["OK" if smite_ok else "FAIL", p_team, p_piece])

	# 11. 点位复用：道具/事件空投点被踩后不消失，直到下一次整波刷新
	var keep_ok := true
	arena.clear_random_marks()
	drops.clear()
	event_cells.clear()
	_spawn_drop_batch(false)
	var ri_drop := -1
	for r in drops:
		ri_drop = int(r)
		break
	var ri_event := -1
	for r in event_cells:
		ri_event = int(r)
		break
	var was_over := game_over
	game_over = true
	var tester: Dictionary = pieces[0]
	if ri_drop >= 0:
		tester["cell"] = ri_drop
		_collect_drop(tester, ri_drop)
		if not drops.has(ri_drop):
			keep_ok = false
			notes.append("道具空投点被踩后消失")
	if ri_event >= 0:
		tester["cell"] = ri_event
		_consume_event_cell(tester, ri_event)
		if not event_cells.has(ri_event):
			keep_ok = false
			notes.append("事件空投点被踩后消失")
	game_over = was_over
	ok = ok and keep_ok
	notes.append("点位复用=%s" % ("OK" if keep_ok else "FAIL"))

	print("SELFTEST_EVENTS ", "OK" if ok else "FAIL", " ", notes)
	get_tree().quit()


## 雷域自测：直接击杀 / 电离传导 / 雷坑寿命 / 麻痹 2 回合 / 环形 3 格判定
func _run_thunder_selftest() -> void:
	var ok := true
	var notes: Array = []
	_start_match(0, 1, THUNDER_THEME, board_cells, char_styles)
	if _thunder_ring_dist(0, FIELDS - 1) != 1 or _thunder_ring_dist(2, FIELDS - 2) != 4:
		ok = false
		notes.append("环形距离")
	var fixed := _fixed_terrain()
	var ring := -1
	for r in range(4, FIELDS - 4):
		if not _is_safe_cell(r) and not fixed.has(r):
			ring = r
			break
	var crater_ring := (ring + 10) % FIELDS
	while _is_safe_cell(crater_ring) or fixed.has(crater_ring) or crater_ring == ring:
		crater_ring = (crater_ring + 1) % FIELDS
	for q in pieces:
		q["cell"] = -1
		q["stun"] = 0
		q["finished"] = false
		q["node"].position = _pt_pos("HM%d_%d" % [int(q["team"]) + 1, int(q["idx"]) + 1])
	var p0: Dictionary = pieces[0]
	var p1: Dictionary = pieces[1]
	var p4: Dictionary = pieces[4]
	var c0 := _cell_for_ring(0, ring)
	var c4 := _cell_for_ring(1, (ring + 2) % FIELDS)
	var c1 := _cell_for_ring(0, (ring + 8) % FIELDS)
	if c0 >= 0:
		p0["cell"] = c0
		p0["node"].position = _piece_cell_pos(p0)
	if c4 >= 0:
		p4["cell"] = c4
		p4["node"].position = _piece_cell_pos(p4)
	if c1 >= 0:
		p1["cell"] = c1
		p1["node"].position = _piece_cell_pos(p1)
	thunder_craters.clear()
	arena.clear_craters()
	await _thunder_play([
		{"r": ring, "kill": [0], "stun": [4], "crater": false},
		{"r": crater_ring, "kill": [], "stun": [], "crater": true},
	])
	if int(p0["cell"]) != -1:
		ok = false
		notes.append("直接击杀")
	if int(p4.get("stun", 0)) != THUNDER_STUN_TURNS:
		ok = false
		notes.append("电离麻痹值")
	if int(thunder_craters.get(crater_ring, 0)) != THUNDER_CRATER_ROUNDS:
		ok = false
		notes.append("雷坑寿命")
	if int(p1.get("stun", 0)) != 0:
		ok = false
		notes.append("范围外误伤")
	_tick_stun(1)
	if int(p4.get("stun", 0)) != THUNDER_STUN_TURNS - 1:
		ok = false
		notes.append("麻痹第 1 回合")
	_tick_stun(1)
	if int(p4.get("stun", 0)) != 0:
		ok = false
		notes.append("麻痹第 2 回合解除")
	notes.append("OK" if ok else "FAIL")
	print("SELFTEST_THUNDER ", "OK" if ok else "FAIL", " ", notes)
	get_tree().quit()


## 音频自测：逐条构建 RECIPES，校验时长/峰值/层数，并确认新增天罚事件在事件池
func _run_audio_selftest() -> void:
	var ok := true
	var notes: Array = []
	var disasters := [
		"w_storm", "w_tornado", "w_flood", "w_sand", "ev_blizzard",
		"ev_eruption", "w_quicksand", "w_geyser", "ev_meteor", "ev_earthquake",
	]
	var divine := ["ev_god_hand", "ev_buddha_palm", "ev_wanfo_chao", "ev_xianglong_youhui"]
	for kind in sfx.kinds():
		var st: Dictionary = sfx.stats(String(kind))
		var line_ok := float(st["duration"]) > 0.0
		if float(st["peak_db"]) < -30.0 or float(st["peak_db"]) > -1.0:
			line_ok = false
		if not line_ok:
			ok = false
		print("%-20s dur=%.2fs peak=%.2f dBFS loop=%s layers=%d src=%s %s" % [
			String(kind), float(st["duration"]), float(st["peak_db"]),
			"是" if bool(st["loop"]) else "否", int(st["layers"]),
			String(st["source"]), "OK" if line_ok else "FAIL"])
	for kind in disasters + divine:
		var st2: Dictionary = sfx.stats(String(kind))
		var lo := 1.5 if disasters.has(kind) else 1.0
		var layers_ok := int(st2["layers"]) >= 2
		var dur_ok := float(st2["duration"]) >= lo and float(st2["duration"]) <= 4.0
		if not layers_ok or not dur_ok:
			ok = false
			notes.append("%s 层=%d 时长=%.2f" % [kind, int(st2["layers"]), float(st2["duration"])])
	var pool: Array = _roulette_event_pool()
	for sid in ["wanfo_chao", "xianglong_youhui"]:
		if not pool.has(sid) or not EVENT_TITLES.has(sid) \
				or not EVENT_COLORS.has(sid) or not EVENT_SYMBOLS.has(sid):
			ok = false
			notes.append("%s 未进事件池或元数据缺失" % sid)
	if not sfx.has_kind("ev_wanfo_chao") or not sfx.has_kind("ev_xianglong_youhui"):
		ok = false
		notes.append("新天罚音效配方缺失")
	# 六款写实场景的专属环境音：必须已加载且长度正常
	for tid in ["suzhou", "taihe", "pingyao", "lujiazui", "venice", "iceland", "camp", "leiyu"]:
		var amb: AudioStream = _amb_streams.get(tid, null)
		if amb == null or amb.get_length() < 1.0:
			ok = false
			notes.append("%s 环境音缺失" % tid)
	print("AUDIO_SELFTEST ", "OK" if ok else "FAIL", " ", notes)
	get_tree().quit()


## 强制天罚事件：走真实 _trigger_event 管线，验证新事件能触发并播放对应音效
func _run_divine_test() -> void:
	_start_match(0, 1, theme_id, board_cells, char_styles)
	for i in 4:
		pieces[i]["cell"] = 5 + i * 3
		_snap_piece(pieces[i])
	var id := _test_divine
	_trigger_event(pieces[0], id, true)
	await get_tree().create_timer(1.3).timeout
	var in_pool: bool = _roulette_event_pool().has(id)
	var has_cue: bool = sfx.has_kind("ev_" + id)
	var good := in_pool and has_cue
	print("TEST_DIVINE ", "OK" if good else "FAIL", " id=%s title=%s pool=%s cue=%s" % [
		id, _event_title(id).replace(" ", ""), in_pool, has_cue])
	get_tree().quit()


func _run_rules_selftest() -> void:
	_start_match(0, 1, "frost", board_cells, char_styles)
	var p: Dictionary = pieces[0]
	var notes: Array = []
	# 总开关：关闭后点数与停稳修正全部失效
	rules_enabled = false
	theme_id = "cozy"
	notes.append(["off-roll", _theme_roll_total(5) == 5 and _theme_roll_total(1) == 1])
	theme_id = "frost"
	p["cell"] = 8
	await _theme_settle(p)
	notes.append(["off-settle", int(p["cell"]) == 8])
	theme_id = "dusk"
	p["cell"] = -1
	p["lane"] = -1
	await _advance(p, 0)
	notes.append(["off-dusk", int(p["cell"]) == 0])
	rules_enabled = true
	theme_id = "cozy"
	notes.append(["cozy", _theme_roll_total(5) == 6])
	theme_id = "dune"
	notes.append(["dune", _theme_roll_total(5) == 4])
	theme_id = "frost"
	p["lane"] = -1
	p["cell"] = 8
	await _theme_settle(p)
	notes.append(["frost", int(p["cell"]) == 9])
	theme_id = "clock"
	p["cell"] = 8
	await _theme_settle(p)
	var c1 := int(p["cell"])
	p["cell"] = 9
	await _theme_settle(p)
	notes.append(["clock", c1 == 9 and int(p["cell"]) == 9])
	theme_id = "ember"
	p["cell"] = 9
	await _theme_land(p)
	notes.append(["ember", int(p["cell"]) == 8])
	theme_id = "void"
	p["cell"] = 8
	await _theme_settle(p)
	notes.append(["void", int(p["cell"]) == 8 or int(p["cell"]) == 9])
	theme_id = "jade"
	notes.append(["jade", _theme_roll_total(1) == 3 and _theme_roll_total(5) == 5])
	# 六款写实场景的停稳规则：园林 +1 / 金殿 +1 / 雨街 +1 / 滨江 +2 / 水城 +1 / 黑沙滩 -1
	theme_id = "suzhou"
	p["lane"] = -1
	p["cell"] = 3
	await _theme_settle(p)
	notes.append(["suzhou", int(p["cell"]) == 4])
	theme_id = "taihe"
	p["cell"] = 5
	await _theme_settle(p)
	notes.append(["taihe", int(p["cell"]) == 6])
	theme_id = "pingyao"
	p["cell"] = 6
	await _theme_settle(p)
	notes.append(["pingyao", int(p["cell"]) == 7])
	theme_id = "lujiazui"
	p["lane"] = -1
	p["cell"] = 5
	await _theme_settle(p)
	notes.append(["lujiazui", int(p["cell"]) == 7])
	theme_id = "venice"
	p["cell"] = 6
	await _theme_settle(p)
	notes.append(["venice", int(p["cell"]) == 7])
	theme_id = "iceland"
	p["cell"] = 7
	await _theme_settle(p)
	notes.append(["iceland", int(p["cell"]) == 6])
	# Q 版主题：营地 6 倍数护盾
	theme_id = "camp"
	p["shield"] = false
	p["cell"] = 12
	await _theme_settle(p)
	var camp_ok: bool = int(p["cell"]) == 12 and bool(p["shield"])
	await _theme_settle(p)
	notes.append(["camp", camp_ok and int(p["cell"]) == 12 and bool(p["shield"])])
	theme_id = "dusk"
	p["cell"] = -1
	p["lane"] = -1
	await _advance(p, 0)
	notes.append(["dusk", int(p["cell"]) == 1])
	# 沙海：掷 6 经 -1 修正后是 5，仍必须能从基地出发
	current_team = 0
	theme_id = "dune"
	p["cell"] = -1
	p["lane"] = -1
	var dune_total: int = _theme_roll_total(6)
	notes.append(["dune-exit", dune_total == 5 and _legal_moves(dune_total, true).size() >= 1])
	notes.append(["dune-lock", _legal_moves(dune_total, false).is_empty()])
	# 安全区护盾链路：跃迁/换位/击退等直接落点也要发盾；炸弹只应破盾，不能击杀
	theme_id = "cozy"
	game_over = false
	human_teams = [0, 1, 2, 3]
	p["lane"] = -1
	p["finished"] = false
	p["shield"] = false
	p["cell"] = 10
	p["node"].position = _piece_cell_pos(p)
	_snap_piece(p)
	var safe_shield: bool = bool(p["shield"])
	print("SAFE_CHAIN cell=", int(p["cell"]) + 1, " safe=", _is_safe_cell(int(p["cell"])),
		" shield_after_arrival=", safe_shield)
	var caster: Dictionary = pieces[4]
	caster["cell"] = 1
	caster["lane"] = -1
	caster["finished"] = false
	caster["node"].position = _piece_cell_pos(caster)
	current_team = 1
	turn_stage = 0
	busy = false
	awaiting_pick = false
	card_mode = "bomb"
	card_stage = 0
	card_slot = 0
	cards[1] = ["bomb"]
	await _apply_card(0)
	var bomb_blocked: bool = int(p["cell"]) == 10 and not bool(p["shield"])
	print("BOMB_CHAIN target_cell=", int(p["cell"]) + 1, " blocked=", bomb_blocked,
		" shield_left=", bool(p["shield"]))
	notes.append(["safe-shield", safe_shield])
	notes.append(["bomb-blocked", bomb_blocked])
	var ok := true
	for n in notes:
		if not bool(n[1]):
			ok = false
	print("SELFTEST_RULES ", "OK" if ok else "FAIL", " ", notes)
	get_tree().quit()


func _start_match(mode: int, level: int, selected_theme: String, cells := 40, styles: Array = []) -> void:
	Engine.time_scale = BASE_TIME_SCALE
	game_mode = mode
	ai_level = level
	theme_id = selected_theme
	board_cells = clampi(cells, 40, 64)
	var new_styles: Array = []
	for t in 4:
		var s := t
		if t < styles.size():
			s = int(styles[t])
		new_styles.append(clampi(s, 0, Arena.PIECE_STYLE_COUNT - 1))
	var styles_changed := new_styles != char_styles
	char_styles = new_styles
	if board_cells != FIELDS:
		_apply_board_size(board_cells)
		_rebuild_arena()
	elif styles_changed:
		_rebuild_pieces()
	# 建场后音频必须已接上：漏接会让 fx_sound 静默跳过，真机只剩骰子声
	assert(arena.sfx != null, "Arena 音效未注入：检查 _make_arena() 是否设置 arena.sfx")
	# 客机不本地发声，只回放房主广播的音频事件，避免同一声音播两遍
	arena.local_sfx_enabled = net_role != "guest"
	arena.set_theme(theme_id)
	if hud != null:
		hud.set_theme_id(theme_id)
	_fit_camera()
	_refresh_rule_hint()
	if rules_enabled:
		_log("场景规则 · %s" % String(THEME_RULE_TEXT.get(theme_id, "")))
	else:
		_log("场景规则已关闭：%s 使用纯掷骰走格" % String(THEME_LABELS.get(theme_id, "本场景")))
	human_teams = [0] if mode == 0 else [0, 1, 2, 3]
	active_teams = [0, 1, 2, 3]
	match_started = true
	# 开局立即恢复 3D 渲染与棋盘逐帧动画
	_apply_power_state()
	game_over = false
	winner = -1
	busy = false
	awaiting_pick = false
	card_mode = ""
	card_slot = -1
	card_stage = 0
	card_self = -1
	_cancel_piece_pointer(false)
	_pick_pool = []
	boost_pending = -1
	double_team = -1
	frozen = [0, 0, 0, 0]
	skill_used = [0, 0, 0, 0]
	skill_boost = [0, 0, 0, 0]
	skill_flag = [0, 0, 0, 0]
	skill_locked = [-1, -1, -1, -1]
	passive_state = [0, 0, 0, 0]
	turn_stage = 0
	_skill_window = false
	last_dice = 0
	current_team = 0
	turn_count = 0
	six_streak = 0
	roulette_open = false
	_roulette_segments = []
	_roulette_spin_pending = false
	_pick_fx_sig = ""
	_duel_active = false
	_duel_pick = -1
	_duel_defender_pick = -1
	_duel_until = 0
	_duel_local_team = -1
	_duel_shown = false
	_duel_game = "rps"
	_duel_values = {}
	_duel_roll = 0
	_victory_shown = false
	_reset_wave_counter()
	_board_sig = ""
	cards = [[], [], [], []]
	captures = [0, 0, 0, 0]
	rolls = [0, 0, 0, 0]
	drops = {}
	event_cells = {}
	arena.clear_random_marks()
	for p in pieces:
		p["cell"] = -1
		p["finished"] = false
		p["shield"] = false
		p["node"].scale = Vector3.ONE
		p["node"].position = _pt_pos("HM%d_%d" % [p["team"] + 1, p["idx"] + 1])
		arena.reset_piece_visual(p["node"])
		arena.remove_shield(p["node"])
		_face_piece_default(p)
	arena.clear_marks()
	arena.clear_piece_marks()
	arena.clear_movable()
	arena.clear_selection()
	if hud:
		hud.hide_win()
		hud.hide_pick()
		hud.hide_roulette()
		hud.hide_duel()
		hud.set_dice(0)
	_apply_theme_audio()
	_seed_random_marks()
	_update_all()
	_log("———— 新对局 ————")
	_log("主题：%s · 棋盘：%d 格" % [String(THEME_LABELS.get(theme_id, "暮色竞技场")), FIELDS])
	_log("掷出 6 点出基地，精确点数进终点")
	_log("踩中道具 / 未知事件空投点会自动开启俄罗斯轮盘，转出什么拿什么")
	if mode == 0:
		_log("AI 难度：%s" % ["简单", "普通", "困难"][ai_level])
	_auto_save()
	_maybe_ai_turn()


func _reset_view() -> void:
	_fit_camera()


# ---------------------------------------------------------------- 棋盘工具

func _pt_pos(name: String) -> Vector3:
	if not pts.has(name):
		return Vector3(0, BOARD_Y, 0)
	var p: Array = pts[name]
	return Vector3(float(p[0]), BOARD_Y, float(p[2]))


func _path_point(team: int, cell: int) -> String:
	return paths[team][clampi(cell, 0, FIELDS - 1)]


func _piece_cell_pos(p: Dictionary) -> Vector3:
	if int(p.get("lane", -1)) >= 0:
		return _goal_pos(int(p["lane"]), int(p.get("lslot", 1)))
	if p["cell"] < 0:
		return _pt_pos("HM%d_%d" % [p["team"] + 1, p["idx"] + 1])
	return _pt_pos(_path_point(p["team"], p["cell"]))


func _goal_pos(team: int, slot: int) -> Vector3:
	return _pt_pos("GL%d_%d" % [team + 1, clampi(slot, 1, 4)])


# ---------------------------------------------------------------- 棋子朝向
## 默认朝向：基地内（cell<0）与终点通道面朝棋盘圆心；场上棋子面朝前进方向。
## 所有朝向最终都走 arena.piece_face_yaw()，这里只负责「朝哪」。
func _piece_default_dir(p: Dictionary) -> Vector3:
	var node: Node3D = p.get("node", null)
	if node == null or not is_instance_valid(node):
		return Vector3.ZERO
	if int(p.get("cell", -1)) < 0 or int(p.get("lane", -1)) >= 0:
		return Vector3(-node.position.x, 0.0, -node.position.z)
	var c := int(p["cell"])
	var d := _item_pos(p, mini(c + 1, FIELDS - 1)) - node.position
	d.y = 0.0
	if d.length() < 1.0 and c > 0:
		d = node.position - _item_pos(p, c - 1)
		d.y = 0.0
	return d


## 后退方向：沿路径往回；第 1 格没有后方，退化为朝圆心
func _piece_back_dir(p: Dictionary) -> Vector3:
	var node: Node3D = p.get("node", null)
	if node == null or not is_instance_valid(node):
		return Vector3.ZERO
	var c := int(p.get("cell", -1))
	if c <= 0:
		return Vector3(-node.position.x, 0.0, -node.position.z)
	var d := _item_pos(p, c - 1) - node.position
	d.y = 0.0
	return d


## 回基地的唯一落点流程：位置/缩放/重生/朝向一起处理，避免某条路径漏刷朝向
func _home_piece_visual(q: Dictionary) -> void:
	q["cell"] = -1
	q["lane"] = -1
	q["lslot"] = 0
	q["finished"] = false
	q["stun"] = 0
	arena.unstun_piece(q["node"])
	q["node"].position = _pt_pos("HM%d_%d" % [int(q["team"]) + 1, int(q["idx"]) + 1])
	q["node"].scale = Vector3.ONE
	q["node"].visible = true
	arena.piece_respawn(q["node"])
	_face_piece_default(q)


## 立即恢复默认朝向（基地/终点朝圆心，场上朝前进方向）
func _face_piece_default(p: Dictionary) -> void:
	var node: Node3D = p.get("node", null)
	if node == null or not is_instance_valid(node):
		return
	arena.piece_face_dir(node, _piece_default_dir(p))


## 平滑恢复默认朝向（走最短角路径，避免绕远路）
func _turn_piece_default(p: Dictionary, dur := 0.14) -> void:
	var node: Node3D = p.get("node", null)
	if node == null or not is_instance_valid(node):
		return
	var dir := _piece_default_dir(p)
	if absf(dir.x) + absf(dir.z) < 0.001:
		return
	var to := arena.piece_face_yaw(dir)
	var from := node.rotation.y
	var delta := wrapf(to - from, -PI, PI)
	if absf(delta) < 0.01:
		node.rotation.y = to
		return
	var t := create_tween()
	t.tween_property(node, "rotation:y", from + delta, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await t.finished


## 转身演出：原地旋身，root 偏航转向「后退方向」，期间棋子背对前进方向
func _turn_piece_around(p: Dictionary, color: Color) -> void:
	var node: Node3D = p.get("node", null)
	if node == null or not is_instance_valid(node):
		return
	arena.piece_turn(node)
	arena.event_ring(node.position, color)
	var dir := _piece_back_dir(p)
	if absf(dir.x) + absf(dir.z) < 0.001:
		await get_tree().create_timer(PieceAnim.TURN_TIME).timeout
		return
	var to := arena.piece_face_yaw(dir)
	var from := node.rotation.y
	var delta := wrapf(to - from, -PI, PI)
	var t := create_tween()
	t.tween_property(node, "rotation:y", from + delta, PieceAnim.TURN_TIME) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await t.finished


## 定身演出：挣扎动作 + 实体藤蔓/锁链 + 头顶「困 N」标牌
func _bind_piece(p: Dictionary, turns: int, color: Color, kind := "") -> void:
	p["jail"] = maxi(int(p.get("jail", 0)), turns)
	arena.piece_bind(p["node"])
	if kind == "vine":
		arena.bind_vines(p["node"], color)
	else:
		arena.bind_chains(p["node"], color)
	arena.jail_piece(p["node"], int(p["jail"]))
	_net_piece_sync(p)


func _is_ai(team: int) -> bool:
	# 客机：自己这一席一定是人类；其余按房主快照里的真人座位判断（房主那席也在里面）
	if net_role == "guest":
		return team != net_guest_team and not (team in human_teams)
	# 局域网房主：断线座位即使仍保留在 human_teams 里，也立刻交给 AI
	if net_role == "host" and team != 0:
		return lan == null or not lan.is_human_seat(team)
	return not (team in human_teams)


func _team_is_human(team: int) -> bool:
	if net_role == "host":
		return team == 0 or (lan != null and lan.is_human_seat(team))
	if net_role == "guest":
		return team == net_guest_team
	return team in human_teams


## 吃棋小游戏：随机抽一种玩法，真人参与，AI 兜底，房主唯一判定
func _duel_attack(p: Dictionary, q: Dictionary) -> bool:
	if _duel_force != 0:
		return _duel_force == 1
	var gid := _pick_minigame()
	var game: Dictionary = MINIGAMES[gid]
	var atk_team := int(p["team"])
	var def_team := int(q["team"])
	var automated := auto_mode or shot_path != "" or _lan_testplay > 0
	var atk_human := not automated and _team_is_human(atk_team)
	var def_human := not automated and _team_is_human(def_team)
	var atk_local := atk_human and _is_local_actor(atk_team)
	var def_local := def_human and _is_local_actor(def_team)
	var atk_remote := atk_human and net_role == "host" and not atk_local
	var def_remote := def_human and net_role == "host" and not def_local
	_duel_team = atk_team
	_duel_target_team = def_team
	_duel_target_idx = int(q["idx"])
	_duel_game = gid
	_duel_values = {}
	_duel_active = atk_human or def_human
	_duel_pick = -1 if atk_human else _minigame_default(gid)
	_duel_defender_pick = -1 if def_human else _minigame_default(gid)
	_duel_roll = randi_range(1, 6) if gid == "dice" else 0
	_duel_until = Time.get_ticks_msec() + 7200 if _duel_active else 0
	_duel_local_team = -1
	if _duel_active:
		_net_dirty = true
		_net_push_now()
		_net_fx("minigame", {"game": gid})
		arena.fx_sound("mg_start", -2.0)

	# 热座同屏时依次请攻方、守方操作；局域网两端同时看到自己的面板
	var local_teams: Array = []
	if atk_local:
		local_teams.append(atk_team)
	if def_local:
		local_teams.append(def_team)
	for team in local_teams:
		_duel_local_team = int(team)
		hud.show_minigame(gid, atk_team, def_team, int(q["idx"]), 6.0, int(team))
		var chosen := _clamp_minigame(gid, int(await hud.duel_chosen))
		if int(team) == atk_team:
			_duel_pick = chosen
			_duel_values[atk_team] = chosen
		else:
			_duel_defender_pick = chosen
			_duel_values[def_team] = chosen
	_duel_local_team = -1

	# 本地操作与客机回传可以并行；未回传的真人座位在超时后兜底
	while _duel_active and Time.get_ticks_msec() < _duel_until:
		var waiting_atk := atk_remote and _duel_pick < 0
		var waiting_def := def_remote and _duel_defender_pick < 0
		if not waiting_atk and not waiting_def:
			break
		await get_tree().create_timer(0.08).timeout
	var av := _duel_pick if _duel_pick >= 0 else _minigame_default(gid)
	var dv := _duel_defender_pick if _duel_defender_pick >= 0 else _minigame_default(gid)
	var win := _resolve_minigame(gid, av, dv, _duel_roll)
	var atxt := _minigame_text(gid, av, _duel_roll)
	var dtext := _minigame_text(gid, dv, _duel_roll)
	_log("吃棋小游戏 · %s：%s %s vs %s %s → %s" % [
		String(game.get("name", gid)), TEAM_NAMES[atk_team], atxt,
		TEAM_NAMES[def_team], dtext, "攻击方胜利" if win else "防守方守住"])
	if _duel_active:
		if not local_teams.is_empty():
			hud.minigame_result(gid, atxt, dtext, win, _duel_roll)
		_net_fx("duel_result", {
			"game": gid, "atk": av, "def": dv, "win": win,
			"atk_txt": atxt, "def_txt": dtext, "roll": _duel_roll,
		})
		# 给两端看清结果，再关闭快照中的对决状态，避免客机面板被提前收掉
		await get_tree().create_timer(1.05).timeout
	_duel_active = false
	_duel_until = 0
	_duel_local_team = -1
	_net_dirty = true
	_net_push_now()
	return win


func _pick_minigame() -> String:
	if _duel_force_game != "" and MINIGAMES.has(_duel_force_game):
		return _duel_force_game
	var ids: Array = MINIGAMES.keys()
	return String(ids[randi() % ids.size()])


func _minigame_max(gid: String) -> int:
	match gid:
		"rps":
			return 2
		"dice":
			return 5
		"timing":
			return 100
		"tug":
			return 30
	return 2


func _minigame_default(gid: String) -> int:
	match gid:
		"rps", "dice":
			return randi() % (_minigame_max(gid) + 1)
		"timing":
			return 50
		"tug":
			return 6
	return 0


func _clamp_minigame(gid: String, value: int) -> int:
	return clampi(value, 0, _minigame_max(gid))


## 统一判定：攻击方胜 = 吃棋成功；平局一律守方守住
func _resolve_minigame(gid: String, a: int, d: int, roll: int) -> bool:
	match gid:
		"rps":
			# 0 石头 / 1 剪刀 / 2 布：守方下标比攻方大 1 时攻方胜
			return (d - a + 3) % 3 == 1
		"dice":
			var ar := absi((a + 1) - roll)
			var dr := absi((d + 1) - roll)
			return ar < dr
		"timing":
			return absi(a - 50) < absi(d - 50)
		"tug":
			return a > d
	return false


func _minigame_text(gid: String, value: int, roll: int) -> String:
	match gid:
		"rps":
			var names := ["石头", "剪刀", "布"]
			return String(names[clampi(value, 0, 2)])
		"dice":
			return "点数 %d（开奖 %d）" % [clampi(value, 0, 5) + 1, roll]
		"timing":
			return "偏差 %d" % absi(value - 50)
		"tug":
			return "%d 次" % value
	return str(value)


## 设置页开关：吃棋对决总开关
func _on_duel_toggled(on: bool) -> void:
	duel_enabled = on
	_save_prefs()


## 小游戏面板回传的输入；客机按座位发给房主，本机按当前攻守身份记录
func _on_duel_chosen(value: int) -> void:
	var v := _clamp_minigame(_duel_game, value)
	if net_role == "guest":
		if lan != null and _duel_shown:
			lan.send_intent({"a": "duel", "v": v, "game": _duel_game})
		return
	if not _duel_active:
		return
	_duel_values[_duel_local_team] = v
	if _duel_local_team == _duel_team:
		_duel_pick = v
	elif _duel_local_team == _duel_target_team:
		_duel_defender_pick = v


## 按参与队伍轮转（局域网只有红蓝两队时自动跳过绿/黄）
func _next_team(team: int) -> int:
	var i := active_teams.find(team)
	if i < 0:
		i = 0
	return int(active_teams[(i + 1) % active_teams.size()])


func _team_display(team: int) -> String:
	return TEAM_NAMES[team] + ("（AI）" if _is_ai(team) else "")


func _ring_idx(p: Dictionary) -> int:
	if p["cell"] < 0:
		return -1
	return int(ring_index.get(_path_point(p["team"], p["cell"]), -1))


## 反查：某队要站在物理环道第 ri 格，需要把 cell 设成多少
func _cell_for_ring(team: int, ri: int) -> int:
	for c in FIELDS:
		if int(ring_index.get(_path_point(team, c), -1)) == ri:
			return c
	return -1


func _team_progress(team: int) -> int:
	var best := -1
	for p in pieces:
		if p["team"] == team and not p["finished"] and p["cell"] > best:
			best = p["cell"]
	return best


# ---------------------------------------------------------------- 规则

func _legal_moves(total: int, leave_base_ok := false) -> Array:
	var out: Array = []
	for i in pieces.size():
		var p: Dictionary = pieces[i]
		if p["team"] != current_team or p["finished"] or int(p.get("lane", -1)) >= 0:
			continue
		# 被捕兽夹夹住 / 被雷域麻痹的棋子不能选中
		if int(p.get("jail", 0)) > 0 or int(p.get("stun", 0)) > 0:
			continue
		# 九转还魂复活的棋子本回合不能再移动
		if i == int(skill_locked[current_team]):
			continue
		if p["cell"] < 0:
			# 出基地看原始骰面 6 或修正后 6：沙海 -1 不会把 6 点锁死在基地
			if leave_base_ok or total == 6:
				out.append(i)
		elif p["cell"] + total <= FIELDS - 1:
			out.append(i)
	return out


func _cell_step() -> int:
	return maxi(FIELDS / 4, 1)


func _is_safe_cell(cell: int) -> bool:
	return cell >= 0 and cell % _cell_step() == 0


## 固定特殊地形：环道常驻，所有队伍经过都会触发；位置用「段号 + 段内比例」描述，
## 自动适配 40 / 52 / 64 格棋盘，并避开安全格（每段起点）。
const FIXED_TERRAIN := [
	{"kind": "spring", "offset": 0.40, "sections": [0, 1, 2, 3]},
	{"kind": "trap", "offset": 0.90, "sections": [0, 2]},
	{"kind": "boost", "offset": 0.70, "sections": [0, 2]},
	{"kind": "portal", "offset": 0.20, "sections": [0, 2]},
	{"kind": "cache", "offset": 0.60, "sections": [1, 3]},
	{"kind": "spike", "offset": 0.30, "sections": [1, 3]},
]
const TERRAIN_NAMES := {
	"spring": "弹 簧", "trap": "捕 兽 夹", "boost": "疾 风 踏 板",
	"portal": "传 送 门", "cache": "补 给 宝 箱", "spike": "尖 刺 陷 阱",
}
const TERRAIN_COLORS := {
	"spring": Color("c8a8ff"), "trap": Color("c0c8d8"), "boost": Color("7fe6ff"),
	"portal": Color("b484ff"), "cache": Color("ffd166"), "spike": Color("ff7a6a"),
}


## 固定地形的环道位置（ring index → 地形 id）
func _fixed_terrain() -> Dictionary:
	var out: Dictionary = {}
	var step := _cell_step()
	for row in FIXED_TERRAIN:
		for sec in row["sections"]:
			var ri := int(sec) * step + int(float(step) * float(row["offset"]))
			if ri <= 0 or ri >= FIELDS or _is_safe_cell(ri) or out.has(ri):
				continue
			out[ri] = String(row["kind"])
	return out


## 事件/天灾共用的标题、颜色、符号查询（天灾只在事件轮盘里出现）
func _event_title(id: String) -> String:
	if EVENT_TITLES.has(id):
		return String(EVENT_TITLES[id])
	if WEATHER.has(id):
		return String(WEATHER[id]["name"])
	return id


func _event_color(id: String) -> Color:
	if EVENT_COLORS.has(id):
		return EVENT_COLORS[id]
	if WEATHER.has(id):
		return WEATHER[id]["color"]
	return Color.WHITE


func _event_symbol(id: String) -> String:
	if EVENT_SYMBOLS.has(id):
		return String(EVENT_SYMBOLS[id])
	if WEATHER.has(id):
		return String(WEATHER[id]["symbol"])
	return "?"


## 落点是否压着敌方棋子（只做判断，不改状态；用于决定「跳杀」还是逐格走）
func _has_enemy_at(p: Dictionary, cell: int) -> bool:
	if cell < 0 or _is_safe_cell(cell):
		return false
	var point := _path_point(int(p["team"]), cell)
	for q in pieces:
		if q["team"] == p["team"] or q["finished"] or int(q.get("lane", -1)) >= 0 or int(q["cell"]) < 0:
			continue
		if _path_point(int(q["team"]), int(q["cell"])) == point:
			return true
	return false


func _resolve_capture(p: Dictionary, from_cell := -1) -> bool:
	if _is_safe_cell(p["cell"]):
		return false
	var point := _path_point(p["team"], p["cell"])
	# 一次踩落只结算一次：同格的护盾各破一层，但最多只吃一枚未带盾的敌子。
	# 先快照当格的敌子，避免结算过程中 cell/护盾变化影响后续判断。
	var blocked: Array = []
	var target: Dictionary = {}
	for q in pieces:
		if q["team"] == p["team"] or q["finished"] or int(q.get("lane", -1)) >= 0 or q["cell"] < 0:
			continue
		if _path_point(q["team"], q["cell"]) != point:
			continue
		if q["shield"]:
			blocked.append(q)
		elif target.is_empty():
			target = q
	if blocked.is_empty() and target.is_empty():
		return false
	# 暗器使·先手：被吃棋时，若攻击者有护盾，先击破其护盾
	if not target.is_empty() and _role_id(int(target["team"])) == "anqi" and bool(p.get("shield", false)):
		p["shield"] = false
		arena.remove_shield(p["node"])
		arena.pulse(p["node"].position, Color("b79cff"))
		_log("暗器使·先手：%s 的护盾被击破" % TEAM_NAMES[int(p["team"])])
	# 吃棋对决：只针对真正要吃掉的那枚发起；输或平则攻击方退回吃棋前的格子
	if not target.is_empty() and duel_enabled and not await _duel_attack(p, target):
		if from_cell >= 0:
			p["cell"] = from_cell
			arena.piece_recoil(p["node"], p["node"].position - target["node"].position, 1.4)
			await _hop_to(p, _piece_cell_pos(p), false, "pushed")
		_log("对决失利：%s 的 %d 号棋子退回第 %d 格" % [
			TEAM_NAMES[p["team"]], p["idx"] + 1, int(p["cell"]) + 1])
		_play(click_player)
		return false
	# 帝王·威仪：每局第一次被吃棋时，改为退回 2 格，不回国基地
	if not target.is_empty() and _role_id(int(target["team"])) == "diwang" \
			and _passive_once(int(target["team"]), PB_GAME):
		var dt: Dictionary = target
		var dback := mini(2, int(dt["cell"]))
		dt["cell"] = maxi(0, int(dt["cell"]) - dback)
		arena.piece_hit(dt["node"])
		await _hop_to(dt, _piece_cell_pos(dt), false, "pushed")
		arena.pulse(dt["node"].position, Color("ffd36a"))
		_log("帝王·威仪：%s 的 %d 号棋子改为后退 %d 格，不回国基地" % [
			TEAM_NAMES[int(dt["team"])], int(dt["idx"]) + 1, dback])
		return false
	# 同格带盾的：只破盾，不死（每枚只破一层），并同步给客机播一次
	for q in blocked:
		q["shield"] = false
		arena.remove_shield(q["node"])
		_log("%s 的护盾挡下了攻击" % TEAM_NAMES[q["team"]])
		arena.pulse(q["node"].position, Color("8fe6ff"))
		arena.fx_sound("cap_block")
		_net_fx("block", {"i": int(q["team"]) * PIECES_PER_TEAM + int(q["idx"]),
			"color": Color("8fe6ff").to_html(false)})
		# 镖师·护镖：护盾被吃棋击破时，攻击者后退 1 格
		if _role_id(int(q["team"])) == "biaoshi" and int(p["cell"]) > 0:
			p["cell"] = int(p["cell"]) - 1
			await _hop_to(p, _piece_cell_pos(p), false, "pushed")
			_log("镖师·护镖：%s 的 %d 号棋子被反震后退 1 格" % [
				TEAM_NAMES[int(p["team"])], int(p["idx"]) + 1])
	if target.is_empty():
		# 只破了盾，没有吃到子：不算一次吃棋（不给额外回合）
		return false
	var q: Dictionary = target
	var pos: Vector3 = q["node"].position
	var home: Vector3 = _pt_pos("HM%d_%d" % [q["team"] + 1, q["idx"] + 1])
	# 慢动作踩爆：整段过程把时间放慢，读得清跳跃、滞空与压扁（音效由 capture_stomp 内部按阶段播放）
	Engine.time_scale = 0.65
	# 命中前把镜头推到攻守之间，让角色动作占住画面（结束后统一回位）
	_cine_aim(p["node"].position, pos)
	# 命中帧才写游戏状态：闪白、震屏、战报、残魂全部在砸中那一瞬发生
	var on_hit := func() -> void:
		q["cell"] = -1
		q["lane"] = -1
		q["lslot"] = 0
		q["finished"] = false
		captures[p["team"]] += 1
		hud.screen_flash(Color(1, 1, 1), 0.18)
		hud.screen_flash(TEAM_COLORS[p["team"]], 0.26)
		_shake(0.30, 18.0)
		arena.piece_soul(pos, home, TEAM_COLORS[q["team"]])
		_log("%s 吃掉了 %s 的 %d 号棋子" % [TEAM_NAMES[p["team"]], TEAM_NAMES[q["team"]], q["idx"] + 1])
		_net_fx("capture", {"color": TEAM_COLORS[p["team"]].to_html(false)})
	# 每个职业三套击杀动作轮换：0 跃斩 / 1 横扫 / 2 压顶
	var kv: int = int(p.get("kills", 0))
	p["kills"] = kv + 1
	var kstyle: int = Arena.style_class(int(char_styles[int(p["team"])])) \
		if int(p["team"]) < char_styles.size() else 0
	await arena.capture_stomp(p["node"], q["node"], TEAM_COLORS[p["team"]], on_hit, kstyle, kv)
	Engine.time_scale = BASE_TIME_SCALE
	_home_piece_visual(q)
	# 吃子奖励：抽一张道具卡
	if cards[p["team"]].size() < 4:
		_draw_card(p["team"], false, Vector3(pos.x, BOARD_Y, pos.z))
	# 女将·军威：每次吃棋胜利后额外前进 1 格（不触发落点）
	if _role_id(int(p["team"])) == "nvjiang" and int(p["cell"]) < FIELDS - 1:
		p["cell"] = int(p["cell"]) + 1
		_net_piece_sync(p)
		await _hop_to(p, _piece_cell_pos(p))
		arena.pulse(p["node"].position, Color("ff6a5c"))
		_log("女将·军威：%s 的 %d 号棋子吃棋后额外前进 1 格" % [
			TEAM_NAMES[int(p["team"])], int(p["idx"]) + 1])
		if int(p["cell"]) >= FIELDS - 1:
			await _finish_piece(p)
	# 特写结束，镜头回到平时的俯视取景
	_cine_restore()
	_play(click_player)
	return true


func _advance(p: Dictionary, steps: int) -> bool:
	var from_cell := -1
	var pounce := false
	if p["cell"] < 0:
		p["cell"] = 0
		# 场景规则：云梯 —— 出基地直接踩到第 2 格
		if rules_enabled and theme_id == "dusk" and FIELDS > 1:
			p["cell"] = 1
			_log("场景规则 · 云梯：%s 直接落在第 2 格" % TEAM_NAMES[p["team"]])
		await _hop_to(p, _piece_cell_pos(p), true)
		arena.pulse(_piece_cell_pos(p), TEAM_COLORS[p["team"]])
	else:
		from_cell = p["cell"]
		var dest: int = mini(int(p["cell"]) + steps, FIELDS - 1)
		# 跳杀：这一步会落在敌子上时，不再逐格走过去，直接从起跳点跃过去，
		# 让「位移」和「击杀」合成同一段动作（落点坐标照常写入，吃棋判定不变）
		if _has_enemy_at(p, dest):
			pounce = true
			p["cell"] = dest
			_net_piece_sync(p)
			_log("跳杀：%s 的 %d 号棋子直接跃向第 %d 格" % [
				TEAM_NAMES[p["team"]], int(p["idx"]) + 1, dest + 1])
		else:
			for _i in steps:
				if p["cell"] >= FIELDS - 1:
					break
				from_cell = p["cell"]
				p["cell"] += 1
				await _hop_to(p, _piece_cell_pos(p), _i == steps - 1 or int(p["cell"]) >= FIELDS - 1)
	# 跳杀时落点被敌子占着，不再触发「冰面滑行 / 齿轮咬合 / 虚空裂隙」这类停稳位移，
	# 否则会把棋子从敌子格上滑开，跳杀永远打不出来
	if not pounce:
		await _theme_settle(p)
	var captured: bool = await _resolve_capture(p, from_cell)
	# 跳杀落点必须是逻辑格子：击杀成功时 GLB 骨骼只播攻击动作、不移动根节点，
	# 这里统一补跳，避免「吃掉敌子后本体还停在起跳格」。被护盾挡下同样补位。
	if pounce and int(p.get("lane", -1)) < 0 and int(p["cell"]) >= 0:
		var want: Vector3 = _piece_cell_pos(p)
		if p["node"].position.distance_to(want) > 2.0:
			await _hop_to(p, want)
	await _theme_land(p)
	arena.pulse(_piece_cell_pos(p), TEAM_COLORS[p["team"]])
	if p["cell"] == FIELDS - 1:
		await _finish_piece(p)
	return captured


## 场景规则 · 掷骰点数修正（牧野 +1 / 沙海 -1）
func _theme_roll_total(total: int) -> int:
	if not rules_enabled:
		return total
	if theme_id == "cozy":
		_log("场景规则 · 牧野微风：点数 +1")
		return total + 1
	if theme_id == "dune" and total > 1:
		_log("场景规则 · 流沙陷足：点数 -1")
		return total - 1
	if theme_id == "jade" and total < 3:
		_log("场景规则 · 丛林捷径：点数至少 3")
		return 3
	return total


## 场景规则 · 停稳后的额外移动（冰面滑行 / 虚空裂隙 / 齿轮咬合）
func _theme_settle(p: Dictionary) -> void:
	if not rules_enabled:
		return
	if int(p.get("lane", -1)) >= 0 or int(p["cell"]) >= FIELDS - 1:
		return
	var reason := ""
	var delta := 1
	var shield_gain := false
	match theme_id:
		"frost":
			reason = "冰面滑行"
		"void":
			if randf() < 0.2:
				reason = "虚空裂隙"
		"clock":
			if int(p["cell"]) > 0 and int(p["cell"]) % 4 == 0:
				reason = "齿轮咬合"
		"suzhou":
			if int(p["cell"]) > 0 and int(p["cell"]) % 3 == 0:
				reason = "曲廊回环"
		"taihe":
			if int(p["cell"]) > 0 and int(p["cell"]) % 5 == 0:
				reason = "殿前御道"
		"pingyao":
			if int(p["cell"]) > 0 and int(p["cell"]) % 6 == 0:
				reason = "雨街湿滑"
		"lujiazui":
			if int(p["cell"]) > 0 and int(p["cell"]) % 5 == 0:
				reason = "江潮推送"
				delta = 2
		"venice":
			if int(p["cell"]) > 0 and int(p["cell"]) % 2 == 0:
				reason = "运河顺流"
		"iceland":
			if int(p["cell"]) > 0 and int(p["cell"]) % 7 == 0:
				reason = "玄武岩脊"
				delta = -1
		"camp":
			if int(p["cell"]) > 0 and int(p["cell"]) % 6 == 0 and not bool(p.get("shield", false)):
				reason = "篝火庇护"
				shield_gain = true
	if reason == "":
		return
	_qa_rules += 1
	if shield_gain:
		p["shield"] = true
		arena.add_shield(p["node"])
		arena.pulse(_piece_cell_pos(p), Color("bff0a0"))
		_log("场景规则 · 篝火庇护：%s %d 号获得护盾" % [
			TEAM_NAMES[p["team"]], int(p["idx"]) + 1])
		return
	p["cell"] = clampi(int(p["cell"]) + delta, 1, FIELDS - 1)
	await _hop_to(p, _piece_cell_pos(p), false, "pushed" if delta < 0 else "step")
	_log("场景规则 · %s：%s %d 号%s第 %d 格" % [
		reason, TEAM_NAMES[p["team"]], int(p["idx"]) + 1,
		"被退回" if delta < 0 else "被带到", int(p["cell"]) + 1])


## 场景规则 · 吃子结算之后（熔岩灼退）
func _theme_land(p: Dictionary) -> void:
	if not rules_enabled:
		return
	if int(p.get("lane", -1)) >= 0 or int(p["cell"]) >= FIELDS - 1:
		return
	if theme_id != "ember":
		return
	if int(p["cell"]) > 0 and int(p["cell"]) % 3 == 0:
		_qa_rules += 1
		p["cell"] = int(p["cell"]) - 1
		await _hop_to(p, _piece_cell_pos(p), false, "pushed")
		arena.piece_hit(p["node"])
		_log("场景规则 · 灼热地面：%s %d 号被烫退 1 格" % [
			TEAM_NAMES[p["team"]], int(p["idx"]) + 1])


func _finish_piece(p: Dictionary) -> void:
	var slot := _free_goal_slot(int(p["team"]))
	p["finished"] = true
	p["lane"] = int(p["team"])
	p["lslot"] = slot
	p["cell"] = FIELDS - 1
	var pos := _goal_pos(p["team"], slot)
	await _hop_to(p, pos)
	# 进入终点通道后面朝圆心
	_face_piece_default(p)
	arena.flash_piece(p["node"])
	arena.pulse(pos, TEAM_COLORS[p["team"]])
	arena.finish_beam(pos, TEAM_COLORS[p["team"]])
	_play(click_player)
	_log("%s 的 %d 号棋子抵达终点" % [TEAM_NAMES[p["team"]], p["idx"] + 1])


func _free_goal_slot(team: int) -> int:
	var used := {}
	for q in pieces:
		if int(q.get("lane", -1)) == team:
			used[int(q.get("lslot", 0))] = true
	for s in range(PIECES_PER_TEAM, 0, -1):
		if not used.has(s):
			return s
	return 1


## 换位/瞬移落点统一结算：终点入口格 → 进入终点通道；安全格 → 补护盾。
## 普通走棋在 _advance 里已经做了这两件事，换位是直接写 cell/lane，必须单独补。
func _settle_swap_arrival(q: Dictionary) -> void:
	if int(q.get("lane", -1)) < 0 and int(q.get("cell", -1)) == FIELDS - 1:
		await _finish_piece(q)
	else:
		q["finished"] = int(q.get("lane", -1)) == int(q["team"])
	_grant_safe_shield(q, true)


func _check_win(team: int) -> bool:
	for q in pieces:
		if q["team"] == team and int(q.get("lane", -1)) != team:
			return false
	game_over = true
	winner = team
	awaiting_pick = false
	_pick_pool = []
	arena.clear_marks()
	arena.clear_piece_marks()
	arena.clear_movable()
	arena.clear_selection()
	hud.hide_duel()
	hud.hide_roulette()
	_play_victory(team)
	_log("★ %s 全部棋子到达终点，获胜！" % TEAM_NAMES[team])
	_update_all()
	return true


## 本机视角是胜利还是失败：联机看客机座位，单机看红队，热座视为全本地
func _local_result_kind(team: int) -> String:
	if net_role == "guest":
		return "win" if team == net_guest_team else "loss"
	if net_role == "host":
		return "win" if team == 0 else "loss"
	if game_mode == 0:
		return "win" if team == 0 else "loss"
	return "win"


## 胜负演出：房主/单机触发，广播给客机；两端同一套 3D + HUD
func _play_victory(team: int) -> void:
	if _victory_shown:
		return
	_victory_shown = true
	_net_fx("victory", {"team": team})
	_show_victory_local(team, true)


func _show_victory_local(team: int, animate := true) -> void:
	if team < 0 or team > 3:
		return
	if _victory_shown and not animate:
		return
	_victory_shown = true
	var kind := _local_result_kind(team)
	var color: Color = TEAM_COLORS[team]
	var title := "胜 利"
	var subtitle := "%s 全员抵达终点" % TEAM_NAMES[team]
	if kind == "loss":
		title = "惜 败"
		subtitle = "%s 抢先抵达终点" % TEAM_NAMES[team]
	elif net_role != "guest" and net_role != "host" and game_mode != 0:
		title = "%s 胜 利" % TEAM_NAMES[team]
	var stats := "掷骰 %d 次 · 吃子 %d 次 · 抽卡 %d 张" % [
		rolls[team], captures[team], cards[team].size()]
	var title_color := Color("ffd166") if kind == "win" else Color("9fb0c8")
	if animate:
		_cine_restore(0.15)
		var goal := _goal_pos(team, 1)
		if kind == "win":
			_cine_to(goal + Vector3(0, 40.0, 0), cam_yaw + 0.55,
				deg_to_rad(17.0), 980.0, 1.5)
		else:
			_cine_to(Vector3(0.0, 30.0, 0.0), cam_yaw - 0.2,
				deg_to_rad(48.0), 2700.0, 1.7)
		if kind == "win":
			arena.victory_fx(team, goal, color, true)
		else:
			# 失败视角只播冷灰雨与暗环，不抢对手的庆祝
			arena.defeat_fx(goal)
		for q in pieces:
			if int(q["team"]) == team:
				arena.piece_victory(q["node"])
		Engine.time_scale = 0.62
		await get_tree().create_timer(2.0, true, false, true).timeout
		Engine.time_scale = BASE_TIME_SCALE
	hud.show_result(kind, title, subtitle, title_color, stats)
	_update_all()


## 走一格：起跳一记脚步，最后一格换成更沉的一步（与逐格起落对拍）
## mode = "step" 走棋小跳；mode = "pushed" 被推 / 后退（面向不变、身体后倾，不跳）
func _hop_to(p: Dictionary, target: Vector3, heavy := false, mode := "step") -> void:
	_net_piece_sync(p)
	var node: Node3D = p["node"]
	var d := target - node.position
	d.y = 0.0
	if d.length() > 1.0:
		node.rotation.y = arena.piece_face_yaw(d)
		var pitch := 1.0 + float(int(p["team"])) * 0.03 + randf_range(-0.05, 0.05)
		arena.fx_sound("step_land" if heavy else "step", -1.0 if heavy else -4.0, pitch)
	if mode == "pushed":
		arena.piece_pushed(node)
	else:
		arena.piece_step(node, heavy)
	var dur := PieceAnim.PUSHED_TIME if mode == "pushed" else PieceAnim.STEP_TIME
	var t := create_tween()
	t.set_trans(Tween.TRANS_SINE)
	t.tween_property(node, "position:x", target.x, dur)
	t.parallel().tween_property(node, "position:z", target.z, dur)
	await t.finished
	if is_instance_valid(node):
		node.position = target
		# 后退过程中棋子背对前进方向；落定后回到默认朝向
		if mode == "pushed":
			await _turn_piece_default(p)


# ---------------------------------------------------------------- 回合流程

func _on_roll_pressed() -> void:
	if net_role == "guest":
		if _is_local_actor(current_team) and not busy and not awaiting_pick and card_mode == "" and match_started:
			lan.send_intent({"a": "roll"})
		return
	if net_role == "host" and current_team != 0:
		return
	# 不是本机座位（单机里就是 AI 回合）时，误触骰子不得替 AI 掷骰；
	# 同一回合已经掷过（turn_stage≥1）也不再接受重复派发。
	if not _is_local_actor(current_team) or turn_stage != 0:
		return
	if busy or game_over or awaiting_pick or card_mode != "" or not match_started:
		return
	_do_roll()


func _do_roll() -> void:
	# 权威入口兜底：同一回合只允许一次掷骰，挡住重复 intent / 延迟输入
	if busy or game_over or not match_started or turn_stage != 0:
		return
	busy = true
	awaiting_pick = false
	card_mode = ""
	card_stage = 0
	_pick_pool = []
	hud.hide_pick()
	arena.clear_marks()
	arena.clear_piece_marks()
	arena.clear_movable()
	arena.clear_selection()
	hud.set_roll_enabled(false, "掷骰中…")
	_update_all()

	var team_now := current_team
	var raw := randi_range(1, 6)
	# 机关傀·校准：每轮第一次掷出 1 自动重掷
	if raw == 1 and _role_id(team_now) == "jiguan" and _passive_once(team_now, PB_TURN):
		var again := randi_range(1, 6)
		_log("机关傀·校准：重掷 1 → %d" % again)
		raw = again
	last_dice = raw
	rolls[team_now] += 1
	var total := raw
	if boost_pending == team_now:
		total += 2
		boost_pending = -1
	if double_team == team_now:
		total *= 2
		double_team = -1
	# 场景规则：牧野顺风 +1 / 沙海陷足 -1（对双方一致）
	total = _theme_roll_total(total)
	# 职业技能给的额外步数（青锋 +2 / 红缨 +3 / 龙吟 +3）
	if skill_boost[team_now] != 0:
		total += int(skill_boost[team_now])
		_log("职业技能加成：移动 +%d" % int(skill_boost[team_now]))
		skill_boost[team_now] = 0
	# 剑客·剑意：掷出 6 额外 +1
	if raw == 6 and _role_id(team_now) == "jianke":
		total += 1
		_log("剑客·剑意：掷出 6，本次移动额外 +1")
	# 御龙使·龙威：每次掷出 6 获得护盾
	if raw == 6 and _role_id(team_now) == "yulong":
		var lp_i := _lead_piece(team_now)
		if lp_i >= 0:
			var lp: Dictionary = pieces[lp_i]
			lp["shield"] = true
			arena.add_shield(lp["node"])
			_log("御龙使·龙威：%d 号棋子获得护盾" % (int(lp["idx"]) + 1))
	pending_total = total
	turn_stage = 1
	# AI / --auto：掷骰后立即判断职业技能（加成、翻转、额外掷骰）
	if (auto_mode or _is_ai(team_now)) and int(skill_used[team_now]) == 0:
		await _use_skill(team_now)
		if game_over:
			return
		total = pending_total
	hud.set_dice(raw, total)
	_net_fx("dice", {"raw": raw, "total": total, "team": current_team})
	_play(dice_player)
	# 功能拓展：连续两次掷出 6 点触发「双六连击」，额外抽一张道具卡
	if raw == 6:
		six_streak += 1
	else:
		six_streak = 0
	if six_streak >= 2:
		six_streak = 0
		var lead_i := _lead_piece(current_team)
		var drop_pos := Vector3.ZERO
		if lead_i >= 0:
			var lp: Dictionary = pieces[lead_i]
			drop_pos = Vector3(lp["node"].position.x, BOARD_Y, lp["node"].position.z)
		if _draw_card(current_team, true, drop_pos):
			_toast("双六连击", "%s 连续两次掷出 6 点，额外获得一张道具卡" % TEAM_NAMES[current_team],
				Color("ffe066"))
			hud.screen_flash(Color("ffe066"), 0.3)
			_log("%s 连续两次掷出 6 点，额外抽到「%s」" % [TEAM_NAMES[current_team],
				ITEM_NAMES.get(cards[current_team][cards[current_team].size() - 1], "道具")])
	# 乐师·余音：每轮第一次掷出 6 抽 1 张道具
	if raw == 6 and _role_id(team_now) == "yueshi" and _passive_once(team_now, PB_TURN):
		if _draw_card(team_now, true):
			_log("乐师·余音：掷出 6，抽到「%s」" % ITEM_NAMES.get(cards[team_now][cards[team_now].size() - 1], "道具"))
	_log("%s 掷出 %d 点%s" % [_team_display(current_team), raw,
		"（强化后 %d）" % total if total != raw else ""])
	await arena.roll_dice(raw)

	var legal := _legal_moves(total, raw == 6)
	if legal.is_empty():
		_play(nope_player)
		_log("没有可以移动的棋子")
		await get_tree().create_timer(0.7).timeout
		_finish_turn(raw == 6)
		return

	if legal.size() == 1:
		await _move_piece(legal[0], total)
		return

	if auto_mode:
		await get_tree().create_timer(0.15).timeout
		await _move_piece(_ai_choose(legal, total), total)
		return

	if _is_ai(current_team):
		var choice := _ai_choose(legal, total)
		await get_tree().create_timer(0.4).timeout
		await _move_piece(choice, total)
		return

	awaiting_pick = true
	_show_move_pick(legal, total)
	_update_all()
	# 客机的选择面板要立刻出现，不能等 120ms 的合并推送
	_net_push_now()


func _show_move_pick(legal: Array, total: int) -> void:
	_cancel_piece_pointer(false)
	var options: Array = []
	var dests: Array = []
	var nodes: Array = []
	var pool: Array = []
	for i in legal:
		var p: Dictionary = pieces[i]
		# 只认“实际当前行动队伍”，不按本地座位或固定索引定位
		if int(p["team"]) != current_team:
			continue
		var label := ""
		if p["cell"] < 0:
			label = "%d号 · 基地出发" % (p["idx"] + 1)
		else:
			label = "%d号 · %d → %d" % [p["idx"] + 1, p["cell"] + 1, p["cell"] + total + 1]
		var dest: int = 0 if p["cell"] < 0 else int(p["cell"]) + total
		pool.append(i)
		options.append({"index": i, "label": label, "color": TEAM_COLORS[p["team"]], "dest": dest})
		dests.append(_pt_pos(_path_point(p["team"], dest)))
		nodes.append(p["node"])
	_pick_pool = pool
	_pick_options = options
	_net_pick_hint = "掷出 %d 点 · 短按走棋，长按预览落点" % total
	arena.mark_tiles(dests, TEAM_COLORS[current_team])
	arena.show_movable(nodes, TEAM_COLORS[current_team])
	if _is_local_actor(current_team):
		hud.show_pick(options, _net_pick_hint)


func _on_piece_pressed(idx: int) -> void:
	if net_role == "guest":
		if _pick_pool.has(idx):
			lan.send_intent({"a": "pick", "i": idx})
		return
	if net_role == "host" and current_team != 0:
		return
	_do_pick(idx)


## 真正执行「选棋」：本地点击与房主代客机执行共用这一段
func _do_pick(idx: int) -> void:
	if card_mode != "":
		await _apply_card(idx)
		return
	if not awaiting_pick:
		return
	_cancel_piece_pointer(false)
	awaiting_pick = false
	_pick_pool = []
	_pick_options = []
	hud.hide_pick()
	arena.clear_piece_marks()
	arena.clear_marks()
	arena.clear_movable()
	if idx >= 0 and idx < pieces.size():
		var p: Dictionary = pieces[idx]
		arena.select_piece(p["node"])
		await get_tree().create_timer(0.16).timeout
	arena.clear_selection()
	await _move_piece(idx, pending_total)


func _move_piece(idx: int, steps: int) -> void:
	var p: Dictionary = pieces[idx]
	_net_fx("move", {"i": idx, "team": int(p["team"])})
	var captured: bool = await _advance(p, steps)
	if not p["finished"]:
		await _on_land(p, 0)
	else:
		_check_win(p["team"])
	_update_all()
	if game_over:
		return
	# 弓手 / 暗器使：移动落定后仍有一次补发技能窗口
	if _skill_post_pending(int(p["team"])):
		await _run_post_move_skill(int(p["team"]))
		if game_over:
			return
	_finish_turn(last_dice == 6 or captured)


## 落点结算：固定地形（仅首次落点） → 空投点（道具/未知事件） → 安全格
func _on_land(p: Dictionary, depth: int) -> void:
	if p["finished"] or p["cell"] < 0:
		return
	# 御龙使·龙吟九霄：本次移动跳过落点事件与空投，只结算吃棋
	if int(skill_flag[int(p["team"])]) & 1:
		_log("龙吟九霄：%s 的 %d 号棋子掠过落点，只结算吃棋" % [TEAM_NAMES[int(p["team"])], int(p["idx"]) + 1])
		return
	var ri := _ring_idx(p)
	# 固定地形只在第一次落点触发；被弹飞/传送后的二次落点不再连锁固定地形
	if depth == 0 and ri >= 0:
		var fixed := _fixed_terrain()
		if fixed.has(ri):
			match String(fixed[ri]):
				"spring":
					# _spring_launch 内部已对二次落点递归结算，这里直接结束
					await _spring_launch(p, ri)
					return
				"trap":
					_trap_snap(p, ri)
				"boost":
					await _boost_pad(p, ri)
				"portal":
					await _portal_pad(p, ri)
				"spike":
					await _spike_pad(p, ri)
				"cache":
					_cache_pad(p, ri)
			if p["finished"] or p["cell"] < 0:
				return
			ri = _ring_idx(p)
	# 雷域雷坑：踩中立即麻痹，雷坑仍按自身寿命持续
	if ri >= 0 and thunder_craters.has(ri):
		_thunder_crater_hit(p, ri)
		if p["finished"] or p["cell"] < 0:
			return
		ri = _ring_idx(p)
	if ri >= 0 and drops.has(ri):
		await _collect_drop(p, ri)
		if p["finished"] or p["cell"] < 0:
			return
		ri = _ring_idx(p)
	if ri >= 0 and event_cells.has(ri):
		await _consume_event_cell(p, ri)
		if p["finished"] or p["cell"] < 0:
			return
		ri = _ring_idx(p)
	# 安全格：踏入自动获得一层护盾
	_grant_safe_shield(p)


## 安全格护盾：无论走格、道具位移、换位、击退还是天灾，只要最终停在安全格就补一层护盾。
## 必须统一走这里，避免只有 _on_land 的普通落点才发盾，换位/跃迁落点被炸弹直接炸死。
func _grant_safe_shield(p: Dictionary, quiet := false) -> bool:
	if not p.has("team") or not p.has("idx"):
		return false
	if p["finished"] or int(p.get("lane", -1)) >= 0 or int(p.get("cell", -1)) < 0:
		return false
	if p["shield"] or not _is_safe_cell(int(p["cell"])):
		return false
	p["shield"] = true
	arena.add_shield(p["node"])
	arena.item_cast(p["node"], Color("8fe6ff"), "shield")
	if not quiet:
		_toast("安全区", "踏入安全区，获得一层护盾", Color("8fe6ff"))
	_log("%s 的 %d 号棋子停在安全区（第 %d 格），获得护盾" % [
		TEAM_NAMES[int(p["team"])], int(p["idx"]) + 1, int(p["cell"]) + 1])
	return true


## 空投点被踩中后不消失：点保留到下一次整波刷新，其他队伍再踩到仍可触发
func _collect_drop(p: Dictionary, ri: int) -> void:
	var info: Dictionary = drops.get(ri, {})
	if info.is_empty():
		return
	var pos: Vector3 = p["node"].position
	var col: Color = DROP_KIND_COLORS.get(String(info.get("kind", "item")), Color("ffe066"))
	arena.item_pickup(Vector3(pos.x, BOARD_Y, pos.z), col)
	if info.has("node"):
		arena.drop_ready(info["node"], col)
	arena.piece_celebrate(p["node"])
	_play(sfx_drop)
	hud.screen_flash(col, 0.16)
	_toast("补 给 空 投", "%s 拾取道具空投，转动道具轮盘（该点保留到下次刷新）" % TEAM_NAMES[p["team"]], col)
	_log("%s 拾取了空投道具，转动道具轮盘；该点保留到下次刷新" % TEAM_NAMES[p["team"]])
	await _run_roulette("item", p)
	await get_tree().create_timer(0.15).timeout


func _consume_event_cell(p: Dictionary, ri: int) -> void:
	var info: Dictionary = event_cells.get(ri, {})
	if info.is_empty():
		return
	arena.event_ring(p["node"].position, arena.theme_accent())
	if info.has("node"):
		arena.drop_ready(info["node"], arena.theme_accent())
	_log("%s 踩中命运之格，转动事件轮盘（该点保留到下次刷新）" % TEAM_NAMES[p["team"]])
	await _run_roulette("event", p)
	await get_tree().create_timer(0.15).timeout


## 固定弹簧：向前或向后随机弹 1~5 格，落地后再结算一次落点；弹簧不消耗
func _spring_launch(p: Dictionary, ri: int) -> void:
	var node: Node3D = p["node"]
	var from := int(p["cell"])
	var dist := randi_range(1, 5)
	# 影卫·无声：弹簧弹飞距离 -1（最低 1 格）
	if _role_id(int(p["team"])) == "yingwei":
		dist = maxi(1, dist - 1)
		_log("影卫·无声：弹簧距离 -1，实际 %d 格" % dist)
	var forward := randf() < 0.55
	var to := clampi(from + (dist if forward else -dist), 0, FIELDS - 1)
	if to == from:
		to = clampi(from - dist, 0, FIELDS - 1)
		forward = false
	if to == from:
		return
	arena.spring_fx(Vector3(node.position.x, BOARD_Y, node.position.z), Color("c8a8ff"))
	_shake(0.2, 10.0)
	_toast("弹 簧", "被弹飞 %d 格（%s）" % [absi(to - from), "前进" if to > from else "后退"], Color("c8a8ff"))
	hud.screen_flash(Color("c8a8ff"), 0.18)
	_log("%s 的 %d 号棋子踩中弹簧，%s %d 格" % [
		TEAM_NAMES[p["team"]], p["idx"] + 1, "前进" if to > from else "后退", absi(to - from)])
	p["cell"] = to
	_net_piece_sync(p)
	await arena.piece_launch(node, _piece_cell_pos(p), 170.0)
	await get_tree().create_timer(0.12).timeout
	if int(p["cell"]) >= FIELDS - 1:
		await _finish_piece(p)
		return
	await _on_land(p, 1)


## 固定捕兽夹：夹住踩中的棋子 1~3 个回合，期间不能被选中移动，护盾不抵挡；夹子不消耗
func _trap_snap(p: Dictionary, ri: int) -> void:
	var node: Node3D = p["node"]
	var hold := randi_range(1, 3)
	arena.trap_snap(ri)
	arena.trap_fx(Vector3(node.position.x, BOARD_Y, node.position.z), Color("c0c8d8"))
	arena.piece_hit(node)
	_shake(0.22, 12.0)
	p["jail"] = hold
	arena.jail_piece(node, hold)
	_toast("捕 兽 夹", "被夹住，接下来 %d 个回合不能移动" % hold, Color("c0c8d8"))
	hud.screen_flash(Color("c0c8d8"), 0.16)
	_log("%s 的 %d 号棋子踩中捕兽夹，被夹住 %d 回合" % [TEAM_NAMES[p["team"]], p["idx"] + 1, hold])
	_net_piece_sync(p)


## 队伍回合开始：被夹住的棋子倒计时 -1，归零时挣脱
func _tick_jail(team: int) -> void:
	for q in pieces:
		if int(q["team"]) != team or int(q.get("jail", 0)) <= 0:
			continue
		q["jail"] = maxi(0, int(q["jail"]) - 1)
		if int(q["jail"]) <= 0:
			arena.unjail_piece(q["node"])
			_toast("挣 脱", "%s 的 %d 号棋子挣脱捕兽夹" % [TEAM_NAMES[team], q["idx"] + 1], Color("c0c8d8"))
			_log("%s 的 %d 号棋子挣脱捕兽夹" % [TEAM_NAMES[team], q["idx"] + 1])
		else:
			arena.jail_tick(q["node"], int(q["jail"]))


# ---------------------------------------------------------------- 雷域 · 天劫

func _thunder_crater_rows() -> Array:
	var out: Array = []
	for ri in thunder_craters.keys():
		out.append({"r": int(ri), "n": int(thunder_craters[ri])})
	out.sort_custom(func(a, b) -> bool: return int(a["r"]) < int(b["r"]))
	return out


## 每完成一整轮：雷坑寿命 -1，并累计天劫轮数
func _thunder_round_step() -> void:
	for ri in thunder_craters.keys():
		var n := int(thunder_craters[ri]) - 1
		if n <= 0:
			thunder_craters.erase(ri)
			arena.hide_crater(int(ri))
		else:
			thunder_craters[ri] = n
	_thunder_round += 1
	if _thunder_round % THUNDER_PERIOD == 0:
		_thunder_pending = true


func _thunder_ring(p: Dictionary) -> int:
	if bool(p.get("finished", false)) or int(p.get("cell", -1)) < 0:
		return -1
	if int(p.get("lane", -1)) >= 0:
		return -1
	return _ring_idx(p)


func _thunder_ring_dist(a: int, b: int) -> int:
	var d := absi(a - b)
	return mini(d, FIELDS - d)


## 随机 3 个环道格：避开安全格、固定地形和已有雷坑；不足时回退到任意非安全格
func _thunder_pick_cells() -> Array:
	var fixed := _fixed_terrain()
	var out: Array = []
	for ri in FIELDS:
		if _is_safe_cell(ri) or fixed.has(ri) or thunder_craters.has(ri):
			continue
		out.append(ri)
	out.shuffle()
	if out.size() >= THUNDER_BOLTS:
		return out.slice(0, THUNDER_BOLTS)
	var extra: Array = []
	for ri2 in FIELDS:
		if _is_safe_cell(ri2) or out.has(ri2):
			continue
		extra.append(ri2)
	extra.shuffle()
	for ri3 in extra:
		if out.size() >= THUNDER_BOLTS:
			break
		out.append(ri3)
	return out.slice(0, THUNDER_BOLTS)


## 先把落雷结果算好（击杀 / 电离传导 / 雷坑），房主与客机按同一份结果演出
func _thunder_build_strikes() -> Array:
	var strikes: Array = []
	for ri in _thunder_pick_cells():
		var kill: Array = []
		for i in pieces.size():
			if _thunder_ring(pieces[i]) == int(ri):
				kill.append(i)
		var stun: Array = []
		if not kill.is_empty():
			for ki in kill:
				var kt := int(pieces[int(ki)]["team"])
				for qi in pieces.size():
					if kill.has(qi):
						continue
					var q: Dictionary = pieces[qi]
					if int(q["team"]) == kt:
						continue
					var qr := _thunder_ring(q)
					if qr < 0:
						continue
					var d := _thunder_ring_dist(qr, int(ri))
					if d > 0 and d <= THUNDER_ION_RANGE and not stun.has(qi):
						stun.append(qi)
		strikes.append({"r": int(ri), "kill": kill, "stun": stun, "crater": kill.is_empty()})
	return strikes


func _thunder_run() -> void:
	var strikes := _thunder_build_strikes()
	if strikes.is_empty():
		return
	_toast("雷 域 天 劫", "三道天雷随机劈落棋盘", Color("9b8cff"))
	_log("雷域天劫：%d 道天雷劈落" % strikes.size())
	_net_fx("thunder", {"strikes": strikes})
	await _thunder_play(strikes)


## 落雷演出 + 状态结算。房主与客机都走这里，保证两端位置/麻痹/雷坑一致。
func _thunder_play(strikes: Array) -> void:
	for s in strikes:
		if not (s is Dictionary):
			continue
		var ri := int(s.get("r", -1))
		if ri < 0 or ri >= FIELDS:
			continue
		var pos := _pt_pos(paths[0][ri]) if not paths.is_empty() else Vector3.ZERO
		var base := Vector3(pos.x, BOARD_Y, pos.z)
		arena.thunder_bolt(base, 1.0)
		_shake(0.34, 18.0)
		await get_tree().create_timer(0.30).timeout
		var kill: Variant = s.get("kill", [])
		if kill is Array:
			for ki in kill:
				var idx := int(ki)
				if idx < 0 or idx >= pieces.size():
					continue
				var q: Dictionary = pieces[idx]
				var qpos: Vector3 = q["node"].position
				arena.piece_electrocute(q["node"])
				if net_role != "guest":
					_toast("天 雷 贯 顶", "%s的 %d 号棋子被雷劈中，直接回基地" % [
						TEAM_NAMES[int(q["team"])], int(q["idx"]) + 1], Color("9b8cff"))
					_log("%s 的 %d 号棋子被天雷劈中，直接回基地" % [
						TEAM_NAMES[int(q["team"])], int(q["idx"]) + 1])
					hud.screen_flash(Color(1.0, 0.96, 1.0), 0.5)
				await get_tree().create_timer(0.46).timeout
				_home_piece_visual(q)
				arena.piece_soul(qpos, _pt_pos("HM%d_%d" % [int(q["team"]) + 1, int(q["idx"]) + 1]),
					TEAM_COLORS[int(q["team"])])
				_net_piece_sync(q)
		var stun: Variant = s.get("stun", [])
		if stun is Array:
			for si in stun:
				var q2idx := int(si)
				if q2idx < 0 or q2idx >= pieces.size():
					continue
				var q2: Dictionary = pieces[q2idx]
				_thunder_stun_piece(q2, base)
				await get_tree().create_timer(0.07).timeout
		if bool(s.get("crater", false)):
			thunder_craters[ri] = THUNDER_CRATER_ROUNDS
			arena.show_crater(ri, THUNDER_CRATER_ROUNDS)
			if net_role != "guest":
				_toast("炸 雷 坑", "第 %d 格留下雷坑，持续 %d 回合" % [
					ri + 1, THUNDER_CRATER_ROUNDS], Color("b9a8ff"))
				_log("第 %d 格被劈出雷坑，持续 %d 回合" % [ri + 1, THUNDER_CRATER_ROUNDS])
		await get_tree().create_timer(0.16).timeout
	if net_role != "guest" and shot_path == "" and not _selftest_thunder:
		_update_all()
		_net_push_now()
		_auto_save()


func _thunder_stun_piece(p: Dictionary, from_pos: Vector3) -> void:
	p["stun"] = maxi(int(p.get("stun", 0)), THUNDER_STUN_TURNS)
	arena.stun_piece(p["node"], int(p["stun"]))
	arena.thunder_ion(from_pos, p["node"].position, Color("b9a8ff"))
	if net_role != "guest":
		_toast("电 离 传 导", "%s的 %d 号棋子被电离波及，麻痹 %d 回合" % [
			TEAM_NAMES[int(p["team"])], int(p["idx"]) + 1, THUNDER_STUN_TURNS], Color("b9a8ff"))
		_log("%s 的 %d 号棋子被电离传导，麻痹 %d 回合" % [
			TEAM_NAMES[int(p["team"])], int(p["idx"]) + 1, THUNDER_STUN_TURNS])
	_net_piece_sync(p)


## 踩中雷坑：麻痹 2 个己方回合，立即播放雷击与麻痹反馈
func _thunder_crater_hit(p: Dictionary, ri: int) -> void:
	var node: Node3D = p["node"]
	var pos := Vector3(node.position.x, BOARD_Y, node.position.z)
	arena.thunder_bolt(pos, 0.62)
	arena.piece_hit(node)
	_shake(0.24, 13.0)
	p["stun"] = maxi(int(p.get("stun", 0)), THUNDER_STUN_TURNS)
	arena.stun_piece(node, int(p["stun"]))
	_toast("雷 坑", "%s的 %d 号棋子踩中雷坑，麻痹 %d 回合" % [
		TEAM_NAMES[int(p["team"])], int(p["idx"]) + 1, THUNDER_STUN_TURNS], Color("b9a8ff"))
	hud.screen_flash(Color("b9a8ff"), 0.18)
	_log("%s 的 %d 号棋子踩中雷坑，麻痹 %d 回合" % [
		TEAM_NAMES[int(p["team"])], int(p["idx"]) + 1, THUNDER_STUN_TURNS])
	_net_piece_sync(p)


## 队伍回合结束：麻痹倒计时 -1；归零恢复行动
func _tick_stun(team: int) -> void:
	for q in pieces:
		if int(q["team"]) != team or int(q.get("stun", 0)) <= 0:
			continue
		q["stun"] = maxi(0, int(q["stun"]) - 1)
		if int(q["stun"]) <= 0:
			arena.unstun_piece(q["node"])
			_toast("麻 痹 解 除", "%s的 %d 号棋子恢复行动" % [TEAM_NAMES[team], int(q["idx"]) + 1],
				Color("b9a8ff"))
			_log("%s 的 %d 号棋子麻痹解除" % [TEAM_NAMES[team], int(q["idx"]) + 1])
		else:
			arena.stun_tick(q["node"], int(q["stun"]))
		_net_piece_sync(q)


## 疾风踏板：向前推进 3 格（不连锁固定地形），落点由外层继续结算
func _boost_pad(p: Dictionary, ri: int) -> void:
	var node: Node3D = p["node"]
	var from := int(p["cell"])
	var to := mini(from + 3, FIELDS - 1)
	if to == from:
		return
	arena.boost_fx(Vector3(node.position.x, BOARD_Y, node.position.z), TERRAIN_COLORS["boost"])
	_toast(TERRAIN_NAMES["boost"], "顺风推进 %d 格" % (to - from), TERRAIN_COLORS["boost"])
	hud.screen_flash(TERRAIN_COLORS["boost"], 0.14)
	_log("%s 的 %d 号棋子踩中疾风踏板，前进 %d 格" % [TEAM_NAMES[p["team"]], p["idx"] + 1, to - from])
	p["cell"] = to
	_net_piece_sync(p)
	await _hop_to(p, _piece_cell_pos(p))
	if to >= FIELDS - 1:
		await _finish_piece(p)


## 传送门：传送到前方最近的安全格；前方没有安全格时原地不动
func _portal_pad(p: Dictionary, ri: int) -> void:
	var node: Node3D = p["node"]
	var target := -1
	for c in range(int(p["cell"]) + 1, FIELDS):
		if _is_safe_cell(c):
			target = c
			break
	if target < 0:
		arena.pulse(node.position, TERRAIN_COLORS["portal"])
		_toast(TERRAIN_NAMES["portal"], "传送门未激活（前方没有安全格）", TERRAIN_COLORS["portal"])
		return
	var from := int(p["cell"])
	p["cell"] = target
	_net_piece_sync(p)
	arena.item_cast(node, TERRAIN_COLORS["portal"], "teleport")
	await arena.portal_warp(node, _piece_cell_pos(p), TERRAIN_COLORS["portal"])
	_toast(TERRAIN_NAMES["portal"], "传送到前方安全区第 %d 格（+%d）" % [target + 1, target - from], TERRAIN_COLORS["portal"])
	hud.screen_flash(TERRAIN_COLORS["portal"], 0.16)
	_log("%s 的 %d 号棋子踩中传送门，传送到第 %d 格" % [TEAM_NAMES[p["team"]], p["idx"] + 1, target + 1])


## 尖刺陷阱：后退 2 格并破盾（最多退到第 1 格）
func _spike_pad(p: Dictionary, ri: int) -> void:
	var node: Node3D = p["node"]
	var from := int(p["cell"])
	var to := maxi(0, from - 2)
	if p["shield"]:
		p["shield"] = false
		arena.remove_shield(node)
	arena.spike_fx(Vector3(node.position.x, BOARD_Y, node.position.z), TERRAIN_COLORS["spike"])
	arena.piece_hit(node)
	_shake(0.2, 12.0)
	_toast(TERRAIN_NAMES["spike"], "被尖刺刺伤，后退 %d 格并失去护盾" % (from - to), TERRAIN_COLORS["spike"])
	hud.screen_flash(TERRAIN_COLORS["spike"], 0.15)
	_log("%s 的 %d 号棋子踩中尖刺陷阱，后退 %d 格" % [TEAM_NAMES[p["team"]], p["idx"] + 1, from - to])
	p["cell"] = to
	_net_piece_sync(p)
	await _hop_to(p, _piece_cell_pos(p), false, "pushed")


## 补给宝箱：直接抽一张道具卡（卡槽满则替换最旧一张，与吃棋奖励规则一致）
func _cache_pad(p: Dictionary, ri: int) -> void:
	var team: int = p["team"]
	var pos: Vector3 = p["node"].position
	arena.cache_fx(Vector3(pos.x, BOARD_Y, pos.z), TERRAIN_COLORS["cache"])
	arena.piece_celebrate(p["node"])
	if _draw_card(team, false, Vector3(pos.x, BOARD_Y, pos.z)):
		_toast(TERRAIN_NAMES["cache"], "%s 开箱获得「%s」" % [TEAM_NAMES[team],
			ITEM_NAMES[cards[team][cards[team].size() - 1]]], TERRAIN_COLORS["cache"])
		_log("%s 的 %d 号棋子踩中补给宝箱，获得道具" % [TEAM_NAMES[team], p["idx"] + 1])
	else:
		_toast(TERRAIN_NAMES["cache"], "%s 卡槽已满，宝箱里的道具没拿走" % TEAM_NAMES[team], TERRAIN_COLORS["cache"])


# ---------------------------------------------------------------- 回合空投 / 主题天灾

func _random_free_ring() -> int:
	var occupied: Dictionary = {}
	for q in pieces:
		if not q["finished"] and int(q["cell"]) >= 0:
			occupied[int(q["cell"])] = true
	var fixed := _fixed_terrain()
	var candidates: Array = []
	for i in FIELDS:
		if drops.has(i) or event_cells.has(i) or fixed.has(i):
			continue
		if _is_safe_cell(i) or occupied.has(i):
			continue
		candidates.append(i)
	if candidates.is_empty():
		# 棋盘很挤时退让：允许落在棋子脚下，保证空投数量
		for i in FIELDS:
			if drops.has(i) or event_cells.has(i) or fixed.has(i) or _is_safe_cell(i):
				continue
			candidates.append(i)
	if candidates.is_empty():
		return -1
	return int(candidates[randi() % candidates.size()])


func _roll_drop_kind() -> String:
	var total := 0
	for k in DROP_WEIGHTS:
		total += int(DROP_WEIGHTS[k])
	var roll := randi() % total
	for k in DROP_WEIGHTS:
		roll -= int(DROP_WEIGHTS[k])
		if roll < 0:
			return String(k)
	return "item"


func _spawn_random_drop(kind := "item") -> int:
	var ri := _random_free_ring()
	if ri < 0:
		return -1
	var pname: String = paths[0][ri]
	var col: Color = DROP_KIND_COLORS.get(kind, Color("8ff0c0"))
	var node: Node3D = arena.spawn_drop(_pt_pos(pname), col)
	_drop_seq += 1
	drops[ri] = {"node": node, "kind": kind, "id": kind, "seq": _drop_seq}
	return ri


func _spawn_random_event_cell(forced := "") -> int:
	var ri := _random_free_ring()
	if ri < 0:
		return -1
	var id := forced
	if id == "":
		var pool := _roulette_event_pool()
		id = String(pool[randi() % pool.size()])
	var node := arena.spawn_event_cell(_pt_pos(paths[0][ri]), _event_color(id), _event_symbol(id))
	_drop_seq += 1
	event_cells[ri] = {"node": node, "id": id, "seq": _drop_seq}
	return ri


## 清空上一波空投点（刷新时整波替换，不再逐回合累积）
func _clear_drop_wave() -> void:
	for r in drops.keys():
		var info: Dictionary = drops[r]
		if info.has("node"):
			arena.remove_drop(info["node"])
	drops.clear()
	for r in event_cells.keys():
		var info2: Dictionary = event_cells[r]
		if info2.has("node"):
			arena.remove_event_cell(info2["node"])
	event_cells.clear()


## 棋盘空投布局签名：客机快照签名一致时不再重建节点
func _mark_sig() -> String:
	var parts: Array = []
	for r in drops:
		parts.append("d%d:%s" % [int(r), String(drops[r].get("kind", "item"))])
	for r in event_cells:
		parts.append("e%d:%s" % [int(r), String(event_cells[r].get("id", ""))])
	parts.sort()
	return "|".join(parts)


## 每 3 回合一波空投：清掉上一波残留，铺 3~4 个新点，保底 1 道具 + 1 事件
## 两波之间盘面不变，被踩掉的点不补；弹簧/捕兽夹是固定地形，不进空投
func _spawn_drop_batch(animate := true) -> void:
	if game_over:
		return
	_clear_drop_wave()
	var count := randi_range(3, 4)
	var kinds: Array = ["item", "event"]
	while kinds.size() < count:
		kinds.append(_roll_drop_kind())
	kinds.shuffle()
	var rows: Array = []
	for k in kinds:
		var kind := String(k)
		var ri := -1
		if kind == "event":
			ri = _spawn_random_event_cell()
			if ri >= 0:
				rows.append({"r": ri, "kind": "event", "id": String(event_cells[ri].get("id", ""))})
		else:
			ri = _spawn_random_drop(kind)
			if ri >= 0:
				rows.append({"r": ri, "kind": kind, "id": kind})
	if rows.is_empty():
		return
	_board_sig = _mark_sig()
	_net_fx("drop_batch", {"drops": rows})
	if animate:
		arena.fx_sound("drop_fall", -6.0)
		for i in rows.size():
			var row: Dictionary = rows[i]
			var ri := int(row.get("r", -1))
			var info: Dictionary = {}
			if String(row.get("kind", "")) == "event":
				info = event_cells.get(ri, {})
			else:
				info = drops.get(ri, {})
			if info.has("node"):
				arena.drop_in(info["node"], 0.1 * float(i))
		await get_tree().create_timer(0.8 + 0.12 * float(rows.size())).timeout
		var n_item := 0
		var n_event := 0
		for row in rows:
			match String(row.get("kind", "")):
				"item":
					n_item += 1
				"event":
					n_event += 1
		_toast("补 给 空 投", "天降 %d 个补给点：道具 %d · 事件 %d（维持 3 回合）" % [
			rows.size(), n_item, n_event], arena.theme_accent())
		_log("空投补给：道具 %d / 事件 %d" % [n_item, n_event])
		hud.screen_flash(arena.theme_accent(), 0.10)
	_net_push_now()


## 开局/读档后的初始空投：只落位，不阻塞开场
func _seed_random_marks() -> void:
	_reset_wave_counter()
	_spawn_drop_batch(false)


## 空投节奏：一轮 = 所有活跃队伍都轮到一次；每 5 轮刷新一波
## 被冰冻跳过的队伍也算「轮到过」，避免冻结把节奏拖乱
func _wave_advance(t: int) -> void:
	if not _wave_seen.has(t):
		_wave_seen.append(t)
	if _wave_seen.size() < active_teams.size():
		return
	_wave_seen.clear()
	_wave_round += 1
	_thunder_round_step()
	if _wave_round >= DROP_ROUNDS:
		_wave_round = 0
		_wave_pending = true


func _reset_wave_counter() -> void:
	_wave_seen = []
	_wave_round = 0
	_wave_pending = false
	_thunder_round = 0
	_thunder_pending = false
	thunder_craters.clear()
	if arena != null:
		arena.clear_craters()


## 回合开始阶段：每 5 轮（4 队各走 5 次）刷新一波空投，其余回合不动盘面
## 天灾不再回合开始自动触发，只在踩中「未知事件」空投点后由事件轮盘抽出
func _begin_turn_phase() -> void:
	# 新一轮：清掉「每轮一次」的被动使用标记与临时技能状态
	passive_state[current_team] = int(passive_state[current_team]) & ~PB_TURN
	skill_locked[current_team] = -1
	turn_stage = 0
	if net_role == "guest" or game_over or shot_path != "":
		return
	busy = true
	_tick_jail(current_team)
	_update_all()
	_wave_advance(current_team)
	# 雷域天劫：每 3 轮在回合开始劈落 3 道雷
	var thunder_due := _thunder_pending and theme_id == THUNDER_THEME
	_thunder_pending = false
	if thunder_due:
		await _thunder_run()
	if not _wave_pending:
		busy = false
		_update_all()
		_net_push_now()
		_auto_save()
		# 回合开始的 AI 调度统一由 _finish_turn 末尾发起，避免同一回合被调度两次
		return
	_wave_pending = false
	await _spawn_drop_batch(true)
	busy = false
	_update_all()
	_net_push_now()
	_auto_save()
	_maybe_ai_turn()


func _weather_pool() -> Array:
	var pool: Array = THEME_WEATHER.get(theme_id, THEME_WEATHER["cozy"])
	return pool.duplicate()


func _active_piece_indices() -> Array:
	var out: Array = []
	for i in pieces.size():
		var p: Dictionary = pieces[i]
		if not p["finished"] and int(p["cell"]) >= 0:
			out.append(i)
	return out


func _pick_indices(pool: Array, n: int) -> Array:
	var copy := pool.duplicate()
	copy.shuffle()
	return copy.slice(0, mini(n, copy.size()))


func _weather_moves_for(id: String) -> Array:
	var idxs := _active_piece_indices()
	var moves: Array = []
	match id:
		"storm", "meteor":
			for i in _pick_indices(idxs, randi_range(2, 3)):
				moves.append({"i": i, "c": maxi(0, int(pieces[i]["cell"]) - 2), "s": false, "hit": true})
		"tornado":
			for i in _pick_indices(idxs, mini(3, idxs.size())):
				var opts := [-3, -2, -1, 1, 2, 3]
				var d: int = int(opts[randi() % opts.size()])
				moves.append({"i": i, "c": clampi(int(pieces[i]["cell"]) + d, 0, FIELDS - 2), "hit": true})
		"flood":
			for i in idxs:
				moves.append({"i": i, "c": maxi(0, int(pieces[i]["cell"]) - 2)})
		"sandstorm":
			for i in idxs:
				moves.append({"i": i, "c": maxi(0, int(pieces[i]["cell"]) - 1), "s": false})
		"blizzard":
			for i in idxs:
				moves.append({"i": i, "c": maxi(0, int(pieces[i]["cell"]) - 1)})
		"eruption":
			for i in _pick_indices(idxs, randi_range(2, 3)):
				moves.append({"i": i, "c": maxi(0, int(pieces[i]["cell"]) - 2), "hit": true})
		"quicksand":
			for i in _pick_indices(idxs, randi_range(2, 3)):
				moves.append({"i": i, "c": maxi(0, int(pieces[i]["cell"]) - 3), "hit": true})
		"geyser":
			for i in _pick_indices(idxs, mini(2, idxs.size())):
				moves.append({"i": i, "c": clampi(int(pieces[i]["cell"]) + 2, 0, FIELDS - 2)})
		"aurora":
			for i in idxs:
				moves.append({"i": i, "s": true})
		"starlight":
			for i in idxs:
				moves.append({"i": i, "c": clampi(int(pieces[i]["cell"]) + 1, 0, FIELDS - 2), "hit": true})
		"clockwork":
			var back := maxi(1, _cell_step() / 2)
			for i in idxs:
				moves.append({"i": i, "c": maxi(0, int(pieces[i]["cell"]) - back)})
		"voidstorm":
			for i in _pick_indices(idxs, mini(3, idxs.size())):
				moves.append({"i": i, "c": randi_range(0, FIELDS - 2), "hit": true})
	return moves


func _apply_weather(id: String) -> void:
	if not WEATHER.has(id):
		return
	_qa_weather += 1
	var w: Dictionary = WEATHER[id]
	var color: Color = w["color"]
	var moves := _weather_moves_for(id)
	var drawn: Array = []
	if id == "goldwind":
		for t in active_teams:
			if cards[t].size() < 4 and _draw_card(t, true):
				drawn.append(t)
	var payload := {"id": id, "moves": moves}
	if not drawn.is_empty():
		payload["draw"] = drawn
	_net_fx("weather", payload)
	_net_hold = net_role == "host"
	await _weather_present(id)
	await _weather_apply_moves(moves)
	_net_hold = false
	if not drawn.is_empty():
		hud.screen_flash(color, 0.14)
		var names := PackedStringArray()
		for t in drawn:
			names.append(String(TEAM_NAMES[int(t)]))
		_log("金风：%s 各抽 1 张道具" % "、".join(names))
	await get_tree().create_timer(0.2).timeout


func _weather_desc(id: String) -> String:
	match id:
		"storm":
			return "雷暴劈落，被击中的棋子后退 2 格并失去护盾"
		"tornado":
			return "龙卷风过境，3 枚棋子被卷得前后乱移"
		"flood":
			return "洪水漫过踏石，所有在场棋子后退 2 格"
		"sandstorm":
			return "沙尘暴压境，所有棋子后退 1 格并失去护盾"
		"meteor":
			return "流星雨坠落，被砸中的棋子后退 2 格"
		"blizzard":
			return "暴风雪封路，所有棋子后退 1 格"
		"eruption":
			return "熔岩喷发，被火柱顶到的棋子后退 2 格"
		"quicksand":
			return "地面化作流沙，被卷入的棋子后退 3 格"
		"geyser":
			return "热泉从踏石缝里喷起，2 枚棋子被顶向前 2 格"
		"aurora":
			return "极光垂落，所有在场棋子获得一层护盾"
		"starlight":
			return "星辉洒落，所有在场棋子前进 1 格"
		"clockwork":
			return "巨大齿轮倒转，所有棋子被拨回半段"
		"voidstorm":
			return "虚空裂隙撕开，3 枚棋子被随机传送"
		"goldwind":
			return "金色风带卷来补给，4 队各抽 1 张道具"
	return "天象异动，棋盘被重新拨动"


func _weather_present(id: String) -> void:
	var w: Dictionary = WEATHER[id]
	var color: Color = w["color"]
	var title := String(w["name"])
	var desc := _weather_desc(id)
	_toast(title, desc, color)
	hud.screen_flash(color, 0.18)
	arena.weather_fx(id, color)
	_shake(0.34, 15.0)
	_log("天灾 · %s：%s" % [title, desc])
	await get_tree().create_timer(0.5).timeout


## 房主与客机都按同一份 moves 播放，保证两端位置一致
func _weather_apply_moves(moves: Array) -> void:
	for m in moves:
		var i := int(m.get("i", -1))
		if i < 0 or i >= pieces.size():
			continue
		var p: Dictionary = pieces[i]
		if p["finished"] or int(p["cell"]) < 0:
			continue
		var node: Node3D = p["node"]
		var old_pos := node.position
		var old_cell := int(p["cell"])
		if m.has("s"):
			var want := bool(m["s"])
			if want != bool(p["shield"]):
				p["shield"] = want
				if want:
					arena.add_shield(node)
				else:
					arena.remove_shield(node)
		if m.has("c"):
			p["cell"] = clampi(int(m["c"]), 0, FIELDS - 2)
		if bool(m.get("hit", false)):
			arena.weather_strike(old_pos, arena.theme_accent())
			arena.piece_blast(node)
		elif int(p["cell"]) < old_cell:
			arena.piece_pushed(node)
		var to := _piece_cell_pos(p)
		var tw := create_tween()
		tw.tween_property(node, "position", to, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_grant_safe_shield(p, true)
	await get_tree().create_timer(0.38).timeout


# ---------------------------------------------------------------- 职业主动/被动
## char_styles 存 0-23 的系列下标；技能只认 12 个职业，这里取“系列内职业”下标
func _role_style(team: int) -> int:
	if team < 0 or team >= char_styles.size():
		return 0
	return Arena.style_class(clampi(int(char_styles[team]), 0, Arena.PIECE_STYLE_COUNT - 1))


func _role_id(team: int) -> String:
	return String(SkillKitScript.for_style(_role_style(team)).get("id", "jianke"))


func _skill_info(team: int) -> Dictionary:
	return SkillKitScript.for_style(_role_style(team))


## 位标记被动：返回 true 表示本次是「每轮/每局第一次」触发
func _passive_once(team: int, bit: int) -> bool:
	if int(passive_state[team]) & bit:
		return false
	passive_state[team] = int(passive_state[team]) | bit
	return true


func _skill_available(team: int) -> bool:
	if not match_started or game_over or team != current_team:
		return false
	if int(skill_used[team]) > 0 or _skill_casting:
		return false
	# 掷骰后的选棋阶段（busy=true + awaiting_pick）允许发动；走棋/结算动画中不允许
	# AI / --auto 在 _do_roll 内部同步决策，不受 busy 限制
	if busy and not awaiting_pick and not _skill_window and not (auto_mode or _is_ai(team)):
		return false
	var info := _skill_info(team)
	if info.is_empty():
		return false
	match String(info.get("timing", "any")):
		"pre":
			return turn_stage == 0
		"roll":
			return turn_stage >= 1
		"post":
			return turn_stage >= 1
		_:
			return turn_stage <= 2


func _on_skill_pressed() -> void:
	if net_role == "guest":
		if _skill_available(current_team) and current_team == net_guest_team:
			lan.send_intent({"a": "skill"})
			_skill_window = false
		return
	_use_skill(current_team)


## 房主/单机权威入口：客机 intent、AI、按钮都走这里
func _use_skill(team := -1) -> void:
	if net_role == "guest":
		return
	var t := team if team >= 0 else current_team
	if t != current_team or _skill_casting:
		return
	if not _skill_available(t):
		if _is_local_actor(t):
			hud.show_item_toast("技能不可用", "当前时机或次数不满足", Color("ff8a6a"))
		return
	_skill_casting = true
	var info := _skill_info(t)
	var res: Dictionary = await _skill_apply(t, info)
	_skill_casting = false
	if not bool(res.get("ok", false)):
		if _is_local_actor(t):
			hud.show_item_toast("技能落空", String(res.get("desc", "没有可用目标")), Color("ff8a6a"))
		return
	skill_used[t] = int(skill_used[t]) + 1
	_skill_window = false
	var desc := String(res.get("desc", ""))
	_log("【技能】%s · %s：%s" % [TEAM_NAMES[t], String(info.get("name", "技能")), desc])
	# 表现：职业专属动作 + 技能光环 + 职业音效 + 语音接口
	var li := _lead_piece(t)
	if li >= 0:
		var ap: Dictionary = pieces[li]
		arena.piece_skill(ap["node"], int(info.get("style", 0)) % 2)
		arena.skill_burst(ap["node"].position, int(info.get("style", 0)))
		arena.play_voice(int(info.get("style", 0)), "skill", -3.0)
	arena.fx_sound(String(info.get("sfx", "it_boost")))
	if not _shot_suppress_banner:
		hud.show_item_toast(String(info.get("name", "技能")), desc, SkillKitScript.color(_role_style(t)))
	_net_fx("skill", {"team": t, "style": _role_style(t),
		"name": String(info.get("name", "技能")), "desc": desc})
	_update_all()
	_net_push_now()
	if not auto_mode:
		_auto_save()


## 技能改变本回合点数后，刷新选棋面板与落点标记
func _skill_refresh_moves() -> void:
	if turn_stage < 1:
		return
	if _is_ai(current_team) or auto_mode or _lan_testplay > 0:
		return
	var legal := _legal_moves(pending_total, false)
	if legal.is_empty():
		return
	awaiting_pick = true
	_show_move_pick(legal, pending_total)
	_update_all()
	_net_push_now()


## 所有对手（不属于 team）的在场棋子
func _enemy_active(team: int) -> Array:
	var out: Array = []
	for q in pieces:
		if int(q["team"]) == team or q["finished"] or q["cell"] < 0 or int(q.get("lane", -1)) >= 0:
			continue
		out.append(q)
	return out


func _team_active_count(team: int) -> int:
	var n := 0
	for q in pieces:
		if int(q["team"]) == team and not q["finished"] and int(q["cell"]) >= 0 \
				and int(q.get("lane", -1)) < 0:
			n += 1
	return n


func _ring_gap(cell_a: int, cell_b: int) -> int:
	var d := absi(cell_a - cell_b)
	return mini(d, maxi(FIELDS - d, 0))


func _enemies_near(team: int, center: int, gap: int) -> Array:
	var out: Array = []
	for q in _enemy_active(team):
		if _ring_gap(int(q["cell"]), center) <= gap:
			out.append(q)
	out.sort_custom(func(a, b): return _ring_gap(int(a["cell"]), center) < _ring_gap(int(b["cell"]), center))
	return out


func _knock_back(q: Dictionary, steps: int, color: Color, by_team: int) -> void:
	if int(q["cell"]) <= 0:
		return
	var to := maxi(0, int(q["cell"]) - steps)
	if to == int(q["cell"]):
		return
	q["cell"] = to
	_net_piece_sync(q)
	arena.piece_hit(q["node"])
	await _hop_to(q, _piece_cell_pos(q), false, "pushed")
	_grant_safe_shield(q, true)
	arena.pulse(q["node"].position, color)
	_log("%s 的 %d 号棋子被击退 %d 格" % [TEAM_NAMES[int(q["team"])], int(q["idx"]) + 1, steps])
	# 弓手·鹰眼：每轮第一次成功击退后，自己最前棋子前进 1 格
	if _role_id(by_team) == "gongshou" and _passive_once(by_team, PB_TURN):
		var li := _lead_piece(by_team)
		if li >= 0:
			var lp: Dictionary = pieces[li]
			if int(lp["cell"]) >= 0 and int(lp["cell"]) < FIELDS - 1:
				lp["cell"] = int(lp["cell"]) + 1
				_net_piece_sync(lp)
				await _hop_to(lp, _piece_cell_pos(lp))
				_grant_safe_shield(lp, true)
				_log("弓手·鹰眼：%s 的 %d 号棋子前进 1 格" % [TEAM_NAMES[by_team], int(lp["idx"]) + 1])


func _skill_apply(team: int, info: Dictionary) -> Dictionary:
	var sid := String(info.get("id", ""))
	var style := int(info.get("style", 0))
	var col: Color = SkillKitScript.color(style)
	var li := _lead_piece(team)
	var me: Dictionary = pieces[li] if li >= 0 else {}
	match sid:
		"jianke":
			pending_total += 2
			_skill_refresh_moves()
			return {"ok": true, "desc": "本回合移动 +2（当前 %d 点）" % pending_total}
		"daoshi":
			# 优先冻结场上棋子最多的对手队伍；已冻结则改为随机敌子后退 2 格
			var best := -1
			var best_n := 0
			for t in 4:
				if t == team:
					continue
				var n := _team_active_count(t)
				if n > best_n:
					best_n = n
					best = t
			if best < 0:
				return {"ok": false, "desc": "场上没有可指定的对手"}
			if int(frozen[best]) > 0:
				var arr := _enemy_active(best)
				var q: Dictionary = arr[randi() % arr.size()]
				await _knock_back(q, 2, col, team)
				return {"ok": true, "desc": "%s 已冻结，改为击退 1 枚棋子 2 格" % TEAM_NAMES[best]}
			frozen[best] = 1
			arena.pulse(me["node"].position if not me.is_empty() else Vector3.ZERO, col)
			return {"ok": true, "desc": "%s 下一回合停一轮" % TEAM_NAMES[best]}
		"gongshou":
			if me.is_empty():
				return {"ok": false, "desc": "没有在场棋子"}
			var near := _enemies_near(team, int(me["cell"]), 6)
			var picked: Dictionary = {}
			for cand in near:
				if int(cand["cell"]) > 0 or bool(cand["shield"]):
					picked = cand
					break
			if picked.is_empty():
				return {"ok": false, "desc": "6 格内没有可击退或破盾的敌子"}
			var q: Dictionary = picked
			if bool(q["shield"]):
				q["shield"] = false
				arena.remove_shield(q["node"])
				arena.pulse(q["node"].position, col)
				return {"ok": true, "desc": "击破 %s 的护盾" % TEAM_NAMES[int(q["team"])]}
			await _knock_back(q, 2, col, team)
			return {"ok": true, "desc": "击退 %s 的 %d 号棋子 2 格" % [TEAM_NAMES[int(q["team"])], int(q["idx"]) + 1]}
		"diwang":
			skill_flag[team] = int(skill_flag[team]) | 4
			return {"ok": true, "desc": "本回合获得 1 次额外掷骰"}
		"yingwei":
			# 换位双方都必须是环道上的棋子；基地与终点通道（lane>=0）不参与
			var me_i := -1
			for i in pieces.size():
				var q0: Dictionary = pieces[i]
				if int(q0["team"]) != team or q0["finished"] or int(q0["cell"]) < 0 \
						or int(q0.get("lane", -1)) >= 0:
					continue
				if me_i < 0 or int(q0["cell"]) > int(pieces[me_i]["cell"]):
					me_i = i
			if me_i < 0:
				return {"ok": false, "desc": "没有在环道上的己方棋子"}
			me = pieces[me_i]
			var candidates := _enemy_active(team)
			if candidates.is_empty():
				return {"ok": false, "desc": "没有可交换的敌子"}
			var enemy: Dictionary = candidates[0]
			for q in candidates:
				if int(q["cell"]) > int(enemy["cell"]):
					enemy = q
			# 真换位：换的是棋盘上的实际占用格。各队环道起点不同，cell 索引不能直接对调，
			# 必须经 _swap_plan 按点名校准（与「换位」道具同一套落点计算）。
			var plan := _swap_plan(me, enemy)
			if String(plan["mode"]) != "full":
				return {"ok": false, "desc": "目标不在可换位的环道格上"}
			await arena.piece_swap_arc(me["node"], enemy["node"], col,
				_swap_slot_pos(me, plan["a"]), _swap_slot_pos(enemy, plan["b"]))
			me["cell"] = int(plan["a"]["cell"])
			me["lane"] = int(plan["a"]["lane"])
			me["lslot"] = int(plan["a"]["lslot"])
			enemy["cell"] = int(plan["b"]["cell"])
			enemy["lane"] = int(plan["b"]["lane"])
			enemy["lslot"] = int(plan["b"]["lslot"])
			# 落点不触发地形/空投/吃棋，只对齐位置与朝向
			me["node"].position = _piece_cell_pos(me)
			enemy["node"].position = _piece_cell_pos(enemy)
			_face_piece_default(me)
			_face_piece_default(enemy)
			_net_piece_sync(me)
			_net_piece_sync(enemy)
			return {"ok": true, "desc": "与 %s 的 %d 号棋子交换位置" % [TEAM_NAMES[int(enemy["team"])], int(enemy["idx"]) + 1]}
		"biaoshi":
			var n := 0
			for q in pieces:
				if int(q["team"]) != team or q["finished"] or q["cell"] < 0 or int(q.get("lane", -1)) >= 0:
					continue
				if not bool(q["shield"]):
					q["shield"] = true
					arena.add_shield(q["node"])
					n += 1
			if n == 0:
				return {"ok": false, "desc": "本队在场棋子都已有护盾"}
			return {"ok": true, "desc": "本队 %d 枚棋子获得护盾" % n}
		"nvjiang":
			pending_total += 3
			_skill_refresh_moves()
			return {"ok": true, "desc": "本回合移动 +3（当前 %d 点）" % pending_total}
		"jiguan":
			pending_total = _theme_roll_total(7 - int(last_dice))
			_skill_refresh_moves()
			return {"ok": true, "desc": "点数翻转为 %d" % pending_total}
		"danshi":
			var pick := -1
			for i in pieces.size():
				var q: Dictionary = pieces[i]
				if int(q["team"]) == team and int(q["cell"]) < 0 and not q["finished"]:
					pick = i
					break
			if pick < 0:
				return {"ok": false, "desc": "基地里没有可复活的棋子"}
			var rp: Dictionary = pieces[pick]
			rp["cell"] = 0
			rp["lane"] = -1
			rp["finished"] = false
			skill_locked[team] = pick
			_net_piece_sync(rp)
			arena.piece_respawn(rp["node"])
			await _hop_to(rp, _piece_cell_pos(rp))
			arena.pulse(rp["node"].position, col)
			return {"ok": true, "desc": "%d 号棋子直接回到起点（本回合不能再动）" % (int(rp["idx"]) + 1)}
		"yueshi":
			var moved := 0
			for q in _enemy_active(team):
				if int(q["cell"]) <= 0:
					continue
				if bool(q["shield"]):
					q["shield"] = false
					arena.remove_shield(q["node"])
				await _knock_back(q, 1, col, team)
				moved += 1
			if moved == 0:
				return {"ok": false, "desc": "对手都已贴边，无法后退"}
			return {"ok": true, "desc": "对手 %d 枚棋子后退 1 格并破盾" % moved}
		"anqi":
			if me.is_empty():
				return {"ok": false, "desc": "没有在场棋子"}
			var near2 := _enemies_near(team, int(me["cell"]), 4)
			if near2.is_empty():
				return {"ok": false, "desc": "4 格内没有敌子"}
			var hit := 0
			for q in near2.slice(0, 2):
				if int(q["cell"]) <= 0 and not bool(q["shield"]):
					continue
				if bool(q["shield"]):
					q["shield"] = false
					arena.remove_shield(q["node"])
				await _knock_back(q, 1, col, team)
				hit += 1
			if hit == 0:
				return {"ok": false, "desc": "4 格内没有可击退或破盾的敌子"}
			return {"ok": true, "desc": "%d 枚敌子被暗器击退 1 格并破盾" % hit}
		"yulong":
			pending_total += 3
			skill_flag[team] = int(skill_flag[team]) | 1
			_skill_refresh_moves()
			return {"ok": true, "desc": "本回合移动 +3（当前 %d 点），且跳过本次落点" % pending_total}
	return {"ok": false, "desc": "未知技能"}


## 移动后技能窗口：弓手/暗器使在走棋落定后仍可补发一次
func _skill_post_pending(team: int) -> bool:
	if int(skill_used[team]) > 0:
		return false
	var info := _skill_info(team)
	if String(info.get("timing", "")) != "post":
		return false
	var li := _lead_piece(team)
	if li < 0:
		return false
	var me: Dictionary = pieces[li]
	return not _enemies_near(team, int(me["cell"]), 6).is_empty()


func _run_post_move_skill(team: int) -> void:
	if not _skill_post_pending(team):
		return
	turn_stage = 2
	if auto_mode or _is_ai(team) or _lan_testplay > 0:
		await _use_skill(team)
		return
	busy = true
	_skill_window = true
	_update_all()
	_net_push_now()
	var deadline := Time.get_ticks_msec() + 3600
	while _skill_window and int(skill_used[team]) == 0 and Time.get_ticks_msec() < deadline \
			and not game_over and is_inside_tree():
		await get_tree().create_timer(0.05).timeout
	_skill_window = false
	busy = false
	turn_stage = 1


func _finish_turn(extra: bool) -> void:
	var ended_team := current_team
	# 天子诏令：本回合额外掷骰一次
	if int(skill_flag[ended_team]) & 4:
		extra = true
		skill_flag[ended_team] = int(skill_flag[ended_team]) & ~4
		_log("天子诏令：%s 获得一次额外掷骰" % TEAM_NAMES[ended_team])
	# 回合结束清理本回合临时技能状态（已用次数与每局被动保留）
	skill_boost[ended_team] = 0
	skill_flag[ended_team] = int(skill_flag[ended_team]) & ~1
	skill_locked[ended_team] = -1
	_skill_window = false
	busy = false
	awaiting_pick = false
	card_mode = ""
	card_stage = 0
	card_self = -1
	card_slot = -1
	_pick_pool = []
	boost_pending = -1
	double_team = -1
	turn_stage = 0
	hud.hide_pick()
	arena.clear_marks()
	arena.clear_piece_marks()
	arena.clear_movable()
	arena.clear_selection()
	if game_over:
		_update_all()
		return
	if extra:
		_log("%s 再掷一次" % _team_display(current_team))
	else:
		_tick_stun(ended_team)
		current_team = _next_team(current_team)
		_skip_frozen()
		turn_count += 1
		_begin_turn_phase()
	hud.set_dice(0)
	_update_all()
	_net_push_now()
	_maybe_ai_turn()


func _skip_frozen() -> void:
	var guard := 0
	while frozen[current_team] > 0 and guard < 8:
		frozen[current_team] -= 1
		guard += 1
		_log("%s 被冰冻，跳过本回合" % TEAM_NAMES[current_team])
		_event_banner("冰 冻", "%s 本回合被冻结，无法行动" % TEAM_NAMES[current_team], Color("7fe6ff"))
		# 被冻结的队伍也算「轮到过」，空投节奏照常推进
		if net_role != "guest":
			_tick_stun(current_team)
			_wave_advance(current_team)
		current_team = _next_team(current_team)


# ---------------------------------------------------------------- 道具卡

func _item_weight(id: String) -> float:
	return maxf(0.0, float(ITEM_WEIGHTS.get(id, 1.0)))


## 加权抽一张（可重复命中），返回 pool 中的 id
func _weighted_item_pick(pool: Array) -> String:
	var total := 0.0
	for id in pool:
		total += _item_weight(String(id))
	if total <= 0.0:
		return String(pool[randi() % pool.size()])
	var roll := randf() * total
	for id in pool:
		roll -= _item_weight(String(id))
		if roll < 0.0:
			return String(id)
	return String(pool[pool.size() - 1])


## 加权不放回抽样：给道具轮盘凑互不相同的 8 格
func _weighted_item_sample(pool: Array, count: int) -> Array:
	var remain: Array = pool.duplicate()
	var out: Array = []
	while out.size() < count and not remain.is_empty():
		var id := _weighted_item_pick(remain)
		out.append(id)
		remain.erase(id)
	return out


func _draw_card(team: int, quiet := false, at := Vector3(INF, INF, INF)) -> bool:
	if cards[team].size() >= 4:
		return false
	var pool: Array = ITEM_POOL.duplicate()
	var exclusive: String = THEME_ITEM.get(theme_id, "")
	if exclusive != "":
		pool.append(exclusive)
	var id: String = _weighted_item_pick(pool)
	cards[team].append(id)
	# 丹师·药香：每轮第一次抽道具额外抽 1 张（手牌上限仍为 4）
	if _role_id(team) == "danshi" and cards[team].size() < 4 and _passive_once(team, PB_TURN):
		var extra_id: String = _weighted_item_pick(pool)
		cards[team].append(extra_id)
		_log("丹师·药香：额外抽到「%s」" % ITEM_NAMES.get(extra_id, "道具"))
	var col: Color = ITEM_COLORS.get(id, Color.WHITE)
	if at.is_finite():
		arena.item_pickup(Vector3(at.x, BOARD_Y, at.z), col)
		hud.screen_flash(col, 0.12)
	if not quiet:
		_log("%s 获得道具「%s」" % [TEAM_NAMES[team], ITEM_NAMES[id]])
		_toast("获得「%s」" % ITEM_NAMES[id], ITEM_DESC.get(id, ""), col)
	_play(click_player)
	_update_all()
	return true


func _on_card_pressed(slot: int) -> void:
	if net_role == "guest":
		if _is_local_actor(current_team) and not busy and not awaiting_pick and card_mode == "" and match_started:
			lan.send_intent({"a": "card", "s": slot})
		return
	if net_role == "host" and current_team != 0:
		return
	_do_card(slot)


## 真正执行「用道具」：本地点击与房主代客机执行共用这一段
func _do_card(slot: int) -> void:
	if busy or game_over or awaiting_pick or not match_started:
		return
	if _is_ai(current_team) or card_mode != "":
		return
	if slot < 0 or slot >= cards[current_team].size():
		return
	var id: String = cards[current_team][slot]
	if id == "steal" and cards[current_team].size() >= 4:
		_play(nope_player)
		_toast("窃取失败", "你的卡槽已满", Color("ffb84a"))
		return
	# 队伍目标复用现有选择面板：选项索引仍指向该队一枚棋子，联机继续走原 pick 意图。
	if id == "freeze" or id == "steal":
		var team_pool: Array = []
		for t in active_teams:
			if t == current_team:
				continue
			if id == "steal" and cards[t].is_empty():
				continue
			var representative := _lead_piece(t)
			if representative < 0:
				for i in pieces.size():
					if int(pieces[i]["team"]) == t:
						representative = i
						break
			if representative >= 0:
				team_pool.append(representative)
		if team_pool.is_empty():
			_play(nope_player)
			if id == "freeze":
				_log("没有可以冰冻的对手")
			else:
				_toast("窃取失败", "对手手中没有道具卡", Color("ffb84a"))
			return
		_enter_card_pick(id, slot, team_pool,
			"选择要冰冻的对手队伍" if id == "freeze" else "选择要窃取的对手队伍 · 随机抽一张")
		return
	if id == "boost" or id == "double" or id == "vortex" \
			or id == "jadeguard" or id == "voidstep":
		_use_instant_card(slot, id)
		return

	var pool: Array = []
	for i in pieces.size():
		var p: Dictionary = pieces[i]
		# 需要指定对手的道具
		if id == "snipe" or id == "frostlock" or id == "bomb":
			if p["team"] != current_team and not p["finished"] and p["cell"] >= 1:
				pool.append(i)
			continue
		if p["team"] != current_team or p["finished"] or p["cell"] < 0:
			continue
		var step := 0
		match id:
			"warp":
				step = 3
			"teleport":
				step = 5
			"moonstep":
				step = 2
			"inferno":
				step = 4
			"gale":
				step = 2
		if step > 0 and int(p["cell"]) + step > FIELDS - 1:
			continue
		pool.append(i)
	if pool.is_empty():
		_play(nope_player)
		_log("现在没有可以%s的棋子" % ITEM_NAMES[id])
		return
	_enter_card_pick(id, slot, pool, "选择要使用「%s」的棋子" % ITEM_NAMES[id])


# ---------------------------------------------------------------- 道具 3D 演出
# 四段式：施法动作 → 传递 → 受击反应 → 结果。
# 这里只演，不改 cell / frozen / cards / shield；数据由主流程在 await 返回后写。

func _item_pos(p: Dictionary, cell: int) -> Vector3:
	var q := p.duplicate()
	q["cell"] = cell
	q["lane"] = -1
	q["lslot"] = 0
	return _piece_cell_pos(q)


## 演出把节点临时挪走后，用真实数据把节点对齐，避免与主流程写入的格子脱节
func _snap_piece(p: Dictionary) -> void:
	if p.has("node") and is_instance_valid(p["node"]):
		var node: Node3D = p["node"]
		node.position = _piece_cell_pos(p)
		if int(p.get("cell", 0)) < 0:
			node.visible = true
			arena.piece_respawn(node)
		# 道具动画（跃迁 / 击退 / 放逐）落定后回到默认朝向
		_face_piece_default(p)
	# 道具/换位/击退等直接改写 cell 的落点也要结算安全格护盾
	_grant_safe_shield(p, true)


func _cast_hud(team: int, item_id: String, target_text: String, effect_text: String) -> void:
	if hud != null:
		hud.show_item_cast(team, item_id, target_text, effect_text)


## 护盾罩默认冰蓝，玉灵护体要染成玉色以区分
func _tint_shield(node: Node3D, color: Color) -> void:
	if node == null or not is_instance_valid(node):
		return
	var sh := node.get_node_or_null("Shield")
	if sh == null:
		return
	var mat := (sh as MeshInstance3D).material_override as StandardMaterial3D
	if mat == null:
		return
	mat.albedo_color = Color(color.r, color.g, color.b, 0.17)
	mat.emission = color


func _play_item_fx(caster: Dictionary, item_id: String, target: Dictionary, params: Dictionary) -> Dictionary:
	var color: Color = ITEM_COLORS.get(item_id, Color.WHITE)
	var team := int(params.get("team", caster.get("team", current_team)))
	var spd := 0.5 if _is_ai(team) else 1.0
	var cnode: Node3D = null
	if not caster.is_empty() and caster.has("node") and is_instance_valid(caster["node"]):
		cnode = caster["node"]
	var tnode: Node3D = null
	if not target.is_empty() and target.has("node") and is_instance_valid(target["node"]):
		tnode = target["node"]
	var target_text := String(params.get("target_text", "→ 自己"))
	var effect_text := String(params.get("effect", ITEM_DESC.get(item_id, "")))
	# 施法者演出期间可能被临时转向目标（狙击等），结束后必须回到原位朝向
	var c_yaw0 := cnode.rotation.y if cnode != null else 0.0
	# 技能起手：统一 0.8s 动作，按职业只分两种变体（起跳旋转 / 蓄势举武器）
	if cnode != null:
		var sk: int = int(char_styles[team]) if team >= 0 and team < char_styles.size() else 0
		await arena.piece_skill(cnode, posmod(sk, 2))
	var hits: Array = []
	var changed := 0
	match item_id:
		"boost":
			if cnode != null:
				await arena.anim_windup(cnode, color, 0.18 * spd)
				await arena.speed_lines(cnode, color, 3, 0.3 * spd)
				await arena.anim_release(cnode, color, 0.12 * spd)
				arena.event_ring(cnode.position, color)
				arena.fx_sound("it_boost")
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"double":
			if cnode != null:
				var c := cnode.position + Vector3(0, 62, 0)
				arena.orb_fly(c + Vector3(-130, 30, -50), c, color, "spark", 0.34 * spd)
				arena.orb_fly(c + Vector3(130, 30, 50), c, color, "spark", 0.34 * spd)
				await get_tree().create_timer(0.36 * spd).timeout
				await arena.anim_windup(cnode, color, 0.18 * spd)
				arena.item_glyph(cnode, "double", color, Vector3(0.25, 0, 0.2))
				arena.item_glyph(cnode, "double", color, Vector3(-0.2, 0, 0.1))
				arena.fx_sound("it_double")
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"shield":
			if cnode != null:
				await arena.shield_build(cnode, color, 12, 0.35 * spd)
				arena.add_shield(cnode)
				arena.fx_sound("it_shield")
				var sh := cnode.get_node_or_null("Shield")
				if sh != null:
					var bt := create_tween()
					bt.tween_property(sh, "scale", Vector3(1.07, 1.07, 1.07), 0.32 * spd)
					bt.tween_property(sh, "scale", Vector3.ONE, 0.32 * spd)
					await bt.finished
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"warp":
			var steps_w := int(params.get("steps", 3))
			if cnode != null:
				var from_w := int(caster["cell"])
				await arena.anim_windup(cnode, color, 0.18 * spd)
				for i in steps_w:
					var pt := _item_pos(caster, from_w + i + 1)
					arena._spawn_swap_ghost(cnode, cnode.position, color)
					var t := create_tween()
					t.tween_property(cnode, "position", pt, 0.14 * spd).set_trans(Tween.TRANS_SINE)
					await t.finished
				await arena.anim_release(cnode, color, 0.12 * spd)
				arena.event_ring(cnode.position, color)
				arena.fx_sound("it_warp")
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"teleport":
			var steps_t := int(params.get("steps", 5))
			if cnode != null:
				var from_t := int(caster["cell"])
				var s0 := cnode.scale
				arena.finish_beam(cnode.position, color)
				var shrink := create_tween()
				shrink.set_parallel(true)
				shrink.tween_property(cnode, "scale", Vector3(0.06, 0.06, 0.06), 0.26 * spd)
				shrink.tween_property(cnode, "rotation:y", cnode.rotation.y + TAU, 0.26 * spd)
				await shrink.finished
				cnode.visible = false
				var to_t := _item_pos(caster, from_t + steps_t)
				arena.snipe_streak(cnode.position, to_t + Vector3(0, 60, 0), color)
				arena.orb_fly(cnode.position + Vector3(0, 60, 0), to_t + Vector3(0, 60, 0), color, "spark", 0.2 * spd)
				await get_tree().create_timer(0.22 * spd).timeout
				cnode.position = to_t
				cnode.visible = true
				var grow := create_tween()
				grow.tween_property(cnode, "scale", s0, 0.18 * spd).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				await grow.finished
				arena.event_ring(to_t, color)
				arena.impact_kind("ice", to_t, color)
				arena.fx_sound("it_teleport")
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"gale":
			var steps_g := int(params.get("steps", 2))
			if cnode != null:
				var from_g := int(caster["cell"])
				await arena.anim_windup(cnode, color, 0.16 * spd)
				await arena.wind_rings(cnode, color, 3, 0.4 * spd)
				arena._fx_spiral(cnode.position, color, 16, 54.0, 96.0, false)
				arena.speed_lines(cnode, color, 3, 0.32 * spd, cnode.position - Vector3(40, 0, 40))
				await get_tree().create_timer(0.12 * spd).timeout
				for i in steps_g:
					var pt2 := _item_pos(caster, from_g + i + 1)
					arena._spawn_swap_ghost(cnode, cnode.position, color)
					var tg := create_tween()
					tg.tween_property(cnode, "position", pt2, 0.15 * spd).set_trans(Tween.TRANS_SINE)
					await tg.finished
				arena._spawn_swap_ghost(cnode, cnode.position, color)
				arena.event_ring(cnode.position, color)
				arena.fx_sound("it_gale")
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"snipe":
			var back_s := int(params.get("back", 3))
			var from_s := int(target.get("cell", 0))
			if cnode != null:
				if tnode != null:
					cnode.rotation.y = arena.piece_face_yaw(tnode.position - cnode.position)
				await arena.anim_windup(cnode, color, 0.18 * spd)
			if tnode != null:
				await arena.lock_on(tnode, color, 0.2 * spd)
				arena.orb_fly(cnode.position + Vector3(0, 68, 0) if cnode != null else tnode.position + Vector3(0, 120, 0),
					tnode.position + Vector3(0, 58, 0), color, "spark", 0.16 * spd)
				await get_tree().create_timer(0.17 * spd).timeout
				arena.impact_kind("hit", tnode.position, color)
				arena.piece_hit(tnode)
				await arena.piece_recoil(tnode, tnode.position - (cnode.position if cnode != null else tnode.position), 1.1)
				for i in back_s:
					var pt3 := _item_pos(target, from_s - i - 1)
					arena.event_ring(pt3, Color("c9b89a"))
					# 倒退过程背对前进方向
					arena.piece_face_dir(tnode, pt3 - tnode.position)
					var ts := create_tween()
					ts.tween_property(tnode, "position", pt3, 0.1 * spd)
					await ts.finished
				arena.impact_kind("hit", tnode.position, color)
				hits.append(target)
				changed += back_s
				arena.fx_sound("it_snipe")
			_cast_hud(team, item_id, target_text, effect_text)
		"freeze":
			if cnode != null:
				await arena.anim_windup(cnode, color, 0.18 * spd)
				if tnode != null:
					await arena.tether(cnode, tnode, color, 0.35 * spd)
					arena.impact_kind("ice", tnode.position, color)
					await arena.ice_shell(tnode, color, 0.45 * spd)
					arena.piece_stun(tnode)
					hits.append(target)
				arena.fx_sound("it_freeze")
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"frostlock":
			var back_f := int(params.get("back", 2))
			var from_f := int(target.get("cell", 0))
			if cnode != null:
				await arena.anim_windup(cnode, color, 0.18 * spd)
			if tnode != null:
				if cnode != null:
					await arena.tether(cnode, tnode, color, 0.32 * spd)
				arena._fx_chains(tnode.position, color)
				_cast_hud(team, item_id, target_text, effect_text)
				await get_tree().create_timer(0.22 * spd).timeout
				await arena.piece_recoil(tnode, tnode.position - (cnode.position if cnode != null else tnode.position), 0.8)
				arena.piece_stun(tnode)
				for i in back_f:
					var pt4 := _item_pos(target, from_f - i - 1)
					arena.event_ring(pt4, color)
					# 倒退过程背对前进方向
					arena.piece_face_dir(tnode, pt4 - tnode.position)
					var tf := create_tween()
					tf.tween_property(tnode, "position", pt4, 0.11 * spd)
					await tf.finished
				await arena.ice_shell(tnode, color, 0.4 * spd)
				hits.append(target)
				changed += back_f
				arena.fx_sound("it_frostlock")
			else:
				_cast_hud(team, item_id, target_text, effect_text)
		"vortex":
			if cnode != null:
				await arena.anim_windup(cnode, color, 0.16 * spd)
				await arena.anim_release(cnode, color, 0.12 * spd)
				arena.event_ring(Vector3(0, BOARD_Y, 0), color)
				arena.impact_kind("gravity", Vector3(0, BOARD_Y, 0), color)
				arena.fx_sound("it_vortex")
			_cast_hud(team, item_id, target_text, effect_text)
			var victims_v: Array = params.get("victims", [])
			for v in victims_v:
				await get_tree().create_timer(0.1 * spd).timeout
				var qv: Dictionary = v["p"]
				var vn: Node3D = qv["node"]
				if vn == null or not is_instance_valid(vn):
					continue
				var squash := create_tween()
				squash.tween_property(vn, "scale", Vector3(1.2, 0.74, 1.2), 0.08)
				squash.tween_property(vn, "scale", Vector3.ONE, 0.1)
				await squash.finished
				var dest_v := _item_pos(qv, int(qv["cell"]) - 1)
				# 被漩涡吸退时背对前进方向
				arena.piece_face_dir(vn, dest_v - vn.position)
				var mv := create_tween()
				mv.tween_property(vn, "position", dest_v, 0.13 * spd).set_trans(Tween.TRANS_QUAD)
				await mv.finished
				arena.event_ring(dest_v, color)
				hits.append(qv)
				changed += 1
		"steal":
			if cnode != null:
				await arena.anim_windup(cnode, color, 0.16 * spd)
				var dir_s := (tnode.position - cnode.position) if tnode != null else Vector3(0, 0, 1)
				await arena.speed_lines(cnode, color, 3, 0.3 * spd, dir_s)
				if tnode != null:
					await arena.tether(cnode, tnode, color, 0.3 * spd)
					arena.card_arc(tnode.position + Vector3(0, 60, 0), cnode.position + Vector3(0, 72, 0))
					await get_tree().create_timer(0.42 * spd).timeout
					arena.piece_recoil(tnode, cnode.position - tnode.position, 0.9)
					hits.append(target)
				arena.fx_sound("it_steal")
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"bomb":
			var blocked_b := bool(params.get("blocked", false))
			if cnode != null:
				await arena.anim_windup(cnode, color, 0.18 * spd)
			if tnode != null:
				var to_b := tnode.position
				await arena.bomb_throw(cnode.position if cnode != null else to_b + Vector3(0, 0, -80), to_b, color)
				_cast_hud(team, item_id, target_text, effect_text)
				if blocked_b:
					arena.remove_shield(tnode)
					arena.piece_recoil(tnode, (cnode.position - tnode.position) if cnode != null else Vector3.BACK, 1.2)
					arena.freeze_burst(tnode.position, color)
					changed += 1
				else:
					arena.capture_blast(tnode.position, color)
					var base_b := _pt_pos("HM%d_%d" % [int(target["team"]) + 1, int(target["idx"]) + 1])
					if cnode != null:
						var smoke := create_tween()
						for k in 4:
							smoke.tween_interval(0.11 * spd)
							var sp := tnode.position.lerp(base_b, float(k + 1) / 4.0) + Vector3(0, 46, 0)
							smoke.tween_callback(arena._spawn_trail_dot.bind(sp, Color("3a3436"), "smoke"))
					await arena.piece_launch(tnode, base_b, 150.0)
					arena.impact_kind("hit", base_b, Color("ff8a5c"))
					hits.append(target)
					changed += 1
					arena.fx_sound("it_bomb")
			else:
				_cast_hud(team, item_id, target_text, effect_text)
		"inferno":
			var steps_i := int(params.get("steps", 4))
			var from_i := int(caster.get("cell", 0))
			if cnode != null:
				var land_i := _item_pos(caster, from_i + steps_i)
				cnode.rotation.y = arena.piece_face_yaw(land_i - cnode.position)
				await arena.anim_windup(cnode, color, 0.16 * spd)
				arena.impact_kind("fire", cnode.position, color)
				for i in steps_i:
					var pt5 := _item_pos(caster, from_i + i + 1)
					arena._fx_shards(pt5, color, 4, 30.0, 60.0, 4.0, 0.3)
					var ti := create_tween()
					ti.tween_property(cnode, "position", pt5, 0.14 * spd).set_trans(Tween.TRANS_QUAD)
					await ti.finished
					arena._spawn_swap_ghost(cnode, pt5, color)
				arena.impact_kind("fire", land_i, color)
				arena.event_ring(land_i, color)
				arena.decal_scorch(Vector3(land_i.x, BOARD_Y, land_i.z))
				arena.fx_sound("it_inferno")
			_cast_hud(team, item_id, target_text, effect_text)
			var commit := params.get("commit", Callable()) as Callable
			if commit.is_valid():
				await commit.call()
			var fetch := params.get("fetch_victims", Callable()) as Callable
			var victims_i: Array = fetch.call() if fetch.is_valid() else []
			for v2 in victims_i:
				await get_tree().create_timer(0.08 * spd).timeout
				var qi2: Dictionary = v2["p"]
				var vn2: Node3D = qi2["node"]
				if vn2 == null or not is_instance_valid(vn2):
					continue
				arena.impact_kind("fire", vn2.position, color)
				await arena.piece_recoil(vn2, vn2.position - (cnode.position if cnode != null else vn2.position), 1.3)
				var back_i2 := int(v2["back"])
				if back_i2 > 0:
					var dst := _item_pos(qi2, int(qi2["cell"]) - back_i2)
					arena.event_ring(dst, Color("ff9a5c"))
					# 被炸退时背对前进方向
					arena.piece_face_dir(vn2, dst - vn2.position)
					var tv := create_tween()
					tv.tween_property(vn2, "position", dst, 0.14 * spd)
					await tv.finished
				hits.append(qi2)
				changed += 1
		"moonstep":
			var steps_m := int(params.get("steps", 2))
			if cnode != null:
				var from_m := int(caster["cell"])
				var dst_m := _item_pos(caster, from_m + steps_m)
				await arena.anim_windup(cnode, color, 0.16 * spd)
				arena._fx_moon(cnode.position, color)
				await arena.piece_launch(cnode, dst_m, 120.0)
				arena._fx_moon(dst_m, color)
				arena.event_ring(dst_m, color)
				arena.fx_sound("it_moonstep")
			else:
				await get_tree().create_timer(0.3 * spd).timeout
			_cast_hud(team, item_id, target_text, effect_text)
		"jadeguard":
			if cnode != null:
				await arena.anim_windup(cnode, color, 0.16 * spd)
				arena.event_ring(cnode.position, color)
				arena.impact_kind("hit", cnode.position, color)
				arena.fx_sound("it_jadeguard")
			_cast_hud(team, item_id, target_text, effect_text)
			var allies: Array = params.get("victims", [])
			for a in allies:
				var qa: Dictionary = a["p"] if a.has("p") else a
				var an: Node3D = qa["node"]
				if an == null or not is_instance_valid(an):
					continue
				arena.aura_bind(an, color)
				hits.append(qa)
				changed += 1
				await get_tree().create_timer(0.12 * spd).timeout
		"voidstep":
			var blocked_v := bool(params.get("blocked", false))
			if cnode != null:
				await arena.anim_windup(cnode, color, 0.16 * spd)
				if tnode != null:
					await arena.tether(cnode, tnode, color, 0.32 * spd)
			if tnode != null:
				await arena.void_crack(tnode.position, color)
				_cast_hud(team, item_id, target_text, effect_text)
				if blocked_v:
					arena.remove_shield(tnode)
					arena.impact_kind("ice", tnode.position, color)
					await arena.piece_recoil(tnode, (cnode.position - tnode.position) if cnode != null else Vector3.BACK, 1.2)
					changed += 1
				else:
					await arena.piece_dissolve(tnode, color)
					var base_v := _pt_pos("HM%d_%d" % [int(target["team"]) + 1, int(target["idx"]) + 1])
					arena.impact_kind("gravity", Vector3(base_v.x, BOARD_Y, base_v.z), color)
					arena._fx_rift(Vector3(base_v.x, BOARD_Y, base_v.z), color)
					tnode.position = base_v + Vector3(0, 230, 0)
					tnode.visible = true
					await arena.piece_reassemble(tnode, color)
					var fall := create_tween()
					fall.tween_property(tnode, "position", base_v, 0.3 * spd).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
					await fall.finished
					arena._fx_shards(Vector3(base_v.x, BOARD_Y + 2, base_v.z), Color("c9b89a"), 8, 40.0, 30.0, 4.0, 0.4)
					hits.append(target)
					changed += 1
					arena.fx_sound("it_voidstep")
			else:
				_cast_hud(team, item_id, target_text, effect_text)
	# 道具落定：施法者回到施法前朝向（位移类随后还会走 _snap_piece 精确校正）
	if cnode != null and is_instance_valid(cnode):
		cnode.rotation.y = c_yaw0
	return {"hits": hits, "changed": changed}


func _use_instant_card(slot: int, id: String, requested_team: int = -1) -> void:
	var leader := _lead_piece(current_team)
	var c: Color = ITEM_COLORS.get(id, Color.WHITE)
	var caster: Dictionary = pieces[leader] if leader >= 0 else {}
	match id:
		"boost":
			if boost_pending == current_team:
				_log("本回合已经使用过加速")
				_play(nope_player)
				return
			cards[current_team].remove_at(slot)
			await _play_item_fx(caster, "boost", {}, {"team": current_team,
				"target_text": "→ 自己", "effect": "本回合点数 +2"})
			boost_pending = current_team
			hud.set_dice(last_dice, last_dice + 2 if last_dice > 0 else 0)
			_log("%s 使用「加速」，本回合点数 +2" % TEAM_NAMES[current_team])
		"double":
			if double_team == current_team:
				_play(nope_player)
				return
			cards[current_team].remove_at(slot)
			await _play_item_fx(caster, "double", {}, {"team": current_team,
				"target_text": "→ 自己", "effect": "本回合点数 ×2"})
			double_team = current_team
			_log("%s 使用「双倍」，本回合点数 ×2" % TEAM_NAMES[current_team])
		"freeze":
			var target := requested_team if requested_team >= 0 else _most_dangerous_opponent(current_team)
			if target < 0:
				_play(nope_player)
				_log("没有可以冰冻的对手")
				return
			cards[current_team].remove_at(slot)
			var victim := _lead_piece(target)
			var vpiece: Dictionary = pieces[victim] if victim >= 0 else {}
			arena.set_active_team(current_team)
			await _play_item_fx(caster, "freeze", vpiece, {"team": current_team,
				"target_text": "→ %s" % TEAM_NAMES[target], "effect": "冻结 1 回合"})
			frozen[target] = maxi(frozen[target], 1)
			_log("%s 使用「冰冻」，%s 下一回合被冻结" % [TEAM_NAMES[current_team], TEAM_NAMES[target]])
			hud.show_event("冰 冻", "%s 被冻结一轮" % TEAM_NAMES[target], Color("7fe6ff"))
		"vortex":
			cards[current_team].remove_at(slot)
			var victims: Array = []
			for q in pieces:
				if q["team"] == current_team or q["finished"] or q["cell"] <= 0:
					continue
				victims.append({"p": q})
			await _play_item_fx(caster, "vortex", {}, {"team": current_team, "victims": victims,
				"target_text": "→ 全体对手", "effect": "全体后退 1 格"})
			var pushed := 0
			for v in victims:
				var qv: Dictionary = v["p"]
				qv["cell"] = int(qv["cell"]) - 1
				_snap_piece(qv)
				pushed += 1
			hud.screen_flash(Color("9a7bff"), 0.3)
			_shake(0.3, 16.0)
			_log("%s 使用「漩涡」，卷退 %d 枚对手棋子" % [TEAM_NAMES[current_team], pushed])
		"steal":
			# 施法队要在此刻锁定：后面有 await，期间 current_team 可能被别的流程推进
			var actor_t := current_team
			var victim_t := requested_team
			var most := 0
			if victim_t >= 0:
				most = cards[victim_t].size()
			else:
				for t in 4:
					if t == actor_t:
						continue
					if cards[t].size() > most:
						most = cards[t].size()
						victim_t = t
			if victim_t < 0 or most <= 0:
				_play(nope_player)
				_toast("窃取失败", "对手手中没有道具卡", Color("ffb84a"))
				return
			if cards[actor_t].size() >= 4:
				_play(nope_player)
				_toast("窃取失败", "你的卡槽已满", Color("ffb84a"))
				return
			cards[actor_t].remove_at(slot)
			var pick: int = randi() % cards[victim_t].size()
			var got: String = cards[victim_t][pick]
			var vp2 := _lead_piece(victim_t)
			var vdict: Dictionary = pieces[vp2] if vp2 >= 0 else {}
			await _play_item_fx(caster, "steal", vdict, {"team": actor_t,
				"target_text": "→ %s" % TEAM_NAMES[victim_t],
				"effect": "抢到「%s」" % ITEM_NAMES.get(got, got)})
			cards[victim_t].remove_at(pick)
			cards[actor_t].append(got)
			hud.screen_flash(Color("ffb84a"), 0.26)
			_log("%s 使用「窃取」，从 %s 手中抢到「%s」" % [TEAM_NAMES[actor_t],
				TEAM_NAMES[victim_t], ITEM_NAMES.get(got, got)])
		"jadeguard":
			cards[current_team].remove_at(slot)
			var allies: Array = []
			for q in pieces:
				if q["team"] != current_team or q["finished"] or q["cell"] < 0:
					continue
				if q["shield"]:
					continue
				allies.append({"p": q})
			await _play_item_fx(caster, "jadeguard", {}, {"team": current_team, "victims": allies,
				"target_text": "→ 己方全体", "effect": "披上翠玉护盾"})
			var shielded := 0
			for a in allies:
				var qa: Dictionary = a["p"]
				if not qa["shield"]:
					qa["shield"] = true
					arena.add_shield(qa["node"])
					_tint_shield(qa["node"], Color("8ff0c0"))
					shielded += 1
			hud.screen_flash(Color("8ff0c0"), 0.3)
			_log("%s 使用「玉灵护体」，%d 枚棋子获得护盾" % [TEAM_NAMES[current_team], shielded])
		"voidstep":
			var cands: Array = []
			for i in pieces.size():
				var q2: Dictionary = pieces[i]
				if q2["team"] != current_team and not q2["finished"] and int(q2["cell"]) >= 0:
					cands.append(i)
			if cands.is_empty():
				_play(nope_player)
				_toast("虚空牵引失败", "没有可放逐的对手棋子", Color("c8b8ff"))
				return
			cards[current_team].remove_at(slot)
			var victim2: Dictionary = pieces[cands[randi() % cands.size()]]
			var vname := "%s%d号" % [TEAM_NAMES[int(victim2["team"])], int(victim2["idx"]) + 1]
			var blocked_v := bool(victim2["shield"])
			await _play_item_fx(caster, "voidstep", victim2, {"team": current_team, "blocked": blocked_v,
				"target_text": "→ %s" % vname,
				"effect": "护盾抵消" if blocked_v else "被放逐回基地"})
			var desc_line := ""
			if blocked_v:
				victim2["shield"] = false
				arena.remove_shield(victim2["node"])
				desc_line = "%s 的护盾被虚空吞噬，但保住了位置" % vname
			else:
				victim2["cell"] = -1
				victim2["lane"] = -1
				victim2["lslot"] = 0
				_snap_piece(victim2)
				desc_line = "%s 被虚空裂隙吞没，回到基地" % vname
			hud.screen_flash(Color("c8b8ff"), 0.34)
			_shake(0.35, 20.0)
			_log("%s 使用「虚空牵引」：%s" % [TEAM_NAMES[current_team], desc_line])
	if leader >= 0:
		arena.piece_celebrate(pieces[leader]["node"])
	hud.screen_flash(c, 0.20)
	_play(click_player)
	_update_all()
	if not game_over:
		_resume_after_card()


func _lead_piece(team: int) -> int:
	var best := -1
	var best_cell := -1
	for i in pieces.size():
		var p: Dictionary = pieces[i]
		if p["team"] != team or p["finished"]:
			continue
		if int(p["cell"]) > best_cell:
			best_cell = int(p["cell"])
			best = i
	return best


func _enter_card_pick(id: String, slot: int, pool: Array, hint: String) -> void:
	card_mode = id
	card_slot = slot
	card_stage = 0
	card_self = -1
	_pick_pool = pool
	_show_card_pick(pool, hint)
	busy = true
	hud.set_roll_enabled(false)
	_update_all()


func _show_card_pick(pool: Array, hint: String) -> void:
	var options: Array = []
	for i in pool:
		var p: Dictionary = pieces[i]
		var label := ""
		if card_mode == "freeze":
			label = "%s · 冻结下一次行动" % TEAM_NAMES[p["team"]]
		elif card_mode == "steal":
			label = "%s · 持有 %d 张道具" % [TEAM_NAMES[p["team"]], cards[p["team"]].size()]
		elif card_mode == "swap" and card_stage == 1:
			if int(p.get("lane", -1)) >= 0:
				label = "%s%d号 · 已到达终点区" % [TEAM_NAMES[p["team"]], p["idx"] + 1]
			else:
				label = "%s%d号 · 第 %d 格" % [TEAM_NAMES[p["team"]], p["idx"] + 1, p["cell"] + 1]
		elif p["team"] == current_team:
			label = "%d号 · 第 %d 格" % [p["idx"] + 1, p["cell"] + 1]
			var step := 0
			match card_mode:
				"warp":
					step = 3
				"teleport":
					step = 5
				"moonstep":
					step = 2
				"inferno":
					step = 4
				"gale":
					step = 2
			if step > 0 and int(p["cell"]) + step == FIELDS - 1:
				label += " · 直达终点"
		else:
			label = "%s%d号 · 第 %d 格" % [TEAM_NAMES[p["team"]], p["idx"] + 1, p["cell"] + 1]
		options.append({"index": i, "label": label, "color": TEAM_COLORS[p["team"]]})
		arena.mark_piece(p["node"])
	_pick_options = options
	_net_pick_hint = hint
	if _is_local_actor(current_team):
		hud.show_pick(options, hint)


## 把 source_team 的第 cell 格换算到 dest_team 路径上的索引（按棋盘上的实际占用格）
## 各队环道是同一圈节点的不同起点，索引不能直接互换；找不到返回 -1
func _swap_target_cell(src_team: int, src_cell: int, dst_team: int) -> int:
	if src_team == dst_team:
		return src_cell
	if src_cell < 0 or paths.size() <= src_team or paths.size() <= dst_team:
		return -1
	var src: Array = paths[src_team]
	var dst: Array = paths[dst_team]
	if src_cell >= src.size():
		return -1
	var want := String(src[src_cell])
	for i in dst.size():
		if String(dst[i]) == want:
			return i
	return -1


## 占位落到指定队伍：环道格换算成该队的实际占用格；通道格保持原样
func _swap_slot_for(slot: Dictionary, from_team: int, to_team: int) -> Dictionary:
	var out: Dictionary = slot.duplicate()
	if int(out.get("lane", -1)) < 0:
		var c := _swap_target_cell(from_team, int(out.get("cell", -1)), to_team)
		if c < 0:
			return {}
		out["cell"] = c
	return out


## 换位试算：只读字典，不碰节点。返回双方最终占位与结算方式
## mode: full = 真换；pull = 对方被拽出、我方不动；shift = 我方位移、对方不动；none = 谁也动不了
func _swap_plan(a: Dictionary, b: Dictionary) -> Dictionary:
	var a_team := int(a["team"])
	var b_team := int(b["team"])
	var a_slot := {
		"cell": int(a["cell"]), "lane": int(a.get("lane", -1)), "lslot": int(a.get("lslot", 0)),
	}
	var b_slot := {
		"cell": int(b["cell"]), "lane": int(b.get("lane", -1)), "lslot": int(b.get("lslot", 0)),
	}
	# 通道格为队伍私有：lane >= 0 的格只允许通道所属队伍的棋子占据
	var mine_can: bool = int(b_slot["lane"]) < 0 or int(b_slot["lane"]) == a_team
	var enemy_can: bool = int(a_slot["lane"]) < 0 or int(a_slot["lane"]) == b_team
	var a_out: Dictionary = a_slot.duplicate()
	var b_out: Dictionary = b_slot.duplicate()
	var mode := "none"
	if mine_can and enemy_can:
		# 双方都落到对方的实际占用格（环道索引按各自路径换算，不是数字对调）
		var nb := _swap_slot_for(b_slot, b_team, a_team)
		var na := _swap_slot_for(a_slot, a_team, b_team)
		if nb.is_empty() or na.is_empty():
			return {"a": a_out, "b": b_out, "mode": "none"}
		mode = "full"
		a_out = nb
		b_out = na
	elif enemy_can:
		# 对方被拽出到我这格：按我这格的实际占用格换算到对方路径
		var pulled := _swap_slot_for(a_slot, a_team, b_team)
		if pulled.is_empty():
			return {"a": a_out, "b": b_out, "mode": "none"}
		mode = "pull"
		b_out = pulled
	elif mine_can:
		var moved := _swap_slot_for(b_slot, b_team, a_team)
		if moved.is_empty():
			return {"a": a_out, "b": b_out, "mode": "none"}
		mode = "shift"
		a_out = moved
	return {"a": a_out, "b": b_out, "mode": mode}


## 按占位算落点：借道 _piece_cell_pos，但不改动棋子字典
func _swap_slot_pos(p: Dictionary, slot: Dictionary) -> Vector3:
	return _piece_cell_pos({
		"team": int(p["team"]), "idx": int(p["idx"]),
		"cell": int(slot["cell"]), "lane": int(slot["lane"]), "lslot": int(slot["lslot"]),
	})


func _apply_card(idx: int) -> void:
	var p: Dictionary = pieces[idx]
	var id := card_mode

	# 冰冻 / 窃取：列表索引只是队伍代表，实际按队伍结算，不移动代表棋子。
	if id == "freeze" or id == "steal":
		var target_team := int(p["team"])
		if target_team == current_team or not active_teams.has(target_team):
			return
		if id == "steal" and cards[target_team].is_empty():
			return
		var team_slot := card_slot
		card_mode = ""
		card_stage = 0
		card_self = -1
		card_slot = -1
		_pick_pool = []
		_pick_options = []
		hud.hide_pick()
		arena.clear_piece_marks()
		arena.clear_selection()
		busy = false
		await _use_instant_card(team_slot, id, target_team)
		return

	# 换位：第一步先选自己的棋子，第二步选对手
	if id == "swap" and card_stage == 0:
		if p["team"] != current_team or p["finished"] or p["cell"] < 0:
			return
		card_self = idx
		card_stage = 1
		var pool: Array = []
		for i in pieces.size():
			var q: Dictionary = pieces[i]
			# 跳过同队与基地棋子；通道内的敌方棋子允许选中
			if q["team"] == current_team or (int(q["cell"]) < 0 and int(q.get("lane", -1)) < 0):
				continue
			pool.append(i)
		if pool.is_empty():
			_log("没有可以换位的对手棋子")
			_cancel_card()
			return
		_pick_pool = pool
		arena.clear_piece_marks()
		arena.select_piece(p["node"])
		_show_card_pick(pool, "再选择一名对手棋子进行换位")
		return

	if id == "snipe" or id == "bomb" or id == "frostlock":
		if p["team"] == current_team or p["finished"] or p["cell"] < 0:
			return
	elif id != "swap":
		if p["team"] != current_team or p["finished"] or p["cell"] < 0:
			return

	var slot := card_slot
	var swap_self := card_self  # card_self 随后会被清空，换位结算仍要用到自己那枚棋子
	card_mode = ""
	card_stage = 0
	card_self = -1
	card_slot = -1
	_pick_pool = []
	hud.hide_pick()
	arena.clear_piece_marks()
	arena.clear_selection()
	busy = false
	if slot >= 0 and slot < cards[current_team].size():
		cards[current_team].remove_at(slot)

	match id:
		"shield":
			await _play_item_fx(p, "shield", {}, {"team": int(p["team"]),
				"target_text": "→ 自己", "effect": "免疫一次吃子"})
			p["shield"] = true
			arena.add_shield(p["node"])
			hud.screen_flash(Color("6cc6ff"), 0.2)
			_log("%s 的 %d 号棋子获得护盾" % [TEAM_NAMES[p["team"]], p["idx"] + 1])
			_play(click_player)
			_update_all()
			return
		"warp", "teleport":
			var steps := 3 if id == "warp" else 5
			var start_cell := int(p["cell"])
			await _play_item_fx(p, id, {}, {"team": int(p["team"]), "steps": steps,
				"target_text": "→ 自己", "effect": "前进 %d 格" % steps})
			p["cell"] = mini(start_cell + steps, FIELDS - 1)
			_snap_piece(p)
			var captured: bool = await _resolve_capture(p, start_cell)
			if int(p["cell"]) == FIELDS - 1:
				await _finish_piece(p)
			arena.piece_celebrate(p["node"])
			hud.screen_flash(ITEM_COLORS[id], 0.24)
			_shake(0.2, 10.0)
			_log("%s 的 %d 号棋子%s %d 格" % [TEAM_NAMES[p["team"]], p["idx"] + 1,
				"跃迁" if id == "warp" else "传送", steps])
			if captured:
				_log("落点吃掉了对手")
			_check_win(p["team"])
			_update_all()
			if not game_over:
				_finish_turn(false)
			return
		"snipe":
			var back := mini(3, int(p["cell"]))
			var caster_p: Dictionary = {}
			for i in pieces.size():
				var q0: Dictionary = pieces[i]
				if q0["team"] == current_team and not q0["finished"] and q0["cell"] >= 0:
					caster_p = q0
					break
			await _play_item_fx(caster_p, "snipe", p, {"team": current_team, "back": back,
				"target_text": "→ %s%d号" % [TEAM_NAMES[p["team"]], p["idx"] + 1],
				"effect": "击退 %d 格" % back})
			p["cell"] = int(p["cell"]) - back
			_snap_piece(p)
			_shake(0.24, 12.0)
			_log("%s 狙击 %s 的 %d 号棋子，击退 %d 格" % [TEAM_NAMES[current_team],
				TEAM_NAMES[p["team"]], p["idx"] + 1, back])
			_play(click_player)
			_update_all()
			_resume_after_card()
			return
		"swap":
			var mine: Dictionary = pieces[swap_self]
			# 先算后演：占位三元组 (cell, lane, lslot) 由 _swap_plan 一次定格
			var plan := _swap_plan(mine, p)
			var mode := String(plan["mode"])
			var note := ""
			if mode == "full":
				# 双方都能落到合法占位：同时起飞、镜像弧线交叉互换
				await arena.piece_swap_arc(mine["node"], p["node"], Color("ffd166"),
					_swap_slot_pos(mine, plan["a"]), _swap_slot_pos(p, plan["b"]))
				note = "与 %s 的棋子交换了位置" % TEAM_NAMES[p["team"]]
			elif mode == "pull":
				# 对方站在自己的终点通道里（不可进入）：只能把对方拽出到我这格，我原地不动
				await _hop_to(p, _swap_slot_pos(p, plan["b"]))
				note = "%s 的棋子在不可进入的终点通道，只能把它拽出到你这格" % TEAM_NAMES[p["team"]]
			elif mode == "shift":
				# 我方在终点通道里（对方进不来）：我方位移出去、对方原地不动
				await _hop_to(mine, _swap_slot_pos(mine, plan["a"]))
				note = "你在不可进入的终点通道，改为位移到 %s 棋子的实际所在格" % TEAM_NAMES[p["team"]]
			else:
				note = "双方都在不可进入的终点通道里，换位失败（未移动任何棋子）"
			# 动画落地后才写数据
			mine["cell"] = int(plan["a"]["cell"])
			mine["lane"] = int(plan["a"]["lane"])
			mine["lslot"] = int(plan["a"]["lslot"])
			p["cell"] = int(plan["b"]["cell"])
			p["lane"] = int(plan["b"]["lane"])
			p["lslot"] = int(plan["b"]["lslot"])
			# 落点可能是终点入口格或安全格：补齐「进入终点通道」与安全区护盾
			await _settle_swap_arrival(mine)
			await _settle_swap_arrival(p)
			_snap_piece(mine)
			_snap_piece(p)
			arena.item_cast(mine["node"], Color("ffd166"), "swap")
			arena.item_cast(p["node"], Color("ffd166"), "swap")
			arena.event_ring(mine["node"].position, Color("ffd166"))
			arena.event_ring(p["node"].position, Color("ffd166"))
			_toast("使用「换位」", note, Color("ffd166"))
			hud.screen_flash(Color("ffd166"), 0.24)
			_shake(0.2, 10.0)
			_log("%s 使用了换位：%s" % [TEAM_NAMES[current_team], note])
			arena.fx_sound("it_swap")
			_update_all()
			_check_win(current_team)
			if not game_over and int(p["team"]) != current_team:
				_check_win(int(p["team"]))
			if not game_over:
				_resume_after_card()
			return
		"moonstep":
			var steps_m := mini(2, FIELDS - 1 - int(p["cell"]))
			var start_m := int(p["cell"])
			await _play_item_fx(p, "moonstep", {}, {"team": int(p["team"]), "steps": steps_m,
				"target_text": "→ 自己", "effect": "跃 2 格并获得护盾"})
			p["cell"] = start_m + steps_m
			_snap_piece(p)
			var cap_m: bool = await _resolve_capture(p, start_m)
			if int(p["cell"]) == FIELDS - 1:
				await _finish_piece(p)
			if not p["finished"] and not p["shield"]:
				p["shield"] = true
				arena.add_shield(p["node"])
				_tint_shield(p["node"], Color("cfd8ff"))
			arena.piece_celebrate(p["node"])
			hud.screen_flash(Color("cfd8ff"), 0.22)
			_log("%s 的 %d 号棋子月影跃步前进 %d 格并获得护盾" % [
				TEAM_NAMES[p["team"]], p["idx"] + 1, steps_m])
			_check_win(p["team"])
			_update_all()
			if not game_over:
				_finish_turn(cap_m)
			return
		"frostlock":
			var back_f := mini(2, int(p["cell"]))
			var caster_f: Dictionary = {}
			for i in pieces.size():
				var qf: Dictionary = pieces[i]
				if qf["team"] == current_team and not qf["finished"] and qf["cell"] >= 0:
					caster_f = qf
					break
			await _play_item_fx(caster_f, "frostlock", p, {"team": current_team, "back": back_f,
				"target_text": "→ %s%d号" % [TEAM_NAMES[p["team"]], p["idx"] + 1],
				"effect": "击退 2 格并冻结"})
			p["cell"] = int(p["cell"]) - back_f
			_snap_piece(p)
			frozen[p["team"]] = maxi(frozen[p["team"]], 1)
			hud.screen_flash(Color("a8e6ff"), 0.24)
			_shake(0.2, 9.0)
			_log("%s 用极寒锁链击退 %s 的棋子，并冻结其队伍" % [TEAM_NAMES[current_team], TEAM_NAMES[p["team"]]])
			_play(click_player)
			_update_all()
			_resume_after_card()
			return
		"inferno":
			var steps_i := mini(4, FIELDS - 1 - int(p["cell"]))
			var start_i := int(p["cell"])
			var cap_holder := [false]
			var commit := func() -> void:
				p["cell"] = start_i + steps_i
				_snap_piece(p)
				cap_holder[0] = await _resolve_capture(p, start_i)
				if int(p["cell"]) == FIELDS - 1:
					await _finish_piece(p)
			var fetch := func() -> Array:
				var ti := _ring_idx(p)
				var arr: Array = []
				if ti < 0:
					return arr
				for q in pieces:
					if q["team"] == current_team or q["finished"] or q["cell"] < 0:
						continue
					var qi := _ring_idx(q)
					if qi < 0:
						continue
					var gap := absi(qi - ti)
					gap = mini(gap, FIELDS - gap)
					if gap > 2:
						continue
					var back_i := mini(2, int(q["cell"]))
					if back_i <= 0:
						continue
					arr.append({"p": q, "back": back_i})
				return arr
			var fx: Dictionary = await _play_item_fx(p, "inferno", {}, {"team": int(p["team"]),
				"steps": steps_i, "commit": commit, "fetch_victims": fetch,
				"target_text": "→ 自己", "effect": "冲锋 %d 格并炸退周围" % steps_i})
			var hit := 0
			for v in fx.get("hits", []):
				var qv: Dictionary = v["p"]
				qv["cell"] = int(qv["cell"]) - int(v["back"])
				_snap_piece(qv)
				hit += 1
			hud.screen_flash(Color("ff7a3c"), 0.34)
			_shake(0.34, 22.0)
			_log("%s 的 %d 号棋子熔火冲锋 %d 格，炸退 %d 枚对手棋子" % [
				TEAM_NAMES[p["team"]], p["idx"] + 1, steps_i, hit])
			_check_win(p["team"])
			_update_all()
			if not game_over:
				_finish_turn(cap_holder[0])
			return
		"gale":
			var steps_g := mini(2, FIELDS - 1 - int(p["cell"]))
			var start_g := int(p["cell"])
			await _play_item_fx(p, "gale", {}, {"team": int(p["team"]), "steps": steps_g,
				"target_text": "→ 自己", "effect": "滑行 2 格并获得额外掷骰"})
			p["cell"] = start_g + steps_g
			_snap_piece(p)
			var cap_g: bool = await _resolve_capture(p, start_g)
			if int(p["cell"]) == FIELDS - 1:
				await _finish_piece(p)
			arena.piece_celebrate(p["node"])
			hud.screen_flash(Color("8ff0c0"), 0.22)
			_log("%s 的 %d 号棋子乘风前进 %d 格，将再掷一次" % [
				TEAM_NAMES[p["team"]], p["idx"] + 1, steps_g])
			_check_win(p["team"])
			_update_all()
			if not game_over:
				_finish_turn(true)
			return
		"bomb":
			var blocked := bool(p["shield"])
			var caster_b: Dictionary = {}
			for i in pieces.size():
				var qb: Dictionary = pieces[i]
				if qb["team"] == current_team and not qb["finished"] and qb["cell"] >= 0:
					caster_b = qb
					break
			await _play_item_fx(caster_b, "bomb", p, {"team": current_team, "blocked": blocked,
				"target_text": "→ %s%d号" % [TEAM_NAMES[p["team"]], p["idx"] + 1],
				"effect": "护盾挡下" if blocked else "炸回基地"})
			if blocked:
				p["shield"] = false
				arena.remove_shield(p["node"])
				_log("%s 的 %d 号棋子用护盾挡下了炸弹" % [TEAM_NAMES[p["team"]], p["idx"] + 1])
			else:
				p["cell"] = -1
				p["lane"] = -1
				p["lslot"] = 0
				_snap_piece(p)
				hud.screen_flash(Color("ff6a3c"), 0.4)
				_shake(0.45, 26.0)
				_log("%s 用炸弹把 %s 的 %d 号棋子炸回基地" % [TEAM_NAMES[current_team],
					TEAM_NAMES[p["team"]], p["idx"] + 1])
			_update_all()
			_resume_after_card()
			return


func _cancel_card() -> void:
	card_mode = ""
	card_stage = 0
	card_self = -1
	card_slot = -1
	_pick_pool = []
	hud.hide_pick()
	arena.clear_piece_marks()
	arena.clear_selection()
	busy = false
	_update_all()


func _resume_after_card() -> void:
	busy = false
	_update_all()
	_maybe_ai_turn()


# ---------------------------------------------------------------- 随机事件

## 天罚选目标：触发队固定 50%，其余仍有合法棋子的队伍平分 50%；
## 命中触发队时，触发棋子独占 60%，其余在外棋子平分 40%。只选已出基地且未完成的棋子。
func _pick_smite_target(p: Dictionary) -> int:
	var trigger_team: int = int(p["team"])
	var trigger_idx := trigger_team * PIECES_PER_TEAM + int(p["idx"])
	var legal: Dictionary = {}
	for i in pieces.size():
		var q: Dictionary = pieces[i]
		if q["finished"] or int(q["cell"]) < 0:
			continue
		var t := int(q["team"])
		if not legal.has(t):
			legal[t] = []
		legal[t].append(i)
	if legal.is_empty():
		return -1
	var teams: Array = legal.keys()
	var total := 0.0
	var weights: Array = []
	for t in teams:
		# 触发队 0.5，其余队均分另外 0.5；没有合法棋子的队伍不参与分配
		var w := 0.5 if int(t) == trigger_team else 0.5 / float(maxi(1, teams.size() - 1))
		weights.append(w)
		total += w
	var roll := randf() * total
	var chosen := int(teams[0])
	for k in teams.size():
		roll -= float(weights[k])
		if roll < 0.0:
			chosen = int(teams[k])
			break
	var pool: Array = legal[chosen]
	if chosen == trigger_team and pool.has(trigger_idx) and pool.size() > 1:
		if randf() < 0.6:
			return trigger_idx
		var rest := pool.duplicate()
		rest.erase(trigger_idx)
		return int(rest[randi() % rest.size()])
	return int(pool[randi() % pool.size()])


func _trigger_event(p: Dictionary, forced := "", dramatic := false) -> void:
	var pool: Array = _roulette_event_pool()
	var id := forced
	if id == "":
		id = pool[randi() % pool.size()]
	_qa_events += 1
	# 主题独占的纯事件不跨场景：强制传入他主题的独占事件时回落到全局事件
	if not WEATHER.has(id):
		for t in THEME_EVENT:
			if String(THEME_EVENT[t]) == id and String(t) != theme_id:
				id = EVENT_POOL[randi() % EVENT_POOL.size()]
				break
	# 天灾只从事件轮盘触发：演出与位移统一走 _apply_weather（房主算 moves 广播，客机按 moves 回放）
	if WEATHER.has(id):
		_log("【轮盘】%s 转出天灾「%s」" % [TEAM_NAMES[int(p["team"])], _event_title(id).replace(" ", "")])
		await _apply_weather(id)
		return
	var team: int = p["team"]
	var title: String = EVENT_TITLES[id]
	var color: Color = EVENT_COLORS[id]
	var desc := ""
	# 轮盘触发时若己方没有棋子在场，自动改判为全局事件
	if p["cell"] < 0 and (id in ["tailwind", "trap", "portal", "bless", "starlight"]):
		var globals := ["meteor", "chaos", "goldrain", "earthquake", "ambush"]
		id = globals[randi() % globals.size()]
		title = EVENT_TITLES[id]
		color = EVENT_COLORS[id]
	var pos: Vector3 = p["node"].position
	var pi := _ring_idx(p)
	arena.event_fx(id, pos, color)
	arena.item_aura(p["node"], color)
	if dramatic:
		arena.sky_sigil(Vector3(pos.x, BOARD_Y, pos.z), color)
		hud.screen_flash(color, 0.42)
		_shake(0.52, 26.0)
	else:
		hud.screen_flash(color, 0.16)
	# 重事件补一点镜头震动；音效由 event_fx 按事件类型各自播放
	if not dramatic and id in ["meteor", "eruption", "earthquake", "voidrift", "ambush"]:
		_shake(0.3, 14.0)
	# 道士·清心：每轮第一次踩中负面事件，改为获得 1 层护盾
	if id in ["meteor", "trap", "ambush", "earthquake", "curse", "blizzard", "eruption", "voidrift"] \
			and _role_id(team) == "daoshi" and _passive_once(team, PB_TURN):
		p["shield"] = true
		arena.add_shield(p["node"])
		desc = "道士·清心：负面事件被化解，%s 的 %d 号棋子获得护盾" % [TEAM_NAMES[team], int(p["idx"]) + 1]
		_log(desc)
		id = "__shielded"
	match id:
		"__shielded":
			pass
		"treasure":
			if _draw_card(team, true, Vector3(pos.x, BOARD_Y, pos.z)):
				desc = "%s 获得一张「%s」道具卡" % [TEAM_NAMES[team], ITEM_NAMES[cards[team][cards[team].size() - 1]]]
			else:
				desc = "%s 卡槽已满，本次未获得道具" % TEAM_NAMES[team]
		"meteor":
			var moved := 0
			for q in pieces:
				if q["team"] == team or q["finished"] or q["cell"] < 0:
					continue
				var back := mini(2, int(q["cell"]))
				if back <= 0:
					continue
				q["cell"] -= back
				arena.piece_blast(q["node"])
				await _hop_to(q, _piece_cell_pos(q), false, "pushed")
				_grant_safe_shield(q, true)
				arena.capture_blast(Vector3(q["node"].position.x, BOARD_Y, q["node"].position.z), color)
				moved += 1
			_shake(0.30, 18.0)
			desc = "陨石砸落，%d 枚对手棋子后退 2 格" % moved
		"tailwind":
			var before: int = p["cell"]
			await _event_move(p, 2)
			desc = "%s 的 %d 号棋子顺风前进 %d 格" % [TEAM_NAMES[team], p["idx"] + 1, int(p["cell"]) - before]
		"trap":
			var before2: int = p["cell"]
			await _event_move(p, -3)
			arena.piece_hit(p["node"])
			desc = "%s 的 %d 号棋子踩中陷阱，后退 %d 格" % [TEAM_NAMES[team], p["idx"] + 1, before2 - int(p["cell"])]
		"portal":
			var target := -1
			for c in range(int(p["cell"]) + 1, FIELDS):
				if _is_safe_cell(c):
					target = c
					break
			if target < 0:
				desc = "传送门黯淡无光，什么也没发生"
			else:
				var before3: int = p["cell"]
				p["cell"] = target
				arena.item_cast(p["node"], color, "teleport")
				await _hop_to(p, _piece_cell_pos(p))
				desc = "%s 的 %d 号棋子被传送到第 %d 格安全区（+%d）" % [TEAM_NAMES[team],
					p["idx"] + 1, target + 1, target - before3]
		"chaos":
			var moved2 := 0
			for q in pieces:
				if q["finished"] or q["cell"] < 0:
					continue
				var d := randi_range(-2, 2)
				if d == 0:
					continue
				var before4: int = q["cell"]
				q["cell"] = clampi(int(q["cell"]) + d, 0, FIELDS - 1)
				if q["cell"] == before4:
					continue
				await _hop_to(q, _piece_cell_pos(q), false, "pushed" if d < 0 else "step")
				_grant_safe_shield(q, true)
				arena.pulse(q["node"].position, Color("ff8ce0"))
				moved2 += 1
			desc = "时空扭曲，%d 枚棋子被随机挪动" % moved2
		"bless":
			p["shield"] = true
			arena.add_shield(p["node"])
			var got := _draw_card(team, true, Vector3(pos.x, BOARD_Y, pos.z))
			arena.item_aura(p["node"], Color("6cc6ff"))
			desc = "%s 的 %d 号棋子获得护盾%s" % [TEAM_NAMES[team], p["idx"] + 1,
				"，并获得一张道具卡" if got else "（卡槽已满）"]
		"starlight":
			var moved0 := 0
			for q in pieces:
				if q["team"] != team or q["finished"] or q["cell"] < 0:
					continue
				var tgt := mini(int(q["cell"]) + 1, FIELDS - 1)
				if tgt == int(q["cell"]):
					continue
				q["cell"] = tgt
				arena.item_aura(q["node"], color)
				await _hop_to(q, _piece_cell_pos(q))
				if tgt == FIELDS - 1:
					await _finish_piece(q)
				else:
					_grant_safe_shield(q, true)
				moved0 += 1
			desc = "星辉洒落，%d 枚己方棋子前进 1 格" % moved0
		"blizzard":
			var movedb := 0
			for q in pieces:
				if q["team"] == team or q["finished"] or q["cell"] < 1:
					continue
				var backb := mini(3, int(q["cell"]))
				q["cell"] = int(q["cell"]) - backb
				arena.piece_blast(q["node"])
				arena.freeze_burst(Vector3(q["node"].position.x, BOARD_Y, q["node"].position.z), color)
				await _hop_to(q, _piece_cell_pos(q), false, "pushed")
				_grant_safe_shield(q, true)
				movedb += 1
			_shake(0.26, 12.0)
			desc = "暴风雪横扫棋盘，%d 枚对手棋子后退 3 格" % movedb
		"eruption":
			var hitn := 0
			var idxs: Array = []
			for i in pieces.size():
				var q: Dictionary = pieces[i]
				if not q["finished"] and q["cell"] >= 0:
					idxs.append(i)
			idxs.shuffle()
			for k in mini(2, idxs.size()):
				var q2: Dictionary = pieces[idxs[k]]
				var back2 := mini(2, int(q2["cell"]))
				if back2 <= 0:
					continue
				q2["cell"] = int(q2["cell"]) - back2
				arena.capture_blast(Vector3(q2["node"].position.x, BOARD_Y, q2["node"].position.z), color)
				arena.piece_blast(q2["node"])
				await _hop_to(q2, _piece_cell_pos(q2), false, "pushed")
				_grant_safe_shield(q2, true)
				hitn += 1
			_shake(0.34, 20.0)
			desc = "火山喷发，%d 枚棋子被冲击波掀退 2 格" % hitn
		"ambush":
			var victims: Array = []
			for i in pieces.size():
				var q: Dictionary = pieces[i]
				if q["team"] == team or q["finished"] or q["cell"] <= 0:
					continue
				if pi >= 0:
					var qi := _ring_idx(q)
					if qi >= 0:
						var gap := absi(qi - pi)
						gap = mini(gap, FIELDS - gap)
						if gap > 4:
							continue
				victims.append(i)
			victims.shuffle()
			var hitc := 0
			for k in mini(3, victims.size()):
				var q3: Dictionary = pieces[victims[k]]
				var back3 := mini(3, int(q3["cell"]))
				if back3 <= 0:
					continue
				q3["cell"] = int(q3["cell"]) - back3
				arena.piece_blast(q3["node"])
				arena.capture_blast(Vector3(q3["node"].position.x, BOARD_Y, q3["node"].position.z), color)
				await _hop_to(q3, _piece_cell_pos(q3), false, "pushed")
				_grant_safe_shield(q3, true)
				hitc += 1
			_shake(0.36, 24.0)
			desc = "伏兵四起！%d 枚对手棋子被突袭后退 3 格" % hitc
		"goldrain":
			var got := 0
			for t in 4:
				if _draw_card(t, true):
					got += 1
			arena.item_pickup(Vector3(pos.x, BOARD_Y, pos.z), color)
			desc = "金色暴雨倾泻而下，全场共获得 %d 张道具卡" % got
		"earthquake":
			var moved_q := 0
			for q in pieces:
				if q["finished"] or q["cell"] <= 0:
					continue
				q["cell"] = int(q["cell"]) - 1
				arena.piece_blast(q["node"])
				await _hop_to(q, _piece_cell_pos(q), false, "pushed")
				_grant_safe_shield(q, true)
				moved_q += 1
			_shake(0.55, 28.0)
			desc = "地动山摇，全场 %d 枚棋子被震退 1 格" % moved_q
		"god_hand", "buddha_palm", "wanfo_chao", "xianglong_youhui":
			# 天罚：随机击毙一枚已出基地的棋子回基地；无视护盾，不触发吃棋小游戏、不加额外回合
			var vi := _pick_smite_target(p)
			if vi < 0:
				desc = "天罚落空，场上没有可击毙的棋子"
			else:
				var q5: Dictionary = pieces[vi]
				var vpos: Vector3 = q5["node"].position
				arena.smite_fx(id, vpos, color)
				_net_fx("smite", {"kind": id, "i": vi})
				await get_tree().create_timer(0.62).timeout
				var home5: Vector3 = _pt_pos("HM%d_%d" % [int(q5["team"]) + 1, int(q5["idx"]) + 1])
				arena.piece_soul(vpos, home5, TEAM_COLORS[int(q5["team"])])
				q5["cell"] = -1
				q5["lane"] = -1
				q5["lslot"] = 0
				q5["finished"] = false
				if q5["shield"]:
					q5["shield"] = false
					arena.remove_shield(q5["node"])
				_snap_piece(q5)
				_shake(0.4, 22.0)
				desc = "%s 击毙 %s 的 %d 号棋子，直接送回基地（护盾无效）" % [
					title.replace(" ", ""), TEAM_NAMES[int(q5["team"])], int(q5["idx"]) + 1]
		"curse":
			frozen[team] = maxi(frozen[team], 1)
			var lead := _lead_piece(team)
			var dragged := 0
			if lead >= 0:
				var q4: Dictionary = pieces[lead]
				var back4 := mini(2, int(q4["cell"]))
				if back4 > 0:
					q4["cell"] = int(q4["cell"]) - back4
					if q4["shield"]:
						q4["shield"] = false
						arena.remove_shield(q4["node"])
					arena.piece_hit(q4["node"])
					await _hop_to(q4, _piece_cell_pos(q4), false, "pushed")
					_grant_safe_shield(q4, true)
					dragged = back4
			_shake(0.3, 16.0)
			desc = "诅咒降临，%s 下一回合被冻结，领先棋子被拖后 %d 格" % [TEAM_NAMES[team], dragged]
		"jadeserpent":
			var bites := 0
			for q in pieces:
				if q["team"] == team or q["finished"] or q["cell"] <= 0:
					continue
				var back5 := mini(2, int(q["cell"]))
				q["cell"] = int(q["cell"]) - back5
				if q["shield"]:
					q["shield"] = false
					arena.remove_shield(q["node"])
				arena.piece_hit(q["node"])
				arena.freeze_burst(Vector3(q["node"].position.x, BOARD_Y, q["node"].position.z), color)
				await _hop_to(q, _piece_cell_pos(q), false, "pushed")
				_grant_safe_shield(q, true)
				bites += 1
			p["shield"] = true
			arena.add_shield(p["node"])
			_shake(0.3, 15.0)
			desc = "翠蛇破土缠住 %d 枚对手棋子，全体后退 2 格；落点获得护盾" % bites
		"lotus_drift":
			var lotus_n := 0
			for q in pieces:
				if q["team"] != team or q["finished"] or q["cell"] < 0:
					continue
				var lb: int = q["cell"]
				await _event_move(q, 1)
				if int(q["cell"]) != lb:
					lotus_n += 1
					if int(q["cell"]) >= FIELDS - 1:
						await _finish_piece(q)
			desc = "荷风穿廊，%d 枚己方棋子前进 1 格" % lotus_n
		"dragon_roar":
			var roar_n := 0
			for q in pieces:
				if q["team"] == team or q["finished"] or q["cell"] <= 0:
					continue
				var rb: int = q["cell"]
				await _event_move(q, -1)
				if int(q["cell"]) != rb:
					roar_n += 1
			_shake(0.32, 18.0)
			desc = "龙吟压境，%d 枚对手棋子被震退 1 格" % roar_n
		"rain_lantern":
			var lamps: Array = []
			for q in pieces:
				if q["team"] != team and not q["finished"] and q["cell"] > 0:
					lamps.append(q)
			lamps.shuffle()
			var lamp_n := 0
			for k in mini(2, lamps.size()):
				var q2: Dictionary = lamps[k]
				arena.piece_hit(q2["node"])
				await _event_move(q2, -2)
				lamp_n += 1
			desc = "雨打灯笼，%d 枚对手棋子滑退 2 格" % lamp_n
		"neon_surge":
			var own2: Array = []
			for q in pieces:
				if q["team"] == team and not q["finished"] and q["cell"] >= 0:
					own2.append(q)
			if not own2.is_empty():
				var q3: Dictionary = own2[randi() % own2.size()]
				var sb: int = q3["cell"]
				await _event_move(q3, 2)
				if int(q3["cell"]) >= FIELDS - 1:
					await _finish_piece(q3)
				desc = "霓虹脉冲推送 %s 的 %d 号棋子前进 %d 格" % [
					TEAM_NAMES[team], int(q3["idx"]) + 1, int(q3["cell"]) - sb]
			else:
				desc = "霓虹脉冲扫过，但己方没有可推送的棋子"
		"tide_call":
			var tide_n := 0
			for q in pieces:
				if q["finished"] or q["cell"] <= 0:
					continue
				var tb: int = q["cell"]
				await _event_move(q, -1)
				if int(q["cell"]) != tb:
					tide_n += 1
			_shake(0.24, 12.0)
			desc = "潮水回落，%d 枚棋子被带回 1 格" % tide_n
		"basalt_echo":
			var rocks: Array = []
			for q in pieces:
				if q["team"] != team and not q["finished"] and q["cell"] > 0:
					rocks.append(q)
			rocks.shuffle()
			var rock_n := 0
			for k in mini(2, rocks.size()):
				var q4: Dictionary = rocks[k]
				arena.piece_hit(q4["node"])
				await _event_move(q4, -2)
				rock_n += 1
			_shake(0.38, 20.0)
			desc = "玄武回响，%d 枚对手棋子被震退 2 格" % rock_n
		"firefly_guide":
			var lead2: Dictionary = {}
			var lead_cell2 := -1
			for q in pieces:
				if q["team"] == team and not q["finished"] and int(q["cell"]) >= 0 \
						and int(q["cell"]) < FIELDS - 1 and int(q["cell"]) > lead_cell2:
					lead2 = q
					lead_cell2 = int(q["cell"])
			if not lead2.is_empty():
				var fgb: int = lead2["cell"]
				await _event_move(lead2, 3)
				if int(lead2["cell"]) >= FIELDS - 1:
					await _finish_piece(lead2)
				desc = "萤火引路，%s 的 %d 号棋子前进 %d 格" % [
					TEAM_NAMES[team], int(lead2["idx"]) + 1, int(lead2["cell"]) - fgb]
			else:
				desc = "萤火绕林一圈，己方没有可引路的棋子"
		"voidrift":
			var swallowed := 0
			for q in pieces:
				if q["finished"] or q["cell"] < 0:
					continue
				var d2 := randi_range(-3, 4)
				if q["team"] == team:
					d2 = absi(d2)
				var before5: int = q["cell"]
				q["cell"] = clampi(int(q["cell"]) + d2, 0, FIELDS - 2)
				if q["cell"] == before5:
					continue
				arena.item_cast(q["node"], color, "teleport")
				await _hop_to(q, _piece_cell_pos(q))
				arena.capture_blast(Vector3(q["node"].position.x, BOARD_Y, q["node"].position.z), color)
				swallowed += 1
			_shake(0.5, 26.0)
			desc = "虚空裂隙撕开棋盘，%d 枚棋子被空间乱流抛动" % swallowed
		# ---- 转向类：转身背对前进方向，再倒退 / 回身反冲 ----
		"turn_about":
			var turned_piece: Dictionary = p
			var turned_cells := 0
			if int(p.get("cell", -1)) > 0 and int(p.get("lane", -1)) < 0 and not p["finished"]:
				turned_cells = await _reverse_event_piece(p, 2, color)
			if turned_cells == 0:
				var alt_t := _event_lead_enemy(team)
				if not alt_t.is_empty():
					turned_piece = alt_t
					turned_cells = await _reverse_event_piece(alt_t, 2, color)
			if turned_cells > 0:
				desc = "斗转星移，%s 的 %d 号棋子原地转身，背身倒退 %d 格" % [
					TEAM_NAMES[int(turned_piece["team"])], int(turned_piece["idx"]) + 1, turned_cells]
			else:
				desc = "斗转星移落空，场上没有可倒退的棋子"
		"horse_back":
			var hb: Dictionary = p
			if int(p.get("cell", -1)) <= 0 or int(p.get("lane", -1)) >= 0 or p["finished"]:
				var alt_h := _event_lead_own(team)
				if not alt_h.is_empty():
					hb = alt_h
			var hb_back := 0
			var hb_forward := 0
			if not hb.is_empty() and int(hb.get("cell", -1)) > 0 \
					and int(hb.get("lane", -1)) < 0 and not hb["finished"]:
				hb_back = await _reverse_event_piece(hb, 1, color)
				if hb_back > 0:
					var hb_before := int(hb["cell"])
					arena.piece_lunge(hb["node"])
					await _event_move(hb, 3)
					hb_forward = int(hb["cell"]) - hb_before
					if int(hb["cell"]) >= FIELDS - 1:
						await _finish_piece(hb)
			if hb_back > 0:
				desc = "回马枪：%s 的 %d 号棋子转身退 %d 格，回身反冲 %d 格" % [
					TEAM_NAMES[int(hb["team"])], int(hb["idx"]) + 1, hb_back, hb_forward]
			else:
				desc = "回马枪落空，场上没有可转身的棋子"
		"magnet_spin":
			var spun := 0
			for q in _enemy_active(team):
				if int(q.get("cell", -1)) <= 0:
					continue
				await _turn_piece_around(q, color)
				spun += 1
			if spun > 0:
				arena.event_ring(Vector3(0, BOARD_Y, 0), color)
				_shake(0.2, 10.0)
				await get_tree().create_timer(1.1).timeout
				for q in _enemy_active(team):
					await _turn_piece_default(q, 0.2)
			desc = "磁极倒转，%d 枚对手棋子原地转身背对前方，僵持一轮后回正" % spun
		"time_reverse":
			var rewound := 0
			for q in _enemy_active(team):
				if int(q.get("cell", -1)) <= 0:
					continue
				if rewound >= 3:
					break
				if await _reverse_event_piece(q, 1, color, 0.04) > 0:
					rewound += 1
			_shake(0.22, 12.0)
			desc = "时光倒流，%d 枚对手棋子转身背身，倒退 1 格" % rewound
		# ---- 定身类：中式盘根 / 西式时之枷锁 ----
		"vine_bind":
			var vine_list: Array = _enemy_active(team)
			vine_list.sort_custom(func(a, b): return int(a["cell"]) > int(b["cell"]))
			var vine_n := 0
			for q in vine_list.slice(0, 2):
				var vg := Vector3(q["node"].position.x, BOARD_Y, q["node"].position.z)
				arena._fx_serpent(vg, color)
				arena.pulse(q["node"].position, color)
				_bind_piece(q, 1, color, "vine")
				vine_n += 1
				await get_tree().create_timer(0.20).timeout
			desc = "盘根定身，%d 枚对手棋子被藤蔓缠住，下一回合无法行动" % vine_n
			if vine_n == 0:
				desc = "盘根定身落空，场上没有可缠住的对手棋子"
		"chrono_lock":
			var lock_target := _event_lead_enemy(team)
			if lock_target.is_empty():
				desc = "时之枷锁落空，场上没有可锁定的对手棋子"
			else:
				arena.ice_shell(lock_target["node"], color, 0.55)
				_bind_piece(lock_target, 2, color, "chain")
				_shake(0.22, 10.0)
				desc = "时之枷锁，%s 的 %d 号棋子被冻在时间夹缝里，2 个回合无法行动" % [
					TEAM_NAMES[int(lock_target["team"])], int(lock_target["idx"]) + 1]

	_event_banner(title, desc, color)
	_log("【%s】%s" % [title.replace(" ", ""), desc])
	# 每种事件的专属音效已在 arena.event_fx 里按 id 播放，这里不再叠通用点击音
	await get_tree().create_timer(0.9).timeout

	# 事件可能把棋子送到终点
	if p["cell"] >= FIELDS - 1 and not p["finished"]:
		await _finish_piece(p)


func _event_move(p: Dictionary, delta: int) -> void:
	var target := clampi(int(p["cell"]) + delta, 0, FIELDS - 1)
	if target == p["cell"]:
		return
	p["cell"] = target
	await _hop_to(p, _piece_cell_pos(p), false, "pushed" if delta < 0 else "step")
	_grant_safe_shield(p, true)
	arena.pulse(p["node"].position, TEAM_COLORS[p["team"]])


## 转向类事件：原地转身（背对前进方向）→ 按后退动画倒退 → 落定回正
func _reverse_event_piece(p: Dictionary, steps: int, color: Color, gap := 0.0) -> int:
	if int(p.get("cell", -1)) <= 0 or int(p.get("lane", -1)) >= 0 or p["finished"]:
		return 0
	if gap > 0.0:
		await get_tree().create_timer(gap).timeout
	await _turn_piece_around(p, color)
	var back := mini(steps, int(p["cell"]))
	p["cell"] = int(p["cell"]) - back
	_net_piece_sync(p)
	arena.piece_pushed(p["node"])
	arena.event_ring(p["node"].position, color)
	await _hop_to(p, _piece_cell_pos(p), false, "pushed")
	_grant_safe_shield(p, true)
	_net_piece_sync(p)
	return back


## 场上最领先的对手棋子（没有则返回空字典）
func _event_lead_enemy(team: int) -> Dictionary:
	var out: Dictionary = {}
	var best := -1
	for q in pieces:
		if int(q["team"]) == team or q["finished"] or int(q["cell"]) <= 0 \
				or int(q.get("lane", -1)) >= 0:
			continue
		if int(q["cell"]) > best:
			best = int(q["cell"])
			out = q
	return out


## 场上最领先的己方棋子（没有则返回空字典）
func _event_lead_own(team: int) -> Dictionary:
	var out: Dictionary = {}
	var best := -1
	for q in pieces:
		if int(q["team"]) != team or q["finished"] or int(q["cell"]) <= 0 \
				or int(q.get("lane", -1)) >= 0:
			continue
		if int(q["cell"]) > best:
			best = int(q["cell"])
			out = q
	return out


func _most_dangerous_opponent(team: int) -> int:
	var best := -1
	var best_cell := -1
	for t in 4:
		if t == team:
			continue
		var prog := _team_progress(t)
		if prog > best_cell:
			best_cell = prog
			best = t
	return best


# ---------------------------------------------------------------- 俄罗斯轮盘
## 轮盘只在踩中「道具 / 未知事件空投点」时自动开启：8 个扇区全是随机道具或随机事件，
## 转到什么拿什么，不能跳过。

func _roulette_event_pool() -> Array:
	var pool: Array = EVENT_POOL.duplicate()
	var ex: String = THEME_EVENT.get(theme_id, "")
	if ex != "":
		pool.append(ex)
		pool.append(ex)
	# 主题天灾进事件轮盘：只有踩中「未知事件」空投点转轮盘才会触发；与主题冲突的不进池
	pool.append_array(_weather_pool())
	# 天罚：随机击毙一枚已出基地的棋子回基地（四套，视觉/音效各自成套）
	pool.append_array(SMITE_EVENTS)
	return pool


func _roulette_item_pool() -> Array:
	var pool: Array = ITEM_POOL.duplicate()
	var ex: String = THEME_ITEM.get(theme_id, "")
	if ex != "":
		pool.append(ex)
		pool.append(ex)
	return pool


func _build_roulette_segments(kind := "item") -> Array:
	var segs: Array = []
	var pool: Array = _roulette_item_pool() if kind == "item" else _roulette_event_pool()
	var uniq: Array = []
	for v in pool:
		if not uniq.has(v):
			uniq.append(v)
	# 道具轮盘按 ITEM_WEIGHTS 加权不放回取 8 格；事件轮盘保持均匀
	if kind == "item":
		uniq = _weighted_item_sample(uniq, 8)
	else:
		uniq.shuffle()
	for id in uniq:
		if segs.size() >= 8:
			break
		if kind == "item":
			segs.append({
				"kind": "item", "id": id,
				"label": String(ITEM_NAMES.get(id, id)),
				"color": ITEM_COLORS.get(id, Color.WHITE),
			})
		else:
			segs.append({
				"kind": "event", "id": id,
				"label": _event_title(id).replace(" ", ""),
				"color": _event_color(id),
			})
	while segs.size() < 8 and not segs.is_empty():
		segs.append(segs[randi() % segs.size()])
	segs.shuffle()
	return segs


## 本地点击“开始旋转”：客机只发意图，房主/单机置位后由权威协程统一抽结果
func _on_roulette_spin_pressed() -> void:
	if net_role == "guest":
		hud.lock_roulette("等待房主确认转动…")
		if lan != null:
			lan.send_intent({"a": "spin"})
		return
	_roulette_spin_pending = true


## 空投点触发：开轮盘 → 当前回合玩家点击 → 房主抽结果并广播 → 两端同步回放
func _run_roulette(kind: String, p: Dictionary) -> void:
	if game_over:
		return
	roulette_open = true
	_roulette_spin_pending = false
	_roulette_segments = _build_roulette_segments(kind)
	var actor: int = int(p["team"])
	var can_spin := _is_local_actor(actor) and not _is_ai(actor)
	var aname: String = TEAM_NAMES[clampi(actor, 0, 3)]
	hud.show_roulette(_roulette_segments, kind, can_spin, aname)
	if not can_spin:
		hud.lock_roulette("等待 %s 转动命运之轮…" % aname)
	_net_fx("roulette", {"kind": kind, "segs": _net_roulette_segments(), "actor": actor})
	_play(click_player)
	# 等待“当前回合玩家”起转：AI/自动演示直接转；否则等本地点击或客机 intent
	if _is_ai(actor) or auto_mode or (_lan_testplay > 0 and net_role == "host"):
		await get_tree().create_timer(0.6).timeout
		_roulette_spin_pending = true
	var waited := 0.0
	while not _roulette_spin_pending and waited < 20.0:
		await get_tree().create_timer(0.15).timeout
		waited += 0.15
		if game_over or _is_ai(actor):
			break
	if game_over:
		roulette_open = false
		_roulette_segments = []
		hud.hide_roulette()
		_net_fx("roulette_hide", {})
		return
	var n := _roulette_segments.size()
	if n <= 0:
		roulette_open = false
		hud.hide_roulette()
		_net_fx("roulette_hide", {})
		return
	# 房主是唯一抽签方；先广播结果与“起播延迟”，再两端按同一延迟起转
	# （两端进程 ticks 不同源，所以用相对延迟而不是绝对时间戳）
	var idx := randi() % n
	var start_delay := 260
	_net_fx("roulette_result", {
		"idx": idx, "label": String(_roulette_segments[idx].get("label", "?")), "delay": start_delay,
	})
	await get_tree().create_timer(float(start_delay) / 1000.0).timeout
	hud.spin_roulette(idx)
	var done_idx: int = await hud.roulette_done
	roulette_open = false
	if done_idx < 0:
		_roulette_segments = []
		hud.hide_roulette()
		_net_fx("roulette_hide", {})
		return
	var seg: Dictionary = _roulette_segments[idx]
	_roulette_segments = []
	var id := String(seg.get("id", ""))
	_log("【轮盘】%s 转出「%s」" % [TEAM_NAMES[actor], String(seg.get("label", "?"))])
	if kind == "item":
		_grant_item(p, id)
		await get_tree().create_timer(0.8).timeout
		hud.hide_roulette()
	else:
		await get_tree().create_timer(0.55).timeout
		hud.hide_roulette()
		await _trigger_event(p, id, true)
	_net_fx("roulette_hide", {})
	await get_tree().create_timer(0.2).timeout


func _net_roulette_segments() -> Array:
	var out: Array = []
	for s in _roulette_segments:
		if not (s is Dictionary):
			continue
		var col: Color = s.get("color", Color.WHITE) if s.get("color") is Color else Color.WHITE
		out.append({"label": String(s.get("label", "?")), "color": col.to_html(false)})
	return out


## 轮盘抽中的道具直接进卡槽（满 4 张时替换最旧的一张）
func _grant_item(p: Dictionary, id: String) -> void:
	if not ITEM_NAMES.has(id):
		return
	var team: int = p["team"]
	var replaced := false
	if cards[team].size() >= 4:
		cards[team].remove_at(0)
		replaced = true
	cards[team].append(id)
	var col: Color = ITEM_COLORS.get(id, Color.WHITE)
	var pos: Vector3 = p["node"].position
	arena.item_pickup(Vector3(pos.x, BOARD_Y, pos.z), col)
	arena.item_cast(p["node"], col, "item")
	arena.piece_celebrate(p["node"])
	hud.screen_flash(col, 0.26)
	_play(sfx_drop)
	var extra := "（卡槽已满，替换最旧的一张）" if replaced else ""
	_toast("轮盘奖励 ·「%s」" % String(ITEM_NAMES[id]),
		String(ITEM_DESC.get(id, "")) + extra, col)
	_log("%s 获得道具「%s」%s" % [TEAM_NAMES[team], String(ITEM_NAMES[id]), extra])
	_update_all()


func _pick_event_piece(team: int) -> Dictionary:
	var lead := _lead_piece(team)
	if lead >= 0:
		return pieces[lead]
	for p in pieces:
		if p["team"] == team:
			return p
	return pieces[0]


# ---------------------------------------------------------------- AI

func _ai_choose(legal: Array, total: int) -> int:
	if ai_level == 0:
		return legal[randi() % legal.size()]
	var best: int = legal[0]
	var best_score := -1.0e9
	var out_count := 0
	for q in pieces:
		if q["team"] == current_team and not q["finished"] and q["cell"] >= 0:
			out_count += 1
	for i in legal:
		var p: Dictionary = pieces[i]
		var start: int = p["cell"]
		var target := 0 if start < 0 else start + total
		var score := float(target) * 3.0
		if start < 0:
			score += 140.0 if out_count > 0 else 360.0
		if target == FIELDS - 1:
			score += 760.0
		if _is_safe_cell(target):
			score += 80.0
		var t_ri := int(ring_index.get(_path_point(p["team"], target), -1))
		if t_ri >= 0 and (drops.has(t_ri) or event_cells.has(t_ri)):
			var dkind := String(drops.get(t_ri, {}).get("kind", "event")) if drops.has(t_ri) else "event"
			score += -55.0 if dkind == "spring" else 45.0
		score += float(start) * 0.4
		var point := _path_point(p["team"], target)
		for q in pieces:
			if q["team"] == p["team"] or q["finished"] or q["cell"] < 0:
				continue
			if _path_point(q["team"], q["cell"]) == point and not _is_safe_cell(target):
				score += 1000.0
		if ai_level >= 2 and not _is_safe_cell(target):
			var ti: int = int(ring_index.get(point, -1))
			for q in pieces:
				if q["team"] == p["team"] or q["finished"] or q["cell"] < 0:
					continue
				if q["shield"]:
					continue
				var qi := _ring_idx(q)
				if qi < 0:
					continue
				var gap := (ti - qi + FIELDS) % FIELDS
				if gap >= 1 and gap <= 6:
					score -= 180.0
		if score > best_score:
			best_score = score
			best = i
	return best


func _maybe_ai_turn() -> void:
	if auto_mode or game_over or busy or not match_started or _restoring or net_role == "guest":
		return
	if not _is_ai(current_team):
		return
	var team := current_team
	await get_tree().create_timer(0.65).timeout
	if game_over or busy or current_team != team or not _is_ai(current_team):
		return
	# AI 的掷骰前技能（符箓/潜行/还魂/铁壁/埋伏）
	if _skill_available(team):
		await _use_skill(team)
		if game_over or busy or current_team != team:
			return
	if ai_level >= 1:
		await _ai_cards()
	if game_over or busy or current_team != team or not _is_ai(current_team):
		return
	await get_tree().create_timer(0.25).timeout
	if game_over or busy or current_team != team:
		return
	await _do_roll()


func _ai_cards() -> void:
	var t := current_team
	if cards[t].is_empty():
		return
	# 冰冻：对手已经快到终点
	var fi: int = cards[t].find("freeze")
	if fi >= 0:
		var target := _most_dangerous_opponent(t)
		if target >= 0 and _team_progress(target) >= 30:
			cards[t].remove_at(fi)
			var ai_caster: Dictionary = pieces[_lead_piece(t)] if _lead_piece(t) >= 0 else {}
			var ai_victim: Dictionary = pieces[_lead_piece(target)] if _lead_piece(target) >= 0 else {}
			await _play_item_fx(ai_caster, "freeze", ai_victim, {"team": t,
				"target_text": "→ %s" % TEAM_NAMES[target], "effect": "冻结 1 回合"})
			frozen[target] = maxi(frozen[target], 1)
			_log("%s 使用「冰冻」冻结 %s" % [TEAM_NAMES[t], TEAM_NAMES[target]])
			hud.show_event("冰 冻", "%s 被冻结一轮" % TEAM_NAMES[target], Color("7fe6ff"))
			_update_all()
			await get_tree().create_timer(0.35).timeout

	# 双倍 / 加速：有棋子接近终点时使用
	var near_goal := false
	for p in pieces:
		if p["team"] == t and not p["finished"] and p["cell"] >= 0 and FIELDS - 1 - int(p["cell"]) <= 12:
			near_goal = true
	var di: int = cards[t].find("double")
	if di >= 0 and (near_goal or ai_level >= 2):
		cards[t].remove_at(di)
		var dc: Dictionary = pieces[_lead_piece(t)] if _lead_piece(t) >= 0 else {}
		await _play_item_fx(dc, "double", {}, {"team": t,
			"target_text": "→ 自己", "effect": "本回合点数 ×2"})
		double_team = t
		_log("%s 使用「双倍」" % TEAM_NAMES[t])
		_update_all()
		await get_tree().create_timer(0.25).timeout
	var bi: int = cards[t].find("boost")
	if bi >= 0 and (near_goal or ai_level >= 2):
		cards[t].remove_at(bi)
		var bc2: Dictionary = pieces[_lead_piece(t)] if _lead_piece(t) >= 0 else {}
		await _play_item_fx(bc2, "boost", {}, {"team": t,
			"target_text": "→ 自己", "effect": "本回合点数 +2"})
		boost_pending = t
		_log("%s 使用「加速」" % TEAM_NAMES[t])
		_update_all()
		await get_tree().create_timer(0.25).timeout

	# 传送 / 跃迁 / 冲锋 / 月影 / 疾风：能直达终点或吃子
	for spec in [["teleport", 5], ["inferno", 4], ["warp", 3], ["moonstep", 2], ["gale", 2]]:
		var cid: String = spec[0]
		var step: int = spec[1]
		var si: int = cards[t].find(cid)
		if si < 0:
			continue
		var pick := -1
		var best := -1
		for i in pieces.size():
			var p: Dictionary = pieces[i]
			if p["team"] != t or p["finished"] or p["cell"] < 0:
				continue
			if p["cell"] + step > FIELDS - 1:
				continue
			var target2: int = int(p["cell"]) + step
			var point := _path_point(t, target2)
			var score: int = target2
			if target2 == FIELDS - 1:
				score += 500
			for q in pieces:
				if q["team"] == t or q["finished"] or q["cell"] < 0:
					continue
				if _path_point(q["team"], q["cell"]) == point and not _is_safe_cell(target2):
					score += 800
			if score > best:
				best = score
				pick = i
		if pick >= 0 and best >= FIELDS - 1:
			cards[t].remove_at(si)
			card_mode = cid
			card_slot = -2
			_log("%s 使用「%s」" % [TEAM_NAMES[t], ITEM_NAMES[cid]])
			await get_tree().create_timer(0.3).timeout
			await _apply_ai_displace(pick, step)
			return

	# 极寒锁链（霜封主题独占）：对手领跑时击退并冻结
	var fzi: int = cards[t].find("frostlock")
	if fzi >= 0:
		var victim := -1
		var victim_cell := 24
		for i in pieces.size():
			var q: Dictionary = pieces[i]
			if q["team"] == t or q["finished"] or q["cell"] < victim_cell:
				continue
			victim_cell = q["cell"]
			victim = i
		if victim >= 0:
			cards[t].remove_at(fzi)
			_log("%s 使用「极寒锁链」" % TEAM_NAMES[t])
			var vp: Dictionary = pieces[victim]
			var back_f := mini(2, int(vp["cell"]))
			var fc: Dictionary = pieces[_lead_piece(t)] if _lead_piece(t) >= 0 else {}
			await _play_item_fx(fc, "frostlock", vp, {"team": t, "back": back_f,
				"target_text": "→ %s%d号" % [TEAM_NAMES[vp["team"]], int(vp["idx"]) + 1],
				"effect": "击退 2 格并冻结"})
			vp["cell"] = int(vp["cell"]) - back_f
			_snap_piece(vp)
			frozen[vp["team"]] = maxi(frozen[vp["team"]], 1)
			hud.show_event("极寒锁链", "%s 被击退并冻结一轮" % TEAM_NAMES[vp["team"]], Color("a8e6ff"))
			hud.screen_flash(Color("a8e6ff"), 0.22)
			_update_all()
			await get_tree().create_timer(0.4).timeout

	# 狙击：对手快进终点，把他打回去
	var ni: int = cards[t].find("snipe")
	if ni >= 0:
		var best_i := -1
		var best_cell := 25
		for i in pieces.size():
			var q: Dictionary = pieces[i]
			if q["team"] == t or q["finished"] or q["cell"] < best_cell:
				continue
			best_cell = q["cell"]
			best_i = i
		if best_i >= 0:
			cards[t].remove_at(ni)
			_log("%s 使用「狙击」" % TEAM_NAMES[t])
			await _ai_snipe(best_i)
			return

	# 换位：自己最落后，对手最靠前
	var swi: int = cards[t].find("swap")
	if swi >= 0:
		var my_i := -1
		var my_cell := 999
		var op_i := -1
		var op_cell := -1
		for i in pieces.size():
			var q: Dictionary = pieces[i]
			if q["finished"] or q["cell"] < 0:
				continue
			if q["team"] == t:
				if q["cell"] < my_cell:
					my_cell = q["cell"]
					my_i = i
			elif q["cell"] > op_cell:
				op_cell = q["cell"]
				op_i = i
		if my_i >= 0 and op_i >= 0 and op_cell - my_cell >= 8:
			cards[t].remove_at(swi)
			_log("%s 使用「换位」" % TEAM_NAMES[t])
			await _ai_swap(my_i, op_i)
			return

	# 炸弹：把对手最靠前的棋子炸回基地
	var boi: int = cards[t].find("bomb")
	if boi >= 0:
		var bi2 := -1
		var bc := 22
		for i in pieces.size():
			var q: Dictionary = pieces[i]
			if q["team"] == t or q["finished"] or q["cell"] < bc:
				continue
			bc = q["cell"]
			bi2 = i
		if bi2 >= 0:
			cards[t].remove_at(boi)
			var bp: Dictionary = pieces[bi2]
			_log("%s 使用「炸弹」" % TEAM_NAMES[t])
			var bcaster: Dictionary = pieces[_lead_piece(t)] if _lead_piece(t) >= 0 else {}
			var bblocked := bool(bp["shield"])
			await _play_item_fx(bcaster, "bomb", bp, {"team": t, "blocked": bblocked,
				"target_text": "→ %s%d号" % [TEAM_NAMES[bp["team"]], int(bp["idx"]) + 1],
				"effect": "护盾挡下" if bblocked else "炸回基地"})
			if bblocked:
				bp["shield"] = false
				arena.remove_shield(bp["node"])
			else:
				bp["cell"] = -1
				bp["lane"] = -1
				bp["lslot"] = 0
				_snap_piece(bp)
			hud.screen_flash(Color("ff6a3c"), 0.32)
			_shake(0.4, 22.0)
			_update_all()
			await get_tree().create_timer(0.4).timeout

	# 漩涡：多名对手领先时全体后退 1 格
	var voi: int = cards[t].find("vortex")
	if voi >= 0:
		var ahead := 0
		for q in pieces:
			if q["team"] != t and not q["finished"] and q["cell"] > 8:
				ahead += 1
		if ahead >= 2:
			cards[t].remove_at(voi)
			_log("%s 使用「漩涡」" % TEAM_NAMES[t])
			var vvics: Array = []
			for q in pieces:
				if q["team"] == t or q["finished"] or q["cell"] <= 0:
					continue
				vvics.append({"p": q})
			var vc: Dictionary = pieces[_lead_piece(t)] if _lead_piece(t) >= 0 else {}
			await _play_item_fx(vc, "vortex", {}, {"team": t, "victims": vvics,
				"target_text": "→ 全体对手", "effect": "全体后退 1 格"})
			for v in vvics:
				var qv: Dictionary = v["p"]
				qv["cell"] = int(qv["cell"]) - 1
				_snap_piece(qv)
			hud.screen_flash(Color("9a7bff"), 0.28)
			_shake(0.26, 14.0)
			_update_all()
			await get_tree().create_timer(0.3).timeout

	# 窃取：对手卡多时抢一张
	var sti: int = cards[t].find("steal")
	if sti >= 0 and cards[t].size() < 4:
		var vt := -1
		var vmost := 0
		for ot in 4:
			if ot == t:
				continue
			if cards[ot].size() > vmost:
				vmost = cards[ot].size()
				vt = ot
		if vt >= 0 and vmost >= 2:
			cards[t].remove_at(sti)
			var pk: int = randi() % cards[vt].size()
			var stole: String = cards[vt][pk]
			var sc: Dictionary = pieces[_lead_piece(t)] if _lead_piece(t) >= 0 else {}
			var svp: Dictionary = pieces[_lead_piece(vt)] if _lead_piece(vt) >= 0 else {}
			await _play_item_fx(sc, "steal", svp, {"team": t,
				"target_text": "→ %s" % TEAM_NAMES[vt],
				"effect": "抢到「%s」" % ITEM_NAMES.get(stole, stole)})
			cards[vt].remove_at(pk)
			cards[t].append(stole)
			_log("%s 使用「窃取」，抢到「%s」" % [TEAM_NAMES[t], ITEM_NAMES.get(stole, stole)])
			hud.show_event("窃 取", "%s 从 %s 手中抢走一张道具卡" % [TEAM_NAMES[t], TEAM_NAMES[vt]], Color("ffb84a"))
			_update_all()
			await get_tree().create_timer(0.3).timeout

	# 护盾：保护最靠前的棋子
	var hi: int = cards[t].find("shield")
	if hi >= 0:
		var lead := -1
		var lead_cell := -1
		for i in pieces.size():
			var p2: Dictionary = pieces[i]
			if p2["team"] != t or p2["finished"] or p2["cell"] < 0 or p2["shield"]:
				continue
			if p2["cell"] > lead_cell:
				lead_cell = p2["cell"]
				lead = i
		var danger := false
		if lead >= 0:
			var ti := _ring_idx(pieces[lead])
			for q in pieces:
				if q["team"] == t or q["finished"] or q["cell"] < 0:
					continue
				var qi := _ring_idx(q)
				if qi < 0:
					continue
				var gap := (qi - ti + FIELDS) % FIELDS
				if gap >= 1 and gap <= 6:
					danger = true
		if lead >= 0 and (danger or ai_level >= 2):
			cards[t].remove_at(hi)
			var pc: Dictionary = pieces[lead]
			await _play_item_fx(pc, "shield", {}, {"team": t,
				"target_text": "→ 自己", "effect": "免疫一次吃子"})
			pc["shield"] = true
			arena.add_shield(pc["node"])
			arena.fx_sound("it_shield")
			_log("%s 使用「护盾」" % TEAM_NAMES[t])
			_play(click_player)
			_update_all()
			await get_tree().create_timer(0.3).timeout


func _apply_ai_displace(idx: int, steps: int) -> void:
	var p: Dictionary = pieces[idx]
	var kind: String = card_mode
	var start := int(p["cell"])
	var captured := false
	if kind == "inferno":
		var cap_holder := [false]
		var team_i := int(p["team"])
		var commit := func() -> void:
			p["cell"] = start + steps
			_snap_piece(p)
			cap_holder[0] = await _resolve_capture(p, start)
			if int(p["cell"]) == FIELDS - 1:
				await _finish_piece(p)
		var fetch := func() -> Array:
			var ti := _ring_idx(p)
			var arr: Array = []
			if ti < 0:
				return arr
			for q in pieces:
				if q["team"] == team_i or q["finished"] or q["cell"] < 0:
					continue
				var qi := _ring_idx(q)
				if qi < 0:
					continue
				var gap := absi(qi - ti)
				gap = mini(gap, FIELDS - gap)
				if gap > 2:
					continue
				var back_i := mini(2, int(q["cell"]))
				if back_i <= 0:
					continue
				arr.append({"p": q, "back": back_i})
			return arr
		var fx: Dictionary = await _play_item_fx(p, "inferno", {}, {"team": team_i, "steps": steps,
			"commit": commit, "fetch_victims": fetch,
			"target_text": "→ 自己", "effect": "冲锋 %d 格" % steps})
		for v in fx.get("hits", []):
			var qv: Dictionary = v["p"]
			qv["cell"] = int(qv["cell"]) - int(v["back"])
			_snap_piece(qv)
		captured = cap_holder[0]
		_shake(0.3, 18.0)
	else:
		await _play_item_fx(p, kind, {}, {"team": int(p["team"]), "steps": steps,
			"target_text": "→ 自己", "effect": "前进 %d 格" % steps})
		p["cell"] = start + steps
		_snap_piece(p)
		captured = await _resolve_capture(p, start)
		if int(p["cell"]) == FIELDS - 1:
			await _finish_piece(p)
		if kind == "moonstep" and not p["finished"] and not p["shield"]:
			p["shield"] = true
			arena.add_shield(p["node"])
	arena.piece_celebrate(p["node"])
	hud.screen_flash(ITEM_COLORS.get(kind, Color.WHITE), 0.22)
	card_mode = ""
	_update_all()
	if game_over:
		return
	if p["cell"] == FIELDS - 1:
		_check_win(p["team"])
		if game_over:
			return
	_finish_turn(false)


func _ai_snipe(idx: int) -> void:
	var p: Dictionary = pieces[idx]
	var back := mini(3, int(p["cell"]))
	var caster: Dictionary = {}
	for q in pieces:
		if q["team"] == current_team and not q["finished"] and q["cell"] >= 0:
			caster = q
			break
	await _play_item_fx(caster, "snipe", p, {"team": current_team, "back": back,
		"target_text": "→ %s%d号" % [TEAM_NAMES[p["team"]], int(p["idx"]) + 1],
		"effect": "击退 %d 格" % back})
	p["cell"] = int(p["cell"]) - back
	_snap_piece(p)
	hud.screen_flash(Color("ff5566"), 0.24)
	_shake(0.22, 10.0)
	_log("%s 的 %d 号棋子被狙击，后退 %d 格" % [TEAM_NAMES[p["team"]], p["idx"] + 1, back])
	_update_all()
	await get_tree().create_timer(0.35).timeout


func _team_front_pos(team: int) -> Vector3:
	var idx := _lead_piece(team)
	if idx < 0:
		return Vector3.ZERO
	return pieces[idx]["node"].position


func _ai_swap(a: int, b: int) -> void:
	var mine: Dictionary = pieces[a]
	var other: Dictionary = pieces[b]
	var plan := _swap_plan(mine, other)
	var mode := String(plan["mode"])
	if mode == "none":
		_log("%s 的换位失败：双方都在不可进入的通道里" % TEAM_NAMES[mine["team"]])
		return
	if mode == "full":
		await arena.piece_swap_arc(mine["node"], other["node"], Color("ffd166"),
			_swap_slot_pos(mine, plan["a"]), _swap_slot_pos(other, plan["b"]))
	elif mode == "pull":
		await _hop_to(other, _swap_slot_pos(other, plan["b"]))
	else:
		await _hop_to(mine, _swap_slot_pos(mine, plan["a"]))
	mine["cell"] = int(plan["a"]["cell"])
	mine["lane"] = int(plan["a"]["lane"])
	mine["lslot"] = int(plan["a"]["lslot"])
	other["cell"] = int(plan["b"]["cell"])
	other["lane"] = int(plan["b"]["lane"])
	other["lslot"] = int(plan["b"]["lslot"])
	await _settle_swap_arrival(mine)
	await _settle_swap_arrival(other)
	_snap_piece(mine)
	_snap_piece(other)
	arena.item_cast(mine["node"], Color("ffd166"), "swap")
	arena.item_cast(other["node"], Color("ffd166"), "swap")
	hud.screen_flash(Color("ffd166"), 0.22)
	_log("%s 与 %s 交换了位置" % [TEAM_NAMES[mine["team"]], TEAM_NAMES[other["team"]]])
	_update_all()
	_check_win(int(mine["team"]))
	if not game_over and int(other["team"]) != int(mine["team"]):
		_check_win(int(other["team"]))
	await get_tree().create_timer(0.35).timeout


# ---------------------------------------------------------------- HUD / 状态

func _update_all() -> void:
	if hud == null:
		return
	if net_role == "host":
		_net_dirty = true
	if net_role != "" and _lan_testplay > 0:
		var sig := _state_signature()
		if sig != _lan_last_sig:
			_lan_last_sig = sig
			print("LAN_STATE ", net_role, " ", sig)
	var color: Color = TEAM_COLORS[current_team]
	hud.set_turn("当前回合：%s" % _team_display(current_team), color)
	var status: Array = []
	for t in 4:
		var fin := 0
		for p in pieces:
			if p["team"] == t and p["finished"]:
				fin += 1
		status.append({
			"name": TEAM_NAMES[t], "color": TEAM_COLORS[t], "ai": _is_ai(t),
			"you": _is_local_actor(t),
			"finished": fin, "captures": captures[t], "cards": cards[t].size(),
			"current": t == current_team,
		})
	hud.set_teams(status)
	var human := _is_local_actor(current_team)
	var can_roll := human and not busy and not awaiting_pick and not game_over and card_mode == "" and match_started
	if can_roll:
		hud.set_roll_enabled(true)
	else:
		var txt := ""
		if not match_started or game_over:
			txt = ""
		elif awaiting_pick:
			txt = "请选择要移动的棋子"
		elif card_mode != "":
			txt = "选择道具目标"
		elif net_role == "host" and current_team != 0 and _team_is_human(current_team):
			txt = "等待对手行动…"
		elif net_role == "guest" and current_team != net_guest_team:
			txt = "%s 行动中…" % TEAM_NAMES[current_team]
		elif not human:
			txt = "%s AI 思考中…" % TEAM_NAMES[current_team]
		else:
			txt = "行动中…"
		hud.set_roll_enabled(false, txt)
	hud.set_cards(cards[current_team], human and not busy and not game_over and match_started)
	var sinfo := _skill_info(current_team)
	if not sinfo.is_empty():
		var can_skill := human and _skill_available(current_team) and not game_over
		hud.set_skill(
			String(sinfo.get("role", "职业")),
			String(sinfo.get("name", "技能")),
			SkillKitScript.color(_role_style(current_team)),
			can_skill,
			int(skill_used[current_team]) > 0,
			String(sinfo.get("desc", "")),
			String(sinfo.get("passive", "被动")),
			String(sinfo.get("passive_desc", "")))
	if arena:
		arena.set_active_team(current_team)


func _log(text: String) -> void:
	if auto_mode or _lan_testplay > 0:
		print("[log] ", text)
	if hud:
		hud.log(text)
	if net_role == "host" and lan != null:
		lan.send_log(text)


## 当前设备能不能替这支队伍操作（热座/单机全放行，局域网只看自己的座位）
func _is_local_actor(team: int) -> bool:
	if net_role == "guest":
		return team == net_guest_team
	if net_role == "host":
		return team == 0
	return not _is_ai(team)


# ---------------------------------------------------------------- 选棋 / 相机

func _world_pick_index(screen_pos: Vector2) -> int:
	if not (awaiting_pick or card_mode != "") or _pick_pool.is_empty():
		return -1
	var origin := camera.project_ray_origin(screen_pos)
	var dir := camera.project_ray_normal(screen_pos)
	if absf(dir.y) < 0.0001:
		return -1
	# 棋子模型世界尺寸恒定，拾取平面取棋子腰高
	var hit_y := BOARD_Y + 78.0
	var t := (hit_y - origin.y) / dir.y
	if t <= 0.0:
		return -1
	var hit := origin + dir * t
	var best := -1
	var best_d := 88.0
	for i in _pick_pool:
		var p: Dictionary = pieces[i]
		var node: Node3D = p["node"]
		var wp := node.global_position
		var d := Vector2(wp.x - hit.x, wp.z - hit.z).length()
		if d < best_d:
			best_d = d
			best = i
	return best


func _try_world_pick(screen_pos: Vector2) -> void:
	var best := _world_pick_index(screen_pos)
	if best < 0:
		return
	if card_mode == "" or card_mode == "swap":
		arena.select_piece(pieces[best]["node"])
	_on_piece_pressed(best)


func _begin_piece_pointer(screen_pos: Vector2, pointer := -1) -> void:
	# 道具目标仍保持单击即选；长按预览只属于普通走棋
	if card_mode != "":
		_try_world_pick(screen_pos)
		return
	if not awaiting_pick or _pick_pool.is_empty():
		return
	var idx := _world_pick_index(screen_pos)
	if idx < 0:
		return
	_cancel_piece_pointer()
	_piece_press = {"idx": idx, "pointer": pointer, "origin": screen_pos,
		"started": Time.get_ticks_msec()}


func _move_piece_pointer(screen_pos: Vector2, pointer := -1) -> void:
	if _piece_press.is_empty() or int(_piece_press.get("pointer", -2)) != pointer:
		return
	var origin: Vector2 = _piece_press.get("origin", screen_pos)
	if origin.distance_to(screen_pos) > PIECE_PRESS_CANCEL_PX:
		_cancel_piece_pointer()


func _end_piece_pointer(screen_pos: Vector2, pointer := -1) -> void:
	if _piece_press.is_empty() or int(_piece_press.get("pointer", -2)) != pointer:
		return
	var idx := int(_piece_press.get("idx", -1))
	var origin: Vector2 = _piece_press.get("origin", screen_pos)
	var dragged := origin.distance_to(screen_pos) > PIECE_PRESS_CANCEL_PX
	var previewed := _piece_preview_idx == idx
	_cancel_piece_pointer(previewed)
	# 长按只是预览；短按且没有拖动才确认走棋
	if previewed or dragged or not awaiting_pick or card_mode != "" or not _pick_pool.has(idx):
		return
	arena.select_piece(pieces[idx]["node"])
	_on_piece_pressed(idx)


func _cancel_piece_pointer(restore := true) -> void:
	var had_preview := _piece_preview_idx >= 0
	_piece_press = {}
	_piece_preview_idx = -1
	if arena != null:
		arena.clear_selection()
	if had_preview and restore:
		_restore_move_marks()


func _show_piece_preview(idx: int) -> void:
	if not awaiting_pick or card_mode != "" or not _pick_pool.has(idx):
		return
	for o in _pick_options:
		if int(o.get("index", -1)) != idx or not o.has("dest"):
			continue
		var p: Dictionary = pieces[idx]
		var team := int(p["team"])
		var dest := int(o.get("dest", 0))
		_piece_preview_idx = idx
		arena.mark_tiles([_pt_pos(_path_point(team, dest))], TEAM_COLORS[team])
		arena.show_movable([p["node"]], TEAM_COLORS[team])
		arena.select_piece(p["node"])
		return


func _restore_move_marks() -> void:
	if not awaiting_pick or card_mode != "":
		return
	var nodes: Array = []
	var dests: Array = []
	for o in _pick_options:
		var idx := int(o.get("index", -1))
		if idx < 0 or idx >= pieces.size() or not o.has("dest"):
			continue
		var p: Dictionary = pieces[idx]
		var team := int(p["team"])
		nodes.append(p["node"])
		dests.append(_pt_pos(_path_point(team, int(o.get("dest", 0)))))
	if not dests.is_empty():
		arena.mark_tiles(dests, TEAM_COLORS[current_team])
		arena.show_movable(nodes, TEAM_COLORS[current_team])


func _try_dice_click(pos: Vector2) -> bool:
	if not match_started or game_over:
		return false
	# 触摸与鼠标模拟事件可能对同一次点击各派发一次，节流去重，避免重复掷骰
	var now := Time.get_ticks_msec()
	if now - _last_roll_tap_ms < 260:
		return false
	var wp := arena.dice_world_position()
	if camera.is_position_behind(wp):
		return false
	var sp := camera.unproject_position(wp)
	if sp.distance_to(pos) > 130.0:
		return false
	_last_roll_tap_ms = now
	_on_roll_pressed()
	return true


func _handle_pinch() -> void:
	var keys := _touches.keys()
	if keys.size() < 2:
		return
	var a: Vector2 = _touches[keys[0]]
	var b: Vector2 = _touches[keys[1]]
	var d := a.distance_to(b)
	var mid := (a + b) * 0.5
	if _pinch_dist <= 1.0:
		_pinch_dist = d
		_pinch_mid = mid
		return
	# 双指捏合缩放
	cam_dist = clampf(cam_dist * (_pinch_dist / maxf(d, 1.0)), CAM_DIST_MIN, CAM_DIST_MAX)
	# 双指拖动：平移相机锚点（棋盘整体移动）
	var delta := mid - _pinch_mid
	if delta.length() > 0.5:
		_pan_camera_by_pixels(delta)
	_update_camera()
	_pinch_dist = d
	_pinch_mid = mid


## 把屏幕上的一段拖动位移换算成相机锚点平移，双指拖动 / 方向键 / 手柄共用同一套规则：
## 内容跟随拖动方向移动，位移量随当前距离缩放，锚点限制在 ±CAM_PAN_LIMIT。
func _pan_camera_by_pixels(delta: Vector2) -> void:
	var k := cam_dist * 0.0016
	var fwd := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
	var right := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
	cam_target += (fwd * delta.y - right * delta.x) * k
	cam_target.x = clampf(cam_target.x, -CAM_PAN_LIMIT, CAM_PAN_LIMIT)
	cam_target.z = clampf(cam_target.z, -CAM_PAN_LIMIT, CAM_PAN_LIMIT)


## 缩放统一入口：滚轮 / 加减号都走这里，保证上下限一致
func _zoom_camera(factor: float) -> void:
	if camera == null:
		return
	cam_dist = clampf(cam_dist * factor, CAM_DIST_MIN, CAM_DIST_MAX)
	_update_camera()


## 输入框（LAN 的 IP/房间名/昵称）聚焦时不要抢方向键和加减号
func _camera_input_allowed() -> bool:
	var focus := get_viewport().gui_get_focus_owner()
	return focus == null or not (focus is LineEdit or focus is TextEdit)


func _shake(duration := 0.26, amp := 12.0) -> void:
	if camera == null:
		return
	var tw := create_tween()
	var steps := 5
	var seg := duration / float(steps)
	for i in steps:
		var a := amp * (1.0 - float(i) / float(steps))
		tw.tween_property(camera, "v_offset", randf_range(-a, a), seg)
		tw.parallel().tween_property(camera, "h_offset", randf_range(-a, a), seg)
	tw.tween_property(camera, "v_offset", 0.0, 0.08)
	tw.parallel().tween_property(camera, "h_offset", 0.0, 0.08)


## 二次确认：重开/退出都先弹框，确认后才真正重载场景
func _on_confirm_action(action: String) -> void:
	if action == "restart" or action == "home":
		get_tree().reload_current_scene()


## Esc / 安卓返回：局内先弹确认框，确认框开着时先关掉它，绝不直接丢局
func _on_back_requested() -> void:
	if hud == null:
		return
	if hud.is_confirm_open():
		hud.hide_confirm()
		return
	if match_started and not game_over:
		hud.show_confirm("返回主菜单？", "当前对局进度会丢失，确定退出吗？", "home")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_requested()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT \
			or what == NOTIFICATION_APPLICATION_PAUSED:
		_set_app_background(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN \
			or what == NOTIFICATION_APPLICATION_RESUMED:
		_set_app_background(false)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_requested()
		get_viewport().set_input_as_handled()
		return
	# 键盘 +/-：缩放。方向键是「按住持续平移」，放在 _process 里按帧处理。
	if event is InputEventKey and event.pressed and _camera_input_allowed():
		var kc: Key = (event as InputEventKey).keycode
		if kc == KEY_NONE:
			kc = (event as InputEventKey).physical_keycode
		if kc == KEY_EQUAL or kc == KEY_PLUS or kc == KEY_KP_ADD:
			_zoom_camera(0.90)
			return
		if kc == KEY_MINUS or kc == KEY_KP_SUBTRACT:
			_zoom_camera(1.10)
			return
	# 鼠标滚轮缩放 / 右键中键拖拽转视角。这些事件不来自触摸模拟，
	# 必须放在 _using_touch 判断之前，否则 PC 上点过一次左键后就会被永久挡掉。
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom_camera(0.92)
			return
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom_camera(1.08)
			return
		if event.button_index == MOUSE_BUTTON_RIGHT or event.button_index == MOUSE_BUTTON_MIDDLE:
			dragging = event.pressed
			return
	if event is InputEventMouseMotion and dragging:
		cam_yaw -= event.relative.x * 0.007
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.005, deg_to_rad(16.0), deg_to_rad(86.0))
		_update_camera()
		return
	if event is InputEventScreenTouch:
		_using_touch = true
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				if _try_dice_click(event.position):
					return
				_begin_piece_pointer(event.position, event.index)
			else:
				# 第二根手指进入捏合，不得把第一根手指误判成走棋
				_cancel_piece_pointer()
		else:
			_end_piece_pointer(event.position, event.index)
			_touches.erase(event.index)
			if _touches.size() < 2:
				_pinch_dist = 0.0
				_pinch_mid = Vector2.ZERO
		return
	if event is InputEventScreenDrag:
		_using_touch = true
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			_cancel_piece_pointer()
			_handle_pinch()
			return
		_move_piece_pointer(event.position, event.index)
		cam_yaw -= event.relative.x * 0.009
		cam_pitch = clampf(cam_pitch + event.relative.y * 0.007, deg_to_rad(16.0), deg_to_rad(86.0))
		_update_camera()
		return
	if _using_touch:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				if _try_dice_click(event.position):
					return
				_begin_piece_pointer(event.position)
			else:
				_end_piece_pointer(event.position)
	elif event is InputEventMouseMotion:
		_move_piece_pointer(event.position)


# ---------------------------------------------------------------- 自动 / 截图

func _auto_play() -> void:
	# --fast：体检时加速动画与等待，只影响本次自动对局
	if _qa_fast:
		Engine.time_scale = 6.0
	# 体检模式放宽回合上限，保证能跑到分出胜负
	var max_iters := 4000 if _qa_fast else 160
	for _i in max_iters:
		await get_tree().create_timer(0.08).timeout
		# 吃棋慢镜等流程会重置时间倍率，体检时每轮重新拉回加速档
		if _qa_fast:
			Engine.time_scale = 6.0
		if game_over:
			break
		if busy or awaiting_pick:
			await get_tree().create_timer(0.25).timeout
			continue
		var team := current_team
		if _skill_available(team):
			await _use_skill(team)
			if game_over:
				break
			if busy:
				continue
		if ai_level >= 1:
			await _ai_cards()
			if game_over or busy or current_team != team:
				continue
		await _do_roll()


	# 体检摘要：整局回放后输出回合数、胜负、吃子、事件 / 天灾 / 场景规则触发次数
	var winner := -1
	for t in 4:
		var done_pieces := 0
		for p in pieces:
			if int(p["team"]) == t and bool(p["finished"]):
				done_pieces += 1
		if done_pieces >= PIECES_PER_TEAM:
			winner = t
	print("AUTO_MATCH turns=", turn_count, " winner=", winner, " over=", game_over,
		" captures=", captures, " events=", _qa_events, " weather=", _qa_weather,
		" rules=", _qa_rules)
	# 画质分级验收：贴图档位与内存占用（static=CPU 堆，video=纹理/缓冲估算）
	print("QA_MEM quality=%s tex_max=%d static=%.1fMB video=%.1fMB" % [
		piece_quality, Arena.texture_max,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])
	if _qa_fast:
		Engine.time_scale = BASE_TIME_SCALE
	if _auto_quit:
		get_tree().quit()


func _setup_showcase() -> void:
	# 给截图/演示用的摆拍：让棋子分布在环道上
	var layout := [
		[6, 14, 23, -1],
		[3, 18, 28, -1],
		[9, 21, 33, -1],
		[12, 26, 36, -1],
	]
	for t in 4:
		for i in 4:
			var p: Dictionary = pieces[t * 4 + i]
			var cell: int = layout[t][i]
			if cell >= 0:
				p["cell"] = cell
				p["node"].position = _pt_pos(_path_point(t, cell))
	cards[0] = ["boost", "shield", "teleport", "snipe"]
	captures = [2, 1, 0, 3]
	rolls = [8, 8, 7, 9]
	# 展示随机掉落与随机事件格
	drops = {}
	event_cells = {}
	arena.clear_random_marks()
	_spawn_random_drop()
	_spawn_random_event_cell()
	_spawn_random_event_cell()
	var eid: String = String(THEME_EVENT.get(theme_id, "starlight"))
	for ri in [2, 26]:
		if event_cells.has(ri) or ri >= FIELDS:
			continue
		var node := arena.spawn_event_cell(_pt_pos(paths[0][ri]), EVENT_COLORS[eid], String(EVENT_SYMBOLS[eid]))
		event_cells[ri] = {"node": node, "id": eid}
	# 摆出"轮到红队、可走棋子高亮"的状态
	var nodes: Array = []
	var dests: Array = []
	for i in 4:
		var p: Dictionary = pieces[i]
		if p["cell"] >= 0:
			nodes.append(p["node"])
			dests.append(_pt_pos(_path_point(0, int(p["cell"]) + 4)))
	arena.show_movable(nodes, TEAM_COLORS[0])
	arena.mark_tiles(dests, TEAM_COLORS[0])
	arena.select_piece(pieces[0]["node"])
	if hud:
		var opts: Array = []
		for i in 2:
			var pp: Dictionary = pieces[i]
			var cell_i: int = pp["cell"]
			opts.append({
				"index": i,
				"label": "%d号 · %d → %d" % [i + 1, cell_i + 1, cell_i + 5],
				"color": TEAM_COLORS[0],
			})
		hud.show_pick(opts, "掷出 4 点，点棋子或按钮选择")


## 三段动态验收片：1 待机接走棋三格 / 2 吃棋含对手被吃 / 3 受击与天灾击飞对照
func _run_anim_clip(n: int) -> void:
	Engine.time_scale = 1.0
	_setup_showcase()
	if hud:
		hud.hide_pick()
		hud.visible = false
	arena.clear_movable()
	arena.clear_marks()
	arena.clear_selection()
	arena.clear_random_marks()
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is Label3D:
			(nd as Label3D).visible = false
	var a: Node3D = pieces[0]["node"]
	var b: Node3D = pieces[4]["node"]
	var keep: Array = [a]
	if n >= 2:
		keep.append(b)
	for q in pieces:
		q["node"].visible = q["node"] in keep
	for k in keep:
		_anim_unshaded(k)
	var base: Vector3 = _pt_pos(_path_point(0, 29))
	var look := base + Vector3(0, 95, 0)
	var dist := 850.0
	match n:
		1:
			# 环道 17→20 连走三格，方向朝镜头：正脸朝向行进方向一眼可验
			var c_from := 17
			var c_to := 20
			a.position = _pt_pos(_path_point(0, c_from))
			var travel: Vector3 = _pt_pos(_path_point(0, c_to)) - a.position
			a.rotation.y = arena.piece_face_yaw(travel)
			look = (a.position + _pt_pos(_path_point(0, c_to))) * 0.5 + Vector3(0, 85, 0)
			dist = 800.0
		2:
			# 攻守双方沿对角线摆开：攻方面向目标格时正脸同时朝向镜头
			var tile := _pt_pos(_path_point(0, 30))
			a.position = tile + Vector3(-60.0, 0.0, -60.0)
			b.position = tile + Vector3(60.0, 0.0, 60.0)
			b.rotation.y = arena.piece_face_yaw(a.position - b.position)
			look = tile + Vector3(0, 85, 0)
			dist = 720.0
		3:
			a.position = _pt_pos(_path_point(0, 32))
			b.position = _pt_pos(_path_point(0, 30))
			a.rotation.y = deg_to_rad(40.0)
			b.rotation.y = deg_to_rad(40.0)
			look = (_pt_pos(_path_point(0, 31))) + Vector3(0, 85, 0)
			dist = 780.0
	_clip_camera(look, dist, 12.0)
	# 技能名等 3D 浮字是玩法 HUD，不该挡住动作验收：整段录制期间持续隐藏
	_anim_hide_fx_labels()
	await get_tree().create_timer(0.6).timeout
	match n:
		1:
			# 待机 0.8s → 三格连跳 → 待机 1.2s
			await get_tree().create_timer(0.8).timeout
			for i in 3:
				arena.piece_step(a, i == 2)
				var target: Vector3 = _pt_pos(_path_point(0, 18 + i))
				var tw := create_tween()
				tw.tween_property(a, "position", target, PieceAnim.STEP_TIME).set_trans(Tween.TRANS_SINE)
				await tw.finished
				if is_instance_valid(a):
					a.position = target
			await get_tree().create_timer(1.2).timeout
		2:
			# 待机 0.5s → 完整吃棋（含对手被吃）→ 干净的慢动作回放被吃姿态
			await get_tree().create_timer(0.5).timeout
			# 不 await：capture_stomp 内部同步段就会把攻方转向目标格
			arena.capture_stomp(a, b, TEAM_COLORS[1], Callable(), 0)
			await get_tree().create_timer(1.1).timeout
			# 战斗特效会把被吃过程整个盖住，这里复位后单独慢放一次，便于核对姿态
			var tile2 := _pt_pos(_path_point(0, 30))
			arena.reset_piece_visual(b)
			b.position = tile2 + Vector3(60.0, 0.0, 60.0)
			b.rotation.y = deg_to_rad(90.0)
			Engine.time_scale = 0.5
			arena.piece_eaten(b)
			await get_tree().create_timer(1.2).timeout
			Engine.time_scale = 1.0
		3:
			# 同时触发：左侧受击 0.25s，右侧天灾击飞 0.6s。
			# 受击只有 0.25s，正常速度下 15 帧扫完，整段降到 0.6 倍速便于肉眼核对后仰角度
			await get_tree().create_timer(0.6).timeout
			Engine.time_scale = 0.6
			arena.piece_hit(a)
			arena.piece_blast(b)
			await get_tree().create_timer(1.5).timeout
			Engine.time_scale = 1.0
	get_tree().quit()


## 探针专用：统一成灰模（去贴图 + 单面），只靠几何明暗判断正脸，24 件口径一致
func _anim_plain_clay(node: Node) -> void:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is MeshInstance3D:
			var mi := nd as MeshInstance3D
			var mat := mi.material_override as StandardMaterial3D
			if mat != null:
				mat.albedo_texture = null
				mat.albedo_color = Color(0.84, 0.82, 0.80)
				mat.roughness = 0.92
				mat.metallic = 0.0
				mat.cull_mode = BaseMaterial3D.CULL_BACK


## 朝向探针：24 个资产（国风 12 + 黏土 12）× 4 个方向各存一张，
## 校验 piece_face_yaw() 后「正面」始终朝传入方向（cam=朝镜头）。
func _run_yaw_probe(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	Engine.time_scale = 1.0
	_setup_showcase()
	if hud:
		hud.hide_pick()
		hud.visible = false
	for q in pieces:
		q["node"].visible = false
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		for ch in nd.get_children():
			stack.append(ch)
		if nd is Label3D:
			(nd as Label3D).visible = false
	var spot: Vector3 = _pt_pos(_path_point(0, 29))
	_clip_camera(spot + Vector3(0, 85, 0), 640.0, 10.0)
	# 三点布光让灰模的五官/发髻有明暗，才能判断正脸
	var key := OmniLight3D.new()
	key.light_energy = 6.0
	key.omni_range = 2400.0
	key.shadow_enabled = false
	key.position = spot + Vector3(-420, 480, 650)
	add_child(key)
	var rim := OmniLight3D.new()
	rim.light_energy = 3.0
	rim.omni_range = 2400.0
	rim.shadow_enabled = false
	rim.position = spot + Vector3(300, 420, -700)
	add_child(rim)
	await get_tree().create_timer(0.4).timeout
	var dirs := [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]
	var tags := ["cam", "x", "back", "nx"]
	for series in ["guofeng", "clay"]:
		arena._piece_series = series
		for si in 12:
			var rig: Dictionary = arena._build_glb_rig(si)
			if rig.is_empty():
				print("YAWPROBE_MISSING ", series, " ", si)
				continue
			var holder := Node3D.new()
			holder.scale = Vector3(1.12, 1.12, 1.12)
			holder.position = spot
			holder.add_child(rig["root"])
			add_child(holder)
			_anim_plain_clay(holder)
			var nm := "%s_%02d" % [series, si]
			for k in 4:
				holder.rotation.y = arena.piece_face_yaw(dirs[k])
				await get_tree().process_frame
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
				var img := get_viewport().get_texture().get_image()
				img.save_png("%s/%s_%s.png" % [dir, nm, tags[k]])
			print("YAWPROBE ", nm)
			holder.queue_free()
			await get_tree().process_frame
	print("YAWPROBE_DONE")
	get_tree().quit()


## 录制期间持续隐藏特效层里的 3D 文字（技能名 / 事件名），避免盖住角色动作
func _anim_hide_fx_labels() -> void:
	while true:
		await get_tree().process_frame
		if arena == null or arena._fx == null:
			continue
		for ch in arena._fx.get_children():
			if ch is Label3D:
				(ch as Label3D).visible = false


func _clip_camera(look: Vector3, dist: float, pitch_deg: float) -> void:
	_cine_active = false
	_shot_cam_custom = true
	_shot_cam_look = look
	_shot_cam_dist = dist
	_shot_cam_pitch = deg_to_rad(pitch_deg)
	_shot_cam_yaw = 0.0
	_shot_cam_yaw_set = true
	_fit_camera()


## 动作关键帧演示：在棋盘上依次播放统一驱动动作，各抓一张峰值帧
func _run_anim_demo(dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	Engine.time_scale = 1.0
	_setup_showcase()
	if hud:
		hud.hide_pick()
		hud.visible = false
	arena.clear_movable()
	arena.clear_marks()
	arena.clear_selection()
	arena.clear_random_marks()
	# 清掉棋盘上的文字招牌/事件标记，动作镜头里只留角色
	var stack: Array[Node] = [self]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is Label3D:
			(n as Label3D).visible = false
	var node: Node3D = pieces[0]["node"]
	# 动作验收只留主角：其他棋子和前景遮挡全部隐藏，避免主体被压暗/挡住
	for q in pieces:
		if q["node"] != node:
			q["node"].visible = false
	_anim_unshaded(node)
	var base: Vector3 = _pt_pos(_path_point(0, 29))
	node.position = base
	# 模型正面朝 -Z，转 140° 得到面向镜头的三分之四侧脸
	node.rotation.y = deg_to_rad(140.0)
	_cine_active = false
	_shot_cam_custom = true
	_shot_cam_look = base + Vector3(0, 102, 0)
	_shot_cam_dist = 680.0
	_shot_cam_pitch = deg_to_rad(14.0)
	_shot_cam_yaw = 0.0
	_shot_cam_yaw_set = true
	_fit_camera()
	# 清掉旧的关键帧，避免上一轮单帧图混进序列
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".png"):
			DirAccess.remove_absolute(dir + "/" + f)
	# 动作验收专用补光：正面打在角色身上，避免逆光只剩剪影
	var fill := OmniLight3D.new()
	fill.light_color = Color(1.0, 0.96, 0.88)
	fill.light_energy = 9.0
	fill.omni_range = 1600.0
	fill.omni_attenuation = 0.8
	fill.shadow_enabled = false
	fill.position = base + Vector3(260, 420, 520)
	add_child(fill)
	await get_tree().create_timer(1.0).timeout

	# 1 待机：呼吸 + 极轻左右摆（4 帧覆盖一个循环）
	_anim_reset(node, base)
	await get_tree().create_timer(0.60).timeout
	await _anim_series(dir, "01_idle", [0.0, 0.5, 1.0, 1.5], Callable(), 0.0)

	# 2 走棋：起跳压 → 滞空 → 落地 → 回弹
	_anim_reset(node, base)
	await _anim_series(dir, "02_step", [0.03, 0.10, 0.17, 0.20],
		func() -> void: arena.piece_step(node, true), 0.24)

	# 3 吃棋：蓄力下沉 → 前冲 → 下压 → 收势
	_anim_reset(node, base)
	var fwd := Vector3(-sin(deg_to_rad(140.0)), 0.0, -cos(deg_to_rad(140.0)))
	await _anim_series(dir, "03_attack", [0.06, 0.14, 0.28, 0.38],
		func() -> void: arena.piece_attack(node, base + fwd * 150.0), 0.45)

	# 4 被吃：后仰 → 上抛 → 缩小淡出 → 消失
	_anim_reset(node, base)
	await _anim_series(dir, "04_eaten", [0.10, 0.22, 0.38, 0.50],
		func() -> void: arena.piece_eaten(node), 0.54)

	# 5 技能 A：蓄力 → 起跳旋转 → 落地
	_anim_reset(node, base)
	await _anim_series(dir, "05_skill_spin", [0.10, 0.28, 0.44, 0.60],
		func() -> void: arena.piece_skill(node, 0), 0.84)

	# 6 技能 B：后蓄 → 前举 → 定势 → 收势
	_anim_reset(node, base)
	await _anim_series(dir, "06_skill_charge", [0.12, 0.30, 0.50, 0.72],
		func() -> void: arena.piece_skill(node, 1), 0.84)

	# 7 胜利：三连跳 → 左挥 → 右挥
	_anim_reset(node, base)
	await _anim_series(dir, "07_victory", [0.05, 0.30, 0.85, 1.10],
		func() -> void: arena.piece_victory(node), 1.32)

	# 8 受击：起手 → 后仰峰值 → 回弹 → 站定
	_anim_reset(node, base)
	await _anim_series(dir, "08_hit", [0.0, 0.06, 0.12, 0.24],
		func() -> void: arena.piece_hit(node), 0.27)

	# 9 天灾击飞：起手 → 最高点 → 下落 → 重压落地
	_anim_reset(node, base)
	await _anim_series(dir, "09_blast", [0.08, 0.20, 0.34, 0.48],
		func() -> void: arena.piece_blast(node), 0.64)

	# 10 被推格：站姿 → 后倾峰值 → 回正 → 站定
	_anim_reset(node, base)
	await _anim_series(dir, "10_pushed", [0.0, 0.06, 0.12, 0.20],
		func() -> void: arena.piece_pushed(node), 0.23)

	# 11 回基地重生：蹲伏 → 淡入 → 起立 → 站定
	_anim_reset(node, base)
	await _anim_series(dir, "11_respawn", [0.0, 0.12, 0.24, 0.40],
		func() -> void: arena.piece_respawn(node), 0.43)

	# 12 短硬直：站姿 → 左颤 → 右颤 → 站定
	_anim_reset(node, base)
	await _anim_series(dir, "12_stun", [0.0, 0.10, 0.20, 0.39],
		func() -> void: arena.piece_stun(node), 0.42)

	print("ANIM_DEMO_DONE ", dir)
	get_tree().quit()


## 按绝对时间抓同一动作的连续帧，用于横排对比
func _anim_series(dir: String, name: String, times: Array, start: Callable, tail: float) -> void:
	if start.is_valid():
		start.call()
	var t0 := 0.0
	for i in times.size():
		var dt: float = float(times[i]) - t0
		if dt > 0.0:
			await get_tree().create_timer(dt).timeout
		await _anim_shot(dir, "%s_%d" % [name, i + 1])
		t0 = float(times[i])
	var left := tail - t0
	if left > 0.0:
		await get_tree().create_timer(left).timeout


func _anim_reset(node: Node3D, base: Vector3) -> void:
	node.position = base
	node.rotation.y = deg_to_rad(140.0)
	arena.reset_piece_visual(node)


## 动作验收用无光照 albedo：动作和轮廓优先，不受场景逆光影响
func _anim_unshaded(node: Node3D) -> void:
	var stack: Array[Node] = [node]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mat := (n as MeshInstance3D).material_override as StandardMaterial3D
			if mat != null:
				mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED


func _anim_shot(dir: String, name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var p := "%s/%s.png" % [dir, name]
	img.save_png(p)
	print("ANIM_SHOT ", p)
	_update_all()


## 连拍：每隔 interval 秒存一帧，用于核对动画过程
func _fx_frame_burst(path: String, count: int, interval: float) -> void:
	var stem := path
	if stem.ends_with(".png"):
		stem = stem.substr(0, stem.length() - 4)
	for k in count:
		await get_tree().create_timer(interval).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%d.png" % [stem, k])
	print("fx frames saved: ", stem)
	get_tree().quit()


## 材质排查：打印场景里所有大块平板（节点名/位置/尺寸/材质参数），
## 用于定位“看起来是另一套材质”的残留网格。仅在 --matdump 下运行。
func _dump_big_meshes(n: Node) -> void:
	if n is MeshInstance3D and n.is_visible_in_tree():
		var mi := n as MeshInstance3D
		var bb := mi.get_aabb()
		var s := bb.size
		if maxf(s.x, s.z) > 90.0:
			var mat: Material = mi.get_active_material(0)
			var desc := "null"
			if mat is StandardMaterial3D:
				var sm := mat as StandardMaterial3D
				desc = "PBR albedo=%s rough=%.2f metal=%.2f" % [sm.albedo_color, sm.roughness, sm.metallic]
			elif mat is ShaderMaterial:
				var shm := mat as ShaderMaterial
				desc = "SHADER stone=%s emis=%s outer_dark=%s" % [
					shm.get_shader_parameter("stone_col"),
					shm.get_shader_parameter("emis"),
					shm.get_shader_parameter("outer_dark")]
			print("MAT path=%s pos=%s size=%s %s" % [
				String(mi.get_path()), mi.global_position, s, desc])
	for c in n.get_children():
		_dump_big_meshes(c)



## 用于优化前后对比，不参与正式玩法。
func _run_perf_probe() -> void:
	for _i in 40:
		await get_tree().process_frame
	var n := 120
	var t0 := Time.get_ticks_msec()
	for _i in n:
		await get_tree().process_frame
	var total := Time.get_ticks_msec() - t0
	var dc := int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var objs := int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var prims := int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	print("PERF frames=%d avg_frame_ms=%.2f draw_calls=%d objects=%d primitives=%d nodes=%d" % [
		n, float(total) / float(n), dc, objs, prims, nodes])
	get_tree().quit()


func _take_screenshot() -> void:
	for _i in _shot_frames:
		await get_tree().process_frame
	# 截图前藏掉居中事件横幅与顶部提示条，避免挡住平台构图
	if hud != null:
		if hud._event_overlay != null:
			hud._event_overlay.visible = false
		if hud._toast != null:
			hud._toast.visible = false
		if hud._cast_bar != null:
			hud._cast_bar.visible = false
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_path)
	print("screenshot saved: ", shot_path)
	get_tree().quit()


## 真实拖拽验证：注入右键按下 -> 逐帧移动 -> 抬起，走玩家 _unhandled_input 的同一路径，
## 依次拖到 0/90/180/270 四个方位并各存一张图，同时打印拖拽后的实际 pitch / 等效 pitch。
func _run_drag_test() -> void:
	DirAccess.make_dir_recursive_absolute(_drag_shot_dir)
	# 等入场演出与场景重铸结束，避免 _cine_to 接管相机
	await get_tree().create_timer(3.2).timeout
	_cine_active = false
	_cam_home.clear()
	# 牌坊特写等场景：锚点/距离可由调试参数指定，方位与俯仰仍然走真实拖拽
	if _shot_cam_look != Vector3.ZERO:
		cam_target = _shot_cam_look
	if _drag_dist > 0.0:
		cam_dist = _drag_dist
	_update_camera()
	for deg in _drag_yaws:
		await _drag_to_yaw(deg_to_rad(float(deg)))
		await get_tree().create_timer(0.35).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var p := "%s/drag_yaw%03d.png" % [_drag_shot_dir, int(deg)]
		img.save_png(p)
		var lp := _lifted_cam()
		print("DRAG theme=%s yaw=%.1f pitch=%.2f eff_pitch=%.2f dist=%.0f cam=(%.0f,%.0f,%.0f) -> %s" % [
			theme_id, rad_to_deg(cam_yaw), rad_to_deg(cam_pitch), rad_to_deg(lp[0]), lp[1],
			camera.position.x, camera.position.y, camera.position.z, p])
	get_tree().quit()


func _drag_to_yaw(target: float) -> void:
	var center := get_viewport().get_visible_rect().size * 0.5
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_RIGHT
	press.pressed = true
	press.position = center
	Input.parse_input_event(press)
	for _step in 90:
		var delta := wrapf(target - cam_yaw, -PI, PI)
		if absf(delta) < 0.008:
			break
		# _unhandled_input 里 cam_yaw -= relative.x * 0.007
		var dx := clampf(-delta / 0.007, -90.0, 90.0)
		var mm := InputEventMouseMotion.new()
		mm.position = center
		mm.relative = Vector2(dx, 0.0)
		mm.button_mask = MOUSE_BUTTON_MASK_RIGHT
		Input.parse_input_event(mm)
		await get_tree().process_frame
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_RIGHT
	rel.pressed = false
	rel.position = center
	Input.parse_input_event(rel)
	await get_tree().process_frame


## 立刻截图：用于捕捉 0.5 秒内就消散的天灾特效
func _snap_now() -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(shot_path)
	print("screenshot saved: ", shot_path)
	get_tree().quit()
