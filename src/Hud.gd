class_name Hud
extends CanvasLayer
## 2026 重制版 HUD
##  布局：左上角「≡」特效按钮展开控制台 / 顶部中央队伍状态 / 右上角折叠战报
##        底部中央骰子提示 / 右下角紧凑道具栏 / 居中事件卡与道具播报

signal roll_pressed
signal skill_pressed
signal restart_pressed
signal home_pressed
signal confirm_action(action: String)
signal card_pressed(index: int)
signal piece_pressed(index: int)
signal start_pressed(mode: int, level: int, theme_id: String, cells: int, styles: Array)
signal theme_previewed(theme_id: String)
signal theme_selected(theme_id: String)
signal sound_toggled(on: bool)
signal music_toggled(on: bool)
signal voice_lang_changed(lang: String)
signal piece_series_changed(series: String)
## 画质档位：auto 自动 / hd 高清 2048 / std 标准 1024
signal quality_changed(mode: String)
signal prefs_changed
signal roulette_done(index: int)
signal roulette_tick
## 本地玩家点击“开始旋转”：由 Main 决定发 intent 还是直接起转
signal roulette_spin_request
signal home_create
signal home_load
signal home_settings
signal home_lan
signal save_pressed
signal load_slot_pressed(slot: int)
signal delete_slot_pressed(slot: int)
signal save_slot_pressed(slot: int)
signal duel_chosen(pick: int)
signal duel_toggled(on: bool)
signal rules_toggled(on: bool)
signal update_toggled(on: bool)
signal update_check_pressed
signal update_download_pressed
signal update_later_pressed
signal update_browser_pressed
signal lan_host_pressed(player_name: String)
signal lan_join_pressed(ip: String, room: String)
signal lan_leave_pressed
signal lan_refresh_pressed
signal lan_start_pressed
signal lan_ready_pressed(on: bool)
signal lan_seat_ai_pressed(seat: int, on: bool)
signal lan_kick_pressed(seat: int)
signal lan_name_changed(name: String)
signal lan_opened
signal lan_closed

const GOLD := Color("f0cd8a")
const TEXT := Color("e8edf7")
const DIM := Color("98a3b8")

const UpdateFeedScript := preload("res://src/Update.gd")
const THEME_IDS := ["cozy", "dusk", "frost", "ember", "jade", "void", "dune", "clock", "suzhou", "taihe", "pingyao", "lujiazui", "venice", "iceland", "sakura", "camp", "windmill"]
const THEME_NAMES := ["晴日牧野", "暮色浮岛", "霜封冰湖", "熔火裂谷", "翠玉雨林", "虚空星海", "沙海神庙", "齿轮高塔", "拙政园·曲廊", "太和殿·金砖广场", "平遥古城·雨街", "陆家嘴·滨江夜色", "威尼斯·晨运河", "冰岛·黑沙滩", "樱花小镇", "星辉营地", "风车麦田"]
const THEME_SHORT := ["晴日", "暮色", "霜封", "熔火", "翠玉", "虚空", "沙海", "齿轮", "园林", "金殿", "雨街", "滨江", "水城", "黑沙", "樱花", "营地", "麦田"]

const ITEM_INFO := {
	"boost": ["加速", "+2 点数", Color("ff9a3c")],
	"shield": ["护盾", "免疫一次", Color("6cc6ff")],
	"warp": ["跃迁", "前进 3 格", Color("b484ff")],
	"snipe": ["狙击", "击退对手", Color("ff5566")],
	"swap": ["换位", "与对手换位", Color("ffd166")],
	"freeze": ["冰冻", "对手停一轮", Color("7fe6ff")],
	"double": ["双倍", "点数 ×2", Color("ffe066")],
	"teleport": ["传送", "前进 5 格", Color("7cf0a8")],
	"moonstep": ["月影跃步", "+2 格并得护盾", Color("cfd8ff")],
	"frostlock": ["极寒锁链", "击退并冻结", Color("a8e6ff")],
	"inferno": ["熔火冲锋", "冲锋并炸退敌人", Color("ff7a3c")],
	"vortex": ["漩涡", "对手全体后退", Color("9a7bff")],
	"steal": ["窃取", "抢对手一张卡", Color("ffb84a")],
	"bomb": ["炸弹", "把对手炸回基地", Color("ff6a3c")],
	"gale": ["疾风", "+2 格并再掷一次", Color("8ff0c0")],
	"jadeguard": ["玉灵护体", "己方全体获得护盾", Color("8ff0c0")],
	"voidstep": ["虚空牵引", "随机放逐一枚敌子", Color("c8b8ff")],
}

## 角色选择按系列分页：每页 12 个，名字统一从 Arena 的 24 角色表取
const CHAR_TABS := [["guofeng", "国风十二侠"], ["clay", "黏土十二职业"]]
const BOARD_SIZES := [40, 52, 64]
## 玩法说明：与 Main.gd 的场景规则、道具、事件保持一致
const HELP_THEME_RULES := [
	"牧野微风：每次掷骰点数 +1。",
	"云梯：棋子从基地出发时直接落在第 2 格。",
	"冰面滑行：棋子停稳后再向前滑 1 格。",
	"灼热地面：停在第 3、6、9… 格（3 的倍数）会被烫退 1 格。",
	"丛林捷径：掷骰点数最低按 3 计算（掷 1、2 都算 3）。",
	"虚空裂隙：每次停稳有 20% 概率再前进 1 格。",
	"流沙陷足：每次掷骰点数 -1（最低 1 点，掷 6 算 5，但仍可出基地）。",
	"齿轮咬合：停在第 4、8、12… 格（4 的倍数）会再前进 1 格。",
	"曲廊回环：停稳在第 3、6、9… 格（3 的倍数）会再前进 1 格。",
	"殿前御道：停稳在第 5、10、15… 格（5 的倍数）会再前进 1 格。",
	"雨街湿滑：停稳在第 6、12、18… 格（6 的倍数）会再滑 1 格。",
	"滨江夜色：停稳在第 5、10、15… 格（5 的倍数）会再前进 2 格。",
	"晨运河：停稳在第 2、4、6… 格（2 的倍数）会再前进 1 格。",
	"黑沙滩：停稳在第 7、14、21… 格（7 的倍数）会被退回 1 格。",
	"樱花小镇：停稳在第 8、16、24… 格（8 的倍数）会再前进 2 格。",
	"星辉营地：停稳在第 6、12、18… 格（6 的倍数）会获得一层护盾。",
	"风车麦田：棋子从基地出发时直接落在第 3 格。",
]
const HELP_ITEM_DESC := {
	"boost": "直接使用；本回合下一次掷骰点数 +2，每回合限用一次。与双倍同时使用会先 +2、再 ×2，最后结算地图的掷骰修正。",
	"shield": "选择一枚己方在场棋子，使其获得一层护盾；可抵挡一次吃棋、炸弹或虚空牵引，触发后消失。重复施加不会叠加层数。",
	"warp": "选择一枚己方在场棋子前进 3 格；不能越过终点入口，落点可吃棋，恰好到达可完成。结算后结束本次行动。",
	"snipe": "选择一枚对手在场棋子，击退最多 3 格；靠近起点时按实际格数后退。不会被护盾抵挡，结算后仍可掷骰。",
	"swap": "先选己方棋子，再选对手棋子交换实际位置；基地棋子不可选。终点通道归各队私有，无法互换时会改为拖拽或单方位移，结算后仍可掷骰。",
	"freeze": "选择一支参赛对手队伍，使其跳过下一次完整行动机会；按队伍冻结而不是只冻结一枚棋子，重复施加不会累积回合数。",
	"double": "直接使用；本回合下一次掷骰点数 ×2，每回合限用一次。与加速同时使用会先 +2、再 ×2，最后结算地图的掷骰修正。",
	"teleport": "选择一枚己方在场棋子前进 5 格；不能越过终点入口，落点可吃棋，恰好到达可完成。结算后结束本次行动。",
	"moonstep": "【暮色浮岛独占】选择己方在场棋子前进 2 格并获得一层护盾；落点可吃棋，吃棋后可再掷一次。已完成时不再补护盾，不能越过终点。",
	"frostlock": "【霜封冰湖独占】选择对手在场棋子后退最多 2 格，并冻结其队伍下一次行动；不会被护盾抵挡，结算后仍可掷骰。",
	"inferno": "【熔火裂谷独占】选择己方在场棋子冲锋 4 格，落点可吃棋；再将落点环形距离 2 格内的对手棋子炸退最多 2 格。吃棋后可再掷一次。",
	"vortex": "直接使用；所有对手在场棋子后退 1 格，第 1 格棋子不受影响。己方棋子不受影响，护盾不抵挡，结算后仍可掷骰。",
	"steal": "选择一支持有道具的参赛对手队伍，随机夺取其中一张，不能指定具体卡牌。使用前自己的手牌须少于 4 张；结算后仍可掷骰。",
	"bomb": "选择一枚对手在场棋子：无护盾时直接炸回基地；有护盾时只消耗护盾，棋子保持原位。结算后仍可掷骰。",
	"gale": "【公共道具；晴日牧野主题加成】选择己方在场棋子前进 2 格，落点可吃棋，随后获得一次额外掷骰；不能越过终点。",
	"jadeguard": "【翠玉雨林独占】直接使用；己方所有尚未完成、且当前没有护盾的在场棋子各获得一层玉色护盾。结算后仍可掷骰。",
	"voidstep": "【虚空星海独占】直接使用，随机选择一枚对手在场棋子：无护盾时放逐回基地；有护盾时消耗护盾并保住位置。结算后仍可掷骰。",
}
const HELP_EVENTS := [
	["秘 宝", "当前队伍随机获得一张道具卡；卡槽已满时本次不再获得道具。"],
	["陨 石", "所有对手在场棋子后退最多 2 格；己方、基地和已完成棋子不受影响，护盾不抵挡。"],
	["顺 风", "触发事件的己方棋子前进最多 2 格，到终点边界停止；到达边界可完成。"],
	["陷 阱", "触发事件的己方棋子后退最多 3 格，最多退到第 1 格。"],
	["传送门", "把触发棋子送到其前方最近的安全格；前方没有安全格则无效果。"],
	["混 沌", "全场所有在场棋子分别随机移动 -2～+2 格，每枚独立随机且可能不动；位置限制在第 1 格至终点边界。"],
	["祝 福", "触发棋子获得一层护盾，同时当前队伍抽一张道具卡；卡满时仍获得护盾，但不再获得道具。"],
	["星辉之赐", "【暮色浮岛独占】己方所有在场棋子各前进 1 格；恰好到达终点边界的棋子会完成。"],
	["暴风雪", "【霜封冰湖独占】所有对手在场棋子后退最多 3 格；第 1 格棋子不受影响，护盾不抵挡。"],
	["火山喷发", "【熔火裂谷独占】从全场在场棋子中随机抽取最多 2 枚，各后退最多 2 格；可能选中己方棋子。"],
	["伏 击", "从触发点环形距离 4 格内的对手在场棋子中随机选最多 3 枚，各后退最多 3 格；第 1 格棋子不参与。"],
	["金 雨", "【公共事件；晴日牧野主题加成】红、蓝、绿、黄四队分别尝试抽一张道具卡；卡满的队伍不获得，并提示实际抽卡总数。"],
	["地 震", "全场所有在场棋子后退 1 格，包括触发者；第 1 格棋子不受影响，护盾不抵挡。"],
	["诅 咒", "当前队伍下一次行动被冻结；该队进度最领先的棋子后退最多 2 格并被破盾。冻结不会累积回合数。"],
	["翠 蛇 缠 绕", "【翠玉雨林独占】所有对手在场棋子后退最多 2 格并移除护盾；触发棋子获得一层护盾。"],
	["虚 空 裂 隙", "【虚空星海独占】全场在场棋子各随机移动 -3～+4 格；己方只取非负位移，对手可前可后。最多移动到终点前，不会直接完成棋子。"],
	["上 帝 之 手", "天罚：随机击毙一枚已出基地的棋子并送回基地。触发事件的队伍被选中概率 50%（其余队伍平分 50%）；命中本队时，触发棋子独占 60% 概率。无视护盾，不触发吃棋对决。"],
	["如 来 神 掌", "天罚：与「上帝之手」同一套概率规则，随机击毙一枚已出基地的棋子回基地，无视护盾。"],
	["万 佛 朝 宗", "天罚：与「如来神掌」同一套判定（随机击毙一枚已出基地的棋子回基地，无视护盾，不触发吃棋对决）；演出复用如来神掌。"],
	["降 龙 有 悔", "天罚：与「上帝之手」同一套判定（随机击毙一枚已出基地的棋子回基地，无视护盾，不触发吃棋对决）；演出复用上帝之手。"],
	["荷 风 送 香", "【拙政园·曲廊独占】己方所有在场棋子各前进 1 格；到达终点边界的棋子会完成。"],
	["龙 吟 九 霄", "【太和殿·金砖广场独占】所有对手在场棋子后退 1 格；第 1 格棋子不受影响。"],
	["雨 打 灯 笼", "【平遥古城·雨街独占】随机 2 枚对手在场棋子后退 2 格；第 1 格棋子不受影响。"],
	["霓 虹 脉 冲", "【陆家嘴·滨江台独占】随机 1 枚己方在场棋子前进 2 格；到达终点边界会完成。"],
	["潮 汐 召 唤", "【威尼斯·晨运河独占】全场所有在场棋子后退 1 格；第 1 格棋子不受影响。"],
	["玄 武 回 响", "【冰岛黑沙滩·玄武岩独占】随机 2 枚对手在场棋子后退 2 格；第 1 格棋子不受影响。"],
	["樱 吹 雪", "【樱花小镇独占】所有对手在场棋子后退 1 格；己方最领先的一枚在场棋子前进 1 格，到达终点边界会完成。"],
	["萤 火 引 路", "【星辉营地独占】己方最领先的一枚在场棋子前进 3 格；到达终点边界会完成，没有可引路棋子时无效果。"],
	["风 车 疾 风", "【风车麦田独占】随机 2 枚己方在场棋子各前进 2 格；到达终点边界会完成。"],
]
const BOARD_SIZE_NAMES := ["标准 · 40 格", "大型 · 52 格", "巨型 · 64 格"]
const TEAMS_ROW_H := 60.0
const CAST_TEAM_COLORS := [Color("e0503f"), Color("3d8ae0"), Color("3fb96a"), Color("e0a92f")]
const SAVE_SLOTS_MAX := 19
const DUEL_TEAM_NAMES := ["红队", "蓝队", "绿队", "黄队"]
const DUEL_GESTURES := ["石头", "剪刀", "布"]
const MG_NAMES := {
	"rps": "猜 拳 对 决", "dice": "点 数 博 弈",
	"timing": "时 机 对 决", "tug": "拔 河 对 决",
}
const MG_PROMPTS := {
	"rps": "选择你的出拳", "dice": "选一个点数，越接近开奖点数越强",
	"timing": "指针进入金区时按下「停」", "tug": "3 秒内快速点击",
}
const MG_OPTIONS := {
	"rps": ["石头", "剪刀", "布"],
	"dice": ["1", "2", "3", "4", "5", "6"],
}

var _root: Control
var _log_panel: PanelContainer
var _log_label: Label
var _log_button: Button
var _menu_panel: PanelContainer
var _menu_button: Button
var _menu_ring: Panel
var _menu_open := false
## 场景规则提示：菜单按钮右侧一行（仅对局中且开启规则时显示）
var _rule_hint: PanelContainer
var _rule_label: Label
var _rule_text := ""
var _game_visible := false
var _skill_panel: PanelContainer
var _skill_btn: Button
var _skill_sub: Label
var _skill_handle: Button
var _skill_tween: Tween
var _skill_open := true
var _skill_used_shown := false
const SKILL_W := 260.0
const SKILL_LEFT := 26.0
const SKILL_BOTTOM := -216.0   # 走子列表顶边 -206，再高 10 像素
const SKILL_H := 66.0
var _sound_on := true
var _sound_button: Button
var _music_on := true
var _music_button: Button
## 战斗语音语言：zh 普通话 / yue 粤语
var _voice_lang := "zh"
var _voice_button: Button
## 棋子外观系列：guofeng 国风 / clay 黏土 Q 版
var _piece_series := "guofeng"
## 画质档位（角色贴图边长）：auto / hd / std
var _piece_quality := "auto"
var _applying_prefs := false
var _theme_row: GridContainer
var _theme_btns: Array = []
var _team_chips: Array = []
var _teams_slide: Control
var _teams_open := false
var _teams_tween: Tween
var _teams_open_y := 34.0
var _turn_bar: PanelContainer
var _turn_bar_label: Label
var _turn_bar_ms := 0
var _card_buttons: Array = []
var _card_labels: Array = []
var _card_ids: Array = ["", "", "", ""]
var _card_bar: Control
var _items_panel: PanelContainer
var _items_handle: Button
var _items_tween: Tween
var _items_open := true
var _items_w := 320.0
var _items_edge := -34.0
var _pick_panel: PanelContainer
var _pick_box: VBoxContainer
var _pick_hint: Label
var _pick_visible := true
var _pick_toggle: Button
var _last_options: Array = []
var _last_hint := "选择一枚棋子"
var _roulette_overlay: Control
var _roulette_wheel: Wheel
var _roulette_title: Label
var _roulette_sub: Label
var _roulette_result: Label
var _roulette_spin_btn: Button
var _roulette_segments: Array = []
var _roulette_spinning := false
var _roulette_hide_pending := false
var _roulette_tween: Tween
var _board_cells := 40
var _board_buttons: Array = []
var _char_styles: Array = [0, 1, 2, 3]
var _char_buttons: Array = []
var _char_team_buttons: Array = []
var _char_team := 0
## 当前角色页：guofeng / clay
var _char_series := "guofeng"
var _char_series_buttons: Array = []
var _char_grid: GridContainer
var _char_sel_label: Label
## 右侧角色预览（SubViewport 实时渲染）
var _preview_viewport: SubViewport
var _preview_stage: Node3D
var _preview_model: Node3D
var _preview_name: Label
var _preview_drag := false
var _start_overlay: Control
var _win_overlay: Control
var _win_title: Label
var _win_sub: Label
var _win_card: PanelContainer
var _win_rays: Control
var _win_tween: Tween
var _win_stats: Label
var _event_overlay: Control
var _event_card: PanelContainer
var _event_title: Label
var _event_desc: Label
var _event_tween: Tween
var _toast: PanelContainer
var _toast_title: Label
var _toast_desc: Label
var _toast_tween: Tween
var _cast_bar: PanelContainer
var _cast_chip: ColorRect
var _cast_left: Label
var _cast_right: Label
var _cast_effect: Label
var _cast_tween: Tween
var _cast_base_top := 32.0
var _cast_base_bottom := 88.0
var _flash: ColorRect
var _gesture: Label
var _turn_text := "准备开始"
var _turn_short := "准备开始"
var _turn_color := GOLD
var _hint_override := ""
var _mode := 0
var _level := 1
var _theme_id := "dusk"
var _theme_locked := false
var _theme_title_label: Label
var _settings_theme_btns: Array = []
var _mode_buttons: Array = []
var _level_buttons: Array = []
var _start_theme_buttons: Array = []
var _start_tab_buttons: Array = []
var _start_tab_panels: Array = []
var _safe := Vector4.ZERO
var _game_nodes: Array = []
var _home_overlay: Control
var _load_overlay: Control
var _saves_box: VBoxContainer
var _load_hint: Label
var _settings_overlay: Control
var _help_overlay: Control
var _help_scroll: ScrollContainer
var _s_sound_button: Button
var _s_music_button: Button
var _s_voice_button: Button
var _s_series_button: Button
var _s_quality_button: Button
var _s_quality_tip: Label
var _s_pick_button: Button
var _s_items_button: Button
var _lan_overlay: Control
var _lan_status: Label
var _lan_rooms_box: VBoxContainer
var _lan_host_info: Label
var _lan_host_btn: Button
var _lan_leave_btn: Button
var _lan_ip_edit: LineEdit
var _lan_room_edit: LineEdit
var _lan_name_edit: LineEdit
var _lan_host_box: PanelContainer
var _lan_browse: VBoxContainer
var _lan_lobby_panel: PanelContainer
var _lan_room_label: Label
var _lan_seats_box: VBoxContainer
var _lan_start_btn: Button
var _lan_ready_btn: Button
var _lan_player_name := "骑士"
var _lan_my_seat := -1
var _lan_is_host := false
var _lan_in_room := false
var _save_overlay: Control
var _save_box: VBoxContainer
var _save_hint: Label
var _save_confirm_slot := -1
var _save_confirm_until := 0
var _save_confirm_btn: Button = null
var _s_duel_button: Button = null
var _s_rules_button: Button = null
var _duel_on := false
var _rules_on := true
var _duel_overlay: Control
var _duel_title: Label
var _duel_sub: Label
var _duel_result: Label
var _duel_bar: ProgressBar
var _duel_buttons: Array = []
var _duel_row: HBoxContainer
var _duel_track: Control
var _duel_marker: ColorRect
var _duel_tap_btn: Button
var _duel_taps := 0
var _duel_game_id := "rps"
var _duel_seconds := 5.0
var _duel_sweep := 0.0
var _duel_token := 0
var _duel_locked := true
var _duel_pick_value := -1
var _duel_defending := false
var _duel_tween: Tween
## 更新检查（小对话框，不做全屏强制）
var _s_update_button: Button = null
var _s_update_check_btn: Button = null
var _s_tab_buttons: Array = []
var _s_tab_panels: Array = []
var _update_on := true
var _update_version_label: Label = null
var _update_status_label: Label = null
var _update_overlay: Control = null
var _update_title: Label = null
var _update_body: Label = null
var _update_download_btn: Button = null
var _update_browser_btn: Button = null
var _update_retry_btn: Button = null

var _confirm_overlay: Control
var _confirm_title: Label
var _confirm_desc: Label
var _confirm_action_id := ""


func _ready() -> void:
	layer = 10
	_safe = _safe_insets()

	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_vignette()
	_build_flash()
	_build_menu()
	_build_teams()
	_build_log()
	_build_cards()
	_build_pick()
	_build_roulette()
	_build_toast()
	_build_cast_bar()
	_build_skill()
	_build_event()
	_build_gesture()
	_build_start()
	_build_win()
	_build_duel()
	_build_home()
	_build_load()
	_build_save()
	_build_settings()
	_build_help()
	_build_lan()
	_build_update_dialog()
	_build_confirm()


# ---------------------------------------------------------------- 基础样式

func _flat(bg: Color, radius := 14, border := Color(1, 1, 1, 0.07), bw := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.border_width_left = bw
	s.border_width_top = bw
	s.border_width_right = bw
	s.border_width_bottom = bw
	s.border_color = border
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 12
	s.shadow_offset = Vector2(0, 6)
	return s


func _btn_style(bg: Color, border: Color, radius := 12) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.corner_radius_top_left = radius
	s.corner_radius_top_right = radius
	s.corner_radius_bottom_left = radius
	s.corner_radius_bottom_right = radius
	s.border_width_left = 1
	s.border_width_top = 1
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.border_color = border
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


func _label(text: String, size: int, color := TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _btn(text: String, size: Vector2, font_size := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size
	b.add_theme_font_size_override("font_size", font_size)
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.1)))
	b.add_theme_stylebox_override("hover", _btn_style(Color(1, 1, 1, 0.14), GOLD))
	b.add_theme_stylebox_override("pressed", _btn_style(Color(1, 1, 1, 0.2), GOLD))
	b.add_theme_stylebox_override("disabled", _btn_style(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.05)))
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	return b


func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _safe_insets() -> Vector4:
	var win := DisplayServer.window_get_size()
	if win.x <= 0 or win.y <= 0:
		return Vector4.ZERO
	var sa := DisplayServer.get_display_safe_area()
	if sa.size.x <= 0 or sa.size.y <= 0:
		return Vector4.ZERO
	var scale := 1280.0 / float(win.x)
	var left := maxf(0.0, float(sa.position.x) * scale)
	var top := maxf(0.0, float(sa.position.y) * scale)
	var right := maxf(0.0, float(win.x - sa.position.x - sa.size.x) * scale)
	var bottom := maxf(0.0, float(win.y - sa.position.y - sa.size.y) * scale)
	# 横屏支持 180° 翻转：左右避让取同一值，两个方向下 HUD 位置保持一致，
	# 避免翻转后左侧按钮压到灵动岛/挖孔、右侧按钮悬空
	var side := maxf(left, right)
	return Vector4(side, top, side, bottom)


func _build_vignette() -> void:
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float strength = 0.40;
void fragment() {
	vec2 uv = UV - vec2(0.5);
	float d = length(uv * vec2(1.0, 0.82));
	float v = smoothstep(0.32, 0.95, d);
	COLOR = vec4(0.015, 0.022, 0.045, v * strength);
}
"""
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = sh
	rect.material = mat
	_root.add_child(rect)


func _build_flash() -> void:
	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0.0)
	_root.add_child(_flash)


# ---------------------------------------------------------------- 左上角控制台

func _build_menu() -> void:
	_menu_ring = Panel.new()
	_menu_ring.position = Vector2(20.0 + _safe.x, 16.0 + _safe.y)
	_menu_ring.size = Vector2(66, 66)
	_menu_ring.pivot_offset = Vector2(33, 33)
	_menu_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(0, 0, 0, 0)
	rs.corner_radius_top_left = 33
	rs.corner_radius_top_right = 33
	rs.corner_radius_bottom_left = 33
	rs.corner_radius_bottom_right = 33
	rs.border_width_left = 2
	rs.border_width_top = 2
	rs.border_width_right = 2
	rs.border_width_bottom = 2
	rs.border_color = GOLD
	_menu_ring.add_theme_stylebox_override("panel", rs)
	_root.add_child(_menu_ring)
	_game_nodes.append(_menu_ring)

	var pulse := create_tween()
	pulse.set_loops()
	pulse.tween_property(_menu_ring, "scale", Vector2(1.38, 1.38), 1.5).set_trans(Tween.TRANS_SINE)
	pulse.parallel().tween_property(_menu_ring, "modulate:a", 0.0, 1.5)
	pulse.tween_property(_menu_ring, "scale", Vector2.ONE, 0.01)
	pulse.tween_property(_menu_ring, "modulate:a", 0.7, 0.01)

	_menu_button = _btn("≡", Vector2(54, 54), 26)
	_menu_button.position = Vector2(26.0 + _safe.x, 22.0 + _safe.y)
	_menu_button.add_theme_stylebox_override("normal", _btn_style(Color(0.05, 0.07, 0.11, 0.88), GOLD, 16))
	_menu_button.add_theme_stylebox_override("hover", _btn_style(Color(0.12, 0.10, 0.06, 0.95), GOLD, 16))
	_menu_button.add_theme_color_override("font_color", GOLD)
	_menu_button.pressed.connect(_toggle_menu)
	_root.add_child(_menu_button)
	_game_nodes.append(_menu_button)

	# 场景规则提示：菜单按钮右侧的细条，克制配色，贴顶不压棋盘
	_rule_hint = PanelContainer.new()
	var rstyle := StyleBoxFlat.new()
	rstyle.bg_color = Color(0.03, 0.045, 0.07, 0.58)
	rstyle.corner_radius_top_left = 12
	rstyle.corner_radius_top_right = 12
	rstyle.corner_radius_bottom_left = 12
	rstyle.corner_radius_bottom_right = 12
	rstyle.border_width_left = 1
	rstyle.border_width_top = 1
	rstyle.border_width_right = 1
	rstyle.border_width_bottom = 1
	rstyle.border_color = Color(1, 1, 1, 0.10)
	rstyle.content_margin_left = 10
	rstyle.content_margin_right = 12
	rstyle.content_margin_top = 4
	rstyle.content_margin_bottom = 4
	_rule_hint.add_theme_stylebox_override("panel", rstyle)
	_rule_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule_hint.visible = false
	var ra := HBoxContainer.new()
	ra.add_theme_constant_override("separation", 6)
	ra.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rule_hint.add_child(ra)
	var rtag := _label("规则", 11, GOLD)
	rtag.modulate.a = 0.78
	ra.add_child(rtag)
	_rule_label = _label("", 12, Color(0.90, 0.93, 0.98, 0.86))
	_rule_label.clip_text = true
	_rule_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rule_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ra.add_child(_rule_label)
	_root.add_child(_rule_hint)
	_game_nodes.append(_rule_hint)
	_layout_rule_hint()
	if not get_viewport().size_changed.is_connected(_layout_rule_hint):
		get_viewport().size_changed.connect(_layout_rule_hint)

	_menu_panel = PanelContainer.new()
	_menu_panel.add_theme_stylebox_override("panel", _flat(Color(0.035, 0.05, 0.085, 0.94), 18, Color(1, 1, 1, 0.12)))
	_menu_panel.position = Vector2(24.0 + _safe.x, 86.0 + _safe.y)
	_menu_panel.custom_minimum_size = Vector2(246, 0)
	_menu_panel.visible = false
	# 控制台置顶：避免被走子列表 / 技能条 / 状态条等后建面板遮挡
	_menu_panel.z_index = 60
	_root.add_child(_menu_panel)
	_game_nodes.append(_menu_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 7)
	_menu_panel.add_child(vb)
	vb.add_child(_label("控 制 台", 12, Color(1, 1, 1, 0.42)))

	var close := _btn("继续对局", Vector2(0, 36), 14)
	close.pressed.connect(_toggle_menu)
	vb.add_child(close)

	var save_btn := _btn("保存进度", Vector2(0, 36), 14)
	save_btn.pressed.connect(func():
		_toggle_menu()
		save_pressed.emit())
	vb.add_child(save_btn)

	var restart := _btn("重新开始", Vector2(0, 36), 14)
	restart.pressed.connect(func():
		_toggle_menu()
		show_confirm("重新开始？", "当前对局进度会丢失，确定重新开始吗？", "restart"))
	vb.add_child(restart)

	var home := _btn("返回主菜单", Vector2(0, 36), 14)
	home.pressed.connect(func():
		_toggle_menu()
		show_confirm("返回主菜单？", "当前对局进度会丢失，确定退出吗？", "home"))
	vb.add_child(home)

	_sound_button = _btn("音效：开", Vector2(0, 36), 14)
	_sound_button.pressed.connect(_toggle_sound)
	vb.add_child(_sound_button)

	_music_button = _btn("主题音乐：开", Vector2(0, 36), 14)
	_music_button.pressed.connect(_toggle_music)
	vb.add_child(_music_button)

	_voice_button = _btn("语音：普通话", Vector2(0, 36), 14)
	_voice_button.pressed.connect(_toggle_voice_lang)
	vb.add_child(_voice_button)

	_pick_toggle = _btn("走子列表：开", Vector2(0, 36), 14)
	_pick_toggle.pressed.connect(_toggle_pick_visible)
	vb.add_child(_pick_toggle)

	vb.add_child(_spacer(4))
	var theme_title: Label = _label("棋盘主题", 12, Color(1, 1, 1, 0.42))
	_theme_title_label = theme_title
	vb.add_child(theme_title)
	_theme_row = GridContainer.new()
	_theme_row.columns = 4
	_theme_row.add_theme_constant_override("h_separation", 5)
	_theme_row.add_theme_constant_override("v_separation", 5)
	vb.add_child(_theme_row)
	for i in THEME_IDS.size():
		var b := _btn(THEME_SHORT[i], Vector2(0, 32), 13)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid: String = THEME_IDS[i]
		b.pressed.connect(func(): _pick_theme(tid))
		_theme_row.add_child(b)
		_theme_btns.append(b)
	_paint_theme_btns()


func _toggle_menu() -> void:
	_menu_open = not _menu_open
	_menu_panel.visible = _menu_open
	_menu_button.text = "✕" if _menu_open else "≡"


## 菜单按钮右侧的规则提示：传空串即隐藏（规则关闭 / 未开局）
func set_rule_hint(text: String) -> void:
	if _rule_label == null:
		return
	_rule_text = text.strip_edges()
	_rule_label.text = _rule_text
	_rule_hint.visible = _game_visible and _rule_text != ""


func _layout_rule_hint() -> void:
	if _rule_hint == null:
		return
	var vw := get_viewport().get_visible_rect().size.x
	_rule_hint.position = Vector2(26.0 + _safe.x + 54.0 + 10.0, 32.0 + _safe.y)
	_rule_hint.size = Vector2(clampf(vw * 0.40, 190.0, 430.0), 32.0)


func _toggle_sound() -> void:
	set_sound(not _sound_on)
	sound_toggled.emit(_sound_on)
	if not _applying_prefs:
		prefs_changed.emit()


func _toggle_music() -> void:
	set_music(not _music_on)
	music_toggled.emit(_music_on)
	if not _applying_prefs:
		prefs_changed.emit()


func _toggle_voice_lang() -> void:
	set_voice_lang("yue" if _voice_lang == "zh" else "zh")
	voice_lang_changed.emit(_voice_lang)
	if not _applying_prefs:
		prefs_changed.emit()


func _toggle_piece_series() -> void:
	set_piece_series("clay" if _piece_series == "guofeng" else "guofeng")
	piece_series_changed.emit(_piece_series)
	if not _applying_prefs:
		prefs_changed.emit()


func _toggle_quality() -> void:
	var idx := Arena.QUALITY_MODES.find(_piece_quality)
	set_quality(String(Arena.QUALITY_MODES[(idx + 1) % Arena.QUALITY_MODES.size()]))
	quality_changed.emit(_piece_quality)
	if not _applying_prefs:
		prefs_changed.emit()


func _toggle_pick_visible() -> void:
	_pick_visible = not _pick_visible
	_pick_toggle.text = "走子列表：开" if _pick_visible else "走子列表：关"
	if _s_pick_button != null:
		_s_pick_button.text = _pick_toggle.text
	if not _pick_visible:
		_pick_panel.visible = false
	elif not _last_options.is_empty():
		_pick_panel.visible = true
	if not _applying_prefs:
		prefs_changed.emit()


func _toggle_duel() -> void:
	_duel_on = not _duel_on
	_paint_duel_button()
	duel_toggled.emit(_duel_on)
	if not _applying_prefs:
		prefs_changed.emit()


func _paint_duel_button() -> void:
	if _s_duel_button != null:
		_s_duel_button.text = "吃棋对决：开" if _duel_on else "吃棋对决：关"


func _toggle_rules() -> void:
	_rules_on = not _rules_on
	_paint_rules_button()
	rules_toggled.emit(_rules_on)
	if not _applying_prefs:
		prefs_changed.emit()


func _paint_rules_button() -> void:
	if _s_rules_button != null:
		_s_rules_button.text = "场景规则：开" if _rules_on else "场景规则：关"


func _pick_theme(id: String) -> void:
	if _theme_locked:
		return
	_theme_id = id
	_paint_theme_btns()
	theme_selected.emit(id)
	if not _applying_prefs:
		prefs_changed.emit()


## 外部同步当前场景（客机跟随房主）：只刷新高亮，不发信号
func set_theme_id(id: String) -> void:
	_theme_id = id
	_paint_theme_btns()
	_paint_choice(_start_theme_buttons, THEME_IDS.find(id))


## 房主权威：客机禁用所有换场景入口
func set_theme_locked(locked: bool) -> void:
	_theme_locked = locked
	for b in _theme_btns:
		(b as Button).disabled = locked
	for b in _start_theme_buttons:
		(b as Button).disabled = locked
	for b in _settings_theme_btns:
		(b as Button).disabled = locked
	if _theme_title_label != null:
		_theme_title_label.text = "棋盘主题（房主决定）" if locked else "棋盘主题"


func _paint_theme_btns() -> void:
	for i in _theme_btns.size():
		var b: Button = _theme_btns[i]
		if THEME_IDS[i] == _theme_id:
			b.add_theme_stylebox_override("normal", _btn_style(Color(0.55, 0.42, 0.22, 0.7), GOLD))
			b.add_theme_color_override("font_color", Color("ffe6b8"))
		else:
			b.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.1)))
			b.add_theme_color_override("font_color", TEXT)


# ---------------------------------------------------------------- 顶部记分牌

## 记分牌默认向上贴边收起，只露出「当前回合」细条；点细条展开 / 收起
func _build_teams() -> void:
	_teams_open_y = 34.0 + _safe.y

	_turn_bar = PanelContainer.new()
	_turn_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_turn_bar.offset_left = -96.0
	_turn_bar.offset_right = 96.0
	_turn_bar.offset_top = 0.0 + _safe.y
	_turn_bar.offset_bottom = 28.0 + _safe.y
	_turn_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_turn_bar.gui_input.connect(_on_turn_bar_input)
	_root.add_child(_turn_bar)
	_game_nodes.append(_turn_bar)

	_turn_bar_label = _label("准备开始  ▾", 13, GOLD)
	_turn_bar_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_bar_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_turn_bar.add_child(_turn_bar_label)

	_teams_slide = Control.new()
	_teams_slide.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_teams_slide.offset_left = -280.0
	_teams_slide.offset_right = 280.0
	_teams_slide.offset_top = _teams_open_y
	_teams_slide.offset_bottom = _teams_open_y + TEAMS_ROW_H
	_teams_slide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_teams_slide)
	_game_nodes.append(_teams_slide)

	var holder := HBoxContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.alignment = BoxContainer.ALIGNMENT_CENTER
	holder.add_theme_constant_override("separation", 8)
	_teams_slide.add_child(holder)

	for t in 4:
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", _flat(Color(0.035, 0.05, 0.085, 0.7), 14))
		chip.custom_minimum_size = Vector2(126, 0)
		holder.add_child(chip)
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 1)
		chip.add_child(vb)
		var name_l := _label("队伍", 15, TEXT)
		vb.add_child(name_l)
		var info_l := _label("0/4", 11, DIM)
		vb.add_child(info_l)
		_team_chips.append({"panel": chip, "name": name_l, "info": info_l})

	_set_teams_open(false, false)
	_paint_turn_bar()


func _set_teams_open(open: bool, animate := true) -> void:
	_teams_open = open
	_paint_turn_bar()
	if _teams_slide == null:
		return
	var target_y := _teams_open_y if open else -TEAMS_ROW_H - 4.0
	if _teams_tween and _teams_tween.is_valid():
		_teams_tween.kill()
	if not animate:
		_teams_slide.offset_top = target_y
		_teams_slide.offset_bottom = target_y + TEAMS_ROW_H
		return
	_teams_tween = create_tween()
	_teams_tween.set_parallel(true)
	_teams_tween.tween_property(_teams_slide, "offset_top", target_y, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_teams_tween.tween_property(_teams_slide, "offset_bottom", target_y + TEAMS_ROW_H, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_turn_bar_input(event: InputEvent) -> void:
	var pressed := false
	if event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		pressed = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if not pressed:
		return
	# 触摸与鼠标模拟事件可能重复触发，做一次节流
	var now := Time.get_ticks_msec()
	if now - _turn_bar_ms < 250:
		return
	_turn_bar_ms = now
	_set_teams_open(not _teams_open)


func _paint_turn_bar() -> void:
	if _turn_bar == null or _turn_bar_label == null:
		return
	var arrow := "▴" if _teams_open else "▾"
	_turn_bar_label.text = "%s  %s" % [_turn_short, arrow]
	_turn_bar_label.add_theme_color_override("font_color", _turn_color)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.035, 0.05, 0.085, 0.88)
	s.corner_radius_top_left = 0
	s.corner_radius_top_right = 0
	s.corner_radius_bottom_left = 12
	s.corner_radius_bottom_right = 12
	s.border_width_left = 1
	s.border_width_top = 0
	s.border_width_right = 1
	s.border_width_bottom = 1
	s.border_color = Color(_turn_color.r, _turn_color.g, _turn_color.b, 0.45)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 2
	s.content_margin_bottom = 2
	_turn_bar.add_theme_stylebox_override("panel", s)


# ---------------------------------------------------------------- 右上角战报

func _build_log() -> void:
	_log_button = _btn("战 报 ▾", Vector2(104, 38), 13)
	_log_button.anchor_left = 1.0
	_log_button.anchor_right = 1.0
	_log_button.offset_left = -126.0 - _safe.z
	_log_button.offset_right = -22.0 - _safe.z
	_log_button.offset_top = 22.0 + _safe.y
	_log_button.offset_bottom = 60.0 + _safe.y
	_log_button.pressed.connect(_toggle_log)
	_root.add_child(_log_button)
	_game_nodes.append(_log_button)

	_log_panel = PanelContainer.new()
	_log_panel.add_theme_stylebox_override("panel", _flat(Color(0.03, 0.045, 0.075, 0.9), 16, Color(1, 1, 1, 0.08)))
	_log_panel.anchor_left = 1.0
	_log_panel.anchor_right = 1.0
	_log_panel.offset_left = -352.0 - _safe.z
	_log_panel.offset_right = -22.0 - _safe.z
	_log_panel.offset_top = 68.0 + _safe.y
	_log_panel.offset_bottom = 250.0 + _safe.y
	_log_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_log_panel.visible = false
	_root.add_child(_log_panel)
	_game_nodes.append(_log_panel)

	_log_label = _label("", 13, Color(0.85, 0.9, 1.0, 0.88))
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.custom_minimum_size = Vector2(296, 0)
	_log_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_log_panel.add_child(_log_label)


func _toggle_log() -> void:
	_log_panel.visible = not _log_panel.visible
	_log_button.text = "战 报 ▴" if _log_panel.visible else "战 报 ▾"


# ---------------------------------------------------------------- 右下角道具抽屉

## 道具栏做成贴右边缘的抽屉：默认展开，点把手向右收起，再点滑出
func _build_cards() -> void:
	_items_panel = PanelContainer.new()
	_items_panel.anchor_left = 1.0
	_items_panel.anchor_top = 1.0
	_items_panel.anchor_right = 1.0
	_items_panel.anchor_bottom = 1.0
	_items_panel.offset_left = _items_edge - _items_w - _safe.z
	_items_panel.offset_right = _items_edge - _safe.z
	_items_panel.offset_top = -108.0 - _safe.w
	_items_panel.offset_bottom = -16.0 - _safe.w
	# 只圆左侧两角：右侧贴着屏幕边缘，像从边上推出来的抽屉
	var ps := _flat(Color(0.035, 0.05, 0.085, 0.9), 18, Color(1, 1, 1, 0.1), 1)
	ps.corner_radius_top_right = 4
	ps.corner_radius_bottom_right = 4
	ps.content_margin_left = 12
	ps.content_margin_right = 12
	ps.content_margin_top = 7
	ps.content_margin_bottom = 7
	_items_panel.add_theme_stylebox_override("panel", ps)
	_root.add_child(_items_panel)
	_game_nodes.append(_items_panel)

	_card_bar = VBoxContainer.new()
	_card_bar.add_theme_constant_override("separation", 4)
	_card_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	_items_panel.add_child(_card_bar)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	_card_bar.add_child(head)
	var cap := _label("道 具", 11, Color(1, 1, 1, 0.5))
	cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(cap)
	var tip := _label("点卡使用", 10, Color(1, 1, 1, 0.3))
	head.add_child(tip)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.alignment = BoxContainer.ALIGNMENT_END
	_card_bar.add_child(row)

	for i in 4:
		var b := Button.new()
		b.custom_minimum_size = Vector2(78, 52)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.09), 14))
		b.add_theme_stylebox_override("hover", _btn_style(Color(1, 1, 1, 0.14), GOLD, 14))
		b.add_theme_stylebox_override("pressed", _btn_style(Color(1, 1, 1, 0.2), GOLD, 14))
		b.add_theme_stylebox_override("disabled", _btn_style(Color(1, 1, 1, 0.02), Color(1, 1, 1, 0.04), 14))
		b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.22))
		var idx := i
		b.pressed.connect(func(): card_pressed.emit(idx))
		row.add_child(b)

		var vb := VBoxContainer.new()
		vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_theme_constant_override("separation", 0)
		b.add_child(vb)
		var t1 := _label("空", 13, Color(1, 1, 1, 0.28))
		t1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(t1)
		var t2 := _label("", 9, Color(1, 1, 1, 0.42))
		t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(t2)
		_card_buttons.append(b)
		_card_labels.append([t1, t2])

	# 抽屉把手：始终贴在右边缘，在抽屉之上
	_items_handle = Button.new()
	_items_handle.anchor_left = 1.0
	_items_handle.anchor_right = 1.0
	_items_handle.anchor_top = 0.5
	_items_handle.anchor_bottom = 0.5
	_items_handle.offset_left = -30.0 - _safe.z
	_items_handle.offset_right = -5.0 - _safe.z
	_items_handle.offset_top = -56.0
	_items_handle.offset_bottom = 56.0
	_items_handle.focus_mode = Control.FOCUS_NONE
	_items_handle.add_theme_font_size_override("font_size", 12)
	var hs := _btn_style(Color(0.05, 0.072, 0.115, 0.92), Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 9)
	hs.corner_radius_top_right = 0
	hs.corner_radius_bottom_right = 0
	hs.content_margin_left = 2
	hs.content_margin_right = 2
	_items_handle.add_theme_stylebox_override("normal", hs)
	_items_handle.add_theme_stylebox_override("hover", _btn_style(Color(0.1, 0.085, 0.05, 0.95), GOLD, 9))
	_items_handle.add_theme_stylebox_override("pressed", _btn_style(Color(0.14, 0.11, 0.06, 0.98), GOLD, 9))
	_items_handle.add_theme_color_override("font_color", Color("ffe6b8"))
	_items_handle.pressed.connect(_toggle_items)
	_root.add_child(_items_handle)
	_game_nodes.append(_items_handle)

	_apply_items_position(false)


func _items_open_offset() -> Vector2:
	return Vector2(_items_edge - _items_w - _safe.z, _items_edge - _safe.z)


func _apply_items_position(animate: bool) -> void:
	if _items_panel == null:
		return
	var o := _items_open_offset()
	var target_left := o.x
	var target_right := o.y
	if not _items_open:
		# 收起：整体推到屏幕右侧外面，只在右边留一个把手
		target_left = 10.0 - _safe.z
		target_right = 10.0 - _safe.z + _items_w
	if _items_tween and _items_tween.is_valid():
		_items_tween.kill()
	if animate:
		_items_tween = create_tween()
		_items_tween.set_parallel(true)
		_items_tween.tween_property(_items_panel, "offset_left", target_left, 0.26) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_items_tween.tween_property(_items_panel, "offset_right", target_right, 0.26) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_items_panel.offset_left = target_left
		_items_panel.offset_right = target_right
	if _items_handle:
		_items_handle.text = ("▶" if _items_open else "◀") + "\n道\n具"


func _toggle_items() -> void:
	set_items_open(not _items_open)


func set_items_open(open: bool, animate := true) -> void:
	_items_open = open
	_apply_items_position(animate)
	if _s_items_button != null:
		_s_items_button.text = "道具面板：开" if open else "道具面板：关"
	if not _applying_prefs:
		prefs_changed.emit()


# ---------------------------------------------------------------- 选择面板

func _build_pick() -> void:
	_pick_panel = PanelContainer.new()
	_pick_panel.add_theme_stylebox_override("panel", _flat(Color(0.035, 0.05, 0.085, 0.92), 16, GOLD, 2))
	_pick_panel.anchor_left = 0.0
	_pick_panel.anchor_top = 1.0
	_pick_panel.anchor_bottom = 1.0
	_pick_panel.offset_left = 18.0 + _safe.x
	_pick_panel.offset_right = 250.0 + _safe.x
	_pick_panel.offset_top = -206.0
	_pick_panel.offset_bottom = -46.0
	_pick_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_pick_panel.custom_minimum_size = Vector2(232, 0)
	_pick_panel.visible = false
	_root.add_child(_pick_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_pick_panel.add_child(vb)
	_pick_hint = _label("选择一枚棋子", 12, Color(1, 1, 1, 0.6))
	_pick_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_pick_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pick_hint.custom_minimum_size = Vector2(204, 0)
	vb.add_child(_pick_hint)
	_pick_box = VBoxContainer.new()
	_pick_box.add_theme_constant_override("separation", 6)
	_pick_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	vb.add_child(_pick_box)


# ---------------------------------------------------------------- 俄罗斯轮盘

func _build_roulette() -> void:
	_roulette_overlay = Control.new()
	_roulette_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_roulette_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_roulette_overlay.visible = false
	_root.add_child(_roulette_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.012, 0.025, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_roulette_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roulette_overlay.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _flat(Color(0.035, 0.045, 0.08, 0.98), 26, GOLD, 3))
	card.custom_minimum_size = Vector2(460, 0)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	_roulette_title = _label("俄 罗 斯 轮 盘", 30, GOLD)
	_roulette_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_roulette_title)
	_roulette_sub = _label("命运之轮 · 掷出你的运气", 12, Color(1, 1, 1, 0.45))
	_roulette_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_roulette_sub)

	var wheel_holder := Control.new()
	wheel_holder.custom_minimum_size = Vector2(360, 360)
	wheel_holder.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	wheel_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(wheel_holder)

	_roulette_wheel = Wheel.new()
	_roulette_wheel.position = Vector2(10, 10)
	_roulette_wheel.size = Vector2(340, 340)
	_roulette_wheel.pivot_offset = Vector2(170, 170)
	_roulette_wheel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_holder.add_child(_roulette_wheel)

	var pointer := _label("▼", 30, Color("ffe0a0"))
	pointer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pointer.custom_minimum_size = Vector2(360, 0)
	pointer.position = Vector2(0, -10)
	pointer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wheel_holder.add_child(pointer)

	_roulette_result = _label("踩中空投点，转动命运之轮", 15, Color(0.9, 0.94, 1.0, 0.85))
	_roulette_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_roulette_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_roulette_result)

	_roulette_spin_btn = _btn("开 始 旋 转", Vector2(0, 52), 20)
	_roulette_spin_btn.add_theme_stylebox_override("normal", _btn_style(Color("c99a4e"), Color("f0cd8a"), 14))
	_roulette_spin_btn.add_theme_stylebox_override("hover", _btn_style(Color("e0b060"), Color("ffe0a0"), 14))
	_roulette_spin_btn.add_theme_stylebox_override("pressed", _btn_style(Color("b5863f"), Color("ffe0a0"), 14))
	_roulette_spin_btn.add_theme_color_override("font_color", Color("1a1206"))
	_roulette_spin_btn.pressed.connect(_request_spin)
	vb.add_child(_roulette_spin_btn)

	var hint := _label("轮盘是强制抽取：转到什么就拿什么", 11, Color(1, 1, 1, 0.38))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(hint)


## 显示轮盘：kind = "item"（道具轮盘） / "event"（事件轮盘）
## can_spin：轮到本机操作才为 true；否则只做展示，按钮禁用
func show_roulette(segments: Array, kind := "item", can_spin := true, actor_name := "") -> void:
	_roulette_segments = segments
	_roulette_spinning = false
	_roulette_hide_pending = false
	if kind == "event":
		_roulette_title.text = "命 运 事 件 轮 盘"
		_roulette_sub.text = "全屏事件 · 转到什么就发生什么"
	else:
		_roulette_title.text = "道 具 轮 盘"
		_roulette_sub.text = "随机道具 · 转到什么就拿到什么"
	_roulette_result.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0, 0.85))
	_roulette_spin_btn.disabled = not can_spin
	if can_spin:
		_roulette_result.text = "轮到你转动命运之轮"
	else:
		_roulette_result.text = "等待 %s 转动命运之轮…" % (actor_name if actor_name != "" else "对手")
	_roulette_wheel.labels.clear()
	_roulette_wheel.colors.clear()
	for s in segments:
		_roulette_wheel.labels.append(String(s.get("label", "?")))
		_roulette_wheel.colors.append(s.get("color", Color.WHITE))
	_roulette_wheel.rotation = 0.0
	_roulette_wheel.queue_redraw()
	_roulette_overlay.visible = true
	_roulette_overlay.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(_roulette_overlay, "modulate:a", 1.0, 0.18)
	_roulette_wheel.scale = Vector2(0.82, 0.82)
	var pop := create_tween()
	pop.tween_property(_roulette_wheel, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 外部（AI 回合 / 自动演示）调用；force 用于客机复现房主的结果
func spin_roulette(force := -1) -> void:
	_spin_roulette(force)


## 客机：等待房主点击，禁用本地按钮，避免各转各的
func lock_roulette(text := "等待对手转动轮盘…") -> void:
	_roulette_spin_btn.disabled = true
	_roulette_result.text = text


## 客机：隐藏必须等本轮旋转+亮相播完，否则会砍断刚起播的转盘
func request_hide_roulette() -> void:
	if _roulette_spinning:
		_roulette_hide_pending = true
		return
	hide_roulette()


func _request_spin() -> void:
	if _roulette_spinning or not _roulette_overlay.visible:
		return
	if _roulette_spin_btn.disabled:
		return
	roulette_spin_request.emit()


func hide_roulette() -> void:
	var was_spinning := _roulette_spinning
	_roulette_spinning = false
	_roulette_hide_pending = false
	if _roulette_tween and _roulette_tween.is_valid():
		_roulette_tween.kill()
	_roulette_overlay.visible = false
	# 若在旋转途中被关闭（例如重开对局），通知等待方结束本次抽取，避免协程永久挂起
	if was_spinning:
		roulette_done.emit(-1)


func _spin_roulette(force := -1) -> void:
	if _roulette_spinning or _roulette_segments.is_empty():
		return
	_roulette_spinning = true
	_roulette_spin_btn.disabled = true
	_roulette_result.text = "命运之轮转动中…"
	_roulette_result.add_theme_color_override("font_color", GOLD)
	var n := _roulette_segments.size()
	var seg := TAU / float(n)
	var idx := randi() % n
	if force >= 0:
		idx = clampi(force, 0, n - 1)
	var jitter := randf_range(-seg * 0.3, seg * 0.3)
	var target: float = -(float(idx) * seg + seg * 0.5) + jitter
	while target < _roulette_wheel.rotation + TAU * 4.0:
		target += TAU
	var ticks := create_tween()
	for k in 22:
		ticks.tween_callback(func(): roulette_tick.emit())
		ticks.tween_interval(0.055 + 0.008 * float(k))
	_roulette_tween = create_tween()
	_roulette_tween.tween_property(_roulette_wheel, "rotation", target, 2.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_roulette_tween.tween_callback(func(): _roulette_reveal(idx))


func _roulette_reveal(idx: int) -> void:
	_roulette_spinning = false
	if idx < 0 or idx >= _roulette_segments.size():
		hide_roulette()
		return
	var s: Dictionary = _roulette_segments[idx]
	var col: Color = s.get("color", GOLD)
	_roulette_result.text = "▶  %s  ◀" % s.get("label", "?")
	_roulette_result.add_theme_color_override("font_color", col.lightened(0.2))
	var pop := create_tween()
	_roulette_result.scale = Vector2(1.3, 1.3)
	pop.tween_property(_roulette_result, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(0.8).timeout
	roulette_done.emit(idx)
	if _roulette_hide_pending:
		_roulette_hide_pending = false
		hide_roulette()


# ---------------------------------------------------------------- 播报 / 事件

func _build_toast() -> void:
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	holder.offset_top = 86.0 + _safe.y
	holder.offset_bottom = 190.0 + _safe.y
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(holder)

	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.94), 20, GOLD, 3))
	_toast.custom_minimum_size = Vector2(420, 0)
	_toast.modulate.a = 0.0
	# 播报只是装饰层：透明时也不能拦截点击，否则顶部居中的 420×~84 矩形会吃掉骰子点击
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_toast)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.add_child(vb)
	_toast_title = _label("道具", 30, GOLD)
	_toast_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_toast_title)
	_toast_desc = _label("", 14, Color(0.9, 0.94, 1.0, 0.85))
	_toast_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_toast_desc)


## 退出/重开二次确认框：Esc、安卓返回与菜单按钮都走到这里
func _build_confirm() -> void:
	_confirm_overlay = Control.new()
	_confirm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.visible = false
	_root.add_child(_confirm_overlay)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.01, 0.015, 0.03, 0.66)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_confirm_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_confirm_overlay.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _flat(Color(0.035, 0.05, 0.085, 0.97), 20, GOLD, 2))
	card.custom_minimum_size = Vector2(440, 0)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_confirm_title = _label("确认", 20, GOLD)
	_confirm_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_confirm_title)

	var desc_h := CenterContainer.new()
	desc_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(desc_h)
	_confirm_desc = _label("", 13, Color(0.9, 0.94, 1.0, 0.82))
	_confirm_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm_desc.custom_minimum_size = Vector2(380, 0)
	_confirm_desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	desc_h.add_child(_confirm_desc)

	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_CENTER
	hb.add_theme_constant_override("separation", 14)
	vb.add_child(hb)

	var cancel := _btn("继续对局", Vector2(160, 42), 15)
	cancel.pressed.connect(hide_confirm)
	hb.add_child(cancel)

	var ok := _btn("确认", Vector2(160, 42), 15)
	ok.add_theme_stylebox_override("normal", _btn_style(Color(0.34, 0.10, 0.10, 0.94), Color(1, 1, 1, 0.18)))
	ok.add_theme_stylebox_override("hover", _btn_style(Color(0.46, 0.14, 0.14, 0.98), GOLD))
	ok.pressed.connect(func():
		var act := _confirm_action_id
		hide_confirm()
		confirm_action.emit(act))
	hb.add_child(ok)


func show_confirm(title: String, desc: String, action: String) -> void:
	if _confirm_overlay == null:
		return
	_confirm_action_id = action
	_confirm_title.text = title
	_confirm_desc.text = desc
	_confirm_overlay.visible = true


func hide_confirm() -> void:
	if _confirm_overlay != null:
		_confirm_overlay.visible = false


func is_confirm_open() -> bool:
	return _confirm_overlay != null and _confirm_overlay.visible


## 道具施放条：顶部居中、队伍状态栏下方，左侧队伍色块 + 施法者，右侧目标，第二行结果
func _build_cast_bar() -> void:
	_cast_base_top = 32.0 + _safe.y
	_cast_base_bottom = _cast_base_top + 56.0
	_cast_bar = PanelContainer.new()
	_cast_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_cast_bar.offset_left = -300.0
	_cast_bar.offset_right = 300.0
	_cast_bar.offset_top = _cast_base_top
	_cast_bar.offset_bottom = _cast_base_bottom
	_cast_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast_bar.modulate.a = 0.0
	_cast_bar.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.92), 14, GOLD, 2))
	_root.add_child(_cast_bar)
	_game_nodes.append(_cast_bar)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 1)
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cast_bar.add_child(vb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(hb)

	_cast_chip = ColorRect.new()
	_cast_chip.custom_minimum_size = Vector2(6, 28)
	_cast_chip.color = CAST_TEAM_COLORS[0]
	_cast_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_cast_chip)

	_cast_left = _label("", 16, Color(1, 1, 1, 0.96))
	_cast_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_cast_left)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(spacer)

	_cast_right = _label("", 14, Color(0.86, 0.92, 1.0, 0.92))
	_cast_right.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_cast_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(_cast_right)

	_cast_effect = _label("", 13, GOLD)
	_cast_effect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(_cast_effect)


## 左下职业技能条：职业 · 主动技能 + 被动说明，客机同样可见可点（只发 intent）
## 抽屉式：默认展开，可点左侧把手收起；收起后整体滑出屏幕，不挡棋盘
func _build_skill() -> void:
	_skill_panel = PanelContainer.new()
	_skill_panel.anchor_top = 1.0
	_skill_panel.anchor_bottom = 1.0
	_skill_panel.offset_left = SKILL_LEFT + _safe.x
	_skill_panel.offset_right = SKILL_LEFT + SKILL_W + _safe.x
	_skill_panel.offset_top = SKILL_BOTTOM - SKILL_H
	_skill_panel.offset_bottom = SKILL_BOTTOM
	# 只圆右侧两角：左侧贴屏幕边，像从边上拉出来的抽屉
	var ps := _flat(Color(0.035, 0.05, 0.085, 0.86), 14, GOLD, 1)
	ps.corner_radius_top_left = 4
	ps.corner_radius_bottom_left = 4
	_skill_panel.add_theme_stylebox_override("panel", ps)
	_root.add_child(_skill_panel)
	_game_nodes.append(_skill_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	_skill_panel.add_child(vb)

	_skill_btn = Button.new()
	_skill_btn.flat = true
	_skill_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_skill_btn.add_theme_font_size_override("font_size", 16)
	_skill_btn.add_theme_color_override("font_color", GOLD)
	_skill_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	_skill_btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	_skill_btn.add_theme_stylebox_override("normal", _flat(Color(0, 0, 0, 0), 10))
	_skill_btn.add_theme_stylebox_override("hover", _flat(Color(1, 1, 1, 0.08), 10))
	_skill_btn.add_theme_stylebox_override("pressed", _flat(Color(1, 1, 1, 0.16), 10))
	_skill_btn.add_theme_stylebox_override("disabled", _flat(Color(0, 0, 0, 0), 10))
	_skill_btn.pressed.connect(func(): skill_pressed.emit())
	vb.add_child(_skill_btn)

	_skill_sub = _label("", 11, Color(1, 1, 1, 0.55))
	_skill_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_skill_sub)

	# 抽屉把手：始终贴在左边缘，收起后靠它拉出来
	_skill_handle = Button.new()
	_skill_handle.anchor_top = 1.0
	_skill_handle.anchor_bottom = 1.0
	_skill_handle.offset_left = 0.0 + _safe.x
	_skill_handle.offset_right = 30.0 + _safe.x
	_skill_handle.offset_top = SKILL_BOTTOM - SKILL_H + 5.0
	_skill_handle.offset_bottom = SKILL_BOTTOM - 5.0
	_skill_handle.focus_mode = Control.FOCUS_NONE
	_skill_handle.add_theme_font_size_override("font_size", 12)
	var hs := _btn_style(Color(0.05, 0.072, 0.115, 0.92), Color(GOLD.r, GOLD.g, GOLD.b, 0.55), 9)
	hs.corner_radius_top_left = 0
	hs.corner_radius_bottom_left = 0
	hs.content_margin_left = 2
	hs.content_margin_right = 2
	_skill_handle.add_theme_stylebox_override("normal", hs)
	_skill_handle.add_theme_stylebox_override("hover", _btn_style(Color(0.1, 0.085, 0.05, 0.95), GOLD, 9))
	_skill_handle.add_theme_stylebox_override("pressed", _btn_style(Color(0.14, 0.11, 0.06, 0.98), GOLD, 9))
	_skill_handle.add_theme_color_override("font_color", Color("ffe6b8"))
	_skill_handle.pressed.connect(_toggle_skill_drawer)
	_root.add_child(_skill_handle)
	_game_nodes.append(_skill_handle)

	_apply_skill_position(false)


func _skill_open_offsets() -> Vector2:
	return Vector2(SKILL_LEFT + _safe.x, SKILL_LEFT + SKILL_W + _safe.x)


func _apply_skill_position(animate: bool) -> void:
	if _skill_panel == null:
		return
	var o := _skill_open_offsets()
	var target_left := o.x
	var target_right := o.y
	if not _skill_open:
		# 收起：整体推到屏幕左侧外面，只在左边留一个把手
		target_left = -SKILL_W - 8.0 + _safe.x
		target_right = -8.0 + _safe.x
	if _skill_tween and _skill_tween.is_valid():
		_skill_tween.kill()
	if animate:
		_skill_tween = create_tween()
		_skill_tween.set_parallel(true)
		_skill_tween.tween_property(_skill_panel, "offset_left", target_left, 0.26) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_skill_tween.tween_property(_skill_panel, "offset_right", target_right, 0.26) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		_skill_panel.offset_left = target_left
		_skill_panel.offset_right = target_right
	if _skill_handle:
		_skill_handle.text = ("◀\n技" if _skill_open else "▶\n技")


func _toggle_skill_drawer() -> void:
	set_skill_open(not _skill_open)


func set_skill_open(open: bool, animate := true) -> void:
	_skill_open = open
	_apply_skill_position(animate)


func set_skill(role: String, name: String, color: Color, enabled: bool, used: bool,
		desc: String, passive: String, passive_desc: String) -> void:
	if _skill_btn == null:
		return
	var state := "已发动" if used else ("可用" if enabled else "待机")
	_skill_btn.text = "【%s】%s · %s" % [role, name, state]
	_skill_btn.disabled = not enabled
	_skill_btn.add_theme_color_override("font_color", color if enabled else Color(1, 1, 1, 0.42))
	_skill_sub.text = "%s：%s" % [passive, passive_desc]
	_skill_sub.tooltip_text = "%s\n被动 · %s：%s" % [desc, passive, passive_desc]
	# 技能发动后自动收起抽屉；下一回合重置后自动展开
	if used and not _skill_used_shown:
		set_skill_open(false)
	elif not used and _skill_used_shown:
		set_skill_open(true)
	_skill_used_shown = used


func _build_event() -> void:
	_event_overlay = Control.new()
	_event_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_event_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_overlay.visible = false
	_root.add_child(_event_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_event_overlay.add_child(center)

	_event_card = PanelContainer.new()
	_event_card.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.96), 22, GOLD, 2))
	_event_card.custom_minimum_size = Vector2(540, 0)
	center.add_child(_event_card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	_event_card.add_child(vb)
	_event_title = _label("随机事件", 32, GOLD)
	_event_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_event_title)
	_event_desc = _label("", 16, Color(0.9, 0.94, 1.0, 0.9))
	_event_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_event_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_event_desc)


func _build_gesture() -> void:
	_gesture = _label("单指拖动旋转视角 · 双指捏合缩放 · 双指拖动平移棋盘 · 点击骰子投掷", 12, Color(1, 1, 1, 0.42))
	_gesture.position = Vector2(26.0 + _safe.x, 0.0)
	_gesture.anchor_top = 1.0
	_gesture.anchor_bottom = 1.0
	_gesture.offset_top = -46.0 - _safe.w
	_gesture.offset_bottom = -28.0 - _safe.w
	_root.add_child(_gesture)
	_game_nodes.append(_gesture)
	var tw := create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(_gesture, "modulate:a", 0.0, 1.2)


# ---------------------------------------------------------------- 吃棋对决

func _build_duel() -> void:
	_duel_overlay = Control.new()
	_duel_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_duel_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_duel_overlay.visible = false
	_root.add_child(_duel_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_overlay.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.97), 24, GOLD, 3))
	card.custom_minimum_size = Vector2(560, 0)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	_duel_title = _label("吃 棋 对 决", 32, GOLD)
	_duel_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_duel_title)

	_duel_sub = _label("红队 → 蓝队 1号", 16, TEXT)
	_duel_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_duel_sub)

	_duel_row = HBoxContainer.new()
	_duel_row.add_theme_constant_override("separation", 10)
	_duel_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(_duel_row)

	# 时机对决：金色指针在轨道上往返
	_duel_track = Control.new()
	_duel_track.custom_minimum_size = Vector2(0, 46)
	_duel_track.visible = false
	vb.add_child(_duel_track)
	var track_bg := ColorRect.new()
	track_bg.color = Color(1, 1, 1, 0.10)
	track_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	track_bg.offset_top = 18
	track_bg.offset_bottom = -18
	track_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_track.add_child(track_bg)
	var gold_zone := ColorRect.new()
	gold_zone.color = Color(0.94, 0.80, 0.42, 0.30)
	gold_zone.anchor_left = 0.42
	gold_zone.anchor_right = 0.58
	gold_zone.anchor_top = 0.0
	gold_zone.anchor_bottom = 1.0
	gold_zone.offset_top = 18
	gold_zone.offset_bottom = -18
	gold_zone.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_track.add_child(gold_zone)
	_duel_marker = ColorRect.new()
	_duel_marker.color = GOLD
	_duel_marker.custom_minimum_size = Vector2(6, 46)
	_duel_marker.size = Vector2(6, 46)
	_duel_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_duel_track.add_child(_duel_marker)

	_duel_tap_btn = _btn("连 点 ！", Vector2(0, 92), 26)
	_duel_tap_btn.visible = false
	_duel_tap_btn.pressed.connect(_duel_tap)
	vb.add_child(_duel_tap_btn)

	_duel_result = _label("选择你的出拳", 15, Color(1, 1, 1, 0.85))
	_duel_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_duel_result)

	_duel_bar = ProgressBar.new()
	_duel_bar.min_value = 0.0
	_duel_bar.max_value = 1.0
	_duel_bar.value = 1.0
	_duel_bar.show_percentage = false
	_duel_bar.custom_minimum_size = Vector2(0, 8)
	_duel_bar.add_theme_stylebox_override("background", _flat(Color(1, 1, 1, 0.08), 4))
	_duel_bar.add_theme_stylebox_override("fill", _flat(Color("f0cd8a"), 4))
	vb.add_child(_duel_bar)


## 弹出小游戏面板：viewer 是本机参与队伍，用来区分攻击与防守身份
func show_minigame(gid: String, attacker: int, target_team: int, target_idx: int,
		seconds: float, viewer := -1) -> void:
	_duel_token += 1
	var token := _duel_token
	_duel_locked = false
	_duel_pick_value = -1
	_duel_game_id = gid
	_duel_seconds = 3.2 if gid == "tug" else maxf(seconds, 1.0)
	_duel_sweep = 0.0
	_duel_taps = 0
	_duel_defending = viewer == target_team
	var gname: String = MG_NAMES.get(gid, "小 游 戏")
	_duel_title.text = "%s · %s" % [gname, "防 守" if _duel_defending else "进 攻"]
	_duel_sub.text = "%s → %s %s号" % [
		DUEL_TEAM_NAMES[clampi(attacker, 0, 3)],
		DUEL_TEAM_NAMES[clampi(target_team, 0, 3)],
		str(clampi(target_idx, 0, 3) + 1)]
	_duel_result.text = MG_PROMPTS.get(gid, "选择你的操作")
	_duel_result.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	_rebuild_duel_options(gid)
	_duel_overlay.visible = true
	if _duel_tween and _duel_tween.is_valid():
		_duel_tween.kill()
	_duel_bar.value = 1.0
	_duel_tween = create_tween()
	_duel_tween.tween_property(_duel_bar, "value", 0.0, _duel_seconds)
	_duel_tween.tween_callback(func():
		if token == _duel_token and not _duel_locked:
			_commit_duel(_duel_timeout_value()))


## 兼容旧调用：石头剪刀布
func show_duel(attacker: int, target_team: int, target_idx: int, seconds: float, viewer := -1) -> void:
	show_minigame("rps", attacker, target_team, target_idx, seconds, viewer)


func _rebuild_duel_options(gid: String) -> void:
	for c in _duel_row.get_children():
		_duel_row.remove_child(c)
		c.queue_free()
	_duel_buttons.clear()
	_duel_track.visible = gid == "timing"
	_duel_tap_btn.visible = gid == "timing" or gid == "tug"
	_duel_tap_btn.disabled = false
	_duel_tap_btn.text = "停 ！" if gid == "timing" else "连 点 ！"
	if gid == "timing":
		_duel_marker.position = Vector2.ZERO
		return
	if gid == "tug":
		return
	var opts: Array = MG_OPTIONS.get(gid, [])
	for i in opts.size():
		var b := _btn(String(opts[i]), Vector2(96 if gid == "dice" else 140, 96), 22)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pick := i
		b.pressed.connect(func(): _choose_duel(pick))
		_duel_row.add_child(b)
		_duel_buttons.append(b)


func _process(delta: float) -> void:
	if _duel_overlay == null or not _duel_overlay.visible or _duel_locked:
		return
	if _duel_game_id == "timing":
		_duel_sweep += delta
		var t := fmod(_duel_sweep / 1.15, 2.0)
		var v := t if t <= 1.0 else 2.0 - t
		var w := maxf(_duel_track.size.x - 6.0, 1.0)
		_duel_marker.position.x = v * w
	elif _duel_game_id == "tug":
		_duel_result.text = "已点 %d 次 · 继续！" % _duel_taps


func _duel_timeout_value() -> int:
	if _duel_game_id == "timing":
		return 50
	if _duel_game_id == "tug":
		return maxi(_duel_taps, 6)
	return randi() % (_mg_max(_duel_game_id) + 1)


func _mg_max(gid: String) -> int:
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


func hide_duel() -> void:
	_duel_token += 1
	_duel_locked = true
	if _duel_tween and _duel_tween.is_valid():
		_duel_tween.kill()
	_duel_overlay.visible = false
	_duel_track.visible = false
	_duel_tap_btn.visible = false


## 展示双方结果；文案由房主下发，客机只显示
func minigame_result(gid: String, atk_txt: String, def_txt: String, win: bool, roll := 0) -> void:
	if not _duel_overlay.visible:
		return
	_duel_token += 1
	var token := _duel_token
	_duel_locked = true
	for b in _duel_buttons:
		b.disabled = true
	_duel_tap_btn.disabled = true
	if _duel_tween and _duel_tween.is_valid():
		_duel_tween.kill()
	var own_txt := def_txt if _duel_defending else atk_txt
	var other_txt := atk_txt if _duel_defending else def_txt
	var own_win := not win if _duel_defending else win
	var outcome := ("防守成功" if own_win else "防守失败") if _duel_defending \
		else ("吃棋成功" if own_win else "对决失利")
	var extra := (" · 开奖 %d" % roll) if gid == "dice" and roll > 0 else ""
	_duel_result.text = "你：%s · 对方：%s%s · %s" % [own_txt, other_txt, extra, outcome]
	_duel_result.add_theme_color_override("font_color", Color("8ff0c0") if own_win else Color("ff8f8f"))
	await get_tree().create_timer(1.0).timeout
	if token == _duel_token:
		hide_duel()


## 兼容旧调用：把 0/1/2 转成猜拳文案
func duel_result(atk_pick: int, def_pick: int, win: bool) -> void:
	minigame_result("rps",
		DUEL_GESTURES[clampi(atk_pick, 0, 2)],
		DUEL_GESTURES[clampi(def_pick, 0, 2)], win, 0)


func _choose_duel(pick: int) -> void:
	if _duel_locked or not _duel_overlay.visible:
		return
	if _duel_game_id == "timing":
		var t := fmod(_duel_sweep / 1.15, 2.0)
		var v := t if t <= 1.0 else 2.0 - t
		_commit_duel(int(round(v * 100.0)))
		return
	if _duel_game_id == "tug":
		return
	_commit_duel(pick)


func _duel_tap() -> void:
	if _duel_locked or not _duel_overlay.visible:
		return
	if _duel_game_id == "timing":
		_choose_duel(0)
		return
	if _duel_game_id != "tug":
		return
	_duel_taps += 1
	_duel_result.text = "已点 %d 次 · 继续！" % _duel_taps


func _commit_duel(pick: int) -> void:
	if _duel_locked or not _duel_overlay.visible:
		return
	_duel_locked = true
	_duel_pick_value = clampi(pick, 0, _mg_max(_duel_game_id))
	for b in _duel_buttons:
		b.disabled = true
	_duel_tap_btn.disabled = true
	if _duel_tween and _duel_tween.is_valid():
		_duel_tween.kill()
	match _duel_game_id:
		"timing":
			_duel_result.text = "锁定偏差 %d · 等待对方…" % absi(_duel_pick_value - 50)
		"tug":
			_duel_result.text = "已点 %d 次 · 等待对方…" % _duel_pick_value
		_:
			var opts: Array = MG_OPTIONS.get(_duel_game_id, [])
			var label := String(opts[_duel_pick_value]) if _duel_pick_value < opts.size() else str(_duel_pick_value)
			_duel_result.text = "你选择 %s · 等待对方…" % label
	_duel_result.add_theme_color_override("font_color", Color(1, 1, 1, 0.85))
	# 提交后保持“等待对方”，由房主的结果演出或结束快照统一收起
	duel_chosen.emit(_duel_pick_value)


# ---------------------------------------------------------------- 开始 / 结算

func _build_start() -> void:
	_start_overlay = Control.new()
	_start_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_start_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(_start_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.80)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_start_overlay.add_child(dim)

	# 卡片铺满安全区：「开始对局」固定在底部，中间的分类内容单独滚动
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.96), 24, Color(1, 1, 1, 0.1)))
	card.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	card.offset_left = 12.0
	card.offset_right = -12.0
	card.offset_top = 60.0
	card.offset_bottom = -10.0
	_start_overlay.add_child(card)

	var back := _btn("‹ 返回", Vector2(104, 40), 15)
	back.position = Vector2(24.0 + _safe.x, 12.0 + _safe.y)
	back.pressed.connect(show_home)
	_start_overlay.add_child(back)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)

	var ttl := _label("创建对局", 30, GOLD)
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(ttl)
	var sub := _label("骑士飞行棋 3 · 对局设置", 11, Color(1, 1, 1, 0.45))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)

	# 分类标签：常用项一屏可见，开始按钮固定在底部不被挤出屏幕
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	vb.add_child(tabs)
	_start_tab_buttons.clear()
	_start_tab_panels.clear()
	var tab_names := ["基 础", "场 景", "棋 子"]
	for i in tab_names.size():
		var tb := _btn(tab_names[i], Vector2(0, 42), 16)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ti := i
		tb.pressed.connect(func(): _select_start_tab(ti))
		tabs.add_child(tb)
		_start_tab_buttons.append(tb)

	var body_scroll := ScrollContainer.new()
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(body_scroll)
	var body_holder := VBoxContainer.new()
	body_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_holder.add_theme_constant_override("separation", 8)
	body_scroll.add_child(body_holder)
	for i in tab_names.size():
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		body.add_theme_constant_override("separation", 8)
		body.visible = i == 0
		body_holder.add_child(body)
		_start_tab_panels.append(body)

	var basic: VBoxContainer = _start_tab_panels[0]
	basic.add_child(_label("对战模式", 13, DIM))
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	basic.add_child(mode_row)
	for i in 2:
		var txt: String = ["人机 · 1v3", "4 人热座"][i]
		var b := _btn(txt, Vector2(0, 48), 17)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		b.pressed.connect(func(): _select_mode(idx))
		mode_row.add_child(b)
		_mode_buttons.append(b)

	basic.add_child(_label("AI 难度", 13, DIM))
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 10)
	basic.add_child(level_row)
	for i in 3:
		var txt2: String = ["简单", "普通", "困难"][i]
		var b2 := _btn(txt2, Vector2(0, 46), 16)
		b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx2 := i
		b2.pressed.connect(func(): _select_level(idx2))
		level_row.add_child(b2)
		_level_buttons.append(b2)

	basic.add_child(_label("棋盘大小（大棋盘可用双指拖动平移）", 13, DIM))
	var size_row := HBoxContainer.new()
	size_row.add_theme_constant_override("separation", 10)
	basic.add_child(size_row)
	for i in BOARD_SIZES.size():
		var bs := _btn(BOARD_SIZE_NAMES[i], Vector2(0, 46), 14)
		bs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var bi := i
		bs.pressed.connect(func(): _select_board_size(bi))
		size_row.add_child(bs)
		_board_buttons.append(bs)

	var scene: VBoxContainer = _start_tab_panels[1]
	scene.add_child(_label("棋盘场景（14 个独立场景 · 地形与光照各不相同）", 13, DIM))
	var theme_row := GridContainer.new()
	theme_row.columns = 4
	theme_row.add_theme_constant_override("h_separation", 8)
	theme_row.add_theme_constant_override("v_separation", 8)
	scene.add_child(theme_row)
	for i in THEME_IDS.size():
		var b3 := _btn(THEME_NAMES[i], Vector2(0, 44), 12)
		b3.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid: String = THEME_IDS[i]
		b3.pressed.connect(func(): _select_theme(tid))
		theme_row.add_child(b3)
		_start_theme_buttons.append(b3)

	var chars: VBoxContainer = _start_tab_panels[2]
	chars.add_child(_label("棋子角色（先选队伍，再选系列与角色；右侧拖动可旋转预览）", 13, DIM))
	var team_row := HBoxContainer.new()
	team_row.add_theme_constant_override("separation", 8)
	chars.add_child(team_row)
	for t in 4:
		var tb := _btn(["红队", "蓝队", "绿队", "黄队"][t], Vector2(0, 38), 13)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ti := t
		tb.pressed.connect(func(): _select_char_team(ti))
		team_row.add_child(tb)
		_char_team_buttons.append(tb)

	# 系列页签：国风十二侠 / 黏土十二职业，一页十二个
	var series_row := HBoxContainer.new()
	series_row.add_theme_constant_override("separation", 8)
	chars.add_child(series_row)
	_char_series_buttons.clear()
	for pair in CHAR_TABS:
		var sb := _btn(String(pair[1]), Vector2(0, 36), 14)
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sid := String(pair[0])
		sb.pressed.connect(func(): select_char_series(sid))
		series_row.add_child(sb)
		_char_series_buttons.append(sb)

	var char_body := HBoxContainer.new()
	char_body.add_theme_constant_override("separation", 12)
	chars.add_child(char_body)
	var char_left := VBoxContainer.new()
	char_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	char_left.add_theme_constant_override("separation", 6)
	char_body.add_child(char_left)

	_char_grid = GridContainer.new()
	_char_grid.columns = 4
	_char_grid.add_theme_constant_override("h_separation", 8)
	_char_grid.add_theme_constant_override("v_separation", 5)
	char_left.add_child(_char_grid)
	_char_sel_label = _label("", 11, Color(1, 1, 1, 0.55))
	_char_sel_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	char_left.add_child(_char_sel_label)

	# 右侧常驻预览：实时 3D，支持拖动旋转
	var preview := PanelContainer.new()
	preview.custom_minimum_size = Vector2(236, 288)
	preview.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	preview.add_theme_stylebox_override("panel",
		_flat(Color(0.02, 0.03, 0.055, 0.8), 14, Color(1, 1, 1, 0.1)))
	char_body.add_child(preview)
	var pv := VBoxContainer.new()
	pv.add_theme_constant_override("separation", 4)
	preview.add_child(pv)
	# 用 TextureRect 显示 SubViewport：容器不拦截输入，拖动旋转一定生效
	_preview_viewport = SubViewport.new()
	# 2 倍超采样再缩回卡片尺寸：黑金袍的金线、道袍衣纹在 212px 卡片上才不糊
	_preview_viewport.size = Vector2i(424, 412)
	_preview_viewport.own_world_3d = true
	# 只在角色页可见时渲染，避免对局中持续占用 GPU
	_preview_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	pv.add_child(_preview_viewport)
	var shot := TextureRect.new()
	shot.custom_minimum_size = Vector2(212, 206)
	shot.texture = _preview_viewport.get_texture()
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_SCALE
	shot.mouse_filter = Control.MOUSE_FILTER_PASS
	shot.gui_input.connect(_on_preview_gui_input)
	pv.add_child(shot)
	_build_preview_stage()
	_preview_name = _label("", 14, GOLD)
	_preview_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(_preview_name)
	var ph := _label("拖动旋转查看正面", 10, Color(1, 1, 1, 0.4))
	ph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pv.add_child(ph)

	_fill_char_buttons()
	_show_preview(int(_char_styles[0]))

	vb.add_child(_spacer(4))
	var go := _btn("开 始 对 局", Vector2(0, 58), 24)
	go.add_theme_stylebox_override("normal", _btn_style(Color("c99a4e"), Color("f0cd8a"), 14))
	go.add_theme_stylebox_override("hover", _btn_style(Color("e0b060"), Color("ffe0a0"), 14))
	go.add_theme_stylebox_override("pressed", _btn_style(Color("b5863f"), Color("ffe0a0"), 14))
	go.add_theme_color_override("font_color", Color("1a1206"))
	go.pressed.connect(_start_clicked)
	vb.add_child(go)

	var hint := _label("17 种道具 · 随机事件轮盘 · 6 种固定地形 · 主题天灾 · 天罚 · 4 种吃棋小游戏", 11, Color(1, 1, 1, 0.45))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)

	_select_start_tab(0)
	_select_mode(0)
	_select_level(1)
	_select_theme("dusk")
	_select_board_size(1)
	_select_char_team(0)


func _build_win() -> void:
	_win_overlay = Control.new()
	_win_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_win_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_win_overlay.visible = false
	_root.add_child(_win_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_win_overlay.add_child(dim)

	_win_rays = VictoryRays.new()
	_win_rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_win_rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_win_overlay.add_child(_win_rays)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_win_overlay.add_child(center)

	var card := PanelContainer.new()
	_win_card = card
	card.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.97), 24, Color(1, 1, 1, 0.1)))
	card.custom_minimum_size = Vector2(500, 0)
	center.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	card.add_child(vb)
	_win_title = _label("红队 胜利", 38, GOLD)
	_win_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_win_title)
	_win_sub = _label("", 15, Color(0.9, 0.94, 1.0, 0.82))
	_win_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_win_sub)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 4)
	vb.add_child(spacer)
	_win_stats = _label("", 14, Color(0.85, 0.9, 1.0, 0.8))
	_win_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_win_stats)
	var again := _btn("再 来 一 局", Vector2(0, 52), 20)
	again.add_theme_stylebox_override("normal", _btn_style(Color("c99a4e"), Color("f0cd8a"), 14))
	again.add_theme_stylebox_override("hover", _btn_style(Color("e0b060"), Color("ffe0a0"), 14))
	again.add_theme_stylebox_override("pressed", _btn_style(Color("b5863f"), Color("ffe0a0"), 14))
	again.add_theme_color_override("font_color", Color("1a1206"))
	again.pressed.connect(func(): restart_pressed.emit())
	vb.add_child(again)
	var home := _btn("返 回 主 菜 单", Vector2(0, 46), 17)
	home.pressed.connect(func(): home_pressed.emit())
	vb.add_child(home)


# ---------------------------------------------------------------- 启动画面 / 载入 / 设置 / 联机

func _page_base(alpha := 0.94) -> Array:
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	_root.add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, alpha)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(center)
	return [overlay, center]


func _page_card(center: CenterContainer, width: float) -> VBoxContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.97), 24, Color(1, 1, 1, 0.1)))
	card.custom_minimum_size = Vector2(width, 0)
	center.add_child(card)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)
	return vb


func _page_head(vb: VBoxContainer, title: String, right_text := "", back_action := Callable()) -> Label:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)
	var back := _btn("‹ 返回", Vector2(104, 40), 15)
	back.pressed.connect(back_action if back_action.is_valid() else show_home)
	row.add_child(back)
	var ttl := _label(title, 26, GOLD)
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(ttl)
	var tail := _label(right_text, 12, Color(1, 1, 1, 0.45))
	tail.custom_minimum_size = Vector2(104, 0)
	tail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tail.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(tail)
	return tail


func _build_home() -> void:
	var pair := _page_base(0.72)
	_home_overlay = pair[0]
	var center: CenterContainer = pair[1]
	var vb := _page_card(center, 560)

	var ttl := _label("骑士飞行棋 3", 46, GOLD)
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(ttl)
	var sub := _label("KNIGHT'S GAMBIT · 局域网对战版", 12, Color(1, 1, 1, 0.45))
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(sub)
	vb.add_child(_spacer(18))

	var entries := [
		["创 建 对 局", true, func(): home_create.emit()],
		["载 入 游 戏", false, func(): home_load.emit()],
		["局 域 网 对 战", false, func(): home_lan.emit()],
		["设 置", false, func(): home_settings.emit()],
	]
	for e in entries:
		var b := _btn(e[0], Vector2(0, 62), 22)
		if bool(e[1]):
			b.add_theme_stylebox_override("normal", _btn_style(Color("c99a4e"), Color("f0cd8a"), 14))
			b.add_theme_stylebox_override("hover", _btn_style(Color("e0b060"), Color("ffe0a0"), 14))
			b.add_theme_stylebox_override("pressed", _btn_style(Color("b5863f"), Color("ffe0a0"), 14))
			b.add_theme_color_override("font_color", Color("1a1206"))
		b.pressed.connect(e[2])
		vb.add_child(b)

	vb.add_child(_spacer(10))
	var foot := _label("存档上限 20 个 · 每回合自动存档 · 同一 Wi-Fi 下可局域网联机", 11, Color(1, 1, 1, 0.35))
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(foot)

	_home_overlay.visible = true
	for n in _game_nodes:
		if is_instance_valid(n):
			n.visible = false


func _build_load() -> void:
	var pair := _page_base()
	_load_overlay = pair[0]
	var center: CenterContainer = pair[1]
	var vb := _page_card(center, 780)
	_load_hint = _page_head(vb, "载 入 游 戏")

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_saves_box = VBoxContainer.new()
	_saves_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_saves_box)

	var tip := _label("自动存档每回合覆盖一次；手动存档在游戏中打开左上角控制台点击「保存进度」。", 12, Color(1, 1, 1, 0.4))
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(tip)


## 存档槽选择页：只列 1..19 号手动槽，0 号自动槽不出现
func _build_save() -> void:
	var pair := _page_base()
	_save_overlay = pair[0]
	var center: CenterContainer = pair[1]
	var vb := _page_card(center, 780)
	_save_hint = _page_head(vb, "保 存 进 度", "", hide_save_slots)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 400)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(scroll)
	_save_box = VBoxContainer.new()
	_save_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_save_box)

	var tip := _label("0 号自动存档不会被覆盖，始终保留", 12, Color(1, 1, 1, 0.45))
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(tip)


func _build_settings() -> void:
	var pair := _page_base()
	_settings_overlay = pair[0]
	var center: CenterContainer = pair[1]
	var vb := _page_card(center, 600)
	_page_head(vb, "设 置")

	# 分类标签：每页内容更短，小屏不用滚动
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	vb.add_child(tabs)
	_s_tab_buttons.clear()
	_s_tab_panels.clear()
	var names := ["对 局", "规 则", "外 观", "更 新"]
	var bodies: Array = []
	for i in names.size():
		var body := VBoxContainer.new()
		body.add_theme_constant_override("separation", 10)
		body.visible = i == 0
		vb.add_child(body)
		bodies.append(body)
		var tb := _btn(names[i], Vector2(0, 44), 16)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var idx := i
		tb.pressed.connect(func(): _select_settings_tab(idx))
		tabs.add_child(tb)
		_s_tab_buttons.append(tb)
		_s_tab_panels.append(body)

	var play: VBoxContainer = bodies[0]
	_s_sound_button = _btn("音效：开", Vector2(0, 48), 16)
	_s_sound_button.pressed.connect(_toggle_sound)
	play.add_child(_s_sound_button)
	_s_music_button = _btn("主题音乐：开", Vector2(0, 48), 16)
	_s_music_button.pressed.connect(_toggle_music)
	play.add_child(_s_music_button)
	_s_voice_button = _btn("语音：普通话", Vector2(0, 48), 16)
	_s_voice_button.pressed.connect(_toggle_voice_lang)
	play.add_child(_s_voice_button)
	_s_pick_button = _btn("走子列表：开", Vector2(0, 48), 16)
	_s_pick_button.pressed.connect(_toggle_pick_visible)
	play.add_child(_s_pick_button)
	_s_items_button = _btn("道具面板：开", Vector2(0, 48), 16)
	_s_items_button.pressed.connect(_toggle_items)
	play.add_child(_s_items_button)
	var play_tip := _label("设置会立即保存，下次启动沿用。", 11, Color(1, 1, 1, 0.4))
	play_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	play.add_child(play_tip)

	var rule: VBoxContainer = bodies[1]
	_s_duel_button = _btn("吃棋对决：关", Vector2(0, 48), 16)
	_s_duel_button.pressed.connect(_toggle_duel)
	rule.add_child(_s_duel_button)
	_paint_duel_button()
	var duel_tip := _label("开启后吃棋前先玩一局，输或平则退回原位", 11, Color(1, 1, 1, 0.4))
	duel_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rule.add_child(duel_tip)
	_s_rules_button = _btn("场景规则：开", Vector2(0, 48), 16)
	_s_rules_button.pressed.connect(_toggle_rules)
	rule.add_child(_s_rules_button)
	_paint_rules_button()
	var rules_tip := _label("关闭后 8 套场景只保留外观，不再附加掷骰/落点修正", 11, Color(1, 1, 1, 0.4))
	rules_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rules_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule.add_child(rules_tip)
	var help_btn := _btn("道具与命运事件 · 详细说明", Vector2(0, 50), 16)
	help_btn.pressed.connect(show_help)
	rule.add_child(help_btn)
	var help_tip := _label("17 种道具 · 16 种命运事件\n包含目标选择、数值、护盾与冻结规则", 11, Color(1, 1, 1, 0.4))
	help_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	help_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rule.add_child(help_tip)

	var look: VBoxContainer = bodies[2]
	_s_series_button = _btn("棋子系列：国风", Vector2(0, 48), 16)
	_s_series_button.pressed.connect(_toggle_piece_series)
	look.add_child(_s_series_button)
	_s_quality_button = _btn("画质：自动", Vector2(0, 48), 16)
	_s_quality_button.pressed.connect(_toggle_quality)
	look.add_child(_s_quality_button)
	_s_quality_tip = _label("", 11, Color(1, 1, 1, 0.4))
	_s_quality_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	look.add_child(_s_quality_tip)
	look.add_child(_spacer(4))
	look.add_child(_label("默认棋盘主题", 13, DIM))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	look.add_child(grid)
	for i in THEME_IDS.size():
		var b := _btn(THEME_NAMES[i], Vector2(0, 42), 14)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tid: String = THEME_IDS[i]
		b.pressed.connect(func(): _pick_theme(tid))
		grid.add_child(b)
		_settings_theme_btns.append(b)

	var upd: VBoxContainer = bodies[3]
	_s_update_button = _btn("更新检查：开", Vector2(0, 48), 16)
	_s_update_button.pressed.connect(_toggle_update)
	upd.add_child(_s_update_button)
	_update_version_label = _label("当前版本 v%s" % UpdateFeedScript.current_version(), 13, DIM)
	_update_version_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upd.add_child(_update_version_label)
	_s_update_check_btn = _btn("检 查 更 新", Vector2(0, 46), 16)
	_s_update_check_btn.pressed.connect(func(): update_check_pressed.emit())
	upd.add_child(_s_update_check_btn)
	_update_status_label = _label("", 12, Color(1, 1, 1, 0.45))
	_update_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_update_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	upd.add_child(_update_status_label)
	_paint_update_button()
	var upd_tip := _label("开启后每次进入设置会自动检查一次；也可以随时手动检查。", 11, Color(1, 1, 1, 0.4))
	upd_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	upd_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	upd.add_child(upd_tip)

	_select_settings_tab(0)


## 设置页分类切换（外部调用，仅调试/截图用）
func select_settings_tab(idx: int) -> void:
	_select_settings_tab(clampi(idx, 0, maxi(_s_tab_buttons.size() - 1, 0)))


## 设置页分类切换：仅选中页可见
func _select_settings_tab(idx: int) -> void:
	for i in _s_tab_buttons.size():
		var b: Button = _s_tab_buttons[i]
		var on := i == idx
		b.add_theme_stylebox_override("normal",
			_btn_style(Color(0.94, 0.8, 0.54, 0.2) if on else Color(1, 1, 1, 0.07), GOLD if on else Color(1, 1, 1, 0.1)))
		b.add_theme_color_override("font_color", GOLD if on else TEXT)
		b.add_theme_color_override("font_hover_color", GOLD if on else Color.WHITE)
	for i in _s_tab_panels.size():
		(_s_tab_panels[i] as Control).visible = i == idx


## 开局设置分类切换（外部调用，调试/截图用）
func select_start_tab(idx: int) -> void:
	_select_start_tab(clampi(idx, 0, maxi(_start_tab_buttons.size() - 1, 0)))


## 开局设置分类切换：仅选中页可见
func _select_start_tab(idx: int) -> void:
	for i in _start_tab_buttons.size():
		var b: Button = _start_tab_buttons[i]
		var on := i == idx
		b.add_theme_stylebox_override("normal",
			_btn_style(Color(0.94, 0.8, 0.54, 0.2) if on else Color(1, 1, 1, 0.07), GOLD if on else Color(1, 1, 1, 0.1)))
		b.add_theme_color_override("font_color", GOLD if on else TEXT)
		b.add_theme_color_override("font_hover_color", GOLD if on else Color.WHITE)
	for i in _start_tab_panels.size():
		(_start_tab_panels[i] as Control).visible = i == idx
	_sync_preview_active()


## 角色预览只在「开始页可见 + 角色页」时渲染
func _sync_preview_active() -> void:
	if _preview_viewport == null:
		return
	var on := _start_overlay != null and _start_overlay.visible \
		and _start_tab_panels.size() > 2 and (_start_tab_panels[2] as Control).visible
	_preview_viewport.render_target_update_mode = \
		SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED


func _build_lan() -> void:
	var pair := _page_base()
	_lan_overlay = pair[0]
	var center: CenterContainer = pair[1]
	var vb := _page_card(center, 780)
	_page_head(vb, "局 域 网 对 战", "同一 Wi-Fi · 4 人")

	# 玩家名称：房主房间名 / 客机入座名共用，随设置持久化
	var nrow := HBoxContainer.new()
	nrow.add_theme_constant_override("separation", 10)
	vb.add_child(nrow)
	var nl := _label("玩家名称", 14, DIM)
	nl.custom_minimum_size = Vector2(84, 0)
	nl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	nrow.add_child(nl)
	_lan_name_edit = LineEdit.new()
	_lan_name_edit.text = _lan_player_name
	_lan_name_edit.max_length = 12
	_lan_name_edit.placeholder_text = "输入昵称"
	_lan_name_edit.custom_minimum_size = Vector2(0, 42)
	_lan_name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_name_edit.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.12), 10))
	_lan_name_edit.add_theme_color_override("font_color", TEXT)
	_lan_name_edit.add_theme_color_override("caret_color", GOLD)
	_lan_name_edit.text_changed.connect(func(t: String):
		_lan_player_name = t.strip_edges()
		if not _applying_prefs:
			lan_name_changed.emit(_lan_player_name))
	nrow.add_child(_lan_name_edit)

	_lan_host_box = PanelContainer.new()
	_lan_host_box.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.04), 14))
	vb.add_child(_lan_host_box)
	var hb := VBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	_lan_host_box.add_child(hb)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hb.add_child(hrow)
	var hlabel := _label("作为房主", 15, TEXT)
	hlabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(hlabel)
	_lan_host_btn = _btn("创建房间", Vector2(130, 40), 16)
	_lan_host_btn.pressed.connect(func(): lan_host_pressed.emit(_lan_player_name))
	hrow.add_child(_lan_host_btn)
	_lan_leave_btn = _btn("解散房间", Vector2(110, 40), 15)
	_lan_leave_btn.visible = false
	_lan_leave_btn.pressed.connect(func(): lan_leave_pressed.emit())
	hrow.add_child(_lan_leave_btn)
	_lan_host_info = _label("创建后房号会自动出现在附近房间列表里", 12, Color(1, 1, 1, 0.45))
	hb.add_child(_lan_host_info)

	# 房间大厅：座位表 + 开始 / 准备 / 离开
	_lan_lobby_panel = PanelContainer.new()
	_lan_lobby_panel.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.045), 14))
	_lan_lobby_panel.visible = false
	vb.add_child(_lan_lobby_panel)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	_lan_lobby_panel.add_child(lvb)
	_lan_room_label = _label("房间", 15, GOLD)
	lvb.add_child(_lan_room_label)
	_lan_seats_box = VBoxContainer.new()
	_lan_seats_box.add_theme_constant_override("separation", 6)
	lvb.add_child(_lan_seats_box)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", 10)
	lvb.add_child(lrow)
	_lan_start_btn = _btn("开 始 对 局", Vector2(0, 44), 17)
	_lan_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_start_btn.visible = false
	_lan_start_btn.pressed.connect(func(): lan_start_pressed.emit())
	lrow.add_child(_lan_start_btn)
	_lan_ready_btn = _btn("准 备", Vector2(0, 44), 17)
	_lan_ready_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_ready_btn.visible = false
	_lan_ready_btn.pressed.connect(func(): lan_ready_pressed.emit(_lan_ready_btn.text == "准 备"))
	lrow.add_child(_lan_ready_btn)
	var exit_btn := _btn("离开", Vector2(96, 44), 15)
	exit_btn.pressed.connect(func(): lan_leave_pressed.emit())
	lrow.add_child(exit_btn)

	_lan_browse = VBoxContainer.new()
	_lan_browse.add_theme_constant_override("separation", 8)
	vb.add_child(_lan_browse)

	var jrow := HBoxContainer.new()
	jrow.add_theme_constant_override("separation", 10)
	_lan_browse.add_child(jrow)
	var jlabel := _label("附近的房间", 15, TEXT)
	jlabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	jrow.add_child(jlabel)
	var refresh := _btn("刷新", Vector2(96, 40), 15)
	refresh.pressed.connect(func(): lan_refresh_pressed.emit())
	jrow.add_child(refresh)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 190)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_lan_browse.add_child(scroll)
	_lan_rooms_box = VBoxContainer.new()
	_lan_rooms_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_rooms_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_lan_rooms_box)

	var mrow := HBoxContainer.new()
	mrow.add_theme_constant_override("separation", 8)
	_lan_browse.add_child(mrow)
	_lan_ip_edit = LineEdit.new()
	_lan_ip_edit.placeholder_text = "房主 IP（可留空）"
	_lan_ip_edit.custom_minimum_size = Vector2(0, 42)
	_lan_ip_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lan_ip_edit.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.12), 10))
	_lan_ip_edit.add_theme_color_override("font_color", TEXT)
	_lan_ip_edit.add_theme_color_override("caret_color", GOLD)
	mrow.add_child(_lan_ip_edit)
	_lan_room_edit = LineEdit.new()
	_lan_room_edit.placeholder_text = "房号"
	_lan_room_edit.custom_minimum_size = Vector2(120, 42)
	_lan_room_edit.max_length = 4
	_lan_room_edit.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.07), Color(1, 1, 1, 0.12), 10))
	_lan_room_edit.add_theme_color_override("font_color", TEXT)
	_lan_room_edit.add_theme_color_override("caret_color", GOLD)
	mrow.add_child(_lan_room_edit)
	var join := _btn("加入", Vector2(100, 42), 16)
	join.pressed.connect(_lan_join_clicked)
	mrow.add_child(join)

	var net_tip := _label("搜不到房间？确认两台设备在同一 Wi-Fi；iOS 首次启动请允许「本地网络」；电脑端请允许防火墙的专用网络访问。也可填房主 IP + 房号直连。",
		11, Color(1, 1, 1, 0.4))
	net_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	net_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(net_tip)

	_lan_status = _label("", 12, Color(1, 1, 1, 0.55))
	_lan_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_lan_status)
	_lan_rooms_box.add_child(_label("正在搜索附近房间…", 12, Color(1, 1, 1, 0.4)))


func _lan_join_clicked() -> void:
	var ip := _lan_ip_edit.text.strip_edges()
	var room := _lan_room_edit.text.strip_edges()
	lan_join_pressed.emit(ip, room)


func _select_mode(i: int) -> void:
	_mode = i
	_paint_choice(_mode_buttons, i)
	if not _applying_prefs:
		prefs_changed.emit()


func _select_level(i: int) -> void:
	_level = i
	_paint_choice(_level_buttons, i)
	if not _applying_prefs:
		prefs_changed.emit()


func _select_theme(id: String) -> void:
	if _theme_locked:
		return
	_theme_id = id
	_paint_choice(_start_theme_buttons, THEME_IDS.find(id))
	_paint_theme_btns()
	theme_previewed.emit(id)
	if not _applying_prefs:
		prefs_changed.emit()


func _select_board_size(i: int) -> void:
	_board_cells = BOARD_SIZES[clampi(i, 0, BOARD_SIZES.size() - 1)]
	_paint_choice(_board_buttons, i)
	if not _applying_prefs:
		prefs_changed.emit()


func _select_char_team(t: int) -> void:
	_char_team = clampi(t, 0, 3)
	_paint_char_ui()
	_show_preview(int(_char_styles[_char_team]))


## 切换系列页签：一页十二个，默认国风
func select_char_series(series: String) -> void:
	_char_series = "clay" if series == "clay" else "guofeng"
	_fill_char_buttons()
	_show_preview(int(_char_styles[_char_team]))
	_paint_char_ui()


## 截图调试入口：直接选中第 style 个角色（0-23）；不写本地设定
func select_char_style(style: int) -> void:
	var keep := _applying_prefs
	_applying_prefs = true
	_select_char(clampi(style, 0, Arena.PIECE_STYLE_COUNT - 1))
	_applying_prefs = keep


func _fill_char_buttons() -> void:
	if _char_grid == null:
		return
	for ch in _char_grid.get_children():
		_char_grid.remove_child(ch)
		ch.queue_free()
	_char_buttons.clear()
	var base := 12 if _char_series == "clay" else 0
	for i in 12:
		var ci := base + i
		var cb := _btn(Arena.style_name(ci), Vector2(0, 42), 14)
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# 按下即预览：点按与长按都走同一入口
		cb.button_down.connect(func(): _select_char(ci))
		_char_grid.add_child(cb)
		_char_buttons.append(cb)
	_paint_char_ui()


func _select_char(style: int) -> void:
	var idx := clampi(style, 0, Arena.PIECE_STYLE_COUNT - 1)
	_char_styles[_char_team] = idx
	if Arena.style_series(idx) != _char_series:
		_char_series = Arena.style_series(idx)
		_fill_char_buttons()
	var local := Arena.style_class(idx)
	if local < _char_buttons.size():
		var b: Button = _char_buttons[local]
		b.pivot_offset = b.size * 0.5
		b.scale = Vector2(1.18, 1.18)
		var tw := create_tween()
		tw.tween_property(b, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_show_preview(idx)
	_paint_char_ui()
	if not _applying_prefs:
		prefs_changed.emit()


func _paint_char_ui() -> void:
	for t in _char_team_buttons.size():
		var tb: Button = _char_team_buttons[t]
		if t == _char_team:
			tb.add_theme_stylebox_override("normal", _btn_style(Color(0.5, 0.38, 0.18, 0.7), GOLD))
			tb.add_theme_color_override("font_color", Color("ffe6b8"))
		else:
			tb.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.1)))
			tb.add_theme_color_override("font_color", TEXT)
	# 系列页签高亮
	for i in _char_series_buttons.size():
		var sb: Button = _char_series_buttons[i]
		var on := (i == 1) == (_char_series == "clay")
		sb.add_theme_stylebox_override("normal",
			_btn_style(Color(0.94, 0.8, 0.54, 0.22) if on else Color(1, 1, 1, 0.06),
				GOLD if on else Color(1, 1, 1, 0.1)))
		sb.add_theme_color_override("font_color", GOLD if on else TEXT)
	# 角色卡片高亮（只在当前页匹配）
	var active: int = int(_char_styles[_char_team])
	var local_active := Arena.style_class(active)
	var same_tab := Arena.style_series(active) == _char_series
	for i in _char_buttons.size():
		var b: Button = _char_buttons[i]
		if same_tab and i == local_active:
			b.add_theme_stylebox_override("normal", _btn_style(Color(0.55, 0.42, 0.22, 0.75), Color("ffe0a0")))
			b.add_theme_color_override("font_color", Color("fff2d0"))
		else:
			b.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.09)))
			b.add_theme_color_override("font_color", Color(0.85, 0.89, 0.96, 0.85))
	# 四队当前选择摘要（跨页也能看清谁选了哪件）
	if _char_sel_label != null:
		var parts: Array = []
		for t in mini(_char_styles.size(), 4):
			parts.append("%s：%s" % [["红", "蓝", "绿", "黄"][t], Arena.style_name(int(_char_styles[t]))])
		_char_sel_label.text = "　".join(parts)


# ---------------------------------------------------------------- 角色预览

func _build_preview_stage() -> void:
	_preview_stage = Node3D.new()
	_preview_viewport.add_child(_preview_stage)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("10141c")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dfe6f2")
	env.ambient_light_energy = 0.85
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	# 预览曝光：与出图管线的 soft 平光同档，避免深色件（帝王）在卡片里发黑
	env.tonemap_exposure = 1.0
	we.environment = env
	_preview_stage.add_child(we)
	var key := DirectionalLight3D.new()
	# 光从相机侧打（+Z 方向）：模型正面朝 +Z，正脸才不会落进阴影
	key.rotation_degrees = Vector3(-34, 8, 0)
	key.light_color = Color("fffaf0")
	key.light_energy = 1.15
	key.shadow_enabled = false
	_preview_stage.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-1.4, 1.6, 2.6)
	fill.light_color = Color("cfe0ff")
	fill.light_energy = 0.40
	fill.omni_range = 9.0
	_preview_stage.add_child(fill)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.near = 0.05
	_preview_stage.add_child(cam)
	cam.look_at_from_position(Vector3(0, 0.78, 2.45), Vector3(0, 0.6, 0), Vector3.UP)


func _show_preview(style: int) -> void:
	if _preview_stage == null:
		return
	if _preview_model != null and is_instance_valid(_preview_model):
		_preview_model.queue_free()
	_preview_model = null
	_preview_stage.rotation.y = 0.0
	var slug := Arena.slug_of_style(style)
	var path := Arena.default_piece_asset_path(slug)
	var ps: PackedScene = load(path) as PackedScene if path != "" else null
	if ps != null:
		var model: Node3D = ps.instantiate()
		_preview_stage.add_child(model)
		var box := _preview_aabb(model)
		var h := maxf(box.size.y, 0.001)
		# 个子矮的国风棋子按 85% 画面高放大，保证正脸和配色看得清
		var s := 0.85 / h
		var c := box.get_center()
		model.scale = Vector3(s, s, s)
		model.position = Vector3(-c.x * s, -box.position.y * s, -c.z * s)
		_apply_preview_material(model, slug)
		_preview_model = model
	if _preview_name != null:
		# 标题已带系列前缀，名字里的系列后缀只用于列表区分，这里去掉避免重复
		var nm := Arena.style_name(style).replace("（国风）", "").replace("（黏土）", "")
		_preview_name.text = "%s · %s" % [
			"黏土" if Arena.style_series(style) == "clay" else "国风", nm]


func _preview_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
			var mi := n as MeshInstance3D
			var box: AABB = mi.global_transform * mi.mesh.get_aabb()
			box = root.global_transform.affine_inverse() * box
			out = box if first else out.merge(box)
			first = false
	return out


## 与对局内一致的受光 PBR：albedo 贴图 + 浅色职业同一档压暗
func _apply_preview_material(root: Node3D, slug: String) -> void:
	var albedo: Texture2D = Arena.piece_albedo_texture(slug)
	if albedo == null:
		return
	var gain := Arena.piece_gain(slug)
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			var mat := StandardMaterial3D.new()
			mat.albedo_texture = albedo
			mat.albedo_color = Color(gain, gain, gain)
			mat.metallic = 0.0
			mat.roughness = 0.87
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mi.material_override = mat


func _on_preview_gui_input(event: InputEvent) -> void:
	if _preview_stage == null:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_preview_drag = event.pressed
	elif event is InputEventMouseMotion and _preview_drag:
		_preview_stage.rotation.y -= event.relative.x * 0.012
	elif event is InputEventScreenTouch:
		_preview_drag = event.pressed
	elif event is InputEventScreenDrag:
		_preview_stage.rotation.y -= event.relative.x * 0.012


func _paint_choice(buttons: Array, active: int) -> void:
	for k in buttons.size():
		var b: Button = buttons[k]
		if k == active:
			b.add_theme_stylebox_override("normal", _btn_style(Color(0.55, 0.42, 0.22, 0.6), GOLD))
			b.add_theme_color_override("font_color", Color("ffe6b8"))
		else:
			b.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.06), Color(1, 1, 1, 0.1)))
			b.add_theme_color_override("font_color", TEXT)


func _start_clicked() -> void:
	hide_start()
	start_pressed.emit(_mode, _level, _theme_id, _board_cells, _char_styles.duplicate())


# ---------------------------------------------------------------- 对外接口

func _hide_pages() -> void:
	var lan_was_visible := _lan_overlay != null and _lan_overlay.visible
	_start_overlay.visible = false
	_sync_preview_active()
	_home_overlay.visible = false
	_load_overlay.visible = false
	_save_overlay.visible = false
	_settings_overlay.visible = false
	_help_overlay.visible = false
	_lan_overlay.visible = false
	if lan_was_visible:
		lan_closed.emit()
	_duel_overlay.visible = false
	if _update_overlay != null:
		_update_overlay.visible = false


func _hide_game_nodes() -> void:
	_game_visible = false
	for n in _game_nodes:
		if is_instance_valid(n):
			n.visible = false


func _show_game_nodes() -> void:
	_game_visible = true
	for n in _game_nodes:
		if is_instance_valid(n):
			n.visible = true
	if _rule_hint != null:
		_rule_hint.visible = _rule_text != ""


func show_home() -> void:
	_hide_pages()
	_hide_game_nodes()
	_home_overlay.visible = true
	_toast.modulate.a = 0.0
	if _cast_bar != null:
		_cast_bar.modulate.a = 0.0
	hide_win()
	hide_pick()
	hide_roulette()


func show_start() -> void:
	_hide_pages()
	_start_overlay.visible = true
	_menu_panel.visible = false
	_menu_open = false
	_menu_button.text = "≡"
	_hide_game_nodes()
	_toast.modulate.a = 0.0
	if _cast_bar != null:
		_cast_bar.modulate.a = 0.0
	hide_win()
	hide_pick()
	hide_roulette()
	# 重新进入创建页时恢复预览渲染（在角色页时）
	_sync_preview_active()


func show_load(records: Array) -> void:
	_hide_pages()
	_load_overlay.visible = true
	_hide_game_nodes()
	for c in _saves_box.get_children():
		c.queue_free()
	_load_hint.text = "%d / 20" % records.size()
	if records.is_empty():
		_saves_box.add_child(_label("还没有存档，先创建一局开始游戏吧。", 14, Color(1, 1, 1, 0.45)))
		return
	for rec in records:
		_saves_box.add_child(_make_save_row(rec))


func _make_save_row(rec: Dictionary) -> PanelContainer:
	var slot := int(rec.get("slot", 0))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.045), 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var tag := _label("自动" if slot == 0 else "%02d" % slot, 14, GOLD if slot == 0 else DIM)
	tag.custom_minimum_size = Vector2(46, 0)
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(tag)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	info.add_child(_label(String(rec.get("title", "存档")), 15, TEXT))
	info.add_child(_label(String(rec.get("detail", "")), 11, Color(1, 1, 1, 0.45)))
	info.add_child(_label(String(rec.get("time_text", "")), 11, Color(1, 1, 1, 0.3)))

	var load := _btn("载入", Vector2(88, 40), 15)
	load.add_theme_stylebox_override("normal", _btn_style(Color("c99a4e"), Color("f0cd8a"), 12))
	load.add_theme_stylebox_override("hover", _btn_style(Color("e0b060"), Color("ffe0a0"), 12))
	load.add_theme_color_override("font_color", Color("1a1206"))
	load.pressed.connect(func(): load_slot_pressed.emit(slot))
	row.add_child(load)
	if slot != 0:
		var del := _btn("删除", Vector2(72, 40), 14)
		del.add_theme_stylebox_override("normal", _btn_style(Color(0.45, 0.16, 0.18, 0.55), Color(1, 1, 1, 0.18), 12))
		del.pressed.connect(func(): delete_slot_pressed.emit(slot))
		row.add_child(del)
	return panel


func show_settings() -> void:
	_hide_pages()
	_settings_overlay.visible = true
	_hide_game_nodes()


# ---------------------------------------------------------------- 更新检查

func _build_update_dialog() -> void:
	_update_overlay = Control.new()
	_update_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_update_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_update_overlay.visible = false
	_root.add_child(_update_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.03, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_overlay.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_update_overlay.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.98), 20, GOLD, 2))
	card.custom_minimum_size = Vector2(470, 0)
	center.add_child(card)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	_update_title = _label("发 现 新 版 本", 24, GOLD)
	_update_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_update_title)

	_update_body = _label("", 14, TEXT)
	_update_body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_update_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_update_body.custom_minimum_size = Vector2(420, 0)
	vb.add_child(_update_body)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(row)

	_update_download_btn = _btn("下载更新", Vector2(0, 44), 16)
	_update_download_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_download_btn.pressed.connect(func(): update_download_pressed.emit())
	row.add_child(_update_download_btn)

	_update_retry_btn = _btn("重新检查", Vector2(0, 44), 15)
	_update_retry_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_retry_btn.visible = false
	_update_retry_btn.pressed.connect(func(): update_check_pressed.emit())
	row.add_child(_update_retry_btn)

	_update_browser_btn = _btn("用浏览器打开", Vector2(0, 44), 15)
	_update_browser_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_update_browser_btn.visible = false
	_update_browser_btn.pressed.connect(func(): update_browser_pressed.emit())
	row.add_child(_update_browser_btn)

	var later := _btn("以后再说", Vector2(0, 44), 15)
	later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	later.pressed.connect(func():
		hide_update_dialog()
		update_later_pressed.emit())
	row.add_child(later)


func _toggle_update() -> void:
	_update_on = not _update_on
	_paint_update_button()
	if not _applying_prefs:
		update_toggled.emit(_update_on)


func _paint_update_button() -> void:
	if _s_update_button != null:
		_s_update_button.text = "更新检查：开" if _update_on else "更新检查：关"


func set_update_enabled(on: bool) -> void:
	_update_on = on
	_paint_update_button()


func set_app_version(v: String) -> void:
	if _update_version_label != null:
		_update_version_label.text = "当前版本 v%s" % v


func set_update_status(text: String, color := Color(1, 1, 1, 0.45)) -> void:
	if _update_status_label != null:
		_update_status_label.text = text
		_update_status_label.add_theme_color_override("font_color", color)


func show_update_found(latest: String) -> void:
	if _update_overlay == null:
		return
	_update_title.text = "发 现 新 版 本"
	_update_body.text = "当前 v%s，最新 v%s。\n是否现在下载更新？" % [UpdateFeedScript.current_version(), latest]
	if UpdateFeedScript.is_desktop():
		_update_body.text += "\n\n（PC 版不会自动替换正在运行的游戏，下载后请退出游戏再手动覆盖）"
	_update_download_btn.text = "下载更新"
	_update_download_btn.visible = true
	_update_download_btn.disabled = false
	_update_retry_btn.visible = false
	# PC 额外提供「打开发布页」，手机端保持原有按钮组合不变
	_update_browser_btn.text = "打开发布页" if UpdateFeedScript.is_desktop() else "用浏览器打开"
	_update_browser_btn.visible = UpdateFeedScript.is_desktop()
	_update_overlay.visible = true


func show_update_error(msg: String) -> void:
	if _update_overlay == null:
		return
	_update_title.text = "检 查 更 新 失 败"
	_update_body.text = msg
	_update_download_btn.visible = false
	_update_retry_btn.visible = true
	_update_browser_btn.visible = true
	_update_overlay.visible = true


func show_update_note(msg: String, retry := false) -> void:
	if _update_overlay == null:
		return
	_update_title.text = "更 新"
	_update_body.text = msg
	_update_download_btn.visible = false
	_update_retry_btn.visible = retry
	_update_browser_btn.visible = retry
	_update_overlay.visible = true


## 已下载完成但缺少「安装未知应用」授权：留一个可直接继续安装的按钮
func show_update_permission(msg: String) -> void:
	if _update_overlay == null:
		return
	_update_title.text = "需 要 授 权"
	_update_body.text = msg
	_update_download_btn.text = "继续安装"
	_update_download_btn.visible = true
	_update_download_btn.disabled = false
	_update_retry_btn.visible = false
	_update_browser_btn.visible = false
	_update_overlay.visible = true


func hide_update_dialog() -> void:
	if _update_overlay != null:
		_update_overlay.visible = false


func _build_help() -> void:
	var pair := _page_base()
	_help_overlay = pair[0]
	var center: CenterContainer = pair[1]
	var vb := _page_card(center, 880)
	_page_head(vb, "玩 法 说 明", "17 道具 · 16 事件 · 完整规则", show_settings)

	_help_scroll = ScrollContainer.new()
	_help_scroll.custom_minimum_size = Vector2(0, 470)
	_help_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vb.add_child(_help_scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 6)
	_help_scroll.add_child(box)

	_help_section(box, "基础规则")
	for line in [
		"棋盘是环形跑道：棋子从基地出发，绕场一周后进入终点跑道，四枚棋子全部到达终点即获胜。",
		"出基地：必须掷出 6 点（原始骰面为 6；场景修正后为 6 也可以）。掷出 6 点后本回合还能再掷一次。",
		"进终点：点数必须正好，多出来的点数不能走，该棋子本回合留在原地。",
		"安全格：每 4 格出现一个，停在上面会获得护盾，护盾可以免疫一次被吃棋。",
		"吃棋：开启「吃棋对决」后，攻守双方随机进入猜拳、点数博弈、时机对决、拔河对决之一；AI 或超时未操作的一方由系统兜底，攻方输或平则退回原位。",
		"走棋操作：短按棋子或走子按钮确认移动；在棋子上长按 0.45 秒只预览它的预计落点，松开恢复全部落点，拖动则取消选择并旋转视角。",
		"回合空投：一轮 = 场上每队各行动一次；每 5 轮（4 队即 20 个行动回合）天降一波 3~4 个补给点（保底 1 道具 + 1 未知事件），一波维持到下一波刷新，刷新时旧点清空。",
		"点位复用：空投点被踩中抽取后不会消失，其他队伍再次踩到同一点仍会再次触发，直到下一次整波刷新换新点。",
		"固定地形 · 弹簧：环道常驻 4 个弹簧，踩中向前或向后随机弹 1~5 格，落地再结算一次落点（不会连锁弹簧）；弹簧不消耗。",
		"固定地形 · 捕兽夹：环道常驻 2 个捕兽夹，踩中被夹住 1~3 个回合，期间该棋子不能被选中移动，护盾不抵挡。",
		"固定地形 · 疾风踏板：常驻 2 个，踩中向前推进 3 格，可直接冲过终点前的最后一跳。",
		"固定地形 · 传送门：常驻 2 个，踩中原地消失、在「前方最近的安全区」重新出现并直接获得护盾。",
		"固定地形 · 补给宝箱：常驻 2 个，踩中直接开箱抽一张道具；卡槽已满则空手而归。",
		"固定地形 · 尖刺陷阱：常驻 2 个，踩中后退 2 格并被破盾（最多退到第 1 格）。",
		"主题天灾：踩中「未知事件」空投点后由事件轮盘抽出（雷暴、龙卷风、洪水、沙尘暴、流星雨、极光等），与场景冲突的天灾不会进入该主题的轮盘。",
		"天罚：事件轮盘里的「上帝之手」「如来神掌」「万佛朝宗」「降龙有悔」会随机击毙一枚已出基地的棋子回基地；触发事件的队伍被选中概率为 50%，命中本队时触发棋子独占 60%。天罚无视护盾，不触发吃棋对决。",
		"场景规则可以在「设置 → 场景规则」整体关闭；关闭后各套地图只保留外观。",
	]:
		_help_line(box, line)

	_help_section(box, "各张地图的特殊规则")
	for i in THEME_NAMES.size():
		_help_line(box, "%s：%s" % [THEME_NAMES[i], HELP_THEME_RULES[i]])

	_help_section(box, "道具使用与目标规则")
	for line in [
		"每队最多持有 4 张道具，同类道具可以重复获得。人类玩家在掷骰前点击道具；需要目标时会弹出列表，AI 会按策略自动选择。",
		"护盾、狙击、换位、冰冻、漩涡、窃取、炸弹、极寒锁链、玉灵护体和虚空牵引结算后仍可掷骰；跃迁、传送、月影跃步和熔火冲锋会完成本次移动行动，疾风随后额外掷骰。",
		"前进类道具不能越过终点入口；后退类效果最多退到第 1 格，明确写“回基地”的道具除外。事件位移不会连锁触发落点格子或吃棋。",
		"护盾只抵挡说明中明确列出的吃棋、炸弹或虚空牵引等效果，不抵挡普通后退；冻结按整支队伍跳过下一次行动，重复施加不累积。",
		"主题独占内容只出现在对应地图；标注“主题加成”的公共内容在其他地图也能获得。",
	]:
		_help_line(box, line)

	_help_section(box, "道具图鉴 · 17 种")
	for id in ITEM_INFO:
		var info: Array = ITEM_INFO[id]
		_help_line(box, "%s：%s" % [info[0], HELP_ITEM_DESC.get(id, info[1])])

	_help_section(box, "命运事件 · 29 种")
	_help_line(box, "踩中命运格后，由当前回合玩家转动由 8 个选项组成的轮盘，结果不能跳过；联机由房主抽取结果并同步两端演出。")
	for e in HELP_EVENTS:
		_help_line(box, "%s：%s" % [e[0], e[1]])


func _help_section(box: VBoxContainer, title: String) -> void:
	box.add_child(_spacer(6))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var bar := ColorRect.new()
	bar.color = GOLD
	bar.custom_minimum_size = Vector2(4, 18)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(bar)
	row.add_child(_label(title, 17, GOLD))
	box.add_child(row)


func _help_line(box: VBoxContainer, text: String) -> void:
	var l := _label(text, 13, Color(0.88, 0.9, 0.96))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(l)


func show_help() -> void:
	_hide_pages()
	_help_overlay.visible = true
	_hide_game_nodes()
	if _help_scroll != null:
		_help_scroll.scroll_vertical = 0


## 打开存档槽选择页：records 来自 Main._save_records()
func show_save_slots(records: Array) -> void:
	_hide_pages()
	_save_overlay.visible = true
	_hide_game_nodes()
	_reset_save_confirm()
	for c in _save_box.get_children():
		c.queue_free()
	var by_slot := {}
	for rec in records:
		if rec is Dictionary:
			var s := int(rec.get("slot", 0))
			if s >= 1 and s <= SAVE_SLOTS_MAX:
				by_slot[s] = rec
	_save_hint.text = "%d / %d" % [by_slot.size(), SAVE_SLOTS_MAX]
	for slot in range(1, SAVE_SLOTS_MAX + 1):
		_save_box.add_child(_make_save_slot_row(slot, by_slot.get(slot, {})))


func hide_save_slots() -> void:
	_save_overlay.visible = false
	_reset_save_confirm()
	_show_game_nodes()
	# 回到对局：收起控制台与战报，避免 _show_game_nodes 把它们一起点亮
	_menu_panel.visible = false
	_menu_open = false
	_menu_button.text = "≡"
	_log_panel.visible = false
	_log_button.text = "战 报 ▾"


## 载入页正在显示时刷新数据；未打开则什么都不做
func refresh_load(records: Array) -> void:
	if _load_overlay != null and _load_overlay.visible:
		show_load(records)


func _make_save_slot_row(slot: int, rec: Dictionary) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.045), 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	panel.add_child(row)

	var tag := _label("【%02d】" % slot, 14, GOLD)
	tag.custom_minimum_size = Vector2(52, 0)
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(tag)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 2)
	row.add_child(info)
	if rec.is_empty():
		info.add_child(_label("空槽 · 保存到此槽", 15, Color(1, 1, 1, 0.45)))
	else:
		info.add_child(_label(String(rec.get("detail", "存档")), 14, TEXT))
		info.add_child(_label(String(rec.get("time_text", "")), 11, Color(1, 1, 1, 0.35)))

	var b := _btn("保存到此槽" if rec.is_empty() else "覆盖", Vector2(118, 40), 14)
	if rec.is_empty():
		b.pressed.connect(func():
			_reset_save_confirm()
			save_slot_pressed.emit(slot))
	else:
		b.add_theme_stylebox_override("normal", _btn_style(Color(0.45, 0.16, 0.18, 0.55), Color(1, 1, 1, 0.18), 12))
		b.pressed.connect(func(): _confirm_save_slot(slot, b))
	row.add_child(b)
	return panel


## 已占用槽：第一次点变「确认覆盖?」，2.5 秒内再点才真正保存
func _confirm_save_slot(slot: int, b: Button) -> void:
	if _save_confirm_slot == slot and Time.get_ticks_msec() <= _save_confirm_until:
		_reset_save_confirm()
		save_slot_pressed.emit(slot)
		return
	_reset_save_confirm()
	_save_confirm_slot = slot
	_save_confirm_btn = b
	_save_confirm_until = Time.get_ticks_msec() + 2500
	b.text = "确认覆盖?"
	var token := _save_confirm_until
	await get_tree().create_timer(2.5).timeout
	if _save_confirm_slot == slot and _save_confirm_until == token:
		_reset_save_confirm()


func _reset_save_confirm() -> void:
	if _save_confirm_btn != null and is_instance_valid(_save_confirm_btn):
		_save_confirm_btn.text = "覆盖"
	_save_confirm_btn = null
	_save_confirm_slot = -1
	_save_confirm_until = 0


## 点别处时取消「确认覆盖?」
func _input(event: InputEvent) -> void:
	if _save_confirm_slot < 0 or _save_overlay == null or not _save_overlay.visible:
		return
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
	elif event is InputEventScreenTouch and event.pressed:
		pos = event.position
	else:
		return
	if _save_confirm_btn != null and is_instance_valid(_save_confirm_btn) \
			and _save_confirm_btn.get_global_rect().has_point(pos):
		return
	_reset_save_confirm()


func show_lan() -> void:
	_hide_pages()
	_lan_overlay.visible = true
	_hide_game_nodes()
	lan_opened.emit()


func set_lan_status(text: String, color := Color(1, 1, 1, 0.55)) -> void:
	_lan_status.text = text
	_lan_status.add_theme_color_override("font_color", color)


func set_lan_rooms(rooms: Array) -> void:
	for c in _lan_rooms_box.get_children():
		c.queue_free()
	if rooms.is_empty():
		_lan_rooms_box.add_child(_label("还没有发现房间。确认两台设备在同一 Wi-Fi，或直接填房主 IP 加入。", 12, Color(1, 1, 1, 0.4)))
		return
	for r in rooms:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.045), 12))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		panel.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 1)
		row.add_child(info)
		var host_name := String(r.get("host", ""))
		info.add_child(_label("房号 %s%s" % [String(r.get("room", "")), " · " + host_name if host_name != "" else ""], 14, TEXT))
		info.add_child(_label("%s · %d/4 人 · %d 格棋盘" % [String(r.get("ip", "")), int(r.get("players", 1)), int(r.get("cells", 40))], 11, Color(1, 1, 1, 0.42)))
		var join := _btn("加入", Vector2(88, 38), 15)
		var ip := String(r.get("ip", ""))
		var room := String(r.get("room", ""))
		join.pressed.connect(func(): lan_join_pressed.emit(ip, room))
		row.add_child(join)
		_lan_rooms_box.add_child(panel)


func set_lan_hosting(text: String) -> void:
	_lan_host_info.text = text
	_lan_host_btn.disabled = true
	_lan_leave_btn.visible = true
	_lan_browse.visible = false


## 大厅座位表：房主看管理按钮（踢人 / AI 开关 / 开始），客机看准备与离开
func set_lan_lobby(lb: Dictionary, is_host: bool, my_seat: int) -> void:
	_lan_is_host = is_host
	_lan_my_seat = my_seat
	_lan_in_room = true
	_lan_lobby_panel.visible = true
	_lan_browse.visible = false
	_lan_host_box.visible = is_host
	_lan_host_btn.disabled = true
	_lan_leave_btn.visible = is_host
	var host_name2 := String(lb.get("host", ""))
	_lan_room_label.text = "房号 %s · 房主 %s" % [String(lb.get("room", "")), host_name2]
	for c in _lan_seats_box.get_children():
		c.queue_free()
	var seat_rows: Array = lb.get("seats", [])
	for s in 4:
		var st: Dictionary = seat_rows[s] if s < seat_rows.size() else {"seat": s, "name": "AI 补位", "ai": true}
		_lan_seats_box.add_child(_lan_seat_row(st))
	var humans := 0
	for st in seat_rows:
		if bool(st.get("connected", false)):
			humans += 1
	_lan_room_label.text += " · %d/4 人" % humans
	_lan_start_btn.visible = is_host
	_lan_ready_btn.visible = not is_host
	if is_host:
		var can := bool(lb.get("can_start", true))
		_lan_start_btn.disabled = not can
		_lan_start_btn.text = "开 始 对 局" if can else "等待所有玩家准备…"
	else:
		var mine_ready := false
		if my_seat >= 0 and my_seat < seat_rows.size():
			mine_ready = bool(seat_rows[my_seat].get("ready", false))
		_lan_ready_btn.text = "取消准备" if mine_ready else "准 备"


func _lan_seat_row(st: Dictionary) -> PanelContainer:
	var s := int(st.get("seat", 0))
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _flat(Color(1, 1, 1, 0.035), 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var dot := _label("●", 16, CAST_TEAM_COLORS[clampi(s, 0, 3)])
	dot.custom_minimum_size = Vector2(18, 0)
	dot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(dot)
	var nm := String(st.get("name", "AI 补位"))
	var title := "%d 号位 · %s" % [s + 1, nm]
	if bool(st.get("host", false)):
		title += "（房主）"
	if s == _lan_my_seat and not _lan_is_host:
		title += "（我）"
	var name_l := _label(title, 14, TEXT)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(name_l)
	var state_text := "空闲"
	var state_color := Color(1, 1, 1, 0.4)
	if bool(st.get("connected", false)):
		if bool(st.get("host", false)):
			state_text = "房主"
			state_color = GOLD
		elif bool(st.get("ready", false)):
			state_text = "已准备"
			state_color = Color("8ff0c0")
		else:
			state_text = "未准备"
			state_color = Color("ffb86b")
	elif bool(st.get("ai", false)):
		state_text = "AI 补位"
		state_color = Color("9ec5ff")
	var state_l := _label(state_text, 12, state_color)
	state_l.custom_minimum_size = Vector2(62, 0)
	state_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	state_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(state_l)
	if _lan_is_host and s > 0:
		if bool(st.get("connected", false)):
			var kick := _btn("踢出", Vector2(66, 32), 13)
			kick.add_theme_stylebox_override("normal", _btn_style(Color(0.45, 0.16, 0.18, 0.55), Color(1, 1, 1, 0.18), 10))
			kick.pressed.connect(func(): lan_kick_pressed.emit(s))
			row.add_child(kick)
		else:
			var ai_on := bool(st.get("ai", true))
			var ai := _btn("AI：开" if ai_on else "AI：关", Vector2(76, 32), 13)
			ai.pressed.connect(func(): lan_seat_ai_pressed.emit(s, not ai_on))
			row.add_child(ai)
	return panel


func set_lan_idle() -> void:
	_lan_host_info.text = "创建后房号会自动出现在附近房间列表里"
	_lan_host_btn.disabled = false
	_lan_leave_btn.visible = false
	_lan_lobby_panel.visible = false
	_lan_browse.visible = true
	_lan_host_box.visible = true
	_lan_start_btn.visible = false
	_lan_ready_btn.visible = false
	_lan_in_room = false
	_lan_my_seat = -1


func hide_start() -> void:
	_hide_pages()
	_show_game_nodes()
	_set_teams_open(false, false)
	_menu_panel.visible = false
	_menu_open = false
	_menu_button.text = "≡"
	_log_panel.visible = false
	_log_button.text = "战 报 ▾"


func set_sound(on: bool) -> void:
	_sound_on = on
	_sound_button.text = "音效：开" if on else "音效：关"
	if _s_sound_button != null:
		_s_sound_button.text = _sound_button.text


func set_music(on: bool) -> void:
	_music_on = on
	_music_button.text = "主题音乐：开" if on else "主题音乐：关"
	if _s_music_button != null:
		_s_music_button.text = _music_button.text


func set_voice_lang(lang: String) -> void:
	_voice_lang = "yue" if lang == "yue" else "zh"
	var text := "语音：粤语" if _voice_lang == "yue" else "语音：普通话"
	if _voice_button != null:
		_voice_button.text = text
	if _s_voice_button != null:
		_s_voice_button.text = text


func set_piece_series(series: String) -> void:
	_piece_series = "clay" if series == "clay" else "guofeng"
	var text := "棋子系列：黏土Q版" if _piece_series == "clay" else "棋子系列：国风"
	if _s_series_button != null:
		_s_series_button.text = text


## 画质档位：auto 自动 / hd 高清 2048 / std 标准 1024
func set_quality(mode: String) -> void:
	_piece_quality = mode if Arena.QUALITY_MODES.has(mode) else Arena.QUALITY_AUTO
	var text := "画质：自动"
	if _piece_quality == Arena.QUALITY_HD:
		text = "画质：高清 2048"
	elif _piece_quality == Arena.QUALITY_STD:
		text = "画质：标准 1024"
	if _s_quality_button != null:
		_s_quality_button.text = text
	if _s_quality_tip != null:
		_s_quality_tip.text = "角色贴图按档位在运行时缩放，当前上限 %d；自动档按设备可用内存选择" \
			% Arena.resolve_quality(_piece_quality)


## 外部改完画质后重贴选择界面预览
func refresh_preview() -> void:
	if _preview_stage != null:
		_show_preview(int(_char_styles[_char_team]))


## 当前所有可持久化的设定
func prefs() -> Dictionary:
	return {
		"mode": _mode,
		"level": _level,
		"theme": _theme_id,
		"cells": _board_cells,
		"styles": _char_styles.duplicate(),
		# 标记本存档已按 24 角色写入，读取时不做旧版系列迁移
		"char_layout": 24,
		"sound": _sound_on,
		"music": _music_on,
		"voice_lang": _voice_lang,
		"piece_series": _piece_series,
		"quality": _piece_quality,
		"pick_visible": _pick_visible,
		"items_open": _items_open,
		"duel": _duel_on,
		"rules": _rules_on,
		"update": _update_on,
		"player": _lan_player_name,
	}


## 套用本地存档的设定（不触发保存信号）
func apply_prefs(p: Dictionary) -> void:
	if p.is_empty():
		return
	_applying_prefs = true
	if p.has("mode"):
		_select_mode(clampi(int(p["mode"]), 0, 1))
	if p.has("level"):
		_select_level(clampi(int(p["level"]), 0, 2))
	if p.has("theme") and THEME_IDS.has(String(p["theme"])):
		_select_theme(String(p["theme"]))
	if p.has("cells"):
		_select_board_size(BOARD_SIZES.find(int(p["cells"])) if BOARD_SIZES.has(int(p["cells"])) else 0)
	if p.has("styles"):
		var st: Array = p["styles"]
		# 旧存档只有 0-11 的职业下标，系列另存在 piece_series；新存档写入 char_layout 后不再迁移
		var legacy_clay := int(p.get("char_layout", 0)) < 24 \
			and String(p.get("piece_series", "guofeng")) == "clay"
		for t in mini(st.size(), 4):
			var v := clampi(int(st[t]), 0, Arena.PIECE_STYLE_COUNT - 1)
			if legacy_clay and v < 12:
				v += 12
			_char_styles[t] = v
		_paint_char_ui()
		_show_preview(int(_char_styles[_char_team]))
	if p.has("sound"):
		set_sound(bool(p["sound"]))
		sound_toggled.emit(_sound_on)
	if p.has("music"):
		set_music(bool(p["music"]))
		music_toggled.emit(_music_on)
	if p.has("voice_lang"):
		set_voice_lang(String(p["voice_lang"]))
		voice_lang_changed.emit(_voice_lang)
	if p.has("piece_series"):
		set_piece_series(String(p["piece_series"]))
		piece_series_changed.emit(_piece_series)
	if p.has("quality"):
		set_quality(String(p["quality"]))
		quality_changed.emit(_piece_quality)
	if p.has("pick_visible"):
		_pick_visible = bool(p["pick_visible"])
		_pick_toggle.text = "走子列表：开" if _pick_visible else "走子列表：关"
	if p.has("items_open"):
		_items_open = bool(p["items_open"])
		_apply_items_position(false)
	if p.has("duel"):
		_duel_on = bool(p["duel"])
		_paint_duel_button()
	if p.has("rules"):
		_rules_on = bool(p["rules"])
		_paint_rules_button()
	if p.has("update"):
		_update_on = bool(p["update"])
		_paint_update_button()
	if p.has("player") and String(p["player"]).strip_edges() != "":
		_lan_player_name = String(p["player"]).strip_edges()
		if _lan_name_edit != null:
			_lan_name_edit.text = _lan_player_name
	_applying_prefs = false


func set_turn(text: String, color: Color) -> void:
	_turn_text = text
	_turn_short = text.replace("当前回合：", "")
	_turn_color = color
	_paint_turn_bar()


func set_dice(_value: int, _total := 0) -> void:
	pass


func set_roll_enabled(_on: bool, text := "") -> void:
	_hint_override = text


func set_teams(status: Array) -> void:
	for t in 4:
		if t >= _team_chips.size() or t >= status.size():
			continue
		var chip: Dictionary = _team_chips[t]
		var s: Dictionary = status[t]
		var name_l: Label = chip["name"]
		var tag := "  AI" if s["ai"] else ("  你" if bool(s.get("you", false)) else "")
		name_l.text = ("▶ " if s["current"] else "") + s["name"] + tag
		name_l.add_theme_color_override("font_color", s["color"])
		var info: Label = chip["info"]
		info.text = "%d/4 · 吃%d · 卡%d" % [s["finished"], s["captures"], s["cards"]]
		var panel: PanelContainer = chip["panel"]
		if s["current"]:
			panel.add_theme_stylebox_override("panel", _flat(Color(0.10, 0.12, 0.18, 0.94), 14, s["color"], 3))
		else:
			panel.add_theme_stylebox_override("panel", _flat(Color(0.035, 0.05, 0.085, 0.7), 14))


func log(text: String) -> void:
	if _log_label == null:
		return
	var lines: Array = Array(_log_label.text.split("\n"))
	if lines.size() == 1 and lines[0] == "":
		lines.clear()
	lines.append(text)
	while lines.size() > 8:
		lines.pop_front()
	_log_label.text = "\n".join(lines)


func set_cards(cards: Array, enabled: bool) -> void:
	for i in _card_buttons.size():
		var b: Button = _card_buttons[i]
		var labels: Array = _card_labels[i]
		if i < cards.size():
			var id: String = cards[i]
			var info: Array = ITEM_INFO.get(id, ["?", "", TEXT])
			labels[0].text = info[0]
			labels[1].text = info[1]
			labels[0].add_theme_color_override("font_color", info[2])
			b.add_theme_stylebox_override("normal", _btn_style(Color(info[2].r * 0.2, info[2].g * 0.2, info[2].b * 0.2, 0.92), info[2].darkened(0.15), 14))
			b.disabled = not enabled
			if id != _card_ids[i]:
				_card_ids[i] = id
				_pop_card(b)
		else:
			labels[0].text = "空"
			labels[1].text = ""
			labels[0].add_theme_color_override("font_color", Color(1, 1, 1, 0.28))
			b.add_theme_stylebox_override("normal", _btn_style(Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.07), 14))
			b.disabled = true
			_card_ids[i] = ""


## 新道具入栏：弹一下 + 金色描边闪光
func _pop_card(b: Button) -> void:
	b.pivot_offset = Vector2(39, 26)
	b.scale = Vector2(1.45, 1.45)
	var tw := create_tween()
	tw.tween_property(b, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func show_pick(options: Array, hint := "选择一枚棋子") -> void:
	_last_options = options.duplicate()
	_last_hint = hint
	for c in _pick_box.get_children():
		c.queue_free()
	if _pick_hint:
		_pick_hint.text = hint
	for opt in options:
		var b := _btn(opt["label"], Vector2(204, 46), 15)
		var col: Color = opt["color"]
		b.add_theme_stylebox_override("normal", _btn_style(Color(col.r * 0.35, col.g * 0.35, col.b * 0.35, 0.9), col))
		b.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		var idx: int = opt["index"]
		b.pressed.connect(func(): piece_pressed.emit(idx))
		_pick_box.add_child(b)
	_pick_panel.visible = _pick_visible


func hide_pick() -> void:
	_pick_panel.visible = false
	_last_options.clear()


func show_event(title: String, desc: String, color: Color) -> void:
	_event_title.text = title
	_event_title.add_theme_color_override("font_color", color)
	_event_desc.text = desc
	_event_card.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.96), 22, color, 3))
	_event_overlay.visible = true
	_event_overlay.modulate.a = 0.0
	if _event_tween and _event_tween.is_valid():
		_event_tween.kill()
	_event_tween = create_tween()
	_event_tween.tween_property(_event_overlay, "modulate:a", 1.0, 0.14)
	_event_tween.tween_interval(1.9)
	_event_tween.tween_property(_event_overlay, "modulate:a", 0.0, 0.26)
	_event_tween.tween_callback(func(): _event_overlay.visible = false)


## 道具播报：不依赖战报，直接居中放大展示
func show_item_toast(title: String, desc: String, color: Color) -> void:
	_toast_title.text = title
	_toast_title.add_theme_color_override("font_color", color.lightened(0.2))
	_toast_desc.text = desc
	_toast.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.95), 20, color, 3))
	_toast.pivot_offset = _toast.size * 0.5
	if _toast_tween and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast.modulate.a = 0.0
	_toast.scale = Vector2(0.86, 0.86)
	_toast_tween = create_tween()
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.14)
	_toast_tween.tween_property(_toast, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_toast_tween.set_parallel(false)
	_toast_tween.tween_interval(1.35)
	_toast_tween.set_parallel(true)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.30)
	_toast_tween.tween_property(_toast, "scale", Vector2(1.06, 1.06), 0.30)


## 道具施放信息条：顶部滑入 → 停留 → 淡出；只做动画的补充说明，不拦输入
func show_item_cast(team: int, item_id: String, target_text: String, effect_text: String) -> void:
	if _cast_bar == null:
		return
	var info: Array = ITEM_INFO.get(item_id, [item_id, "", Color("d8d8e8")])
	var accent: Color = info[2]
	var team_color: Color = CAST_TEAM_COLORS[clampi(team, 0, 3)]
	var team_name: String = DUEL_TEAM_NAMES[clampi(team, 0, 3)]
	_cast_left.text = "%s  使用了  %s" % [team_name, String(info[0])]
	_cast_right.text = target_text
	_cast_effect.text = effect_text
	_cast_effect.add_theme_color_override("font_color", accent.lightened(0.15))
	_cast_chip.color = team_color
	_cast_bar.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.92), 14, team_color, 2))
	_cast_bar.visible = true
	if _cast_tween and _cast_tween.is_valid():
		_cast_tween.kill()
	_cast_bar.modulate.a = 0.0
	_cast_bar.offset_top = _cast_base_top - 16.0
	_cast_bar.offset_bottom = _cast_base_bottom - 16.0
	_cast_tween = create_tween()
	_cast_tween.set_parallel(true)
	_cast_tween.tween_property(_cast_bar, "modulate:a", 1.0, 0.2)
	_cast_tween.tween_property(_cast_bar, "offset_top", _cast_base_top, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cast_tween.tween_property(_cast_bar, "offset_bottom", _cast_base_bottom, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_cast_tween.set_parallel(false)
	_cast_tween.tween_interval(1.4)
	_cast_tween.set_parallel(true)
	_cast_tween.tween_property(_cast_bar, "modulate:a", 0.0, 0.3)
	_cast_tween.tween_property(_cast_bar, "offset_top", _cast_base_top - 10.0, 0.3)
	_cast_tween.tween_property(_cast_bar, "offset_bottom", _cast_base_bottom - 10.0, 0.3)


func screen_flash(color: Color, strength := 0.32) -> void:
	_flash.color = Color(color.r, color.g, color.b, strength)
	var t := create_tween()
	t.tween_property(_flash, "color:a", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func show_result(kind: String, title: String, subtitle: String, color: Color, stats: String) -> void:
	_win_title.text = title
	_win_title.add_theme_color_override("font_color", color)
	_win_sub.text = subtitle
	_win_stats.text = stats
	if _win_card != null:
		var border := color if kind == "win" else Color(0.55, 0.64, 0.78, 0.55)
		_win_card.add_theme_stylebox_override("panel", _flat(Color(0.04, 0.055, 0.095, 0.97), 24, border, 2))
	if _win_rays != null:
		_win_rays.visible = true
		_win_rays.set_mood(kind, color)
	_win_overlay.visible = true
	if _win_tween and _win_tween.is_valid():
		_win_tween.kill()
	_win_overlay.modulate.a = 0.0
	_win_title.modulate.a = 0.0
	_win_tween = create_tween()
	_win_tween.set_parallel(true)
	_win_tween.tween_property(_win_overlay, "modulate:a", 1.0, 0.35)
	_win_tween.tween_property(_win_title, "modulate:a", 1.0, 0.45).set_delay(0.18)
	_win_tween.tween_property(_win_title, "scale", Vector2.ONE, 0.45) \
		.from(Vector2(0.72, 0.72)).set_delay(0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func show_win(title: String, color: Color, stats: String) -> void:
	show_result("win", title, "", color, stats)


func hide_win() -> void:
	_win_overlay.visible = false
	if _win_rays != null:
		_win_rays.visible = false


## 结算卡放射光：胜利金光旋转 + 星点，失败冷灰同心环
class VictoryRays extends Control:
	var mood := "win"
	var color := Color("ffd166")
	var _t := 0.0

	func set_mood(k: String, c: Color) -> void:
		mood = k
		color = c
		_t = 0.0
		queue_redraw()

	func _process(delta: float) -> void:
		if not visible:
			return
		_t += delta
		queue_redraw()

	func _draw() -> void:
		if size.x <= 1.0 or size.y <= 1.0:
			return
		var c := size * 0.5
		var far := maxf(size.x, size.y)
		if mood == "win":
			for i in 18:
				var a := _t * 0.22 + TAU * float(i) / 18.0
				var dir := Vector2(cos(a), sin(a))
				draw_line(c, c + dir * far, Color(color.r, color.g, color.b, 0.095), 34.0, true)
			for i in 26:
				var a2 := float(i) * 2.39 + _t * 0.7
				var rr := minf(size.x, size.y) * (0.20 + fmod(float(i) * 0.137, 0.26))
				draw_circle(c + Vector2(cos(a2), sin(a2)) * rr, 2.6,
					Color(color.r, color.g, color.b, 0.22))
		else:
			for i in 5:
				var rr2 := minf(size.x, size.y) * (0.16 + float(i) * 0.06) \
					+ sin(_t * 1.1 + float(i)) * 6.0
				draw_arc(c, rr2, 0.0, TAU, 64, Color(0.62, 0.70, 0.82, 0.05), 18.0, true)


func set_start_visible(v: bool) -> void:
	_start_overlay.visible = v
	_sync_preview_active()


## 轮盘绘制：八等分扇区 + 中心轴 + 金色外环（不依赖任何贴图）
class Wheel extends Control:
	var labels: Array = []
	var colors: Array = []

	func _draw() -> void:
		var c := size * 0.5
		var r: float = min(size.x, size.y) * 0.5 - 6.0
		var n := labels.size()
		if n <= 0:
			draw_circle(c, r, Color(0.08, 0.1, 0.15, 1.0))
			draw_arc(c, r, 0.0, TAU, 96, Color("f0cd8a"), 3.0, true)
			return
		var seg := TAU / float(n)
		for i in n:
			var a0 := -PI * 0.5 + seg * float(i)
			var col: Color = colors[i] if i < colors.size() else Color.WHITE
			var wedge := PackedVector2Array()
			wedge.append(c)
			var steps := 12
			for k in steps + 1:
				var a := a0 + seg * float(k) / float(steps)
				wedge.append(c + Vector2(cos(a), sin(a)) * r)
			var fill := Color(col.r * 0.42 + 0.04, col.g * 0.42 + 0.04, col.b * 0.42 + 0.05, 0.98)
			draw_colored_polygon(wedge, fill)
			var edge := c + Vector2(cos(a0), sin(a0)) * r
			draw_line(c, edge, Color(1, 1, 1, 0.16), 1.5)
			# 外缘高亮弧
			draw_arc(c, r - 2.0, a0, a0 + seg, 16, Color(col.r, col.g, col.b, 0.85), 3.0, true)
		var font := get_theme_default_font()
		if font:
			for i in n:
				var mid := -PI * 0.5 + seg * (float(i) + 0.5)
				var lp := c + Vector2(cos(mid), sin(mid)) * r * 0.66
				draw_string(font, lp + Vector2(-62.0, 6.0), String(labels[i]),
					HORIZONTAL_ALIGNMENT_CENTER, 124.0, 15, Color(1, 1, 1, 0.96))
		draw_circle(c, r * 0.24, Color(0.03, 0.04, 0.075, 1.0))
		draw_circle(c, r * 0.24, Color(0.95, 0.8, 0.45, 1.0), false, 2.5)
		draw_arc(c, r, 0.0, TAU, 96, Color("f0cd8a"), 3.0, true)
