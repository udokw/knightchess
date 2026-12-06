class_name Arena
extends Node3D
## 天空竞技场：程序化生成的全部场景美术（不依赖原版贴图）
##  - 暮色全景天空 + ACES 色调映射 + 辉光
##  - 悬浮石台 / 40 格环道 / 四条终点跑道 / 四角阵地 / 中央高台
##  - 程序化棋子（车削网格）、3D 骰子、落点与吃子特效

## 音频镜像出口：本机真正播放了一声合成音效 / 角色语音时发出。
## 房主端由 Main 转成 LAN 事件广播；客机端不本地发声，只回放广播，避免双响。
signal sfx_played(kind: String, vol_db: float, pitch: float)
signal voice_played(style: int, event: String, vol_db: float)

const TILE_SIZE := 100.0
## 画面清晰度调校：弱化辉光与雾、提升对比与暗部，避免“眼花缭乱”
const GLOW_SCALE := 0.32
const FOG_SCALE := 0.32
const AMBIENT_LIFT := 1.25
const SAT_SCALE := 0.92
const CONTRAST := 1.16
const TILE_TOP := 8.0
const DECK_HALF := 890.0
## 自然场景的地面高度：广场像真实村落广场一样贴着地面，而不是悬空的台子
const SCENE_GROUND := -70.0
## 骰子悬浮高度：必须高于中央水景的穹顶/悬浮金球（顶部约 y=213），否则会与拱形结构互穿
const DICE_HOME_BASE := Vector3(0, 396, 0)
const DICE_LAND := Vector3(0, 372, 0)
## 骰子整体缩放：2 倍于原尺寸，保证手机屏上点数清晰可读
const DICE_SCALE := 2.45

## 雷光带：整条连续 ribbon + 横向中心亮/边缘透明 + 纵向连续渐变。
## 逐段方片会在叠加处露出方框拼缝，这里用单张网格 + UV 衰减彻底消掉接缝。
const BOLT_RIBBON_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.7, 0.92, 1.0, 1.0);
uniform float energy = 3.0;
uniform float alpha = 1.0;
uniform float edge_pow = 1.8;
uniform float len_base = 1.15;
uniform float len_tip = 0.55;
void fragment() {
	float x = abs(UV.x - 0.5) * 2.0;
	float edge = 1.0 - clamp(x, 0.0, 1.0);
	float a = pow(edge, edge_pow);
	// 纵向按整条路径连续渐变：底端略强、云端收弱，段与段之间没有台阶
	float lon = mix(len_base, len_tip, clamp(UV.y, 0.0, 1.0));
	ALBEDO = tint.rgb * energy + vec3(1.0) * energy * 0.45 * pow(edge, 6.0);
	ALPHA = tint.a * a * lon * alpha;
}
"""

const DIE_FACES := {
	1: {"n": Vector3(1, 0, 0), "u": Vector3(0, 1, 0), "v": Vector3(0, 0, 1)},
	6: {"n": Vector3(-1, 0, 0), "u": Vector3(0, 1, 0), "v": Vector3(0, 0, -1)},
	2: {"n": Vector3(0, 1, 0), "u": Vector3(0, 0, 1), "v": Vector3(1, 0, 0)},
	5: {"n": Vector3(0, -1, 0), "u": Vector3(0, 0, 1), "v": Vector3(-1, 0, 0)},
	3: {"n": Vector3(0, 0, 1), "u": Vector3(1, 0, 0), "v": Vector3(0, 1, 0)},
	4: {"n": Vector3(0, 0, -1), "u": Vector3(-1, 0, 0), "v": Vector3(0, 1, 0)},
}

## 三套棋盘主题：天空 / 光照 / 雾 / 石材 / 金属 全部参数化
const THEMES := {
	"dusk": {
		"scene": "dusk",
		"sky": "res://assets/textures/sky_dusk.png", "sky_energy": 0.85,
		"ambient": 0.24, "exposure": 1.00, "saturation": 1.18, "glow": 0.7,
		"sun_color": "ffdcb8", "sun_energy": 2.0, "sun_rot": Vector3(-38, -56, 0),
		"fill_color": "6f8fd8", "fill_energy": 0.28,
		"fog_color": "8a93b8", "fog_energy": 0.20, "fog_density": 0.00003,
		"center_color": "ffb46b", "center_energy": 2.2,
		"stone_a": "c8d2e2", "stone_b": "b4c0d6", "stone_dark": "8e99b2", "deck": "7d879e",
		"tint_a": 0.94, "tint_b": 0.94, "tint_dark": 0.85, "tint_deck": 0.60,
		"gold": "d2a356", "gold_em": "a06a24",
		"chevron": "8e7440", "chevron_em": "c79a4e",
		"trim": "7fe3ff", "motes": "ffcf94",
	},
	"frost": {
		"scene": "frost",
		"sky": "res://assets/textures/sky_frost.png", "sky_energy": 0.95,
		"ambient": 0.24, "exposure": 0.84, "saturation": 1.04, "glow": 0.55,
		"sun_color": "e6f4ff", "sun_energy": 1.05, "sun_rot": Vector3(-64, 12, 0),
		"fill_color": "7fb0ff", "fill_energy": 0.40,
		"fog_color": "9ec4e0", "fog_energy": 0.14, "fog_density": 0.00002,
		"center_color": "bfe6ff", "center_energy": 1.7,
		"stone_a": "a9c0d8", "stone_b": "93aecb", "stone_dark": "5d7288", "deck": "6a7f96",
		"tint_a": 0.94, "tint_b": 0.94, "tint_dark": 0.78, "tint_deck": 0.62,
		"gold": "d8ecff", "gold_em": "4fa8dc",
		"chevron": "6f93a8", "chevron_em": "6fd4ff",
		"trim": "aef0ff", "motes": "e8f8ff",
	},
	"ember": {
		"scene": "ember",
		"sky": "res://assets/textures/sky_ember.png", "sky_energy": 0.80,
		"ambient": 0.30, "exposure": 0.96, "saturation": 1.26, "glow": 0.76,
		"sun_color": "ffb070", "sun_energy": 2.0, "sun_rot": Vector3(-58, -30, 0),
		"fill_color": "ff5a3a", "fill_energy": 0.30,
		"fog_color": "d98a6a", "fog_energy": 0.5, "fog_density": 0.00007,
		"center_color": "ff7a3a", "center_energy": 2.7,
		"stone_a": "8a6f66", "stone_b": "78605a", "stone_dark": "42333a", "deck": "3f3134",
		"tint_a": 1.0, "tint_b": 1.0, "tint_dark": 1.0, "tint_deck": 1.0,
		"gold": "e0a04a", "gold_em": "ff6a1e",
		"chevron": "c07038", "chevron_em": "ff9a3c",
		"trim": "ffb84a", "motes": "ffb066",
	},
	"jade": {
		"scene": "jade",
		"sky": "res://assets/textures/sky_jade.png", "sky_energy": 0.88,
		"ambient": 0.20, "exposure": 0.90, "saturation": 1.10, "glow": 0.62,
		"sun_color": "dcffd2", "sun_energy": 1.25, "sun_rot": Vector3(-50, 34, 0),
		"fill_color": "58c88a", "fill_energy": 0.32,
		"fog_color": "4f8a72", "fog_energy": 0.10, "fog_density": 0.00002,
		"center_color": "7cffb8", "center_energy": 2.1,
		"stone_a": "a6c6ac", "stone_b": "8cae96", "stone_dark": "45604e", "deck": "526f5c",
		"tint_a": 0.95, "tint_b": 0.95, "tint_dark": 0.88, "tint_deck": 0.72,
		"gold": "cbbb72", "gold_em": "4f9b62",
		"chevron": "7c9a6a", "chevron_em": "a8ff9a",
		"trim": "a8ffd0", "motes": "d8ffe0",
	},
	"void": {
		"scene": "void",
		"sky": "res://assets/textures/sky_void.png", "sky_energy": 0.92,
		"ambient": 0.26, "exposure": 0.90, "saturation": 1.16, "glow": 0.86,
		"sun_color": "c0b0ff", "sun_energy": 1.35, "sun_rot": Vector3(-70, -60, 0),
		"fill_color": "6a4fd8", "fill_energy": 0.42,
		"fog_color": "7a6ac0", "fog_energy": 0.40, "fog_density": 0.00006,
		"center_color": "a07cff", "center_energy": 2.6,
		"stone_a": "72729a", "stone_b": "5c5c80", "stone_dark": "2c2a44", "deck": "26243a",
		"tint_a": 0.95, "tint_b": 0.95, "tint_dark": 0.9, "tint_deck": 0.78,
		"gold": "bcacec", "gold_em": "7c5cff",
		"chevron": "6a5a9a", "chevron_em": "b8a0ff",
		"trim": "c8b8ff", "motes": "e0d8ff",
	},
	# 晴日草地：程序化晴空 + 暖砂台面，零泛光，主打松弛清晰的休闲感
	"cozy": {
		"scene": "cozy",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "B7DDEE", "sky_horizon": "FDF4E2",
		"ground_horizon": "EEF4DF", "ground_bottom": "CFE3C0",
		"ambient": 0.18, "exposure": 0.72, "saturation": 1.12, "glow": 0.0, "contrast": 1.24,
		"sun_color": "fff3da", "sun_energy": 1.18, "sun_rot": Vector3(-50, 62, 0),
		"fill_color": "d2e6f4", "fill_energy": 0.18,
		"fog_color": "e6f1e2", "fog_energy": 0.0, "fog_density": 0.0,
		"center_color": "ffe6b4", "center_energy": 0.6,
		"stone_a": "C3A87C", "stone_b": "B79C6E", "stone_dark": "8E744E", "deck": "BFA270",
		"deck_gain": 0.86,
		"tint_a": 0.84, "tint_b": 0.84, "tint_dark": 0.80, "tint_deck": 0.86,
		"gold": "B08748", "gold_em": "3A2C14",
		"chevron": "B99E74", "chevron_em": "4E3F26",
		"trim": "F2E0BA", "motes": "FFF6E2",
		"ground": "6A9446",
		# 环道踏步石比广场更浅，像被踩得发白的旧石板，路径一眼可读
		"path_a": "DFD2B4", "path_b": "CDBF9E",
		# 自然场景色板：夯土 / 木料 / 树叶 / 水面 / 远景山丘
		"nature": true,
		"soil": "A87F50", "wood": "6E4E32",
		"leaf_a": "3F7A30", "leaf_b": "33652A", "leaf_c": "5C9340",
		"water": "6FB6C8", "hill": "7FA85F",
	},
	# 沙海神庙：刺眼低角度日光、长影、暖砂台面
	"dune": {
		"scene": "dune",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "8FB8D8", "sky_horizon": "F6E0B4",
		"ground_horizon": "E8C88A", "ground_bottom": "C9A468",
		"ambient": 0.22, "exposure": 0.78, "saturation": 1.16, "glow": 0.14, "contrast": 1.26,
		"sun_color": "fff0c8", "sun_energy": 1.15, "sun_rot": Vector3(-30, -118, 0),
		"fill_color": "ffd08a", "fill_energy": 0.18,
		"fog_color": "d8b87a", "fog_energy": 0.08, "fog_density": 0.00002,
		"center_color": "ffd68a", "center_energy": 1.8,
		"stone_a": "C8B084", "stone_b": "B89C70", "stone_dark": "7E6440", "deck": "A8875A",
		"deck_gain": 0.92,
		"tint_a": 1.0, "tint_b": 1.0, "tint_dark": 0.90, "tint_deck": 0.78,
		"gold": "C8A050", "gold_em": "6A4A18",
		"chevron": "B89A6A", "chevron_em": "FFCF7A",
		"trim": "FFD88A", "motes": "FFE6B0",
		"ground": "B78E52",
		"path_a": "E8D8B8", "path_b": "D8C4A0",
		"soil": "C9A468", "wood": "7A5A3A",
		"leaf_a": "6A8A4A", "leaf_b": "557A3C", "leaf_c": "8A9A5A",
		"water": "6FB6C8",
	},
	# 齿轮高塔：室内暖琥珀灯、黄铜机关盘、深色天顶
	"clock": {
		"scene": "clock",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "0E0B08", "sky_horizon": "6A4A20",
		"ground_horizon": "2A1E12", "ground_bottom": "0A0806",
		"ambient": 0.30, "exposure": 0.92, "saturation": 1.05, "glow": 0.70, "contrast": 1.14,
		"sun_color": "ffcf94", "sun_energy": 1.3, "sun_rot": Vector3(-76, 20, 0),
		"fill_color": "5a6a8a", "fill_energy": 0.30,
		"fog_color": "4a3a24", "fog_energy": 0.22, "fog_density": 0.00004,
		"center_color": "ffc46a", "center_energy": 2.0,
		"stone_a": "C8A464", "stone_b": "B08C50", "stone_dark": "5A4024", "deck": "8A6434",
		"deck_gain": 0.98,
		"tint_a": 1.0, "tint_b": 1.0, "tint_dark": 0.90, "tint_deck": 0.82,
		"gold": "E0B060", "gold_em": "8A5A18",
		"chevron": "A87A3C", "chevron_em": "FFD28A",
		"trim": "FFD28A", "motes": "FFD8A0",
		"ground": "6A4A28",
		"path_a": "D8B070", "path_b": "C8A060",
		"soil": "5A3A1E", "wood": "4A2E16",
		"leaf_a": "4A3A24", "leaf_b": "3A2C1A", "leaf_c": "5A4630",
		"water": "FFC46A",
	},
	# 拙政园·曲廊：清晨逆光，白墙黛瓦、木廊、荷池与太湖石
	"suzhou": {
		"scene": "suzhou",
		"sky": "res://assets/hdri/forest_grove_4k.hdr", "sky_energy": 1.0,
		"sky_top": "B8D2CE", "sky_horizon": "FFE6C2",
		"ground_horizon": "DCE6D4", "ground_bottom": "9FB89A",
		"realistic": true, "volumetric": 0.6,
		"cell_shape": "hex",
		"ambient": 0.22, "exposure": 0.72, "saturation": 1.04, "glow": 0.18, "contrast": 1.18,
		"sun_color": "fff2dc", "sun_energy": 2.5, "sun_rot": Vector3(-32, -144, 0),
		"fill_color": "cfdcd6", "fill_energy": 0.55,
		"fog_color": "c9d6d2", "fog_energy": 0.10, "fog_density": 0.00009,
		"center_color": "ffd9a0", "center_energy": 1.2,
		"stone_a": "C9CDBE", "stone_b": "B4BAA8", "stone_dark": "72786A", "deck": "8E9484",
		"deck_gain": 0.90,
		"tint_a": 0.92, "tint_b": 0.92, "tint_dark": 0.82, "tint_deck": 0.72,
		"gold": "B08A4A", "gold_em": "6A4A18",
		"chevron": "8E8A6A", "chevron_em": "D8C07A",
		"trim": "D8E8D0", "motes": "FFE8C0",
		"ground": "6F8A58",
		"path_a": "B8B098", "path_b": "A79E86",
		"nature": true,
		"soil": "8A6A48", "wood": "6A4630",
		"leaf_a": "4F7A44", "leaf_b": "3F6538", "leaf_c": "7A9A58",
		"water": "6FA8A0", "hill": "7A8A6A",
	},
	# 太和殿·金砖广场：午后偏西暖光，灰砖广场、金砖圆盘、汉白玉台基与金瓦红墙
	"taihe": {
		"scene": "taihe",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "2F6BA8", "sky_horizon": "8FBCE4",
		"ground_horizon": "A8BECC", "ground_bottom": "7E8286",
		"realistic": true, "volumetric": 0.22,
		"cell_shape": "square",
		"ambient": 0.40, "exposure": 0.83, "saturation": 1.03, "glow": 0.12, "contrast": 1.15,
		"sun_color": "ffe8c2", "sun_energy": 2.9, "sun_rot": Vector3(-33, -25, 0),
		"fill_color": "c6d8ea", "fill_energy": 0.55,
		"fog_color": "cbd9e6", "fog_energy": 0.08, "fog_density": 0.00006,
		"center_color": "ffe0a8", "center_energy": 1.0,
		"stone_a": "C9BFAA", "stone_b": "B9AD94", "stone_dark": "6E6454", "deck": "8C8578",
		"deck_gain": 0.92,
		"tint_a": 0.92, "tint_b": 0.90, "tint_dark": 0.84, "tint_deck": 0.74,
		"gold": "D6A94E", "gold_em": "7A5218",
		"chevron": "8A7A5C", "chevron_em": "FFD68A",
		"trim": "FFE0A8", "motes": "FFE8C0",
		"ground": "8A8070",
		"path_a": "CDBFA4", "path_b": "BFB094",
		"nature": true,
		"soil": "8A7A64", "wood": "8A3B2E",
		"leaf_a": "5A7A48", "leaf_b": "486A3C", "leaf_c": "7A9658",
		"water": "6FA8B8", "hill": "8A8A78",
		"fog_tint": "d3dfe8",
	},
	# 平遥古城·雨街：阴天漫射 + 湿青石镜面，冷灰天光里只留暖灯笼做层次
	"pingyao": {
		"scene": "pingyao",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "9AA6AE", "sky_horizon": "D8DAD2",
		"ground_horizon": "A8B0AE", "ground_bottom": "6E7674",
		"realistic": true, "volumetric": 0.55, "ssr": true,
		"cell_shape": "slab",
		"ambient": 0.95, "exposure": 0.95, "saturation": 1.02, "glow": 0.10, "contrast": 1.10,
		"sun_color": "eef3f5", "sun_energy": 1.15, "sun_rot": Vector3(-52, -20, 0),
		"fill_color": "bccdd8", "fill_energy": 0.55,
		"fog_color": "bcc4c4", "fog_energy": 0.18, "fog_density": 0.00010,
		"center_color": "ffb066", "center_energy": 1.10,
		"stone_a": "8A969C", "stone_b": "7A868C", "stone_dark": "424C52", "deck": "5E6A70",
		"deck_gain": 0.94,
		"tint_a": 0.96, "tint_b": 0.94, "tint_dark": 0.88, "tint_deck": 0.72,
		"gold": "B08A4A", "gold_em": "5A3A14",
		"chevron": "8A9298", "chevron_em": "E8C88A",
		"trim": "FFC98A", "motes": "FFD8A8",
		"ground": "4E585E",
		"path_a": "9EAAB0", "path_b": "8E9AA1",
		"nature": true,
		"soil": "4A5054", "wood": "5A3A2A",
		"leaf_a": "4E6A4A", "leaf_b": "3E563C", "leaf_c": "6E8A58",
		"water": "7E9298", "hill": "66747C",
		"fog_tint": "c6cccc",
	},
	# 陆家嘴·滨江台：蓝调时刻的湿花岗岩江台，对岸外滩灯带 + 陆家嘴三件套
	"lujiazui": {
		"scene": "lujiazui",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "1A2A52", "sky_horizon": "6278A6",
		"ground_horizon": "2A3A5C", "ground_bottom": "18223A",
		"realistic": true, "volumetric": 0.55, "ssr": true,
		"cell_shape": "mixed",
		"ambient": 0.66, "exposure": 1.04, "saturation": 1.10, "glow": 1.25, "contrast": 1.12,
		"sun_color": "A8C0E8", "sun_energy": 0.60, "sun_rot": Vector3(-16, -150, 0),
		"fill_color": "5A7AAA", "fill_energy": 0.70,
		"fog_color": "2A3A5C", "fog_energy": 0.22, "fog_density": 0.00005,
		"center_color": "8FC8FF", "center_energy": 1.15,
		# 石材（亮）与沥青地面（暗）拉开明度差，格子才从广场里读出来
		"stone_a": "A8B6C6", "stone_b": "34404F", "stone_dark": "2A3442", "deck": "62718A",
		"deck_gain": 1.04,
		"tint_a": 0.98, "tint_b": 0.96, "tint_dark": 0.92, "tint_deck": 1.0,
		"gold": "C8D8E8", "gold_em": "5A9AC8",
		"chevron": "5A6A7C", "chevron_em": "8FD8FF",
		"trim": "9FE0FF", "motes": "CFE8FF",
		"ground": "2A3242",
		"path_a": "8E9AAA", "path_b": "818D9D",
		"nature": false,
		"soil": "1A2230", "wood": "3A2C1E",
		"leaf_a": "24443A", "leaf_b": "1C3830", "leaf_c": "2E5244",
		"water": "0E2236", "hill": "1A2234",
		"fog_tint": "1A2840",
	},
	# 威尼斯·晨运河：日出偏左侧光，伊斯特拉白石 + 粉/赭灰泥，运河与拱桥
	"venice": {
		"scene": "venice",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "7E9FC4", "sky_horizon": "FFD9A6",
		"ground_horizon": "DCC9B0", "ground_bottom": "8A7E72",
		"realistic": true, "volumetric": 0.30, "ssr": true,
		"cell_shape": "square",
		"ambient": 0.38, "exposure": 0.88, "saturation": 1.06, "glow": 0.32, "contrast": 1.12,
		"sun_color": "FFD9A0", "sun_energy": 2.7, "sun_rot": Vector3(-20, -128, 0),
		"fill_color": "A8C4DC", "fill_energy": 0.42,
		"fog_color": "E6D8C6", "fog_energy": 0.12, "fog_density": 0.000035,
		"center_color": "FFE0B0", "center_energy": 1.0,
		# 伊斯特拉白石亮、铺地暗，方石格子才从广场里读得出来
		"stone_a": "E0D6C2", "stone_b": "CEC3AD", "stone_dark": "6A5E4E", "deck": "8E8272",
		"deck_gain": 0.92,
		"tint_a": 0.98, "tint_b": 0.96, "tint_dark": 0.86, "tint_deck": 0.80,
		"gold": "C8A050", "gold_em": "7A5218",
		"chevron": "8A7E6A", "chevron_em": "FFD9A0",
		"trim": "FFE0B8", "motes": "FFE8C8",
		"ground": "9A8E7E",
		"path_a": "D8CCB4", "path_b": "C9BCA4",
		"nature": true,
		"soil": "7A5A3E", "wood": "5A3A22",
		"leaf_a": "5E7A48", "leaf_b": "46603A", "leaf_c": "7A9458",
		"water": "4E7E8A", "hill": "8A8A7A",
		"fog_tint": "EADCC8",
	},
	# 冰岛黑沙滩·玄武岩：风暴天冷银压色，黑沙/黑海/六棱柱节理
	"iceland": {
		"scene": "iceland",
		"sky": "", "sky_energy": 0.68,
		"sky_top": "34404A", "sky_horizon": "93A2AC",
		"ground_horizon": "46515A", "ground_bottom": "0B0E11",
		"realistic": true, "volumetric": 0.55, "ssr": true,
		"cell_shape": "hex",
		"ambient": 0.30, "exposure": 0.92, "saturation": 1.10, "glow": 0.10, "contrast": 1.22,
		"sun_color": "DCE8F0", "sun_energy": 1.45, "sun_rot": Vector3(-16, -38, 0),
		"fill_color": "8FA6B8", "fill_energy": 1.05,
		"fog_color": "6F7D88", "fog_energy": 0.45, "fog_density": 0.00008,
		"center_color": "C8DCE8", "center_energy": 0.9,
		# 六棱格与柱子同系：深玄武岩，顶面留一档亮灰把六边形读出来
		"stone_a": "565E66", "stone_b": "414850", "stone_dark": "0D0F11", "deck": "191C1F",
		"deck_gain": 0.80,
		"tint_a": 1.0, "tint_b": 0.98, "tint_dark": 0.95, "tint_deck": 0.90,
		"gold": "B8C4CC", "gold_em": "5A7688",
		"chevron": "9FB0BA", "chevron_em": "EAF4F8",
		"trim": "CFE0E8", "motes": "E8F2F6",
		"ground": "141618",
		"path_a": "4A5158", "path_b": "383E45",
		"nature": false,
		"soil": "121416", "wood": "4A3E32",
		"leaf_a": "4E5E44", "leaf_b": "3E4E38", "leaf_c": "6E7A52",
		"water": "16242A", "hill": "2A3036",
		"fog_tint": "B4C2CA",
	},
	# 星辉营地：星夜林间空地，帐篷 + 篝火 + 萤火
	"camp": {
		"scene": "camp",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "0E1A2E", "sky_horizon": "26405E",
		"ground_horizon": "1A2A3A", "ground_bottom": "070C14",
		"realistic": true, "volumetric": 0.35, "ssr": false,
		"cell_shape": "square",
		"ambient": 0.62, "exposure": 1.02, "saturation": 1.05, "glow": 0.42, "contrast": 1.16,
		"sun_color": "9FC0E0", "sun_energy": 1.35, "sun_rot": Vector3(-58, 24, 0),
		"fill_color": "4A70A8", "fill_energy": 1.55,
		"fog_color": "1A2C40", "fog_energy": 0.22, "fog_density": 0.00005,
		"center_color": "FFB46B", "center_energy": 2.2,
		"stone_a": "A8A89A", "stone_b": "8E8C80", "stone_dark": "3A3E42", "deck": "5A4E40",
		"deck_gain": 1.0,
		"tint_a": 0.98, "tint_b": 0.96, "tint_dark": 0.88, "tint_deck": 0.82,
		"gold": "C8A050", "gold_em": "A05A1A",
		"chevron": "6A7A5A", "chevron_em": "BFE8C8",
		"trim": "9FE8C8", "motes": "D8F0C8",
		"ground": "22301E",
		"path_a": "5A4E3E", "path_b": "4A4034",
		"nature": true,
		"soil": "2A2018", "wood": "4A3424",
		"leaf_a": "1E3A2A", "leaf_b": "16301E", "leaf_c": "345840",
		"water": "1E3A44", "hill": "18242A",
		"fog_tint": "1E3044",
	},
	# 雷域：冷青白雷暴高原，青灰石板台面 + 雷门石阵 + 引雷塔 + 悬浮雷岩
	"leiyu": {
		"scene": "leiyu",
		"sky": "", "sky_energy": 1.0,
		"sky_top": "0E1A22", "sky_horizon": "5A8496",
		"ground_horizon": "2A3A44", "ground_bottom": "0A1216",
		"realistic": true, "volumetric": 1.45, "ssr": false,
		"cell_shape": "slab",
		"ambient": 0.40, "exposure": 1.22, "saturation": 1.02, "glow": 0.55, "contrast": 1.34,
		"sun_color": "D6ECFF", "sun_energy": 1.10, "sun_rot": Vector3(-52, -118, 0),
		"fill_color": "7FD8F5", "fill_energy": 0.34,
		"fog_color": "2C566A", "fog_energy": 0.28, "fog_density": 0.00010,
		"center_color": "BFEFFF", "center_energy": 2.0,
		"stone_a": "7A95A4", "stone_b": "647E8E", "stone_dark": "22323C",
		"deck": "445D6B", "deck_gain": 0.95,
		"tint_a": 1.0, "tint_b": 0.98, "tint_dark": 0.92, "tint_deck": 0.90,
		"gold": "9FD8E8", "gold_em": "2F7F9F",
		"chevron": "8FC8DC", "chevron_em": "D8F4FF",
		"trim": "D8F4FF", "motes": "E8FBFF",
		"ground": "101A22",
		"path_a": "6A8292", "path_b": "566C7A",
		"nature": false,
		"soil": "16222A", "wood": "46525C",
		"leaf_a": "2A3C48", "leaf_b": "1E2E38", "leaf_c": "3E5260",
		"water": "3A6A8A", "hill": "1E2E38",
		"fog_tint": "35606E",
	},
}

var team_colors: Array = []
var theme_id := "dusk"
var _env: Environment
var _sun: DirectionalLight3D
var _fill_light: DirectionalLight3D
var _center_light: OmniLight3D
var _cam_fill: DirectionalLight3D
var _motes_mat: StandardMaterial3D
var _base_rings: Array = []
var _base_lights: Array = []
var _base_gems: Array = []
var _base_flags: Array = []
var _active_team := -1
var _movable_fx: Array = []
var _movable_halos: Array = []
var _sel_rings: Array = []
var _sel_orbs: Array = []
var _selected: Node3D
var _center_orb: Node3D
var _stone_a: StandardMaterial3D
var _stone_b: StandardMaterial3D
var _stone_dark: StandardMaterial3D
var _deck_top: StandardMaterial3D
var _gold: StandardMaterial3D
var _trim: StandardMaterial3D
var _chevron: StandardMaterial3D
var _team_metal: Array = []
var _team_glow: Array = []
var _team_soft: Array = []
# 自然场景材质：夯土 / 木料 / 树叶 / 水面
var _soil: StandardMaterial3D
var _wood: StandardMaterial3D
var _leaf_a: StandardMaterial3D
var _leaf_b: StandardMaterial3D
var _leaf_c: StandardMaterial3D
var _water: StandardMaterial3D
# 环道踏步石：比广场浅一档，让"路"从广场里浮出来
var _path_a: StandardMaterial3D
var _path_b: StandardMaterial3D
# 场景层：地形 / 远景 / 道具 / 专属光源，随主题整组重建
const WorldBuilderScript := preload("res://src/WorldBuilder.gd")
## 12 职业 Q 版棋子（国风 / 黏土 Q 版两系列）
const PR := preload("res://src/PieceRig.gd")
const PACT := preload("res://src/PieceActionKit.gd")
var _world: Node3D
## 雷域最近那座断柱的两级方形础石中心：截图特写用
var leiyu_plinth_pos := Vector3.ZERO
var _scene_id := ""
var _camp_fires: Array = []
var _noise_tex: NoiseTexture2D
## 由原石纹提亮而来的浅色细节贴图：能直接当反照率用，又不会把广场压成黑片
var _stone_light: Texture2D
var _stone_rgh: Texture2D
var _shadow_tex: Texture2D
var _pawn_mesh: ArrayMesh

var _dice: Node3D
var _fx: Node3D
## 天灾用的全屏闪色（Arena 自己持有，避免依赖 HUD 时序）
var _fx_flash: ColorRect
var _motes: MultiMeshInstance3D
var _marks: Array = []
var _piece_marks: Array = []
var _time := 0.0
var _rolling := false
var _dice_locked := false
var _dice_home := DICE_HOME_BASE
## 投掷拖影：骰子飞行时留下的一串渐淡光点
var _dice_trail: Array = []
var _dice_trail_pts: Array = []
var _tile_size := TILE_SIZE
var _board_scale := 1.0

# 安全格 3D 标记
var _safe_marks: Array = []
# 随机事件格与随机空投物（会频繁增删）
var _event_nodes: Array = []
var _drop_nodes: Array = []
## 固定捕兽夹：ring index → 两片夹板，触发时咬合
var _trap_pads: Dictionary = {}
## 固定地形视觉计数：kind → 已生成的个数（自测用，确保与逻辑表一致）
var _fixed_visuals: Dictionary = {}
## 环道格节点：ring index → tile（雷坑 / 落雷特效挂点）
var _tile_nodes: Dictionary = {}
## 雷域炸雷坑：ring index → Node3D
var _craters: Dictionary = {}
# 主题环境粒子
var _theme_mm: MultiMeshInstance3D
var _theme_pts: Array = []
var _theme_kind := "dusk"
## 雷域风暴氛围：持续雨幕、远景闪电与天光脉冲
var _storm_root: Node3D
var _storm_rain: CPUParticles3D
var _storm_flash_light: DirectionalLight3D
var _storm_flash_t := 2.4
var _storm_bolt_cd := 0.0
# 棋子拟人动画数据
var _actors: Array = []
## 程序化音效合成器（由 Main 注入，内部用 fx_sound 调用）
var sfx: Node = null
## false 时本地表现不再发声：客机完全由房主广播的音频事件驱动，避免同一声音播两遍。
var local_sfx_enabled := true
## 胜负音效按各端自己的视角播放（赢家听 victory、输家听 defeat），不参与网络镜像。
const LOCAL_ONLY_SFX := ["victory", "defeat"]
## 音效漏接只警告一次，避免逐格走子时刷屏
var _sfx_warned := false
## 天灾单体命中：同帧多枚合并成一次闷响，避免叠音爆音
var _w_hit_batch := 0
var _w_hit_pending := false
var _w_hit_cool := 0

## 国风十二侠（与 PIECE_SLUGS["guofeng"] 同序）
const PIECE_STYLE_NAMES_GUOFENG := [
	"剑客", "道士", "弓手", "帝王", "暗器", "镖师",
	"女将", "机关师", "丹士", "乐师", "影卫", "御龙",
]
## 黏土十二职业（与 PIECE_SLUGS["clay"] 同序）
const PIECE_STYLE_NAMES := [
	"骑士", "法师", "弓手", "国王", "刺客", "守卫", "女武神", "机械兵",
	"炼金术士", "吟游诗人", "忍者", "龙骑士",
]
## 选择界面与每队独立系列共用的下标：0-11 国风，12-23 黏土
const PIECE_STYLE_COUNT := 24
## 24 下标 -> 系列名（供选择界面 / 每队独立系列共用）
static func style_series(style: int) -> String:
	return "clay" if style >= 12 else "guofeng"
## 24 下标 -> 系列内职业下标（0-11）
static func style_class(style: int) -> int:
	return posmod(style, 12)
## 24 下标 -> 资产 slug
static func slug_of_style(style: int) -> String:
	var series := style_series(style)
	var slugs: Array = PIECE_SLUGS.get(series, PIECE_SLUGS["guofeng"])
	return String(slugs[style_class(style)])
## 24 下标 -> 中文正式名；两个“弓手”带系列后缀，避免同名混淆
static func style_name(style: int) -> String:
	var series := style_series(style)
	var names: Array = PIECE_STYLE_NAMES if series == "clay" else PIECE_STYLE_NAMES_GUOFENG
	var nm := String(names[style_class(style)])
	if nm == "弓手":
		nm += "（黏土）" if series == "clay" else "（国风）"
	return nm
## 12 职业 × 2 系列的 3D 资产 slug（与 assets/pieces/<slug> 一一对应）
## 单职业定版模型覆盖：剑客默认用带 4096 PBR 与五官的 hy3d 版
## （final_swordsman.glb 当前与 fix8 字节一致，背面肩线有白片）
const PIECE_GLB_PREFER := {
	"swordsman": "res://assets/pieces/swordsman/gen/final_swordsman_hy3d.glb",
}

const PIECE_SLUGS := {
	"guofeng": [
		"swordsman", "daoshi", "gongshou", "diwang", "anqi", "biaoshi",
		"nvjiang", "jiguan", "danshi", "yueshi", "yingwei", "yulong",
	],
	"clay": [
		"clay_knight", "clay_mage", "clay_archer", "clay_king", "clay_assassin",
		"clay_guard", "clay_valkyrie", "clay_mech", "clay_alchemist",
		"clay_bard", "clay_ninja", "clay_dragoon",
	],
}
## 过渡期兜底色：还没拿到 final_<id>.glb 的角色，用概念图中位色平涂，
## 避免整盘棋子是一色灰。拿到正式贴图后自动不再使用。
const PIECE_FALLBACK_TINT := {
	"swordsman": Color(0.667, 0.533, 0.514),
	"daoshi": Color(0.604, 0.565, 0.545),
	"gongshou": Color(0.545, 0.494, 0.463),
	"diwang": Color(0.506, 0.424, 0.412),
	"anqi": Color(0.447, 0.396, 0.451),
	"biaoshi": Color(0.482, 0.420, 0.427),
	"nvjiang": Color(0.514, 0.369, 0.380),
	"jiguan": Color(0.420, 0.349, 0.341),
	"danshi": Color(0.514, 0.427, 0.424),
	"yueshi": Color(0.663, 0.643, 0.631),
	"yingwei": Color(0.318, 0.322, 0.369),
	"yulong": Color(0.369, 0.404, 0.396),
	"clay_knight": Color(0.675, 0.510, 0.490),
	"clay_mage": Color(0.467, 0.486, 0.561),
	"clay_archer": Color(0.592, 0.533, 0.443),
	"clay_king": Color(0.682, 0.490, 0.357),
	"clay_assassin": Color(0.408, 0.388, 0.447),
	"clay_guard": Color(0.435, 0.412, 0.408),
	"clay_valkyrie": Color(0.659, 0.565, 0.482),
	"clay_mech": Color(0.490, 0.388, 0.373),
	"clay_alchemist": Color(0.533, 0.471, 0.416),
	"clay_bard": Color(0.718, 0.506, 0.420),
	"clay_ninja": Color(0.329, 0.318, 0.427),
	"clay_dragoon": Color(0.588, 0.416, 0.412),
}
## 浅色职业曝光补偿（无额外美术成本）：按 albedo 平均亮度实测，仅对最亮的几件轻微压暗，
## 避免在园林 / 金殿这类强光主题下整片发白糊掉。1.0 表示不处理。
const PIECE_EXPOSURE_GAIN := {
	"daoshi": 0.94,
	"yueshi": 0.92,
	"swordsman": 0.94,
	"clay_king": 0.90,
	"clay_bard": 0.92,
	"clay_valkyrie": 0.86,
}
## 调色验收用：命令行临时覆盖单件增益（--gain=slug:0.9,...），不改常量、不落盘
static var debug_gain := {}

## 单件曝光增益：命令行覆盖优先，其次走常量表
static func piece_gain(slug: String) -> float:
	if debug_gain.has(slug):
		return float(debug_gain[slug])
	return float(PIECE_EXPOSURE_GAIN.get(slug, 1.0))
## 3D 资产场景缓存：slug → PackedScene（缺失时为空）
var _piece_scene_cache := {}
## slug → 实际加载的 GLB 路径（用于找同目录 albedo 贴图）
var _piece_path_cache := {}

## ---------------------------------------------------------------- 画质分级
## 标准发布包：角色贴图母版 2048（assets/pieces_lod），运行时按设备可用内存自动降到 1024；
## PC 满血包（custom_features 带 piece_tex_full）：直接用仓库里的 4096 原图，仓库原件不改。
const QUALITY_AUTO := "auto"
const QUALITY_HD := "hd"
const QUALITY_STD := "std"
const QUALITY_MODES := [QUALITY_AUTO, QUALITY_HD, QUALITY_STD]
## 2048 母版目录：文件名与 GLB 同名（final_<slug>_xxx_albedo.png）
const LOD_ALBEDO_DIR := "res://assets/pieces_lod"
## 运行期生效的贴图边长上限（由画质档位解析而来；Hud 预览与对局共用）
static var texture_max := 2048
## 缩放后的贴图缓存：路径|边长 → 共用实例，避免每枚棋子各存一份
static var _albedo_tex_cache := {}

## 当前构建的角色贴图母版边长：标准包 2048，PC 满血包 4096
static func build_master_max() -> int:
	return 4096 if OS.has_feature("piece_tex_full") else 2048


## 画质档位 → 实际贴图边长；auto 按设备当前可用物理内存分档
static func resolve_quality(q: String) -> int:
	if OS.has_feature("piece_tex_lite"):
		return 1024
	if q == QUALITY_STD:
		return 1024
	if q == QUALITY_HD:
		return mini(2048, build_master_max())
	var info := OS.get_memory_info()
	var avail := int(info.get("available", 0))
	if avail <= 0:
		avail = int(info.get("physical", 0))
	var gb := float(avail) / 1073741824.0
	if build_master_max() >= 4096 and gb >= 6.0:
		return 4096
	if gb >= 2.5:
		return 2048
	return 1024


## 某 slug 实际使用的 albedo 路径：标准包优先 2048 母版，找不到再回落到 GLB 同目录原图
static func piece_albedo_path(slug: String, glb_path := "") -> String:
	var gp := glb_path if glb_path != "" else default_piece_asset_path(slug)
	if gp == "":
		return ""
	var lod := "%s/%s_albedo.png" % [LOD_ALBEDO_DIR, gp.get_file().get_basename()]
	if ResourceLoader.exists(lod):
		return lod
	return gp.get_basename() + "_albedo.png"


## 棋子贴图：载入后按画质上限缩放，全场景共用一份实例
## 注意：低画质时不再让 ResourceLoader 缓存母版，否则大图会一直占着显存
static func piece_albedo_texture(slug: String, glb_path := "") -> Texture2D:
	var ap := piece_albedo_path(slug, glb_path)
	if ap == "" or not ResourceLoader.exists(ap):
		return null
	if _albedo_tex_cache.has(ap):
		return _albedo_tex_cache[ap] as Texture2D
	var tex := ResourceLoader.load(ap, "", ResourceLoader.CACHE_MODE_IGNORE) as Texture2D
	if tex == null:
		return null
	if texture_max > 0 and tex.get_width() > texture_max:
		var img: Image = tex.get_image()
		if img != null:
			img.resize(texture_max, texture_max, Image.INTERPOLATE_LANCZOS)
			img.generate_mipmaps()
			tex = ImageTexture.create_from_image(img)
	_albedo_tex_cache[ap] = tex
	return tex


## 切换画质档位：清缓存并按新上限重贴所有在场棋子的 albedo
func set_quality(q: String) -> void:
	texture_max = resolve_quality(q)
	_albedo_tex_cache.clear()
	for a in _actors:
		var rig: Dictionary = a.get("rig", {})
		var root: Node3D = rig.get("root", null)
		if root == null or not is_instance_valid(root) or not bool(rig.get("glb", false)):
			continue
		var slug := String(rig.get("slug", ""))
		if slug == "":
			continue
		_apply_pbr_material(root, slug)


## 空闲省电：菜单/后台时停掉棋盘与场景的逐帧动画，避免静止画面持续吃 CPU。
## 只停 _process，不改节点状态；恢复后动画从当前 _time 继续，不打断对局表现。
func set_idle(on: bool) -> void:
	set_process(not on)
	if _world != null and is_instance_valid(_world):
		_world.set_process(not on)


## 调试用：把某个 slug 的 GLB 临时指向别处（截图验收新资产用，不影响正式路径）
var debug_glb_override: Dictionary = {}
## 调试用：优先加载 _staging/pieces/<slug>/<slug>.glb（督办线验收新资产用）
var use_staging := false
## 当前棋子外观系列：guofeng（国风） / clay（黏土 Q 版）
var _piece_series := "guofeng"
## 战斗语音语言：zh 普通话 / yue 粤语
var voice_lang := "zh"
## 语音与技能表现的节流状态
var _voice_player: AudioStreamPlayer
var _voice_cache: Dictionary = {}
var _skill_fx_cd := 0.0
## --perf 时打印建场各阶段耗时，用于定位启动/进对局卡顿
var _perf := false
## 雷光带 shader：所有落雷共用一份编译结果
var _bolt_shader: Shader


func build(points: Dictionary, ring: Array, colors: Array, theme := "dusk",
		tile_size := TILE_SIZE, board_scale := 1.0) -> void:
	_perf = "--perf" in OS.get_cmdline_args() or "--perf" in OS.get_cmdline_user_args()
	var _pt := Time.get_ticks_msec()
	team_colors = colors
	theme_id = theme if THEMES.has(theme) else "dusk"
	_tile_size = tile_size
	_board_scale = board_scale
	# 重建棋盘时重置固定地形登记（视觉与逻辑数量要对得上）
	_trap_pads.clear()
	_fixed_visuals.clear()
	_tile_nodes.clear()
	_craters.clear()
	# 骰子悬浮在棋盘正中央上空，慢慢自转，镜头一眼就能读到点数
	_dice_home = Vector3(0.0, 600.0, 0.0)
	# 棋盘不再整体缩放：格数越多，坐标外扩越大，格子世界尺寸恒定，画面更清晰不拥挤
	_build_environment()
	_make_materials()
	_build_platform()
	_build_track(points, ring)
	_build_goal_lanes(points)
	_build_bases(points)
	_build_center()
	_scene_id = String(THEMES[theme_id].get("scene", theme_id))
	if _perf:
		print("PERF arena.board_ms=", Time.get_ticks_msec() - _pt)
	_pt = Time.get_ticks_msec()
	_build_world()
	if _perf:
		print("PERF arena.world_ms=", Time.get_ticks_msec() - _pt)
	_pt = Time.get_ticks_msec()
	_build_motes()
	_build_theme_fx()
	_build_dice()
	_fx = Node3D.new()
	_fx.name = "FX"
	add_child(_fx)
	# 天灾全屏闪色：固定盖在 3D 之上、HUD 之下
	var flash_layer := CanvasLayer.new()
	flash_layer.layer = 1
	add_child(flash_layer)
	_fx_flash = ColorRect.new()
	_fx_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_flash.color = Color(1, 1, 1, 0)
	flash_layer.add_child(_fx_flash)
	set_theme(theme_id)
	if _perf:
		print("PERF arena.fx_ms=", Time.get_ticks_msec() - _pt, " bare_cmd=", _perf)


func _process(delta: float) -> void:
	_time += delta
	for m in _marks:
		if is_instance_valid(m):
			var s: float = 1.0 + sin(_time * 4.0) * 0.06
			m.scale = Vector3(s, 1.0, s)
	for m in _piece_marks:
		if is_instance_valid(m):
			var s: float = 1.0 + sin(_time * 6.0) * 0.08
			m.scale = Vector3(s, 1.0, s)
	if _motes and is_instance_valid(_motes):
		_motes.rotation.y += delta * 0.01
	_animate_theme_fx(delta)
	_update_storm_fx(delta)
	if _dice and not _rolling:
		_dice.position.y = _dice_home.y + sin(_time * 1.6) * 5.0
		_dice.rotation.y += delta * 0.55
		# 斜着摆：同时看到三个面，远看才像个立方体而不是一张白卡片
		_dice.rotation.x = 0.40 + sin(_time * 0.9) * 0.08
		_dice.rotation.z = 0.22
	_update_dice_trail()

	# 事件宝箱：悬浮 + 自转 + 光柱呼吸
	for i in _safe_marks.size():
		var pad: Node3D = _safe_marks[i]
		if not is_instance_valid(pad):
			continue
		pad.rotation.y -= delta * 0.6
		var pulse: float = 1.0 + sin(_time * 3.0 + float(i)) * 0.08
		pad.scale = Vector3(pulse, 1.0, pulse)

	for i in _event_nodes.size():
		var ev: Node3D = _event_nodes[i]
		if not is_instance_valid(ev) or bool(ev.get_meta("falling", false)):
			continue
		ev.position.y = float(ev.get_meta("rest_y", 30.0)) + sin(_time * 2.6 + float(i) * 0.9) * 7.0
		ev.rotation.y += delta * 1.4
	for i in _drop_nodes.size():
		var dr: Node3D = _drop_nodes[i]
		if not is_instance_valid(dr) or bool(dr.get_meta("falling", false)):
			continue
		dr.position.y = float(dr.get_meta("rest_y", 34.0)) + sin(_time * 3.4 + float(i) * 1.3) * 9.0
		dr.rotation.y += delta * 2.6
		dr.rotation.x = sin(_time * 1.8 + float(i)) * 0.25

	_skill_fx_cd = maxf(0.0, _skill_fx_cd - delta)

	# 棋子待机拟人动画
	for a in _actors:
		if not is_instance_valid(a["body"]):
			continue
		# 道具演出期间由 tween 接管身体姿态，待机摆动让位，避免逐帧覆盖
		if int(a.get("anim", 0)) > 0:
			continue
		# 12 职业 rig：部件级待机姿态（呼吸 / 披风 / 羽饰 / 武器摆动）
		if a.has("rig"):
			var rig_d: Dictionary = a["rig"]
			if bool(rig_d.get("glb", false)):
				var drive: PieceAnim = a.get("drive", null)
				if drive != null and is_instance_valid(drive):
					# 职业待机参数：呼吸幅度/频率、侧摆、前倾、扭转各不相同
					if not drive.busy and not drive.hidden and drive.body != null:
						PACT.idle(drive.body, int(a.get("style", drive.style)),
							_time + float(a.get("phase", 0.0)))
					else:
						drive.tick(_time)
				else:
					var body_glb: Node3D = a["body"]
					var ph_glb: float = a["phase"]
					body_glb.position.y = sin(_time * 1.9 + ph_glb) * 1.8
					body_glb.rotation.z = sin(_time * 1.4 + ph_glb) * 0.012
				continue
			PR.apply_pose(a["rig"], "idle", _time + float(a["phase"]))
			continue
		var body: Node3D = a["body"]
		var ph: float = a["phase"]
		var style_i := int(a["style"])
		body.position.y = sin(_time * 2.2 + ph) * 2.4
		body.rotation.z = sin(_time * 1.7 + ph) * 0.022
		body.rotation.x = sin(_time * 1.1 + ph) * 0.018
		var gem: Node3D = a.get("gem")
		if is_instance_valid(gem):
			gem.rotation.y += delta * 1.9
			var gp: float = 1.0 + sin(_time * 3.4 + ph) * 0.16
			gem.scale = Vector3(gp, gp, gp)
		var orbit: Node3D = a.get("orbit")
		if is_instance_valid(orbit):
			var oa: float = _time * (1.6 + 0.12 * float(style_i)) + ph
			orbit.position = Vector3(cos(oa) * 42.0, 66.0 + sin(_time * 2.6 + ph) * 12.0, sin(oa) * 42.0)
		if style_i == 1 or style_i == 7:
			var spin_plume: Node3D = a["plume"]
			if is_instance_valid(spin_plume):
				spin_plume.rotation.y += delta * 0.9
		var cape: Node3D = a["cape"]
		if is_instance_valid(cape):
			cape.rotation.x = 0.12 + sin(_time * 2.9 + ph) * 0.10
		var plume: Node3D = a["plume"]
		if is_instance_valid(plume):
			plume.rotation.z = sin(_time * 3.4 + ph) * 0.16
		var banner: Node3D = a["banner"]
		if is_instance_valid(banner):
			banner.rotation.y = sin(_time * 1.3 + ph) * 0.22

	# 当前回合的基地呼吸
	for t in _base_rings.size():
		var ring: MeshInstance3D = _base_rings[t]
		if not is_instance_valid(ring):
			continue
		var active := t == _active_team
		var base_scale := 1.0
		var amp := 0.06
		if active:
			base_scale = 1.12
			amp = 0.14
		var s2: float = base_scale + sin(_time * (4.2 if active else 1.6)) * amp
		ring.scale = Vector3(s2, 1.0, s2)
		var gem: MeshInstance3D = _base_gems[t]
		if is_instance_valid(gem):
			var gs: float = (1.0 + sin(_time * (5.0 if active else 2.0)) * (0.22 if active else 0.06))
			gem.scale = Vector3(gs, gs, gs)
		var flag: Node3D = _base_flags[t]
		if is_instance_valid(flag):
			flag.rotation.z = sin(_time * 2.4 + float(t)) * (0.16 if active else 0.05)

	# 营地篝火：火苗上下跳动
	for i in _camp_fires.size():
		var fl: MeshInstance3D = _camp_fires[i]
		if is_instance_valid(fl):
			var fs: float = 1.0 + sin(_time * 8.6 + float(i) * 1.7) * 0.17
			fl.scale = Vector3(1.0 + sin(_time * 6.2 + float(i)) * 0.06, fs, 1.0 + cos(_time * 7.1 + float(i)) * 0.06)

	for fx in _movable_fx:
		if is_instance_valid(fx):
			fx.position.y = 172.0 + sin(_time * 5.0) * 9.0
			fx.rotation.y += delta * 1.8
	for r in _sel_rings:
		if is_instance_valid(r):
			var ss: float = 1.0 + sin(_time * 7.0) * 0.07
			r.scale = Vector3(ss, 1.0, ss)
	for i in _sel_orbs.size():
		var orb: MeshInstance3D = _sel_orbs[i]
		if is_instance_valid(orb):
			var a: float = _time * 2.6 + TAU * float(i) / 3.0
			orb.position = Vector3(cos(a) * 56.0, 30.0 + sin(_time * 3.0 + float(i)) * 6.0, sin(a) * 56.0)
	if _center_orb and is_instance_valid(_center_orb):
		_center_orb.rotation.y += delta * 0.35
		_center_orb.rotation.x = sin(_time * 0.4) * 0.12


# ---------------------------------------------------------------- 环境与材质

## 场景层：交给 WorldBuilder 构建当前主题的地形/远景/道具/光源，切主题时整组重建
func _build_world() -> void:
	if _world != null and is_instance_valid(_world):
		remove_child(_world)
		_world.queue_free()
		_world = null
	_world = WorldBuilderScript.new()
	add_child(_world)
	_world.build(self, theme_id, _board_scale)
	leiyu_plinth_pos = Vector3.ZERO
	var plinth = _world.get("leiyu_plinth_pos")
	if plinth is Vector3:
		leiyu_plinth_pos = plinth


## 写实场景的渲染特性：SSAO/SSIL 暗角、体积雾体积光、克制的 bloom
func _apply_realism(env: Environment, th: Dictionary) -> void:
	var on := bool(th.get("realistic", false))
	env.ssao_enabled = on
	env.ssil_enabled = on
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = on
	if on:
		env.ssao_radius = 2.6
		env.ssao_intensity = 2.6
		env.ssao_power = 1.5
		env.ssao_light_affect = 0.22
		env.ssil_radius = 4.5
		env.ssil_intensity = 1.1
		env.ssil_normal_rejection = 0.55
		# 湿地面场景（雨街）开屏幕空间反射：低粗糙度青石把灯笼与天光映回地面
		env.ssr_enabled = bool(th.get("ssr", false))
		if env.ssr_enabled:
			env.ssr_max_steps = 96
			env.ssr_fade_in = 0.10
			env.ssr_fade_out = 1.6
			env.ssr_depth_tolerance = 0.4
		env.volumetric_fog_density = 0.00012 * float(th.get("volumetric", 1.0))
		env.volumetric_fog_albedo = Color(th.get("fog_tint", "dbe6dc"))
		env.volumetric_fog_emission = Color("000000")
		env.volumetric_fog_emission_energy = 0.0
		env.volumetric_fog_anisotropy = 0.45
		env.volumetric_fog_length = 3000.0
		env.volumetric_fog_gi_inject = 0.0
		env.glow_bloom = 0.08
		env.glow_hdr_threshold = 1.32
		env.tonemap_white = 4.0
		if theme_id == "leiyu":
			# 雷域远景的「近暗远亮」由山脊分层霾与山谷雾带承担；
			# 不加长体积雾（会把整块棋盘一起洗白）。落雷/断口需要真实光晕：
			# 主题 glow 0.55 会被 GLOW_SCALE 压到 0.176，这里直接覆盖成有效强度。
			env.glow_intensity = 0.85
			env.glow_strength = 1.20
			env.glow_bloom = 0.22
			env.glow_hdr_threshold = 0.85
	if _sun:
		_sun.light_volumetric_fog_energy = 0.9 * float(th.get("volumetric", 1.0)) if on else 1.0


func _build_environment() -> void:
	var th: Dictionary = THEMES[theme_id]
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var sky_path: String = th["sky"]
	if sky_path != "" and ResourceLoader.exists(sky_path):
		var pano := PanoramaSkyMaterial.new()
		pano.panorama = load(sky_path)
		pano.energy_multiplier = th["sky_energy"]
		sky.sky_material = pano
	else:
		# 程序化晴空：不用贴图也能得到干净通透的日光天空
		var ps := ProceduralSkyMaterial.new()
		ps.sky_top_color = Color(th.get("sky_top", "0b1026"))
		ps.sky_horizon_color = Color(th.get("sky_horizon", "ffa06a"))
		ps.sky_curve = 0.16
		ps.ground_bottom_color = Color(th.get("ground_bottom", "1a2036"))
		ps.ground_horizon_color = Color(th.get("ground_horizon", "c98a72"))
		sky.sky_material = ps
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.ambient_light_energy = float(th["ambient"]) * AMBIENT_LIFT
	# 暗色主题：夜空本身很暗，若继续用 SKY 做环境光，棋子会塌成剪影。
	# 改成 COLOR 环境光给棋子一层真实底光（不发光、不产泛光），结构才读得出来。
	var dark_ambient := {
		"camp": ["7A90B4", 1.05],
		"iceland": ["93A3B0", 0.95],
		"lujiazui": ["6E8CBC", 1.90],
		"leiyu": ["6B86AC", 0.92],
	}
	if dark_ambient.has(theme_id):
		var da: Array = dark_ambient[theme_id]
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(String(da[0]))
		env.ambient_light_energy = float(da[1])
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = th["exposure"]
	env.glow_enabled = true
	env.glow_intensity = float(th["glow"]) * GLOW_SCALE
	env.glow_strength = 0.9
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 1.15
	env.set("glow_levels/2", 0.8)
	env.set("glow_levels/3", 0.6)
	env.set("glow_levels/4", 0.25)
	env.adjustment_enabled = true
	env.adjustment_saturation = float(th["saturation"]) * SAT_SCALE
	env.adjustment_contrast = float(th.get("contrast", CONTRAST))
	env.ssao_enabled = false
	env.ssil_enabled = false
	env.sdfgi_enabled = false
	env.volumetric_fog_enabled = false
	env.fog_enabled = true
	env.fog_light_color = Color(th["fog_color"])
	env.fog_light_energy = float(th["fog_energy"]) * FOG_SCALE
	env.fog_density = float(th["fog_density"]) * FOG_SCALE
	env.fog_sky_affect = 0.0
	if theme_id == "iceland":
		# 深度雾：只有 8km 外起雾，远海/远山渐隐到海天霾色，近景与棋盘不受影响。
		# 指数雾会按密度把远海压成一条暗带，和天空之间形成硬跳变，所以这里必须切到 DEPTH。
		env.fog_mode = Environment.FOG_MODE_DEPTH
		env.fog_depth_begin = 8000.0
		env.fog_depth_end = 46000.0
		env.fog_depth_curve = 1.30
	we.environment = env
	add_child(we)
	_env = env

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = th["sun_rot"]
	sun.light_energy = th["sun_energy"]
	sun.light_color = Color(th["sun_color"])
	# 开启柔和日光投影：让棋子真正"落在"棋盘上，层次立刻立起来
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	# 阴影距离按相机到广场的距离算：镜头在 3700 外，原来 2200 会把整盘阴影全裁掉
	sun.directional_shadow_max_distance = 6500.0
	sun.shadow_blur = 1.6
	sun.shadow_bias = 0.08
	add_child(sun)
	_sun = sun

	var fill := DirectionalLight3D.new()
	# 雷域：补光放到太阳对侧，当冷青轮廓光用，把断柱从风暴暗部里勾出来
	fill.rotation_degrees = Vector3(-14, 62, 0) if theme_id == "leiyu" else Vector3(-22, 148, 0)
	fill.light_energy = th["fill_energy"]
	fill.light_color = Color(th["fill_color"])
	add_child(fill)
	_fill_light = fill

	var center_light := OmniLight3D.new()
	center_light.position = Vector3(0, 260.0 * _board_scale, 0)
	center_light.light_color = Color(th["center_color"])
	center_light.light_energy = th["center_energy"]
	center_light.omni_range = 900.0 * _board_scale
	add_child(center_light)
	_center_light = center_light

	# 相机方位补光：跟随相机朝向，保证玄武岩柱在四个方位都有受光面
	var cam_fill := DirectionalLight3D.new()
	cam_fill.name = "CamFill"
	cam_fill.light_energy = 0.0
	cam_fill.light_color = Color("A8C0D0")
	cam_fill.shadow_enabled = false
	add_child(cam_fill)
	_cam_fill = cam_fill

	_apply_realism(env, th)
	# 诊断开关：--diag-sky 把天空临时换成纯色，其他场景内容不动，用来判断
	# 屋顶是"没渲染"还是"灰瓦和灰天同色"。正常游戏不会带这个参数。
	var _diag_args := OS.get_cmdline_args()
	_diag_args.append_array(OS.get_cmdline_user_args())
	if _diag_args.has("--diag-sky"):
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.86, 0.02, 0.78)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.72, 0.74, 0.74)
		env.ambient_light_energy = 1.10
	if _diag_args.has("--diag-no-vfog"):
		env.volumetric_fog_enabled = false
		env.fog_density = 0.0


func _make_materials() -> void:
	_noise_tex = NoiseTexture2D.new()
	var f := FastNoiseLite.new()
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX
	f.frequency = 0.035
	f.fractal_octaves = 4
	_noise_tex.noise = f
	_noise_tex.width = 512
	_noise_tex.height = 512
	_noise_tex.seamless = true
	_noise_tex.as_normal_map = true
	_noise_tex.bump_strength = 3.0

	# 接地软阴影贴图：径向渐变的暗斑，棋子/骰子垫在下面才有"压在地上"的重量感
	var st := GradientTexture2D.new()
	st.fill = GradientTexture2D.FILL_RADIAL
	st.fill_from = Vector2(0.5, 0.5)
	st.fill_to = Vector2(1.0, 0.5)
	st.width = 128
	st.height = 128
	var sg := Gradient.new()
	sg.offsets = PackedFloat32Array([0.0, 0.58, 1.0])
	sg.colors = PackedColorArray([
		Color(0, 0, 0, 0.44), Color(0, 0, 0, 0.26), Color(0, 0, 0, 0.0)])
	st.gradient = sg
	_shadow_tex = st

	if ResourceLoader.exists("res://assets/textures/stone_light.png"):
		_stone_light = load("res://assets/textures/stone_light.png")
	if ResourceLoader.exists("res://assets/textures/stone_rough.png"):
		_stone_rgh = load("res://assets/textures/stone_rough.png")

	var th: Dictionary = THEMES[theme_id]
	_stone_a = _pbr(Color(th["stone_a"]), 0.22, 0.62)
	_recolor_stone(_stone_a, Color(th["stone_a"]), float(th["tint_a"]), 0.0075, 0.22, 0.62)

	_stone_b = _pbr(Color(th["stone_b"]), 0.22, 0.56)
	_recolor_stone(_stone_b, Color(th["stone_b"]), float(th["tint_b"]), 0.0075, 0.22, 0.56)

	_stone_dark = _pbr(Color(th["stone_dark"]), 0.3, 0.5)
	_recolor_stone(_stone_dark, Color(th["stone_dark"]), float(th["tint_dark"]), 0.0065, 0.3, 0.5)

	_deck_top = _pbr(Color(th["deck"]), 0.26, 0.58)
	_recolor_stone(_deck_top, Color(th["deck"]), float(th["tint_deck"]) * float(th.get("deck_gain", 1.28)), 0.0060, 0.26, 0.58)

	_gold = _pbr(Color(th["gold"]), 0.72, 0.3)
	_gold.emission_enabled = true
	_gold.emission = Color(th["gold_em"])
	_gold.emission_energy_multiplier = 0.28
	_gold.rim_enabled = true
	_gold.rim = 0.18

	_trim = _pbr(Color("101820"), 0.4, 0.3)
	_trim.emission_enabled = true
	_trim.emission = Color(th["trim"])
	_trim.emission_energy_multiplier = 0.7

	_chevron = _pbr(Color(th["chevron"]).darkened(0.3), 0.5, 0.42)
	_chevron.emission_enabled = true
	_chevron.emission = Color(th["chevron_em"])
	_chevron.emission_energy_multiplier = 0.5

	# 自然场景材质：没有自然色板的主题退化为石材色，保持各处可运行
	_soil = _pbr(Color(th.get("soil", th["stone_dark"])), 0.0, 0.95)
	_wood = _pbr(Color(th.get("wood", th["stone_dark"])), 0.0, 0.8)
	_leaf_a = _pbr(Color(th.get("leaf_a", th["stone_b"])), 0.0, 0.86)
	_leaf_b = _pbr(Color(th.get("leaf_b", th["stone_a"])), 0.0, 0.86)
	_leaf_c = _pbr(Color(th.get("leaf_c", th["stone_a"])), 0.0, 0.86)
	_water = _pbr(Color(th.get("water", th["trim"])), 0.0, 0.34)
	_water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var wc := Color(th.get("water", th["trim"]))
	_water.albedo_color = Color(wc.r, wc.g, wc.b, 0.86)
	_water.emission_enabled = true
	_water.emission = wc
	_water.emission_energy_multiplier = 0.10
	_path_a = _pbr(Color(th.get("path_a", th["stone_a"])), 0.16, 0.58)
	_path_b = _pbr(Color(th.get("path_b", th["stone_b"])), 0.16, 0.54)
	# 踏步石铺一层石纹，环道不再是纯色塑料片
	_add_stone_detail(_path_a, 0.013, true)
	_add_stone_detail(_path_b, 0.012, true)
	# 雨街湿滑：青石与条石压低粗糙度，靠 SSR 把灯笼与天光映到地面
	if theme_id == "pingyao":
		_stone_a.roughness = 0.20
		_stone_b.roughness = 0.18
		_stone_dark.roughness = 0.30
		_deck_top.roughness = 0.11
		_deck_top.metallic = 0.02
		_path_a.roughness = 0.10
		_path_b.roughness = 0.09
		_path_a.metallic = 0.16
		_path_b.metallic = 0.14
	# 滨江夜景：湿花岗岩台面压低粗糙度，让 SSR 把对岸灯带与灯柱映回地面
	if theme_id == "lujiazui":
		_stone_a.roughness = 0.72
		_stone_b.roughness = 0.70
		_stone_dark.roughness = 0.72
		_deck_top.roughness = 0.92
		_deck_top.metallic = 0.0
		_path_a.roughness = 0.55
		_path_b.roughness = 0.53
		_path_a.metallic = 0.02
		_path_b.metallic = 0.02
		# 亮石顶面降低金属度，湿反光保留但不至于把顶面反成一片白
		_stone_a.metallic = 0.02
		# 夜景近景地面补光：台面与裙台自发光一档，四向底部不再读成黑带
		_deck_top.emission_enabled = true
		_deck_top.emission = Color("1A2436")
		_deck_top.emission_energy_multiplier = 0.10
		_stone_b.emission_enabled = true
		_stone_b.emission = Color("151C2A")
		_stone_b.emission_energy_multiplier = 0.08
		_stone_a.emission_enabled = true
		_stone_a.emission = Color("18202E")
		_stone_a.emission_energy_multiplier = 0.06
	# 雷域：台面是粗粝湿石，不是镜面。降低金属度 + 提高粗糙度，
	# 避免明亮风暴天空被 PBR 环境反射整片刷成青白（棋盘 147+ 的主因之一）。
	if theme_id == "leiyu":
		_deck_top.metallic = 0.03
		_deck_top.roughness = 0.80
		_stone_a.metallic = 0.02
		_stone_a.roughness = 0.74
		_stone_b.metallic = 0.02
		_stone_b.roughness = 0.72
		_stone_dark.metallic = 0.02
		_stone_dark.roughness = 0.82
		_path_a.metallic = 0.02
		_path_a.roughness = 0.70
		_path_b.metallic = 0.02
		_path_b.roughness = 0.68

	for c in team_colors:
		var m := _pbr(Color(c).darkened(0.04), 0.34, 0.34)
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 0.14
		m.rim_enabled = true
		m.rim = 0.5
		_team_metal.append(m)

		var g := _pbr(Color(c).darkened(0.55), 0.2, 0.35)
		g.emission_enabled = true
		g.emission = c
		g.emission_energy_multiplier = 1.1
		_team_glow.append(g)

		var s := _pbr(Color(c).darkened(0.45), 0.32, 0.5)
		s.emission_enabled = true
		s.emission = c
		s.emission_energy_multiplier = 0.16
		s.rim_enabled = true
		s.rim = 0.35
		_apply_stone(s, 1.0, 0.0024)
		_team_soft.append(s)


func _pbr(albedo: Color, metallic: float, roughness: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = albedo
	m.metallic = metallic
	m.roughness = roughness
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _apply_stone(m: StandardMaterial3D, tint: float, tri: float) -> void:
	m.albedo_color = Color(m.albedo_color.r * tint, m.albedo_color.g * tint, m.albedo_color.b * tint)
	_add_stone_detail(m, tri, true)


## 只叠加石纹的粗糙度与法线，保留材质本身的浅色反照率
func _add_stone_detail(m: StandardMaterial3D, tri: float, albedo := false) -> void:
	if albedo and _stone_light:
		m.albedo_texture = _stone_light
	if _stone_rgh:
		m.roughness_texture = _stone_rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = _noise_tex
	m.normal_scale = 0.55
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(tri, tri, tri)


func _recolor_stone(m: StandardMaterial3D, base: Color, tint: float, tri: float, metallic: float, rough: float) -> void:
	if m == null:
		return
	# 台面提亮：让棋盘、棋子、道具分层清晰，不再大片死黑
	var t := minf(tint * 1.20, 1.08)
	m.albedo_color = Color(base.r * t, base.g * t, base.b * t)
	m.metallic = metallic
	m.roughness = rough
	# 用提亮过的石纹做反照率：既保留石板斑驳的天然质感，又不会把台面压暗
	m.albedo_texture = _stone_light
	if _stone_rgh:
		m.roughness_texture = _stone_rgh
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.normal_enabled = true
	m.normal_texture = _noise_tex
	# 法线强度提高一档：广场石缝和颗粒在斜视角下也读得出来，不再是平板一块
	m.normal_scale = 0.55
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(tri, tri, tri)


## 运行时切换主题：只改环境与材质，不重建几何
func set_theme(id: String) -> void:
	if not THEMES.has(id):
		return
	var changed := id != theme_id
	theme_id = id
	var th: Dictionary = THEMES[id]

	if _env:
		_env.ambient_light_energy = float(th["ambient"]) * AMBIENT_LIFT
		if theme_id == "lujiazui":
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			_env.ambient_light_color = Color("6E8CBC")
			_env.ambient_light_energy = 1.30
		elif theme_id == "leiyu":
			# 雷域：天空压得很深，环境光改用冷青独立补光，棋子与台面才不会塌黑
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			_env.ambient_light_color = Color("5E8A9C")
			_env.ambient_light_energy = 1.30
		else:
			_env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			_env.ambient_light_sky_contribution = 1.0
		_env.tonemap_exposure = th["exposure"]
		_env.glow_intensity = float(th["glow"]) * GLOW_SCALE
		_env.adjustment_saturation = float(th["saturation"]) * SAT_SCALE
		_env.fog_light_color = Color(th["fog_color"])
		_env.fog_light_energy = float(th["fog_energy"]) * FOG_SCALE
		_env.fog_density = float(th["fog_density"]) * FOG_SCALE
		_apply_realism(_env, th)
		var sky_path: String = th["sky"]
		if _env.sky:
			if sky_path != "" and ResourceLoader.exists(sky_path):
				var pano := PanoramaSkyMaterial.new()
				pano.panorama = load(sky_path)
				pano.energy_multiplier = th["sky_energy"]
				_env.sky.sky_material = pano
			else:
				var ps := ProceduralSkyMaterial.new()
				ps.sky_top_color = Color(th.get("sky_top", "0b1026"))
				ps.sky_horizon_color = Color(th.get("sky_horizon", "ffa06a"))
				ps.sky_curve = 0.16
				ps.ground_bottom_color = Color(th.get("ground_bottom", "1a2036"))
				ps.ground_horizon_color = Color(th.get("ground_horizon", "c98a72"))
				_env.sky.sky_material = ps
			# 冰岛风暴天 / 平遥雨天：用天空 shader 覆盖程序化渐变（云层结构 + 雨幕）
			if theme_id == "iceland" and _world != null and is_instance_valid(_world):
				_world.apply_storm_sky()
			elif theme_id == "pingyao" and _world != null and is_instance_valid(_world):
				_world.apply_rain_sky()
			elif theme_id == "leiyu" and _world != null and is_instance_valid(_world):
				_world.apply_leiyu_sky()
	if _sun:
		_sun.light_energy = th["sun_energy"]
		_sun.light_color = Color(th["sun_color"])
		_sun.rotation_degrees = th["sun_rot"]
	if _fill_light:
		_fill_light.light_energy = th["fill_energy"]
		_fill_light.light_color = Color(th["fill_color"])
		_fill_light.rotation_degrees = Vector3(-14, 62, 0) if theme_id == "leiyu" else Vector3(-22, 148, 0)
	if _center_light:
		_center_light.light_energy = th["center_energy"]
		_center_light.light_color = Color(th["center_color"])
	if _cam_fill:
		if theme_id == "iceland":
			_cam_fill.light_energy = 3.3
		elif theme_id == "lujiazui":
			_cam_fill.light_energy = 0.65
		elif theme_id == "leiyu":
			# 雷域：相机侧冷青补光，让石阵与棋子从风暴暗部里立起来
			_cam_fill.light_energy = 0.45
			_cam_fill.light_color = Color("B8E4FF")
		else:
			_cam_fill.light_energy = 0.0
		if theme_id != "leiyu":
			_cam_fill.light_color = Color("A8C0D0")

	_recolor_stone(_stone_a, Color(th["stone_a"]), float(th["tint_a"]), 0.0014, 0.22, 0.62)
	_recolor_stone(_stone_b, Color(th["stone_b"]), float(th["tint_b"]), 0.0014, 0.22, 0.56)
	_recolor_stone(_stone_dark, Color(th["stone_dark"]), float(th["tint_dark"]), 0.0011, 0.3, 0.5)
	_recolor_stone(_deck_top, Color(th["deck"]), float(th["tint_deck"]) * float(th.get("deck_gain", 1.28)), 0.0009, 0.26, 0.58)
	if theme_id == "venice":
		# 冷灰石铺广场：哑光石材，石纹尺度放大到可读，台面压深与浅色棋盘拉开层次
		_recolor_stone(_deck_top, Color("6B7177"), 1.0, 0.006, 0.0, 0.88)
		_stone_dark.albedo_color = Color("3E4449")
		_stone_dark.roughness = 0.82
	if theme_id == "iceland":
		# 黑沙平台：顶面压成近黑的粗沙，WorldBuilder 会在其上覆一层 SAND_CODE 沙面
		_recolor_stone(_deck_top, Color("171A1C"), 1.0, 0.020, 0.0, 0.72)
	if theme_id == "leiyu":
		# 干面石统一：棋盘格、终点门、外围构件全部与铺装同一条反射规则。
		# 只允许 WorldBuilder 铺装 shader 内的水洼有湿感，任何整块板子都不允许低粗糙/清漆发亮。
		_deck_top.roughness = 0.82
		_deck_top.metallic = 0.02
		_deck_top.clearcoat_enabled = false
		_deck_top.normal_scale = 1.0
		_stone_a.roughness = 0.76
		_stone_a.metallic = 0.02
		_stone_a.roughness_texture = null
		_stone_a.clearcoat_enabled = false
		_stone_a.normal_scale = 1.0
		_stone_b.roughness = 0.74
		_stone_b.metallic = 0.02
		_stone_b.roughness_texture = null
		_stone_b.clearcoat_enabled = false
		_stone_b.normal_scale = 1.0
		_stone_dark.roughness = 0.84
		_stone_dark.metallic = 0.02
		if _path_a:
			_path_a.roughness = 0.78
			_path_a.metallic = 0.02
		if _path_b:
			_path_b.roughness = 0.76
			_path_b.metallic = 0.02

	if _gold:
		_gold.albedo_color = Color(th["gold"])
		_gold.emission = Color(th["gold_em"])
	if _trim:
		_trim.emission = Color(th["trim"])
	if _chevron:
		_chevron.albedo_color = Color(th["chevron"])
		_chevron.emission = Color(th["chevron_em"])
	if _soil:
		_soil.albedo_color = Color(th.get("soil", th["stone_dark"]))
	if _wood:
		_wood.albedo_color = Color(th.get("wood", th["stone_dark"]))
	if _leaf_a:
		_leaf_a.albedo_color = Color(th.get("leaf_a", th["stone_b"]))
	if _leaf_b:
		_leaf_b.albedo_color = Color(th.get("leaf_b", th["stone_a"]))
	if _leaf_c:
		_leaf_c.albedo_color = Color(th.get("leaf_c", th["stone_a"]))
	if _water:
		var wc2 := Color(th.get("water", th["trim"]))
		_water.albedo_color = Color(wc2.r, wc2.g, wc2.b, 0.8)
		_water.emission = wc2
	if _path_a:
		_path_a.albedo_color = Color(th.get("path_a", th["stone_a"]))
	if _path_b:
		_path_b.albedo_color = Color(th.get("path_b", th["stone_b"]))
	# 场景几何随主题切换重建：8 个场景的地形/远景/道具各不相同
	var scene: String = String(th.get("scene", id))
	if changed and scene != _scene_id:
		_scene_id = scene
		_build_world()
	if _motes_mat:
		_motes_mat.albedo_color = Color(th["motes"])
		_motes_mat.emission = Color(th["motes"])
	if changed and _theme_mm != null:
		_theme_mm.queue_free()
		_theme_mm = null
		_build_theme_fx()



# ---------------------------------------------------------------- 几何工具

func _add_box(parent: Node, size: Vector3, pos: Vector3, mat: Material, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = yaw
	if mat != null and mat.has_meta("no_shadow"):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_cyl(parent: Node, rt: float, rb: float, h: float, pos: Vector3, mat: Material, seg := 28) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = rt
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = seg
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	if mat != null and mat.has_meta("no_shadow"):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _add_torus(parent: Node, inner: float, outer: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 36
	tm.ring_segments = 8
	mi.mesh = tm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## 按主题 cell_shape 生成一块"垫/台"的底板：让内圈站点与环道格子用同一套形状语言
func _add_shape_plate(parent: Node, r: float, h: float, pos: Vector3, mat: Material, seed := 0) -> MeshInstance3D:
	var shape := String(THEMES[theme_id].get("cell_shape", "circle"))
	if shape == "mixed":
		shape = "square" if seed % 2 == 0 else "circle"
	var mi: MeshInstance3D
	match shape:
		"hex":
			mi = _add_cyl(parent, r, r, h, pos, mat, 6)
			mi.rotation.y = PI / 6.0
		"square":
			mi = _add_box(parent, Vector3(r * 1.72, h, r * 1.72), pos, mat)
		"slab":
			mi = _add_box(parent, Vector3(r * 1.50, h, r * 1.92), pos, mat)
			mi.rotation.y = sin(float(seed) * 2.31) * 0.16
		_:
			mi = _add_cyl(parent, r, r, h, pos, mat, 24)
	return mi
func _add_contact_shadow(parent: Node, radius: float, y := 0.8) -> MeshInstance3D:
	var pm := PlaneMesh.new()
	pm.size = Vector2(radius * 2.0, radius * 2.0)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.albedo_texture = _shadow_tex
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	sm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = sm
	mi.position = Vector3(0, y, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## 3D 场景里的广告牌文字（宝箱 / 安全格标识）
func _billboard_label(text: String, color: Color, height_units: float) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = load("res://assets/fonts/NotoSansSC-Regular.otf")
	l.font_size = 64
	l.pixel_size = height_units / 64.0
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.shaded = false
	l.double_sided = true
	l.no_depth_test = true
	l.modulate = color
	l.outline_size = 18
	l.outline_modulate = Color(0.02, 0.02, 0.05, 0.9)
	l.render_priority = 4
	return l


func _pt(points: Dictionary, name: String) -> Vector3:
	if not points.has(name):
		return Vector3.ZERO
	var p: Array = points[name]
	return Vector3(float(p[0]), TILE_TOP, float(p[2]))


# ---------------------------------------------------------------- 石台与环道

# 按主题覆盖石台外扩量：默认 560（广场），拙政园收成 200 让庭院贴近棋盘，
# 太和殿放到 820，给殿前广场与汉白玉台基留出进深
const PLATFORM_EXT := {"suzhou": 200.0, "taihe": 820.0, "pingyao": 620.0, "lujiazui": 780.0, "venice": 700.0, "iceland": 760.0,
	"camp": 660.0, "leiyu": 760.0}


func _build_platform() -> void:
	var grow := maxf(_board_scale, 0.001)
	# 村落广场：圆形石铺广场贴着地面铺开。环道 940 是主体，广场只比环道外扩一圈营地
	var ring_r := 940.0 * grow
	var ext := float(PLATFORM_EXT.get(theme_id, 560.0))
	# 太和殿的殿身与丹陛随格数一起外扩，广场外扩量也要跟着长，避免石阶悬在台外
	if theme_id == "taihe":
		ext = 700.0 * grow + 200.0
	# 雨街的街面与商铺随格数一起外扩，64 格也不至于把台沿露成一圈土坡
	if theme_id == "pingyao":
		ext = 620.0 * grow
	# 滨江台的外沿要接住滨江步道与栏杆，外扩量随格数增长
	if theme_id == "lujiazui":
		ext = 780.0 * grow
	# 黑沙滩的沙面要一直铺到平台边缘，外扩量随格数增长
	if theme_id == "iceland":
		ext = 760.0 * grow
	var r := ring_r + ext
	var edges := 72
	var skirt_h := -SCENE_GROUND
	var skirt := _add_cyl(self, r * 0.995, r * 1.10, skirt_h, Vector3(0, SCENE_GROUND * 0.5, 0), _soil, edges)
	skirt.name = "PlazaSkirt"
	var deck := _add_cyl(self, r, r * 1.01, 18.0, Vector3(0, -9.0, 0), _stone_b, edges)
	deck.name = "Deck"
	if theme_id == "leiyu":
		# 雷域台面由 WorldBuilder 的石铺圆盘承担；Arena 底板与之共面会互相穿插
		deck.visible = false
	var top := _add_cyl(self, r - 26.0, r - 22.0, 9.0, Vector3(0, -4.2, 0), _deck_top, edges)
	top.name = "DeckTop"
	if theme_id == "leiyu":
		# 同上：台面由 WorldBuilder 铺装覆盖
		top.visible = false

	# 放射状铺石缝：把大石面切成扇形石板，近看才有的手工感
	# 黑沙滩整面是沙，不留石缝（沙面纹理由 WorldBuilder 的 SAND_CODE 提供）
	if theme_id != "iceland" and theme_id != "leiyu":
		var seam_w := 8.0 if theme_id == "venice" else 5.0
		var ring_half := 4.0 if theme_id == "venice" else 2.6
		for k in 24:
			var a := TAU * float(k) / 24.0 + PI * 0.1
			var plen := r - 34.0
			var seam := _add_box(self, Vector3(plen, 1.8, seam_w), Vector3(cos(a) * plen * 0.5, 0.4, sin(a) * plen * 0.5), _stone_dark, -a)
			seam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 同心石缝：一圈圈石板接缝，把广场铺成规整的环形铺装
		var seam_r := 190.0
		while seam_r < r - 46.0:
			var gro := _add_torus(self, seam_r - ring_half, seam_r + ring_half, Vector3(0, 0.5, 0), _stone_dark)
			gro.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			seam_r += 190.0

	# 广场外沿的矮石缘。滨江台换成哑光石材收边：压扁的环形石冠贴着地面，
	# 不再用低粗糙环形管在掠射角反成一圈白亮描边（像悬浮盘）
	var kerb_mat: Material = _stone_dark
	var kerb_y := 2.0
	var kerb_in := r - 12.0
	var kerb_out := r + 10.0
	if theme_id == "lujiazui":
		var km := _stone_a.duplicate() as StandardMaterial3D
		# 收边石比广场亮一档但压到中灰，避免远看成一圈发光细线
		km.albedo_color = Color("525C6A")
		km.roughness = 0.90
		km.metallic = 0.0
		km.rim_enabled = false
		km.emission_enabled = false
		kerb_mat = km
		kerb_y = -1.0
		kerb_in = r - 24.0
		kerb_out = r + 10.0
	var kerb := _add_torus(self, kerb_in, kerb_out, Vector3(0, kerb_y, 0), kerb_mat)
	kerb.name = "Kerb"
	kerb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if theme_id == "lujiazui":
		kerb.scale = Vector3(1.0, 0.5, 1.0)
	if theme_id == "leiyu":
		# 雷域台沿由 WorldBuilder 的压边石/台沿砌石承担；Arena 收边环与台面重叠（z-fighting 源），隐藏
		kerb.visible = false


func _build_track(points: Dictionary, ring: Array) -> void:
	var n := ring.size()
	if n == 0:
		return
	var step: int = maxi(n / 4, 1)
	# 环线格子尺寸按周长自适应：格数越多格子越小，配合 board_scale 让整盘真正变大/变小
	var perim := 0.0
	for i in n:
		var pa := _pt(points, ring[i])
		var pb := _pt(points, ring[(i + 1) % n])
		perim += Vector2(pa.x - pb.x, pa.z - pb.z).length()
	var ts: float = clampf(perim / float(n) * 0.96, 45.0, 180.0)
	# 拙政园的六角砖缝里带一点苔色
	var gap_mat: Material = _stone_dark
	if theme_id == "suzhou":
		var gm := _stone_dark.duplicate() as StandardMaterial3D
		gm.albedo_color = gm.albedo_color.lerp(Color("4F6E3E"), 0.35)
		gap_mat = gm
	for i in n:
		var p := _pt(points, ring[i])
		var prev := _pt(points, ring[(i - 1 + n) % n])
		var nxt := _pt(points, ring[(i + 1) % n])
		var d_prev := (p - prev)
		var d_next := (nxt - p)
		d_prev.y = 0.0
		d_next.y = 0.0
		var d_avg := (d_prev.normalized() - d_next.normalized())
		var yaw_avg := atan2(-d_avg.x, -d_avg.z) if d_avg.length() > 0.001 else atan2(d_next.x, d_next.z)
		var yaw_next := atan2(d_next.x, d_next.z)

		var tile := Node3D.new()
		tile.position = p
		tile.rotation.y = yaw_avg
		add_child(tile)
		_tile_nodes[i] = tile

		var team := i / step
		var is_start := i % step == 0
		var base_mat := _path_b if i % 2 == 0 else _path_a
		# 格子顶面形状由主题参数决定：圆（默认）/ 方 / 六边形 / 不规则石板 / 圆方混拼
		var shape := String(THEMES[theme_id].get("cell_shape", "circle"))
		var shp := shape
		if shape == "mixed":
			shp = "square" if i % 2 == 0 else "circle"
		var wob := 1.0 + sin(float(i) * 2.31) * 0.035
		var sr := ts * 0.455 * wob
		if shp == "square" or shp == "slab":
			# 方砖 / 不规则石板：厚石嵌在深缝里，顶面内收压边，近看有厚度
			var jy := 0.0
			var bw := 0.80
			var bl := 0.80
			var gw := 0.94
			var gl := 0.94
			if shp == "slab":
				bw = 0.70 + sin(float(i) * 2.31) * 0.055
				bl = 0.90 + cos(float(i) * 1.77) * 0.050
				gw = 0.92
				gl = 1.02
				jy = sin(float(i) * 1.13) * 0.18
			var gap := _add_box(tile, Vector3(ts * gw, 8.0, ts * gl), Vector3(0, -TILE_TOP + 2.0, 0), gap_mat)
			gap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var slab := _add_box(tile, Vector3(ts * bw, TILE_TOP, ts * bl), Vector3(0, -TILE_TOP * 0.5, 0), base_mat)
			slab.rotation.y = jy
			slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			var topd := _add_box(tile, Vector3(ts * bw * 0.84, 1.4, ts * bl * 0.84), Vector3(0, 0.2, 0), _stone_a)
			topd.rotation.y = jy
			topd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif shp == "hex":
			# 六角砖：六棱厚石嵌在深缝里，缝色可带苔；顶面内收让六个边都读得出来
			var hr := ts * 0.47
			var gap_h := _add_cyl(tile, hr * 1.07, hr * 1.07, 8.0, Vector3(0, -TILE_TOP + 2.0, 0), gap_mat, 6)
			gap_h.rotation.y = PI / 6.0
			gap_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var slab_h := _add_cyl(tile, hr, hr, TILE_TOP, Vector3(0, -TILE_TOP * 0.5, 0), base_mat, 6)
			slab_h.rotation.y = PI / 6.0
			slab_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			var top_h := _add_cyl(tile, hr * 0.80, hr * 0.80, 1.4, Vector3(0, 0.2, 0), _stone_a, 6)
			top_h.rotation.y = PI / 6.0
			top_h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		else:
			var stone2 := _add_cyl(tile, sr, sr * 1.05, TILE_TOP, Vector3(0, -TILE_TOP * 0.5, 0), base_mat, 22)
			stone2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			stone2.scale = Vector3(1.0, 1.0, 1.0 + cos(float(i) * 1.7) * 0.05)
			var gap2 := _add_cyl(tile, sr * 1.09, sr * 1.09, 4.0, Vector3(0, -TILE_TOP + 2.0, 0), gap_mat, 22)
			gap2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# 滨江台的圆形格加一层亮石顶面，圆盘有厚度和倒角感，与方砖顶面同一语汇
			if theme_id == "lujiazui":
				var capt := _add_cyl(tile, sr * 0.82, sr * 0.86, 1.4, Vector3(0, 0.4, 0), _stone_a, 22)
				capt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# 方向箭头（尖端指向行进方向）
		var local_yaw := wrapf(yaw_next - yaw_avg, -PI, PI)
		var chev := Node3D.new()
		chev.rotation.y = local_yaw
		chev.position.y = 0.8
		tile.add_child(chev)
		for side in [-1, 1]:
			var bar := _add_box(chev, Vector3(ts * 0.1, 2.4, ts * 0.34), Vector3(ts * 0.12 * side, 0, ts * 0.03), _chevron, deg_to_rad(-32.0 * side))
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# 固定地形：安全格 + 六种特殊地形（永久存在，与回合空投互斥）
		if i % step == 0:
			_make_safe_pad(tile)
		else:
			match _fixed_terrain_kind(i, n):
				"spring":
					_make_spring_pad(tile)
					_bump_visual("spring")
				"trap":
					_make_trap_pad(tile, i)
					_bump_visual("trap")
				"boost":
					_make_boost_pad(tile)
					_bump_visual("boost")
				"portal":
					_make_portal_pad(tile)
					_bump_visual("portal")
				"cache":
					_make_cache_pad(tile)
					_bump_visual("cache")
				"spike":
					_make_spike_pad(tile)
					_bump_visual("spike")

		if is_start and team >= 0 and team < _team_glow.size():
			_add_cyl(tile, ts * 0.40, ts * 0.40, 2.0, Vector3(0, 0.6, 0), _team_soft[team], 20).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var halo := _add_torus(tile, ts * 0.34, ts * 0.38, Vector3(0, 1.4, 0), _team_glow[team])
			halo.name = "StartHalo"


## 固定地形位置表：必须与 Main.FIXED_TERRAIN 完全一致（自测会比对）
const FIXED_TERRAIN := [
	{"kind": "spring", "offset": 0.40, "sections": [0, 1, 2, 3]},
	{"kind": "trap", "offset": 0.90, "sections": [0, 2]},
	{"kind": "boost", "offset": 0.70, "sections": [0, 2]},
	{"kind": "portal", "offset": 0.20, "sections": [0, 2]},
	{"kind": "cache", "offset": 0.60, "sections": [1, 3]},
	{"kind": "spike", "offset": 0.30, "sections": [1, 3]},
]


## 固定地形判定：与 Main._fixed_terrain() 同一套位置公式
func _fixed_terrain_kind(i: int, n: int) -> String:
	var step := maxi(n / 4, 1)
	for row in FIXED_TERRAIN:
		if not (int(i / step) in row["sections"]):
			continue
		if i % step == int(float(step) * float(row["offset"])):
			return String(row["kind"])
	return ""


## 固定弹簧：实体金属底座 + 三层弹簧线圈 + 顶板 + 「弹」字，不消耗
func _make_spring_pad(tile: Node3D) -> void:
	var col := Color("c8a8ff")
	var base := _solid(Color("3E3352"), 0.55, 0.55)
	var coil := _solid(col, 0.32, 0.72, 0.35)
	var plate := _solid(col.lightened(0.28), 0.28, 0.62, 0.28)
	_add_cyl(tile, 36.0, 39.0, 7.0, Vector3(0, 3.5, 0), base, 24).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for k in 3:
		var ring := _add_torus(tile, 21.0, 27.0, Vector3(0, 10.0 + float(k) * 7.0, 0), coil)
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_cyl(tile, 25.0, 28.0, 6.0, Vector3(0, 32.0, 0), plate, 20).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_cyl(tile, 5.0, 6.0, 10.0, Vector3(0, 39.0, 0), coil, 10).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON



## 固定捕兽夹：实体金属底座 + 两片带齿夹板，平时张开，触发时咬合
func _make_trap_pad(tile: Node3D, ring_idx: int) -> void:
	var col := Color("c0c8d8")
	var steel := _solid(col, 0.34, 0.78)
	var dark := _solid(Color("2E3440"), 0.52, 0.6)
	_add_cyl(tile, 34.0, 37.0, 7.0, Vector3(0, 3.5, 0), dark, 22).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_cyl(tile, 28.0, 30.0, 2.5, Vector3(0, 8.0, 0), _solid(Color("4A5260"), 0.6, 0.5), 22).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var jaws: Array = []
	for side in [-1, 1]:
		var jaw := Node3D.new()
		jaw.position = Vector3(0, 10.0, 26.0 * float(side))
		tile.add_child(jaw)
		var plate := _add_box(jaw, Vector3(52.0, 6.0, 24.0), Vector3(0, 0, -12.0 * float(side)), steel)
		plate.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for k in 5:
			_add_box(jaw, Vector3(6.0, 13.0, 7.0), Vector3(-20.0 + float(k) * 10.0, 7.0, -22.0 * float(side)),
				steel).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var open := deg_to_rad(38.0) * float(side)
		jaw.rotation.x = open
		jaw.set_meta("open_rx", open)
		jaws.append(jaw)
	_trap_pads[ring_idx] = jaws



## 捕兽夹咬合：夹板闭合 → 停顿 → 重新张开
func trap_snap(ring_idx: int) -> void:
	if not _trap_pads.has(ring_idx):
		return
	for jaw in _trap_pads[ring_idx]:
		var open := float(jaw.get_meta("open_rx", 0.0))
		var tw := create_tween()
		tw.tween_property(jaw, "rotation:x", 0.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_interval(0.4)
		tw.tween_property(jaw, "rotation:x", open, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func trap_fx(pos: Vector3, color: Color) -> void:
	fx_sound("trap")
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	_shockwave(g, color, 0.0, 1.8, 0.32)
	_fx_shards(g, color, 10, 60.0, 90.0, 4.0, 0.4)


func _bump_visual(kind: String) -> void:
	_fixed_visuals[kind] = int(_fixed_visuals.get(kind, 0)) + 1


## 疾风踏板：实体青色底盘 + 三组前进箭头 + 「疾」字
func _make_boost_pad(tile: Node3D) -> void:
	var col := Color("7fe6ff")
	var base := _solid(Color("26343C"), 0.55, 0.45)
	var glow := _solid(col, 0.30, 0.35, 0.45)
	_add_cyl(tile, 36.0, 39.0, 6.0, Vector3(0, 3.0, 0), base, 22).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_cyl(tile, 30.0, 33.0, 2.5, Vector3(0, 7.0, 0), glow, 22).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 3:
		var chev := Node3D.new()
		chev.position = Vector3(0, 10.0, -18.0 + float(k) * 18.0)
		tile.add_child(chev)
		for side in [-1, 1]:
			var bar := _add_box(chev, Vector3(6.0, 5.0, 20.0), Vector3(7.0 * float(side), 0, 0),
				glow, deg_to_rad(36.0 * float(side)))
			bar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON



## 传送门：实体石环 + 内凹暗面 + 竖直光柱 + 中心光核 + 「门」字，缓慢自转
func _make_portal_pad(tile: Node3D) -> void:
	var col := Color("b484ff")
	var stone := _solid(Color("4A3E62"), 0.62, 0.25)
	var rune := _solid(col, 0.28, 0.35, 0.9)
	_add_cyl(tile, 34.0, 37.0, 6.0, Vector3(0, 3.0, 0), stone, 24).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var ring := _add_torus(tile, 24.0, 31.0, Vector3(0, 9.0, 0), rune)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_cyl(tile, 23.0, 24.0, 1.5, Vector3(0, 7.8, 0), _solid(Color("171422"), 0.9, 0.0), 24).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam := _add_cyl(tile, 11.0, 17.0, 72.0, Vector3(0, 42.0, 0), _solid(col.lightened(0.15), 0.25, 0.2, 1.4), 12)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 13.0
	sm.height = 26.0
	sm.radial_segments = 6
	sm.rings = 3
	core.mesh = sm
	core.material_override = _solid(col.lightened(0.4), 0.2, 0.2, 2.0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.position = Vector3(0, 44.0, 0)
	core.name = "PortalCore"
	tile.add_child(core)
	var tw := create_tween().set_loops()
	tw.tween_property(core, "rotation:y", TAU, 5.0).from(0.0)



## 补给宝箱：实体木箱 + 微开的箱盖 + 金色包边与锁扣 + 「箱」字
func _make_cache_pad(tile: Node3D) -> void:
	var col := Color("ffd166")
	var wood := _solid(Color("7A4A26"), 0.78, 0.0)
	var wood_light := _solid(Color("9A6436"), 0.72, 0.0)
	var gold := _solid(col, 0.35, 0.55, 0.35)
	_add_box(tile, Vector3(48, 28, 36), Vector3(0, 16, 0), wood).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var lid := Node3D.new()
	lid.position = Vector3(0, 30, -18)
	lid.rotation.x = deg_to_rad(-20.0)
	tile.add_child(lid)
	_add_box(lid, Vector3(50, 9, 38), Vector3(0, 4, 19), wood_light).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_box(tile, Vector3(52, 4, 38), Vector3(0, 30, 0), gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_box(tile, Vector3(9, 11, 5), Vector3(0, 16, 20), gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for side in [-1, 1]:
		_add_box(tile, Vector3(4, 30, 40), Vector3(24.0 * float(side), 16, 0), gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON



## 尖刺陷阱：实体暗色底盘 + 一圈金属尖刺 + 「刺」字
func _make_spike_pad(tile: Node3D) -> void:
	var col := Color("ff7a6a")
	var base := _solid(Color("2C2224"), 0.62, 0.45)
	var steel := _solid(Color("B8BEC8"), 0.28, 0.8)
	_add_cyl(tile, 35.0, 38.0, 6.0, Vector3(0, 3.0, 0), base, 20).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for k in 6:
		var a := TAU * float(k) / 6.0
		var spike := _add_cyl(tile, 0.0, 6.5, 26.0, Vector3(cos(a) * 13.0, 19.0, sin(a) * 13.0),
			steel, 6)
		spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		spike.rotation.z = cos(a) * 0.16
		spike.rotation.x = sin(a) * 0.16



# ---------------------------------------------------------------- 雷域 · 天雷 / 雷坑 / 麻痹

## 炸雷坑：暗色焦土 + 内凹坑洞 + 碎石环 + 电光余烬，坑上标剩余回合
func show_crater(ring_idx: int, rounds: int) -> void:
	hide_crater(ring_idx)
	if not _tile_nodes.has(ring_idx):
		return
	var tile: Node3D = _tile_nodes[ring_idx]
	var root := Node3D.new()
	root.name = "ThunderCrater"
	tile.add_child(root)
	var scorch := _solid(Color("0B0809"), 0.95, 0.0)
	var ash := _solid(Color("231C2A"), 0.9, 0.0)
	var rim := _solid(Color("3A3040"), 0.8, 0.1)
	var ember := _solid(Color("9B8CFF"), 0.35, 0.2, 1.7)
	_add_cyl(root, 46.0, 53.0, 3.0, Vector3(0, 1.8, 0), scorch, 20).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_cyl(root, 30.0, 36.0, 14.0, Vector3(0, -4.0, 0), _solid(Color("050405"), 1.0, 0.0), 18).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 9:
		var a := TAU * float(k) / 9.0
		var rr := 42.0 + sin(float(k) * 2.7) * 7.0
		var rock := _add_box(root, Vector3(9.0, 8.0, 12.0), Vector3(cos(a) * rr, 5.0, sin(a) * rr), rim)
		rock.rotation.y = -a
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_add_torus(root, 31.0, 35.0, Vector3(0, 4.5, 0), ember)
	for k in 4:
		var a2 := TAU * float(k) / 4.0 + 0.4
		_add_box(root, Vector3(3.0, 16.0, 3.0), Vector3(cos(a2) * 25.0, 16.0, sin(a2) * 25.0), ember)
	# 余烬呼吸：让实体坑口有电光，但不变成整块透明光斑
	var t := root.create_tween().set_loops()
	t.tween_property(root, "scale", Vector3(1.02, 1.0, 1.02), 0.8).set_trans(Tween.TRANS_SINE)
	t.tween_property(root, "scale", Vector3.ONE, 0.8).set_trans(Tween.TRANS_SINE)
	_craters[ring_idx] = root


func hide_crater(ring_idx: int) -> void:
	if _craters.has(ring_idx):
		var root: Node3D = _craters[ring_idx]
		if is_instance_valid(root):
			root.queue_free()
		_craters.erase(ring_idx)


func clear_craters() -> void:
	for ri in _craters.keys():
		hide_crater(int(ri))
	_craters.clear()


## 麻痹标牌：紫色电环 + 头顶「麻 N」，与捕兽夹的「困 N」区分
func stun_piece(node: Node3D, turns: int) -> void:
	if not is_instance_valid(node):
		return
	unstun_piece(node)
	node.set_meta("stun_n", turns)
	var root := Node3D.new()
	root.name = "StunBadge"
	node.add_child(root)
	var col := Color("b9a8ff")
	var lbl := _billboard_label("麻 %d" % turns, col, 34.0)
	lbl.name = "StunLabel"
	lbl.position = Vector3(0, 96.0, 0)
	root.add_child(lbl)
	var ring := _add_torus(root, 19.0, 25.0, Vector3(0, 3.0, 0), _unshaded(col, 1.9))
	ring.name = "StunRing"
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 3:
		var a := TAU * float(k) / 3.0
		_add_box(root, Vector3(4.0, 12.0, 4.0), Vector3(cos(a) * 20.0, 14.0, sin(a) * 20.0),
			_unshaded(Color("e8e0ff"), 2.4)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func stun_tick(node: Node3D, turns: int) -> void:
	var lbl: Label3D = node.get_node_or_null("StunBadge/StunLabel") if is_instance_valid(node) else null
	if lbl != null:
		lbl.text = "麻 %d" % turns


func unstun_piece(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	node.remove_meta("stun_n")
	var badge: Node3D = node.get_node_or_null("StunBadge")
	if badge != null:
		badge.free()


## 天雷：分形主干 + 自然分叉的连续雷柱，落地瞬间用一盏临时点光真正照亮周边。
func thunder_bolt(pos: Vector3, power := 1.0) -> void:
	flash_screen(Color(1.0, 1.0, 1.0), 0.42 * power)
	fx_sound("th_strike", -2.0, randf_range(0.94, 1.06))
	var base := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	var top := base + Vector3(randf_range(-50.0, 50.0), 980.0 * power, randf_range(-50.0, 50.0))
	# 路径从云底走向地面：云底最粗、落地端收细，像一簇向下发散的根须
	var trunk := _bolt_fractal(top, base, 5, 0.20)
	var trunk_w := 9.0 * power
	var strokes: Array = [[trunk, trunk_w, 1.2 * power]]
	var n := trunk.size()
	# 一级分叉：从主干上半段向下甩出，越靠下越细、越短
	for b in 4:
		var t := randf_range(0.06, 0.46)
		var idx := clampi(int(n * t), 1, n - 2)
		var from: Vector3 = trunk[idx]
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.7, -0.55), randf_range(-1.0, 1.0)).normalized()
		var ln := randf_range(230.0, 520.0) * power * (1.0 - 0.55 * t)
		var to := from + dir * ln
		to.y = maxf(to.y, base.y + 14.0)
		var bw := lerpf(trunk_w, 1.2 * power, t) * randf_range(0.24, 0.36)
		var bp := _bolt_fractal(from, to, 3, 0.26)
		strokes.append([bp, bw, 0.5])
		# 二级细枝：沿分叉中下段继续向下派生，越往下越多越细
		for s in 2:
			var st := randf_range(0.38, 0.72)
			var si := clampi(int(bp.size() * st), 1, bp.size() - 2)
			var sfrom: Vector3 = bp[si]
			var sdir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.9, -0.5), randf_range(-1.0, 1.0)).normalized()
			var sto := sfrom + sdir * ln * randf_range(0.28, 0.48)
			sto.y = maxf(sto.y, base.y + 10.0)
			strokes.append([_bolt_fractal(sfrom, sto, 2, 0.30), bw * randf_range(0.38, 0.55), 0.35])
	_bolt_strike(strokes, Color("eef6ff"), 4.6, 0.34 * power)
	# 落地照亮：一盏短命点光，让石台/棋子在电光里真实亮一下（不投影，避免闪黑）
	var flash := OmniLight3D.new()
	flash.light_color = Color(0.74, 0.88, 1.0)
	flash.light_energy = 7.0 * power
	flash.omni_range = 1100.0 * power
	flash.omni_attenuation = 1.3
	flash.shadow_enabled = false
	flash.position = base + Vector3(0.0, 80.0, 0.0)
	_fx.add_child(flash)
	var flt := create_tween()
	flt.tween_property(flash, "light_energy", 0.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	flt.tween_callback(func() -> void:
		if is_instance_valid(flash):
			flash.queue_free())
	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 22.0 * power
	sm.height = 44.0 * power
	sm.radial_segments = 8
	sm.rings = 4
	core.mesh = sm
	core.material_override = _unshaded(Color(1.0, 1.0, 1.0), 5.0)
	core.position = base + Vector3(0, 18.0, 0)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(core)
	_shockwave(base, Color("b9a8ff"), 0.0, 3.2, 0.4)
	_fx_shards(base, Color("d8ccff"), 12, 90.0, 140.0, 5.0, 0.45)
	var t := create_tween()
	t.tween_property(core.material_override, "albedo_color:a", 0.0, 0.45).set_delay(0.16)
	t.tween_callback(func() -> void:
		if is_instance_valid(core):
			core.queue_free())


## 分形闪电路径：中点位移在垂直方向反复抖动，得到连续主干而不是一节一节的折线。
func _bolt_fractal(a: Vector3, b: Vector3, detail := 5, roughness := 0.20) -> PackedVector3Array:
	var pts := PackedVector3Array([a, b])
	var amp := a.distance_to(b) * roughness
	for _d in detail:
		var out := PackedVector3Array()
		for i in pts.size() - 1:
			var p0 := pts[i]
			var p1 := pts[i + 1]
			out.append(p0)
			var dir := p1 - p0
			var n1 := dir.cross(Vector3.UP)
			if n1.length() < 0.001:
				n1 = dir.cross(Vector3.RIGHT)
			n1 = n1.normalized()
			var n2 := dir.cross(n1).normalized()
			var mid := (p0 + p1) * 0.5 + n1 * randf_range(-amp, amp) \
				+ n2 * randf_range(-amp, amp) * 0.55
			out.append(mid)
		out.append(pts[pts.size() - 1])
		pts = out
		amp *= 0.52
	return pts


## 沿雷径生成连续光带（两条正交 ribbon 共用一套顶点），UV.x 横向、UV.y 走向。
## 相邻段共用同一轴向与宽度，配合 shader 的横向衰减，段与段之间没有方框拼缝。
func _bolt_ribbon_mesh(strokes: Array, width_scale: float, facing: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var view := facing
	view.y = 0.0
	if view.length() < 0.001:
		view = Vector3(0, 0, 1)
	view = view.normalized()
	for s in strokes:
		var pts: PackedVector3Array = s[0]
		if pts.size() < 2:
			continue
		var w0: float = float(s[1]) * width_scale
		var w1: float = float(s[2]) * width_scale
		var n := pts.size()
		# 路径归一化长度：纵向渐变在整条带上连续，不按段重置
		var vs := PackedFloat32Array()
		vs.append(0.0)
		var total := 0.0
		for i in n - 1:
			total += pts[i].distance_to(pts[i + 1])
			vs.append(total)
		var denom := maxf(total, 0.001)
		for i in n:
			vs[i] = vs[i] / denom
		# 每个点只算一次轴向与宽度；相邻段共用，接缝处不会错开或扭转
		var axes_a: Array = []
		var axes_b: Array = []
		var widths := PackedFloat32Array()
		var prev_a := Vector3.ZERO
		var prev_b := Vector3.ZERO
		for i in n:
			var dir: Vector3
			if i == 0:
				dir = pts[1] - pts[0]
			elif i == n - 1:
				dir = pts[i] - pts[i - 1]
			else:
				dir = pts[i + 1] - pts[i - 1]
			dir = dir.normalized()
			var ax := dir.cross(view)
			if ax.length() < 0.001:
				ax = dir.cross(Vector3.RIGHT)
			ax = ax.normalized()
			if i > 0 and ax.dot(prev_a) < 0.0:
				ax = -ax
			var bx := dir.cross(ax).normalized()
			if i > 0 and bx.dot(prev_b) < 0.0:
				bx = -bx
			prev_a = ax
			prev_b = bx
			axes_a.append(ax)
			axes_b.append(bx)
			widths.append(lerpf(w0, w1, float(i) / float(maxi(n - 1, 1))))
		for axis_set: Array in [axes_a, axes_b]:
			for i in n - 1:
				var ax0: Vector3 = axis_set[i]
				var ax1: Vector3 = axis_set[i + 1]
				var wa: float = widths[i]
				var wb: float = widths[i + 1]
				var l0: Vector3 = pts[i] - ax0 * wa * 0.5
				var r0: Vector3 = pts[i] + ax0 * wa * 0.5
				var l1: Vector3 = pts[i + 1] - ax1 * wb * 0.5
				var r1: Vector3 = pts[i + 1] + ax1 * wb * 0.5
				st.set_uv(Vector2(0.0, vs[i]))
				st.add_vertex(l0)
				st.set_uv(Vector2(1.0, vs[i]))
				st.add_vertex(r0)
				st.set_uv(Vector2(1.0, vs[i + 1]))
				st.add_vertex(r1)
				st.set_uv(Vector2(0.0, vs[i]))
				st.add_vertex(l0)
				st.set_uv(Vector2(1.0, vs[i + 1]))
				st.add_vertex(r1)
				st.set_uv(Vector2(0.0, vs[i + 1]))
				st.add_vertex(l1)
	return st.commit()


## 生成雷光带材质：横向中心亮边缘透明、能量可调，淡出由 uniform alpha 控制。
func _bolt_shader_mat(color: Color, energy: float, edge_pow: float) -> ShaderMaterial:
	if _bolt_shader == null:
		_bolt_shader = Shader.new()
		_bolt_shader.code = BOLT_RIBBON_CODE
	var mat := ShaderMaterial.new()
	mat.shader = _bolt_shader
	mat.set_shader_parameter("tint", color)
	mat.set_shader_parameter("energy", energy)
	mat.set_shader_parameter("edge_pow", edge_pow)
	mat.set_shader_parameter("alpha", 1.0)
	mat.render_priority = 8
	return mat


## 生成一道雷（核心 + 整体柔光），返回核心材质以便调用方接管淡出。
func _bolt_strike(strokes: Array, color: Color, energy: float, hold := 0.2) -> ShaderMaterial:
	var anchor: Vector3 = strokes[0][0][0]
	var facing := Vector3(0, 0, 1)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		facing = cam.global_position - anchor
	var mat := _bolt_shader_mat(color, energy, 2.1)
	var core := MeshInstance3D.new()
	core.mesh = _bolt_ribbon_mesh(strokes, 1.0, facing)
	core.material_override = mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(core)
	# 整体柔光：更宽、更弱，交给 bloom 撑开；不是逐段方块，所以没有拼接边
	var halo_mat := _bolt_shader_mat(Color(color.r, color.g, color.b, 0.55), energy * 0.30, 1.25)
	var halo := MeshInstance3D.new()
	halo.mesh = _bolt_ribbon_mesh(strokes, 3.0, facing)
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(halo)
	var t := create_tween()
	t.tween_property(mat, "shader_parameter/alpha", 0.0, 0.42).set_delay(hold)
	t.tween_property(halo_mat, "shader_parameter/alpha", 0.0, 0.42).set_delay(hold)
	t.tween_callback(func() -> void:
		if is_instance_valid(core):
			core.queue_free()
		if is_instance_valid(halo):
			halo.queue_free())
	return mat


func _bolt_segment(parent: Node3D, a: Vector3, b: Vector3, width: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = width * 0.6
	cm.bottom_radius = width
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = mat
	mi.position = (a + b) * 0.5
	var dir := (b - a).normalized()
	mi.quaternion = Quaternion(Vector3(0, 1, 0), dir)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## 电离传导：两枚棋子之间的紫白电弧
func thunder_ion(from: Vector3, to: Vector3, color := Color("b9a8ff")) -> void:
	fx_sound("th_ion", -5.0, randf_range(0.92, 1.08))
	var a := Vector3(from.x, TILE_TOP + 26.0, from.z)
	var b := Vector3(to.x, TILE_TOP + 26.0, to.z)
	var mat := _unshaded(color.lightened(0.35), 3.2)
	var prev := a
	for k in 5:
		var t := float(k + 1) / 5.0
		var nxt := a.lerp(b, t) + Vector3(randf_range(-18.0, 18.0), randf_range(-8.0, 22.0),
			randf_range(-18.0, 18.0))
		_bolt_segment(_fx, prev, nxt, 3.0, mat)
		prev = nxt
	var tw := create_tween()
	tw.tween_property(mat, "albedo_color:a", 0.0, 0.3).set_delay(0.08)
	tw.tween_callback(func() -> void:
		for child in _fx.get_children():
			if child is MeshInstance3D and child.material_override == mat:
				child.queue_free())


## 棋子遭雷劈：身体白色过电、猛烈抽搐，再由 Main 统一送回基地
func piece_electrocute(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_electrocute()


func boost_fx(pos: Vector3, color: Color) -> void:
	fx_sound("boost")
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	_shockwave(g, color, 0.0, 2.2, 0.34)
	_fx_shards(g, color, 12, 70.0, 90.0, 4.0, 0.42)


func portal_fx(pos: Vector3, color: Color) -> void:
	fx_sound("portal")
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	_shockwave(g, color, 0.0, 2.6, 0.4)
	_fx_shards(g, color.lightened(0.3), 14, 90.0, 130.0, 5.0, 0.55)


func cache_fx(pos: Vector3, color: Color) -> void:
	fx_sound("cache")
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	_shockwave(g, color, 0.0, 2.0, 0.34)
	_fx_shards(g, color, 14, 80.0, 120.0, 5.0, 0.5)


func spike_fx(pos: Vector3, color: Color) -> void:
	fx_sound("spike")
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	_shockwave(g, color, 0.0, 1.8, 0.3)
	_fx_shards(g, color, 10, 60.0, 90.0, 4.0, 0.4)


## 空投点被踩中后不消失：弹跳一下 + 地面环，提示「这个点还在」
func drop_ready(node: Node3D, color: Color) -> void:
	if not is_instance_valid(node):
		return
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3(1.18, 1.35, 1.18), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "scale", Vector3.ONE, 0.2)
	event_ring(Vector3(node.position.x, TILE_TOP + 1.0, node.position.z), color)


## 传送门的「消失 → 出现」两段动画：原地光爆后缩小，移动到目标格再弹回
func portal_warp(node: Node3D, to_pos: Vector3, color: Color) -> void:
	if not is_instance_valid(node):
		return
	portal_fx(Vector3(node.position.x, TILE_TOP + 2.0, node.position.z), color)
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector3(0.05, 0.05, 0.05), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	await tw.finished
	node.position = to_pos
	var tw2 := create_tween()
	tw2.tween_property(node, "scale", Vector3.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	portal_fx(Vector3(to_pos.x, TILE_TOP + 2.0, to_pos.z), color)
	await tw2.finished


## 被捕兽夹夹住：棋子头顶「困 N」标牌 + 脚下金属夹环与两片夹齿
func jail_piece(node: Node3D, hold: int) -> void:
	if not is_instance_valid(node):
		return
	unjail_piece(node)
	node.set_meta("jail_n", hold)
	var root := Node3D.new()
	root.name = "JailBadge"
	node.add_child(root)
	var lbl := _billboard_label("困 %d" % hold, Color("ff8f7a"), 34.0)
	lbl.name = "JailLabel"
	lbl.position = Vector3(0, 84.0, 0)
	root.add_child(lbl)
	var ring := _add_torus(root, 20.0, 26.0, Vector3(0, 2.0, 0), _unshaded(Color("c0c8d8"), 1.2))
	ring.name = "JailRing"
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side in [-1, 1]:
		_add_box(root, Vector3(6, 8, 20), Vector3(16.0 * float(side), 12.0, 0),
			_unshaded(Color("aeb8c8"), 0.9), deg_to_rad(18.0 * float(side))).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 禁锢倒计时刷新
func jail_tick(node: Node3D, hold: int) -> void:
	if not is_instance_valid(node):
		return
	node.set_meta("jail_n", hold)
	var lbl := node.get_node_or_null("JailBadge/JailLabel")
	if lbl is Label3D:
		lbl.text = "困 %d" % hold


func unjail_piece(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	node.set_meta("jail_n", 0)
	var old := node.get_node_or_null("JailBadge")
	if old:
		old.queue_free()


## 天罚：巨手/掌印从天而降压碎棋子。god_hand = 白金巨手 + 光柱；buddha_palm = 金色掌印 + 佛字 + 环形冲击
func smite_fx(kind: String, pos: Vector3, color: Color) -> void:
	# 四套天罚的完整音效由事件层 ev_* 提供（客机在 _net_fx 里补播），这里只做视觉
	if kind not in ["god_hand", "buddha_palm", "wanfo_chao", "xianglong_youhui"]:
		fx_sound("smite")
	var g := Vector3(pos.x, TILE_TOP + 1.0, pos.z)
	var hand := Node3D.new()
	_fx.add_child(hand)
	hand.position = g + Vector3(0, 430.0, 0)
	var mat := _unshaded(color, 1.8)
	_add_box(hand, Vector3(54.0, 14.0, 60.0), Vector3.ZERO, mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 4:
		_add_box(hand, Vector3(11.0, 12.0, 30.0), Vector3(-19.5 + float(k) * 13.0, 0, -43.0), mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_box(hand, Vector3(12.0, 12.0, 24.0), Vector3(33.0, 0, 12.0), mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var is_buddha := kind == "buddha_palm" or kind == "wanfo_chao"
	var lbl := _billboard_label("佛" if is_buddha else "神", color.lightened(0.3), 60.0)
	lbl.position = Vector3(0, 40.0, 0)
	hand.add_child(lbl)
	# 光柱：从天空直通落点
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 34.0
	cm.bottom_radius = 22.0
	cm.height = 430.0
	cm.radial_segments = 18
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	var bm := _unshaded(color, 1.4)
	bm.albedo_color = Color(color.r, color.g, color.b, 0.16)
	beam.material_override = bm
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(beam)
	beam.position = g + Vector3(0, 215.0, 0)
	var tw := create_tween()
	tw.tween_property(hand, "position:y", g.y + 14.0, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_shockwave(g, color, 0.0, 3.4, 0.5)
		_shockwave(g, color.lightened(0.3), 0.08, 2.4, 0.42)
		_fx_shards(g, color, 18, 110.0, 170.0, 6.0, 0.7))
	tw.tween_interval(0.3)
	tw.tween_property(hand, "scale", Vector3(0.01, 0.01, 0.01), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(beam, "scale", Vector3(0.05, 1.0, 0.05), 0.3)
	tw.tween_callback(func():
		hand.queue_free()
		beam.queue_free())


## 安全格：贴地的旋转金环 + 四枚小晶棱
func _make_safe_pad(tile: Node3D) -> void:
	var pad := Node3D.new()
	pad.position.y = 1.4
	tile.add_child(pad)
	_safe_marks.append(pad)

	var mat := _unshaded(Color("8fe6ff"), 1.4)
	var ring := _add_torus(pad, 26.0, 31.0, Vector3.ZERO, mat)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_torus(pad, 14.0, 17.0, Vector3.ZERO, _gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 4:
		var a := TAU * float(k) / 4.0 + deg_to_rad(45.0)
		var gem := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 4.0
		sm.height = 8.0
		sm.radial_segments = 4
		sm.rings = 2
		gem.mesh = sm
		gem.material_override = mat
		gem.position = Vector3(cos(a) * 36.0, 1.0, sin(a) * 36.0)
		gem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pad.add_child(gem)




## 随机事件格：漂浮符印 + 光柱（位置由 Main 随机指定）
func spawn_event_cell(pos: Vector3, color: Color, symbol: String) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(pos.x, 30.0, pos.z)
	root.set_meta("rest_y", 30.0)
	root.set_meta("fx_color", color)
	add_child(root)
	_event_nodes.append(root)

	var ring := _add_torus(root, 28.0, 34.0, Vector3.ZERO, _unshaded(color, 2.2))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ring2 := _add_torus(root, 14.0, 18.0, Vector3(0, 6.0, 0), _unshaded(color.lightened(0.3), 2.8))
	ring2.rotation.x = deg_to_rad(90.0)
	ring2.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var core := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 10.0
	sm.height = 20.0
	sm.radial_segments = 4
	sm.rings = 2
	core.mesh = sm
	core.material_override = _unshaded(color.lightened(0.45), 1.8)
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(core)



	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 18.0
	cm.bottom_radius = 9.0
	cm.height = 190.0
	cm.radial_segments = 16
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	var bm := _unshaded(color, 1.4)
	(bm as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.055)
	beam.material_override = bm
	beam.position = Vector3(0, 80.0, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	return root


func remove_event_cell(node: Node3D) -> void:
	_event_nodes.erase(node)
	if is_instance_valid(node):
		node.queue_free()


## 随机掉落道具：悬浮宝珠 + 小光柱（位置由 Main 随机指定）
func spawn_drop(pos: Vector3, color: Color) -> Node3D:
	var root := Node3D.new()
	root.position = Vector3(pos.x, 34.0, pos.z)
	root.set_meta("rest_y", 34.0)
	root.set_meta("fx_color", color)
	add_child(root)
	_drop_nodes.append(root)

	var shell := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(18, 18, 18)
	shell.mesh = bm
	shell.material_override = _unshaded(color.lightened(0.35), 3.0)
	shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(shell)

	var ring := _add_torus(root, 20.0, 24.0, Vector3.ZERO, _unshaded(color, 2.4))
	ring.rotation.x = deg_to_rad(72.0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 14.0
	cm.bottom_radius = 6.0
	cm.height = 200.0
	cm.radial_segments = 12
	cm.cap_top = false
	cm.cap_bottom = false
	beam.mesh = cm
	var bm2 := _unshaded(color, 1.2)
	(bm2 as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.10)
	beam.material_override = bm2
	beam.position = Vector3(0, -100.0, 0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	return root


## 空投下落：从高空落到 rest_y，带蓄力压缩与落地弹跳；delay 用于错峰
func drop_in(node: Node3D, delay := 0.0) -> void:
	if not is_instance_valid(node):
		return
	node.set_meta("falling", true)
	var rest_y := float(node.get_meta("rest_y", 34.0))
	node.position.y = rest_y + 680.0
	node.scale = Vector3(0.55, 1.6, 0.55)
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
		if not is_instance_valid(node):
			return
	var tw := create_tween()
	tw.tween_property(node, "position:y", rest_y - 4.0, 0.46).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(node, "scale", Vector3.ONE, 0.46).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "position:y", rest_y + 18.0, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(node, "position:y", rest_y, 0.14).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): drop_land(node))


## 落地反馈：地面环 + 碎晶 + 音效；随后交回待机浮动
func drop_land(node: Node3D) -> void:
	if not is_instance_valid(node):
		return
	node.set_meta("falling", false)
	var col: Color = node.get_meta("fx_color", Color.WHITE)
	var g := Vector3(node.position.x, TILE_TOP + 1.0, node.position.z)
	event_ring(g, col)
	_shockwave(g, col, 0.0, 2.4, 0.45)
	_fx_shards(g, col, 10, 60.0, 90.0, 4.0, 0.5)
	fx_sound("drop_land", -2.0)


## 弹簧触发：弹簧圈被压到底再弹起，给棋子起跳让出画面
func spring_fx(pos: Vector3, color: Color) -> void:
	fx_sound("spring")
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	_shockwave(g, color, 0.0, 2.8, 0.42)
	_shockwave(g, color, 0.10, 1.8, 0.38)
	_fx_shards(g, color, 12, 70.0, 120.0, 5.0, 0.55)
	for k in 3:
		var ring := _add_torus(_fx, 18.0, 22.0, g + Vector3(0, float(k) * 6.0, 0), _unshaded(color, 1.6))
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(ring, "position:y", g.y + 90.0 + float(k) * 18.0, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(ring, "scale", Vector3(1.8, 1.8, 1.8), 0.34)
		t.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.34)
		t.chain().tween_callback(ring.queue_free)


func remove_drop(node: Node3D) -> void:
	_drop_nodes.erase(node)
	if is_instance_valid(node):
		node.queue_free()


func clear_random_marks() -> void:
	for n in _event_nodes.duplicate():
		remove_event_cell(n)
	for n in _drop_nodes.duplicate():
		remove_drop(n)

func _build_goal_lanes(points: Dictionary) -> void:
	for t in 4:
		# 由外向内：GLt_1 .. GLt_4
		var outer := _pt(points, "GL%d_1" % (t + 1))
		var inner := _pt(points, "GL%d_4" % (t + 1))
		var d := inner - outer
		d.y = 0.0
		var yaw := atan2(d.x, d.z)
		for s in 4:
			var p := _pt(points, "GL%d_%d" % [t + 1, s + 1])
			var pad := Node3D.new()
			pad.position = p
			pad.rotation.y = yaw
			add_child(pad)
			_add_shape_plate(pad, 58.0, 8.0, Vector3(0, -4.0, 0), _stone_b, t * 4 + s).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_add_cyl(pad, 44.0, 45.0, 2.0, Vector3(0, 0.6, 0), _stone_a, 22).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_torus(pad, 37.0, 40.0, Vector3(0, 2.2, 0), _team_glow[t])
			if s == 3:
				_add_torus(pad, 30, 36, Vector3(0, 2.2, 0), _gold)

		# 跑道两沿的黄铜嵌线：像广场上铺出的迎宾石径
		var lane_mid := (outer + inner) * 0.5
		var length := d.length() + 80.0
		for side in [-1, 1]:
			var sd := float(side)
			var off: Vector3 = Vector3(cos(yaw), 0, -sin(yaw)) * 56.0 * sd
			_add_box(self, Vector3(4, 2.4, length), Vector3(lane_mid.x + off.x, 0.4, lane_mid.z + off.z), _gold, yaw).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# 终点门拱：两根立柱 + 横梁 + 队色宝石
		var arch := Node3D.new()
		arch.position = inner - d.normalized() * 8.0
		arch.rotation.y = yaw
		arch.name = "GoalArch%d" % t
		add_child(arch)
		for side in [-1, 1]:
			var sd2 := float(side)
			_add_box(arch, Vector3(16, 118, 16), Vector3(64.0 * sd2, 59.0, 0), _stone_b).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_add_box(arch, Vector3(10, 104, 10), Vector3(64.0 * sd2, 55.0, 10.0), _team_metal[t]).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add_box(arch, Vector3(148, 14, 16), Vector3(0, 120.0, 0), _gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var crown := MeshInstance3D.new()
		var cs := SphereMesh.new()
		cs.radius = 12.0
		cs.height = 24.0
		cs.radial_segments = 6
		cs.rings = 3
		crown.mesh = cs
		crown.material_override = _team_glow[t]
		crown.position = Vector3(0, 142.0, 0)
		crown.name = "ArchCrown%d" % t
		arch.add_child(crown)


func _build_bases(points: Dictionary) -> void:
	var ring_pt := _pt(points, "BS00")
	var ring_r := Vector2(ring_pt.x, ring_pt.z).length()
	for t in 4:
		var c := Vector3.ZERO
		for i in 4:
			c += _pt(points, "HM%d_%d" % [t + 1, i + 1])
		c /= 4.0
		var outward := Vector3(c.x, 0, c.z).normalized()
		var tangent := Vector3(-outward.z, 0, outward.x)
		var ba := atan2(outward.z, outward.x)

		# 站位：1+3 两行紧凑弧形，贴着环道外沿，不再铺一大块圆形营地
		for i in 4:
			var p := _pt(points, "HM%d_%d" % [t + 1, i + 1])
			var pad := _add_shape_plate(self, 55.0, 8.0, Vector3(p.x, 4.0, p.z), _stone_dark, t * 4 + i)
			pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			_add_cyl(self, 43.0, 44.0, 2.2, Vector3(p.x, 8.6, p.z), _team_metal[t], 26).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_torus(self, 40.0, 45.0, Vector3(p.x, 9.4, p.z), _gold)

		# 队伍地界：贴着广场的一圈细光（当前回合会呼吸）
		var halo := _add_torus(self, 132.0, 140.0, Vector3(c.x, 1.2, c.z), _team_glow[t])
		halo.name = "BaseHalo%d" % t
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_base_rings.append(halo)

		# 弧形石栏：把 1+3 四个站位围成"一家人的地界"，而不是散落的四块石头
		for k in 7:
			var ka := (float(k) - 3.0) * 0.062
			var kp := outward * (ring_r + 228.0 + 74.0) + tangent * (sin(ka) * (ring_r + 302.0))
			var kb := _add_box(self, Vector3(62.0, 10.0, 20.0), Vector3(kp.x, 5.0, kp.z), _stone_dark, -ba - ka - PI * 0.5)
			kb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

		# 队伍图腾柱 + 旗帜：立在基地一侧
		var ob_pos := c - tangent * 380.0
		var ob := _add_cyl(self, 5.0, 24.0, 150.0, Vector3(ob_pos.x, 83.0, ob_pos.z), _team_metal[t], 4)
		ob.rotation.y = deg_to_rad(45.0)
		var gem := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 13.0
		sm.height = 26.0
		sm.radial_segments = 4
		sm.rings = 2
		gem.mesh = sm
		gem.material_override = _team_glow[t]
		gem.position = Vector3(ob_pos.x, 178.0, ob_pos.z)
		gem.name = "BaseGem%d" % t
		add_child(gem)
		_base_gems.append(gem)
		_add_torus(self, 26.0, 30.0, Vector3(ob_pos.x, 120.0, ob_pos.z), _team_glow[t], Vector3(deg_to_rad(90), 0, 0))

		var flag := Node3D.new()
		flag.position = Vector3(ob_pos.x, 0, ob_pos.z)
		flag.name = "BaseFlag%d" % t
		add_child(flag)
		_add_cyl(flag, 2.4, 2.4, 120.0, Vector3(0, 60.0, 0), _gold, 10).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var cloth := _add_box(flag, Vector3(58.0, 30.0, 3.0), Vector3(30.0, 108.0, 0), _team_soft[t])
		cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var cloth_gem := MeshInstance3D.new()
		var cg := SphereMesh.new()
		cg.radius = 9.0
		cg.height = 18.0
		cg.radial_segments = 6
		cg.rings = 3
		cloth_gem.mesh = cg
		cloth_gem.material_override = _team_glow[t]
		cloth_gem.position = Vector3(30.0, 108.0, 3.0)
		flag.add_child(cloth_gem)
		_base_flags.append(flag)

		# 毡帐：扎在基地最外侧，门朝环道
		var tent_pos := c - tangent * 240.0
		var tent := Node3D.new()
		tent.position = tent_pos
		tent.rotation.y = atan2(-outward.x, -outward.z)
		tent.name = "BaseTent%d" % t
		add_child(tent)
		_add_cyl(tent, 92.0, 96.0, 6.0, Vector3(0, 3.0, 0), _soil, 24)
		# 短帐身 + 陡锥顶：从上往下看是一个"尖顶帐"，不会再像扁鼓或帽子
		_add_cyl(tent, 66.0, 72.0, 58.0, Vector3(0, 35.0, 0), _path_a, 24)
		_add_torus(tent, 70.0, 76.0, Vector3(0, 10.0, 0), _wood)
		_add_torus(tent, 68.0, 73.0, Vector3(0, 52.0, 0), _team_soft[t])
		var roof := _add_cyl(tent, 6.0, 88.0, 62.0, Vector3(0, 95.0, 0), _wood, 24)
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_add_torus(tent, 82.0, 90.0, Vector3(0, 66.0, 0), _gold)
		_add_cyl(tent, 1.6, 1.6, 36.0, Vector3(0, 140.0, 0), _wood, 6).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pennant := _add_box(tent, Vector3(2.0, 16.0, 36.0), Vector3(0, 152.0, 19.0), _team_glow[t])
		pennant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 门帘朝环道，让"门在哪"一眼可辨
		_add_box(tent, Vector3(26.0, 40.0, 8.0), Vector3(0, 24.0, 68.0), _stone_dark).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		# 营地杂物：木箱 / 酒桶 / 柴堆，把"有人在这儿生活"的细节补上
		var prop := tent_pos + outward * 44.0 - tangent * 62.0
		_add_box(self, Vector3(30, 30, 30), Vector3(prop.x, 23.0, prop.z), _wood, 0.4)
		_add_box(self, Vector3(24, 24, 24), Vector3(prop.x - tangent.x * 34.0, 20.0, prop.z - tangent.z * 34.0), _wood, -0.3)
		_add_cyl(self, 15.0, 17.0, 34.0, Vector3(prop.x + outward.x * 36.0, 25.0, prop.z + outward.z * 36.0), _wood, 10)
		var pile := prop + tangent * 58.0
		var log1 := _add_cyl(self, 9.0, 9.0, 52.0, Vector3(pile.x, 17.0, pile.z), _wood, 8)
		log1.rotation.z = deg_to_rad(90.0)
		var log2 := _add_cyl(self, 9.0, 9.0, 46.0, Vector3(pile.x, 27.0, pile.z + 12.0), _wood, 8)
		log2.rotation.z = deg_to_rad(90.0)

		# 篝火：围石 + 交叉柴火 + 跳动的火苗
		var fire := Node3D.new()
		fire.position = c - tangent * 472.0
		fire.name = "BaseFire%d" % t
		add_child(fire)
		for k in 6:
			var fa := TAU * float(k) / 6.0
			_add_cyl(fire, 7.0, 9.0, 9.0, Vector3(cos(fa) * 27.0, 12.5, sin(fa) * 27.0), _stone_dark, 6)
		for k in 2:
			var logm := _add_box(fire, Vector3(48, 9, 9), Vector3(0, 18.0, 0), _wood, deg_to_rad(36.0 + 92.0 * float(k)))
			logm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var flame := _add_cyl(fire, 0.0, 16.0, 42.0, Vector3(0, 40.0, 0), _unshaded(Color("FFB258"), 1.7), 6)
		flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		flame.name = "Flame"
		_camp_fires.append(flame)

		var light := OmniLight3D.new()
		light.position = Vector3(c.x, 70.0, c.z)
		light.light_color = team_colors[t]
		light.light_energy = 1.1
		light.omni_range = 430.0
		light.shadow_enabled = false
		add_child(light)
		_base_lights.append(light)


## 当前回合：对应基地整体提亮
func set_active_team(team: int) -> void:
	_active_team = team
	for t in _base_lights.size():
		var light: OmniLight3D = _base_lights[t]
		if is_instance_valid(light):
			light.light_energy = 2.4 if t == team else 0.9


func _build_center() -> void:
	# 广场中央的水景：石砌水池 + 中央石柱 + 悬浮水球
	_add_cyl(self, 150.0, 162.0, 16.0, Vector3(0, 8.0, 0), _stone_dark, 40)
	_add_cyl(self, 132.0, 134.0, 3.0, Vector3(0, 15.5, 0), _water, 40).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_add_torus(self, 130.0, 152.0, Vector3(0, 17.0, 0), _stone_b)
	for k in 4:
		var a := TAU * float(k) / 4.0 + deg_to_rad(45.0)
		_add_cyl(self, 16.0, 21.0, 18.0, Vector3(cos(a) * 142.0, 25.0, sin(a) * 142.0), _stone_dark, 6)
	# 中央石柱与上水盘
	_add_cyl(self, 26.0, 38.0, 56.0, Vector3(0, 47.0, 0), _stone_b, 22)
	_add_cyl(self, 60.0, 28.0, 14.0, Vector3(0, 82.0, 0), _stone_a, 30)
	_add_cyl(self, 44.0, 44.0, 3.0, Vector3(0, 89.0, 0), _water, 30).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	var orb := Node3D.new()
	orb.name = "CenterOrb"
	orb.position = Vector3(0, 158, 0)
	add_child(orb)
	_center_orb = orb

	var gem := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 28.0
	sm.height = 56.0
	sm.radial_segments = 12
	sm.rings = 6
	gem.mesh = sm
	gem.material_override = _gold
	gem.name = "CenterGem"
	orb.add_child(gem)

	# 金球外的两道细环
	_add_torus(orb, 40.0, 44.0, Vector3.ZERO, _trim, Vector3(deg_to_rad(24), 0, 0))
	_add_torus(orb, 52.0, 55.0, Vector3.ZERO, _trim, Vector3(deg_to_rad(-30), deg_to_rad(24), 0))

	for t in 4:
		var a := TAU * t / 4.0 + deg_to_rad(45.0)
		var p := Vector3(cos(a) * 196.0, 30.0, sin(a) * 196.0)
		var g := MeshInstance3D.new()
		var s2 := SphereMesh.new()
		s2.radius = 11.0
		s2.height = 22.0
		s2.radial_segments = 4
		s2.rings = 2
		g.mesh = s2
		g.material_override = _team_glow[t]
		g.position = p
		g.name = "CenterCrystal%d" % t
		add_child(g)


func _build_motes() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = 7788
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = 40
	var sm := SphereMesh.new()
	sm.radius = 1.8
	sm.height = 3.6
	sm.radial_segments = 6
	sm.rings = 3
	var th: Dictionary = THEMES[theme_id]
	var mat := _pbr(Color(th["motes"]), 0.0, 1.0)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = Color(th["motes"])
	mat.emission_energy_multiplier = 0.9
	_motes_mat = mat
	sm.material = mat
	mm.mesh = sm
	for i in mm.instance_count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 980.0 * _board_scale
		var y := rng.randf_range(20.0, 520.0)
		var xf := Transform3D(Basis(), Vector3(cos(a) * r, y, sin(a) * r))
		mm.set_instance_transform(i, xf)
	_motes = MultiMeshInstance3D.new()
	_motes.multimesh = mm
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_motes)


## 主题专属环境粒子：8 个场景各有一套形状与运动语言
func _build_theme_fx() -> void:
	_theme_kind = theme_id
	if _storm_root != null and is_instance_valid(_storm_root):
		_storm_root.queue_free()
	_storm_root = null
	_storm_rain = null
	_storm_flash_light = null
	if DisplayServer.get_name() == "headless":
		return
	var count := 44
	var mesh: Mesh
	match theme_id:
		"cozy":
			# 树叶：薄片，边落边转
			count = 36
			var lm := BoxMesh.new()
			lm.size = Vector3(7.0, 0.8, 4.0)
			mesh = lm
		"frost":
			count = 48
			var bm := BoxMesh.new()
			bm.size = Vector3(3.4, 3.4, 3.4)
			mesh = bm
		"ember":
			count = 40
			var cm := CylinderMesh.new()
			cm.top_radius = 0.0
			cm.bottom_radius = 2.6
			cm.height = 7.0
			cm.radial_segments = 4
			mesh = cm
		"jade":
			count = 34
			var jm := BoxMesh.new()
			jm.size = Vector3(5.0, 1.2, 3.0)
			mesh = jm
		"void":
			count = 60
			var vm := BoxMesh.new()
			vm.size = Vector3(2.6, 2.6, 2.6)
			mesh = vm
		"dune":
			# 飞沙：细长条，横向掠过
			count = 48
			var dm := BoxMesh.new()
			dm.size = Vector3(52.0, 1.2, 1.2)
			mesh = dm
		"clock":
			# 金色尘埃：悬浮明灭
			count = 40
			var cm2 := SphereMesh.new()
			cm2.radius = 2.4
			cm2.height = 4.8
			cm2.radial_segments = 5
			cm2.rings = 3
			mesh = cm2
		"leiyu":
			# 电火花：细长棱柱，沿电场抖动
			count = 56
			var lm2 := BoxMesh.new()
			lm2.size = Vector3(2.2, 2.2, 13.0)
			mesh = lm2
		_:
			var sm := SphereMesh.new()
			sm.radius = 2.2
			sm.height = 4.4
			sm.radial_segments = 5
			sm.rings = 3
			mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var col: Color = Color(THEMES[theme_id]["motes"])
	match theme_id:
		"cozy":
			col = Color(0.72, 0.92, 0.52)
		"frost":
			col = Color(0.82, 0.94, 1.0)
		"ember":
			col = Color(1.0, 0.55, 0.22)
		"jade":
			col = Color(0.62, 1.0, 0.72)
		"void":
			col = Color(0.76, 0.66, 1.0)
		"dune":
			col = Color(1.0, 0.87, 0.62)
		"clock":
			col = Color(1.0, 0.83, 0.52)
		"leiyu":
			col = Color(THEMES[theme_id]["motes"])
	mat.albedo_color = Color(col.r, col.g, col.b, 0.5)
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 1.2
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if mesh is PrimitiveMesh:
		(mesh as PrimitiveMesh).material = mat
	elif mesh is ArrayMesh and (mesh as ArrayMesh).get_surface_count() > 0:
		mesh.surface_set_material(0, mat)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.instance_count = count
	mm.mesh = mesh
	_theme_pts.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261117
	var spread := 1060.0 * _board_scale
	if theme_id == "dune" or theme_id == "cozy":
		spread = 2200.0 * _board_scale
	var y_lo := 10.0
	var y_hi := 620.0
	if theme_id == "dune":
		y_hi = 380.0
	for i in count:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * spread
		var y := rng.randf_range(y_lo, y_hi)
		var base := Vector3(cos(a) * r, y, sin(a) * r)
		mm.set_instance_transform(i, Transform3D(Basis(), base))
		_theme_pts.append({"pos": base, "speed": rng.randf_range(0.5, 1.5),
			"phase": rng.randf() * TAU, "dir": Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1))})
	_theme_mm = MultiMeshInstance3D.new()
	_theme_mm.multimesh = mm
	_theme_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_theme_mm)
	if theme_id == "leiyu":
		_build_storm_fx()


## 雷域持续氛围：斜雨幕 + 高空冷光闪电。只在 leiyu 场景创建，切场景时随 _storm_root 释放。
func _build_storm_fx() -> void:
	_storm_root = Node3D.new()
	_storm_root.name = "LeiyuStorm"
	add_child(_storm_root)
	var rain_c := Color(0.72, 0.86, 0.96, 0.40)
	var rain_mat := StandardMaterial3D.new()
	rain_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rain_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rain_mat.albedo_color = rain_c
	rain_mat.emission_enabled = true
	rain_mat.emission = Color(rain_c.r, rain_c.g, rain_c.b)
	rain_mat.emission_energy_multiplier = 0.8
	rain_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rain_mesh := BoxMesh.new()
	rain_mesh.size = Vector3(2.8, 132.0, 2.8)
	rain_mesh.material = rain_mat
	var rain := CPUParticles3D.new()
	rain.name = "StormRain"
	rain.amount = 860
	rain.lifetime = 1.15
	rain.preprocess = 1.15
	rain.local_coords = false
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	rain.emission_box_extents = Vector3(4200.0 * _board_scale, 40.0, 4200.0 * _board_scale)
	rain.position = Vector3(0, 1500.0, 0)
	rain.direction = Vector3(0.42, -1.0, 0.22)
	rain.spread = 4.0
	rain.initial_velocity_min = 980.0
	rain.initial_velocity_max = 1420.0
	rain.gravity = Vector3(0, -320.0, 0)
	rain.scale_amount_min = 0.55
	rain.scale_amount_max = 1.35
	rain.mesh = rain_mesh
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_storm_root.add_child(rain)
	_storm_rain = rain
	# 闪电天光：不投影，只负责一瞬间把整片棋盘从冷紫暗部里照亮
	var flash := DirectionalLight3D.new()
	flash.name = "StormFlash"
	flash.rotation_degrees = Vector3(-58.0, -118.0, 0.0)
	flash.light_color = Color("7EC4F0")
	flash.light_energy = 0.0
	flash.shadow_enabled = false
	_storm_root.add_child(flash)
	_storm_flash_light = flash
	_storm_flash_t = randf_range(0.8, 1.8)


func _update_storm_fx(delta: float) -> void:
	if theme_id != "leiyu" or _storm_root == null or not is_instance_valid(_storm_root):
		return
	_storm_flash_t -= delta
	if _storm_flash_t > 0.0:
		return
	_storm_flash_t = randf_range(1.5, 3.8)
	_storm_remote_bolt()


## 远景闪电：在相机正前方的高空劈落，分形主干 + 分叉 + 辉光，配天光脉冲和远处滚雷，不参与任何玩法判定。
func _storm_remote_bolt(center := false, dist_override := 0.0, height_scale := 1.0) -> void:
	if _fx == null or not is_instance_valid(_fx):
		return
	var cam := get_viewport().get_camera_3d()
	var far_a := 0.6
	if cam != null:
		var fwd := -cam.global_transform.basis.z
		far_a = atan2(fwd.z, fwd.x)
	var jitter := 0.16 if center else 0.62
	var a := far_a + randf_range(-jitter, jitter)
	var dist := (dist_override if dist_override > 0.0 else randf_range(3200.0, 5600.0) * _board_scale)
	var base := Vector3(cos(a) * dist, 60.0, sin(a) * dist)
	var top := base + Vector3(randf_range(-260.0, 260.0), randf_range(2100.0, 3400.0) * height_scale,
		randf_range(-260.0, 260.0))
	var trunk := _bolt_fractal(top, base, 5, 0.17)
	# 云底粗、落地细：分叉都从靠近云底的一段向下发散，越往下越细
	var tw_top := randf_range(110.0, 145.0) * (0.78 + 0.22 * height_scale)
	var strokes: Array = [[trunk, tw_top, randf_range(4.0, 7.0)]]
	var tn := trunk.size()
	for b in 5:
		var t := randf_range(0.04, 0.48)
		var idx := clampi(int(tn * t), 1, tn - 2)
		var from: Vector3 = trunk[idx]
		var dir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.5, -0.45), randf_range(-1.0, 1.0)).normalized()
		var ln := randf_range(900.0, 2200.0) * (0.5 + 0.5 * height_scale) * (1.0 - 0.5 * t)
		var to := from + dir * ln
		to.y = maxf(to.y, base.y + 20.0)
		var bw0 := lerpf(tw_top, 6.0, t) * randf_range(0.22, 0.34)
		var bp := _bolt_fractal(from, to, 3, 0.24)
		strokes.append([bp, bw0, 3.0])
		# 二级细枝：每条分叉再向下派生两根，越靠下越细，形成根须状层级
		for s in 2:
			var st := randf_range(0.34, 0.74)
			var si := clampi(int(bp.size() * st), 1, bp.size() - 2)
			var sfrom: Vector3 = bp[si]
			var sdir := Vector3(randf_range(-1.0, 1.0), randf_range(-1.7, -0.4), randf_range(-1.0, 1.0)).normalized()
			var sto := sfrom + sdir * ln * randf_range(0.26, 0.46)
			sto.y = maxf(sto.y, base.y + 12.0)
			strokes.append([_bolt_fractal(sfrom, sto, 2, 0.28), bw0 * randf_range(0.35, 0.5), 2.0])
	var bolt_c := Color(0.94, 0.99, 1.0, 1.0)
	var facing := Vector3(0, 0, 1)
	if cam != null:
		facing = cam.global_position - base
	var mat := _bolt_shader_mat(bolt_c, 5.2, 2.1)
	var core := MeshInstance3D.new()
	core.mesh = _bolt_ribbon_mesh(strokes, 1.0, facing)
	core.material_override = mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(core)
	# 加色柔光层：更宽更弱、中心到边缘连续衰减，靠 bloom 撑开，没有逐段拼接边
	var halo_mat := _bolt_shader_mat(Color(0.55, 0.82, 1.0, 0.55), 1.8, 1.25)
	var halo := MeshInstance3D.new()
	halo.mesh = _bolt_ribbon_mesh(strokes, 3.0, facing)
	halo.material_override = halo_mat
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(halo)
	var fade := create_tween()
	fade.tween_property(mat, "shader_parameter/alpha", 0.0, 0.90).set_delay(0.18)
	fade.tween_property(halo_mat, "shader_parameter/alpha", 0.0, 0.75).set_delay(0.18)
	fade.tween_callback(func() -> void:
		if is_instance_valid(core):
			core.queue_free()
		if is_instance_valid(halo):
			halo.queue_free())
	# 双脉冲天光：落雷瞬间先把整片场景照亮，再回弹一次，比单次闪烁更像真实闪电
	if _storm_flash_light != null and is_instance_valid(_storm_flash_light):
		var lt := create_tween()
		lt.tween_property(_storm_flash_light, "light_energy", 4.6, 0.035)
		lt.tween_property(_storm_flash_light, "light_energy", 0.9, 0.06)
		lt.tween_property(_storm_flash_light, "light_energy", 2.6, 0.05)
		lt.tween_property(_storm_flash_light, "light_energy", 0.0, 0.34).set_trans(Tween.TRANS_SINE)
	if _env != null and is_instance_valid(_env):
		# 天空整体闪一下：云墙被照亮，而不是只有一道孤立的白线
		var et := create_tween()
		et.tween_property(_env, "background_energy_multiplier", 1.55, 0.035)
		et.tween_property(_env, "background_energy_multiplier", 1.0, 0.38).set_trans(Tween.TRANS_SINE)
	fx_sound("th_far", -7.0, randf_range(0.82, 1.08))


func _animate_theme_fx(delta: float) -> void:
	if _theme_mm == null or _theme_mm.multimesh == null:
		return
	var mm: MultiMesh = _theme_mm.multimesh
	var count := _theme_pts.size()
	var spread := 2200.0 * _board_scale
	var basis_extra := Basis()
	for i in count:
		var d: Dictionary = _theme_pts[i]
		var p: Vector3 = d["pos"]
		var sp: float = d["speed"]
		var ph: float = d["phase"]
		match _theme_kind:
			"cozy":
				# 落叶：慢速下坠 + 左右打旋
				p.y -= delta * 22.0 * sp
				p.x += sin(_time * 0.7 + ph) * delta * 24.0
				p.z += cos(_time * 0.5 + ph) * delta * 16.0
				if p.y < 6.0:
					p.y = 560.0
			"frost":
				# 落雪：缓慢下坠 + 横向摆动
				p.y -= delta * 34.0 * sp
				p.x += sin(_time * 0.8 + ph) * delta * 10.0
				if p.y < 6.0:
					p.y = 620.0
			"ember":
				# 飞灰：快速上升 + 闪烁偏移
				p.y += delta * 62.0 * sp
				p.x += sin(_time * 2.4 + ph) * delta * 16.0
				if p.y > 640.0:
					p.y = 6.0
			"jade":
				# 翠叶：随风飘落并打旋
				p.y -= delta * 18.0 * sp
				p.x += sin(_time * 0.9 + ph) * delta * 22.0
				p.z += cos(_time * 0.7 + ph) * delta * 14.0
				if p.y < 6.0:
					p.y = 560.0
			"void":
				# 虚空星尘：缓慢上浮 + 明灭
				p.y += delta * 12.0 * sp
				p.x += sin(_time * 0.4 + ph) * delta * 8.0
				if p.y > 640.0:
					p.y = 8.0
			"dune":
				# 飞沙：横向掠过棋盘上空，越界后从另一侧回来
				p.x += delta * 240.0 * sp
				p.z += delta * 46.0 * sp
				p.y += sin(_time * 1.1 + ph) * delta * 6.0
				if p.x > spread:
					p.x = -spread
					p.z = (ph / TAU * 2.0 - 1.0) * spread * 0.7
			"clock":
				# 金色尘埃：缓慢上浮，灯下打转
				p.y += delta * 9.0 * sp
				p.x += sin(_time * 0.6 + ph) * delta * 10.0
				p.z += cos(_time * 0.4 + ph) * delta * 8.0
				if p.y > 620.0:
					p.y = 12.0
			"leiyu":
				# 电离火花：忽快忽慢地向上窜，横向抖动像被电场拉扯
				p.y += delta * (90.0 + 180.0 * absf(sin(_time * 2.6 + ph))) * sp
				p.x += sin(_time * 7.0 + ph) * delta * 46.0
				p.z += cos(_time * 6.0 + ph * 1.7) * delta * 38.0
				if p.y > 900.0:
					p.y = 4.0
			_:
				# 暮色余烬：缓慢上升 + 盘旋
				p.y += delta * 16.0 * sp
				p.x += sin(_time * 0.5 + ph) * delta * 6.0
				if p.y > 620.0:
					p.y = 8.0
		d["pos"] = p
		var s := 1.0
		match _theme_kind:
			"ember":
				s = 0.7 + 0.5 * absf(sin(_time * 3.0 + ph))
			"void":
				s = 0.5 + 0.7 * absf(sin(_time * 1.7 + ph))
			"clock":
				s = 0.6 + 0.6 * absf(sin(_time * 1.3 + ph))
			"jade":
				s = 0.85 + 0.3 * absf(sin(_time * 2.1 + ph))
			"leiyu":
				s = 0.45 + 0.9 * absf(sin(_time * 5.0 + ph))
		if _theme_kind == "cozy" or _theme_kind == "jade" or _theme_kind == "leiyu":
			# 叶片 / 电火花自身翻转，避免看起来像静止的薄片
			basis_extra = Basis().rotated(Vector3.UP, _time * 0.9 + ph) \
				.rotated(Vector3.RIGHT, sin(_time * 1.3 + ph) * 0.9)
		else:
			basis_extra = Basis()
		mm.set_instance_transform(i, Transform3D(basis_extra.scaled(Vector3(s, s, s)), p))


# ---------------------------------------------------------------- 棋子

func make_piece(team: int, style := 0, series_name := "") -> Node3D:
	style = clampi(style, 0, PIECE_STYLE_NAMES.size() - 1)
	# 每队可以选不同系列：为空时沿用全局系列（旧存档 / 自测）
	var series := series_name if series_name != "" else _piece_series
	var root := Node3D.new()
	root.name = "Piece"

	# 底座与队伍光环由 Arena 统一提供，四队视觉语言保持一致
	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 47.0
	bm.bottom_radius = 49.0
	bm.height = 6.0
	bm.radial_segments = 32
	base.mesh = bm
	base.position.y = 3.0
	base.material_override = _stone_dark
	root.add_child(base)

	var ring := _add_torus(root, 38.0, 47.0, Vector3(0, 7.0, 0), _team_glow[team])
	ring.name = "Ring"

	# 接地软阴影：人物看起来是站在石板上，而不是飘在半空
	var shadow := _add_contact_shadow(root, 64.0)
	shadow.name = "ContactShadow"

	# 12 职业 Q 版人物：holder 承接整体位移/倾斜/缩放，rig 内部只做部件动作
	var holder := Node3D.new()
	holder.name = "Body"
	root.add_child(holder)
	var tc: Color = team_colors[team] if team < team_colors.size() else Color("e0503f")
	var rig: Dictionary = _build_glb_rig(style, series)
	if rig.is_empty():
		rig = PR.build(team, style, tc, series, false)
	var rig_root: Node3D = rig["root"]
	# 1.12 倍：头顶约 170u，仍低于旧棋子 188u，60px 格子里既能读清又不压格
	rig_root.scale = Vector3(1.12, 1.12, 1.12)
	holder.add_child(rig_root)

	# 统一程序化动作驱动：所有 GLB 棋子共用一套参数，不按角色手调
	var drive: PieceAnim = null
	if bool(rig.get("glb", false)):
		drive = PieceAnim.new()
		drive.name = "Anim"
		drive.setup(root, holder, style, randf() * TAU)
		root.add_child(drive)

	_actors.append({
		"root": root, "body": holder, "cape": null, "plume": null, "banner": null,
		"gem": null, "orbit": null, "phase": randf() * TAU, "style": style,
		"series": series, "team": team, "rig": rig, "drive": drive,
	})
	return root


## 当前系列下某职业对应的资产 slug（供验收/调试查询）
func piece_slug(style: int) -> String:
	var slugs: Array = PIECE_SLUGS.get(_piece_series, PIECE_SLUGS["guofeng"])
	return String(slugs[clampi(style, 0, slugs.size() - 1)])


## 模型本地朝向：灰模四向探针实测（24 件同口径）正面朝 +Z，与棋盘相机同侧，无需额外旋转。
## 朝向计算统一走 piece_face_yaw()（方向 -> rotation.y），不要在各玩法处重复写 atan2。
const PIECE_YAW_FIX := 0.0


## 棋子朝向唯一入口：传入「要面朝的方向」（世界 XZ 向量），返回 rotation.y。
func piece_face_yaw(dir: Vector3) -> float:
	if absf(dir.x) + absf(dir.z) < 0.001:
		return 0.0
	return atan2(dir.x, dir.z) + PIECE_YAW_FIX


## 立即转向：正面朝传入的世界 XZ 方向（方向为 0 时保持不动）
func piece_face_dir(node: Node3D, dir: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	if absf(dir.x) + absf(dir.z) < 0.001:
		return
	node.rotation.y = piece_face_yaw(dir)


## 面朝棋盘圆心（基地内 / 终点通道的默认朝向）
func piece_face_center(node: Node3D, center := Vector3.ZERO) -> void:
	if node == null or not is_instance_valid(node):
		return
	piece_face_dir(node, Vector3(center.x - node.position.x, 0.0, center.z - node.position.z))


## 装配 3D 资产棋子：定版 final_<slug>*.glb + idle.png 正面投影
## 资源缺失时返回空字典，由调用方回退到程序化 PieceRig
func _build_glb_rig(style: int, series_name := "") -> Dictionary:
	var series := series_name if series_name != "" else _piece_series
	var slugs: Array = PIECE_SLUGS.get(series, PIECE_SLUGS["guofeng"])
	var slug := String(slugs[clampi(style, 0, slugs.size() - 1)])
	var ps := _piece_scene(slug)
	if ps == null:
		return {}
	var model: Node3D = ps.instantiate()
	model.name = "Model"
	# 外层容器承接 Arena 的统一缩放，模型自身保留归一化比例
	var wrap := Node3D.new()
	wrap.name = "PieceModel"
	wrap.add_child(model)
	# 资产原始朝向即正面朝 +Z，不在这里预转；所有朝向计算统一走 piece_face_yaw()
	wrap.rotation.y = 0.0
	# 与预览台一致：模型高 156、脚底 y=0、水平居中
	var aabb := _glb_aabb(model)
	if aabb.size.y <= 0.001:
		wrap.queue_free()
		return {}
	var s := 156.0 / aabb.size.y
	var c := aabb.get_center()
	model.scale = Vector3(s, s, s)
	model.position = Vector3(-c.x * s, -aabb.position.y * s, -c.z * s)
	# 受光 PBR：albedo 用管线烘出的贴图，不再做屏空间投影
	_apply_pbr_material(model, slug)
	return {"root": wrap, "glb": true, "kind": style, "pose": "idle", "slug": slug}


## 棋子材质：StandardMaterial3D 受光 PBR，albedo 取管线贴图，metallic 0 / roughness 0.87
func _apply_pbr_material(root: Node3D, slug: String) -> void:
	# 管线把贴图写在 GLB 同目录同名 _albedo.png；标准包会先命中 2048 母版
	var albedo: Texture2D = piece_albedo_texture(slug, String(_piece_path_cache.get(slug, "")))
	var fallback_color: Color = PIECE_FALLBACK_TINT.get(slug, Color(0.72, 0.70, 0.66))
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var mat := StandardMaterial3D.new()
		mat.metallic = 0.0
		mat.roughness = 0.87
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		# 轮廓补光：暗场/亮棋盘上给深色件描一圈边缘光，读出结构，但不参与自发光泛光
		mat.rim_enabled = true
		mat.rim = 0.32
		mat.rim_tint = 0.35
		var tex := albedo
		if tex == null and mi.mesh.get_surface_count() > 0:
			var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
			if src != null and src.albedo_texture != null:
				tex = src.albedo_texture
		if tex != null:
			mat.albedo_texture = tex
			# 暗色主题（营地/冰原/夜城）：贴图自发光抬一档，深色件不再塌成剪影
			var lift := float(THEMES.get(_theme_kind, {}).get("piece_lift", 0.0))
			if lift > 0.0:
				mat.emission_enabled = true
				mat.emission = Color(1, 1, 1)
				mat.emission_texture = tex
				mat.emission_energy_multiplier = lift
			# 浅色职业在主题强光下容易整片发白：按 albedo 平均亮度轻微压一档，保住细节
			var gain := piece_gain(slug)
			if gain < 1.0:
				mat.albedo_color = Color(gain, gain, gain)
		else:
			mat.albedo_color = fallback_color
		# 只覆盖有 UV 的 surface：补件（无 UV 的几何）保留 GLB 自带纯色材质，
		# 否则会被贴图在 UV(0,0) 处采成脏色。
		for s in mi.mesh.get_surface_count():
			if (mi.mesh.surface_get_format(s) & Mesh.ARRAY_FORMAT_TEX_UV) != 0:
				mi.set_surface_override_material(s, mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## 某职业最终使用的 GLB 路径：只认定版资产
## 顺序：调试覆盖 / staging / 人工偏好 / final_<slug> / final_<slug>_hy3d / final_<slug>_ai3d
func piece_asset_path(slug: String) -> String:
	if debug_glb_override.has(slug):
		return String(debug_glb_override[slug])
	if use_staging:
		var sp := "res://_staging/pieces/%s/%s.glb" % [slug, slug]
		if ResourceLoader.exists(sp):
			return sp
	return default_piece_asset_path(slug)


## 成品资产路径（无调试覆盖）：选择界面预览与对局共用同一套优先级
static func default_piece_asset_path(slug: String) -> String:
	if PIECE_GLB_PREFER.has(slug) and ResourceLoader.exists(String(PIECE_GLB_PREFER[slug])):
		return String(PIECE_GLB_PREFER[slug])
	var dir := "res://assets/pieces/%s/gen" % slug
	for cand in ["final_%s.glb", "final_%s_hy3d.glb", "final_%s_ai3d.glb"]:
		var p := "%s/%s" % [dir, String(cand) % slug]
		if ResourceLoader.exists(p):
			return p
	return ""


func _piece_scene(slug: String) -> PackedScene:
	if _piece_scene_cache.has(slug):
		return _piece_scene_cache[slug] as PackedScene
	var path := piece_asset_path(slug)
	var ps: PackedScene = null
	if path != "" and ResourceLoader.exists(path):
		ps = load(path) as PackedScene
		_piece_path_cache[slug] = path
	else:
		push_warning("棋子 3D 资产缺失，回退程序化骨架: " + path)
	_piece_scene_cache[slug] = ps
	return ps


## 模型自身（不含传入的根节点变换）的网格包围盒
func _glb_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for ch in n.get_children():
			stack.append(ch)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			if mi.mesh == null:
				continue
			var box := mi.mesh.get_aabb()
			var xf := Transform3D.IDENTITY
			var p: Node = mi
			while p != null and p != root:
				if p is Node3D:
					xf = (p as Node3D).transform * xf
				p = p.get_parent()
			box = xf * box
			if first:
				out = box
				first = false
			else:
				out = out.merge(box)
	return out


## 切换棋子外观系列：只重建人物 rig，保留位置、朝向与底座
func set_piece_series(name: String) -> void:
	if name not in PR.SERIES or name == _piece_series:
		return
	_piece_series = name
	for a in _actors:
		if not a.has("rig") or not is_instance_valid(a["root"]):
			continue
		var holder: Node3D = a["body"]
		if not is_instance_valid(holder):
			continue
		for ch in holder.get_children():
			holder.remove_child(ch)
			ch.queue_free()
		var style := int(a["style"])
		var team := int(a.get("team", 0))
		var tc: Color = team_colors[team] if team < team_colors.size() else Color("e0503f")
		var rig: Dictionary = _build_glb_rig(style, name)
		if rig.is_empty():
			rig = PR.build(team, style, tc, name, false)
		var rig_root: Node3D = rig["root"]
		rig_root.scale = Vector3(1.12, 1.12, 1.12)
		holder.add_child(rig_root)
		a["rig"] = rig
		a["series"] = name
		var drive: PieceAnim = a.get("drive", null)
		if drive != null and is_instance_valid(drive):
			drive.invalidate()
			drive.reset_visual()


## 旧版程序化积木棋子（保留为造型对照，不再由 make_piece 调用）
func _make_piece_procedural(team: int, style := 0) -> Node3D:
	if _pawn_mesh == null:
		_pawn_mesh = _build_pawn_mesh()
	style = clampi(style, 0, PIECE_STYLE_NAMES.size() - 1)
	var root := Node3D.new()
	root.name = "Piece"

	var base := MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 47.0
	bm.bottom_radius = 49.0
	bm.height = 6.0
	bm.radial_segments = 32
	base.mesh = bm
	base.position.y = 3.0
	base.material_override = _stone_dark
	root.add_child(base)

	var ring := _add_torus(root, 38.0, 47.0, Vector3(0, 7.0, 0), _team_glow[team])
	ring.name = "Ring"

	# 接地软阴影：一圈渐变的暗斑，人物看起来是站在石板上，而不是飘在半空
	var shadow := _add_contact_shadow(root, 64.0)
	shadow.name = "ContactShadow"

	# 拟人化身体：所有部件挂在 Body 下，可独立做呼吸 / 出剑 / 受击动画
	var body := Node3D.new()
	body.name = "Body"
	# 人物比例放大一档：底座不变，身形/头盔更高大，远看也读得出是"人"
	body.scale = Vector3(1.16, 1.24, 1.16)
	root.add_child(body)

	var torso := MeshInstance3D.new()
	torso.mesh = _pawn_mesh
	torso.material_override = _team_metal[team]
	body.add_child(torso)

	var belt := _add_torus(body, 16.0, 20.0, Vector3(0, 34.0, 0), _gold)
	belt.name = "Belt"
	# 腰带扣：正面一枚小金牌，近看有做工感
	var buckle := _add_box(body, Vector3(7.0, 7.0, 3.0), Vector3(0, 34.0, 20.0), _gold)
	buckle.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if style != 7:
		var crest := _add_box(body, Vector3(15.0, 20.0, 4.0), Vector3(0, 62.0, 19.0), _team_glow[team])
		crest.name = "Crest"
		crest.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_add_box(body, Vector3(7.0, 10.0, 3.0), Vector3(0, 62.0, 21.5), _gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# ---- 头部：按角色风格区分轮廓 ----
	if style == 7:
		# 机械兵：方形头颅 + 单眼 + 天线
		_add_box(body, Vector3(30.0, 28.0, 28.0), Vector3(0, 104.0, 0), _pbr(Color("46525f"), 0.8, 0.35))
		var eye := MeshInstance3D.new()
		var es := SphereMesh.new()
		es.radius = 4.6
		es.height = 9.2
		es.radial_segments = 10
		es.rings = 5
		eye.mesh = es
		eye.position = Vector3(0, 106.0, 15.5)
		eye.material_override = _team_glow[team]
		eye.name = "Eye"
		body.add_child(eye)
		_add_box(body, Vector3(22.0, 3.0, 3.0), Vector3(0, 94.0, 15.0), _pbr(Color("141a24"), 0.4, 0.3))
	else:
		var helmet := MeshInstance3D.new()
		var hs := SphereMesh.new()
		hs.radius = 17.5
		hs.height = 30.0
		hs.radial_segments = 16
		hs.rings = 8
		helmet.mesh = hs
		helmet.material_override = _team_metal[team]
		helmet.position.y = 104.0
		body.add_child(helmet)
		_add_torus(body, 15.0, 18.5, Vector3(0, 96.0, 0), _gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if style != 2 and style != 4:
			var visor := _add_box(body, Vector3(22.0, 6.0, 4.0), Vector3(0, 105.0, 14.0), _pbr(Color("141a24"), 0.4, 0.3))
			visor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_box(body, Vector3(6.0, 3.0, 2.0), Vector3(0, 105.0, 17.0), _team_glow[team]).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

		if style == 1:
			# 法师尖顶帽 + 帽环
			_add_cyl(body, 0.0, 22.0, 44.0, Vector3(0, 130.0, 0), _pbr(team_colors[team].darkened(0.35), 0.2, 0.6), 18)
			_add_torus(body, 18.0, 23.0, Vector3(0, 112.0, 0), _gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif style == 2 or style == 4:
			# 兜帽
			_add_cyl(body, 3.0, 23.0, 36.0, Vector3(0, 118.0, -1.0), _pbr(team_colors[team].darkened(0.5), 0.1, 0.8), 16)
			_add_box(body, Vector3(24.0, 8.0, 5.0), Vector3(0, 104.0, 13.5), _pbr(Color("10151c"), 0.3, 0.4))
		elif style == 3:
			# 王冠
			_add_cyl(body, 20.0, 20.0, 8.0, Vector3(0, 122.0, 0), _gold, 20)
			for k in 5:
				var a := TAU * float(k) / 5.0
				var spike := _add_box(body, Vector3(4.0, 13.0, 4.0), Vector3(cos(a) * 16.0, 130.0, sin(a) * 16.0), _gold)
				spike.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif style == 6:
			# 女武神双翼头盔
			for sd in [-1.0, 1.0]:
				var wing := _add_box(body, Vector3(5.0, 17.0, 26.0), Vector3(20.0 * sd, 116.0, -4.0), _gold, deg_to_rad(20.0 * sd))
				wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif style == 5:
			# 守卫重盔护颊
			for sd in [-1.0, 1.0]:
				_add_box(body, Vector3(5.0, 16.0, 14.0), Vector3(15.0 * sd, 101.0, 5.0), _gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	# 肩甲（守卫更宽大）
	var pauldron_scale := 1.35 if style == 5 else 1.0
	for sd in [-1.0, 1.0]:
		var pauldron := MeshInstance3D.new()
		var ps := SphereMesh.new()
		ps.radius = 11.0 * pauldron_scale
		ps.height = 20.0 * pauldron_scale
		ps.radial_segments = 12
		ps.rings = 6
		pauldron.mesh = ps
		pauldron.material_override = _gold
		pauldron.position = Vector3(22.0 * sd, 76.0, 0)
		pauldron.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		body.add_child(pauldron)

	# ---- 头饰 / 披风 / 武器：每个角色的辨识度 ----
	var plume := Node3D.new()
	plume.name = "Plume"
	plume.position = Vector3(0, 112.0, -4.0)
	body.add_child(plume)
	var cape := Node3D.new()
	cape.name = "Cape"
	cape.position = Vector3(0, 86.0, -16.0)
	body.add_child(cape)
	var banner := Node3D.new()
	banner.name = "Banner"
	banner.position = Vector3(0, 70.0, -20.0)
	body.add_child(banner)

	match style:
		0:
			# 骑士：羽饰 + 披风 + 长剑 + 背旗
			var pc := _add_cyl(plume, 0.0, 6.0, 30.0, Vector3(0, 12.0, -4.0), _team_glow[team], 6)
			pc.rotation.x = -0.35
			pc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_cape_sheet(cape, team, 33.0, 54.0)
			var sword := Node3D.new()
			sword.position = Vector3(27.0, 56.0, 6.0)
			sword.rotation.z = -0.22
			body.add_child(sword)
			_add_box(sword, Vector3(4.0, 42.0, 9.0), Vector3.ZERO, _pbr(Color("dfe8f6"), 0.7, 0.28))
			_add_box(sword, Vector3(12.0, 4.0, 6.0), Vector3(0, -21.0, 0), _gold)
			_add_box(sword, Vector3(4.0, 12.0, 5.0), Vector3(0, -29.0, 0), _pbr(Color("4a2f1c"), 0.1, 0.7))
			_add_banner(banner, team)
		1:
			# 法师：长袍 + 法杖 + 绕体符文环
			var robe := _add_cyl(body, 26.0, 36.0, 46.0, Vector3(0, 16.0, 0), _pbr(team_colors[team].darkened(0.3), 0.2, 0.55), 18)
			robe.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var staff := Node3D.new()
			staff.position = Vector3(28.0, 52.0, 8.0)
			staff.rotation.z = -0.12
			body.add_child(staff)
			_add_cyl(staff, 1.8, 1.8, 66.0, Vector3.ZERO, _pbr(Color("5a3c22"), 0.1, 0.7), 6)
			var orb := MeshInstance3D.new()
			var os := SphereMesh.new()
			os.radius = 6.2
			os.height = 12.4
			os.radial_segments = 12
			os.rings = 6
			orb.mesh = os
			orb.position = Vector3(0, 36.0, 0)
			orb.material_override = _unshaded(team_colors[team].lightened(0.25), 2.6)
			staff.add_child(orb)
			var rune := _add_torus(plume, 17.0, 20.0, Vector3(0, -4.0, 0), _unshaded(team_colors[team].lightened(0.3), 2.0))
			rune.rotation.x = deg_to_rad(78.0)
			rune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_cape_sheet(cape, team, 30.0, 50.0)
		2:
			# 弓手：兜帽羽翎 + 长弓 + 箭袋
			var feather := _add_cyl(plume, 0.0, 4.0, 34.0, Vector3(0, 10.0, -6.0), _team_glow[team], 6)
			feather.rotation.x = -0.6
			_add_cape_sheet(cape, team, 28.0, 44.0)
			var bow := Node3D.new()
			bow.position = Vector3(-27.0, 60.0, 4.0)
			bow.rotation.z = 0.18
			body.add_child(bow)
			_add_box(bow, Vector3(3.0, 20.0, 4.0), Vector3(0, 14.0, 0), _pbr(Color("6a4a2a"), 0.2, 0.6), deg_to_rad(16.0))
			_add_box(bow, Vector3(3.0, 20.0, 4.0), Vector3(0, -14.0, 0), _pbr(Color("6a4a2a"), 0.2, 0.6), deg_to_rad(-16.0))
			_add_box(bow, Vector3(1.4, 46.0, 1.4), Vector3(-5.0, 0, 0), _pbr(Color("d8e2f0"), 0.6, 0.3))
			var quiver := _add_cyl(body, 8.0, 7.0, 30.0, Vector3(16.0, 76.0, -18.0), _pbr(Color("4a2f1c"), 0.1, 0.7), 10)
			quiver.rotation.x = -0.3
			for k in 3:
				_add_box(body, Vector3(1.4, 18.0, 1.4), Vector3(14.0 + k * 2.4, 92.0, -20.0), _gold)
		3:
			# 国王：披风 + 权杖 + 背旗
			var scepter := Node3D.new()
			scepter.position = Vector3(28.0, 54.0, 6.0)
			scepter.rotation.z = -0.16
			body.add_child(scepter)
			_add_cyl(scepter, 2.2, 2.2, 54.0, Vector3.ZERO, _gold, 8)
			var jewel := MeshInstance3D.new()
			var js := SphereMesh.new()
			js.radius = 7.0
			js.height = 14.0
			js.radial_segments = 8
			js.rings = 4
			jewel.mesh = js
			jewel.position = Vector3(0, 30.0, 0)
			jewel.material_override = _unshaded(team_colors[team].lightened(0.35), 2.4)
			scepter.add_child(jewel)
			_add_cape_sheet(cape, team, 42.0, 66.0)
			_add_banner(banner, team)
		4:
			# 刺客：面巾 + 双匕首 + 短披风
			_add_box(body, Vector3(24.0, 10.0, 24.0), Vector3(0, 100.0, 0), _pbr(Color("20262f"), 0.4, 0.5))
			_add_box(body, Vector3(12.0, 4.0, 3.0), Vector3(0, 103.0, 14.0), _team_glow[team])
			_add_cape_sheet(cape, team, 24.0, 38.0)
			for sd in [-1.0, 1.0]:
				var dagger := Node3D.new()
				dagger.position = Vector3(27.0 * sd, 54.0, 8.0)
				dagger.rotation.z = 0.5 * sd
				body.add_child(dagger)
				_add_box(dagger, Vector3(3.0, 26.0, 6.0), Vector3(0, 4.0, 0), _pbr(Color("e2ecf8"), 0.8, 0.25))
				_add_box(dagger, Vector3(9.0, 3.0, 5.0), Vector3(0, -10.0, 0), _gold)
		5:
			# 守卫：塔盾 + 战锤
			var shield := _add_box(body, Vector3(8.0, 64.0, 40.0), Vector3(-30.0, 58.0, 8.0), _team_metal[team])
			shield.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_box(body, Vector3(11.0, 12.0, 30.0), Vector3(-30.0, 58.0, 8.0), _gold).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var hammer := Node3D.new()
			hammer.position = Vector3(30.0, 58.0, 4.0)
			hammer.rotation.z = -0.2
			body.add_child(hammer)
			_add_cyl(hammer, 2.4, 2.4, 54.0, Vector3.ZERO, _pbr(Color("4a2f1c"), 0.1, 0.7), 8)
			_add_box(hammer, Vector3(18.0, 14.0, 14.0), Vector3(0, 30.0, 0), _team_metal[team])
			_add_cape_sheet(cape, team, 30.0, 42.0)
		6:
			# 女武神：长枪 + 披风 + 翼羽
			var spear := Node3D.new()
			spear.position = Vector3(28.0, 58.0, 8.0)
			spear.rotation.z = -0.1
			body.add_child(spear)
			_add_cyl(spear, 1.8, 1.8, 96.0, Vector3.ZERO, _pbr(Color("e8eef8"), 0.7, 0.3), 8)
			var tip := _add_cyl(spear, 0.0, 5.0, 20.0, Vector3(0, 54.0, 0), _gold, 4)
			tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_add_cape_sheet(cape, team, 34.0, 58.0)
			var wing := _add_box(plume, Vector3(4.0, 26.0, 10.0), Vector3(0, 12.0, -2.0), _team_glow[team])
			wing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		7:
			# 机械兵：天线 + 活塞臂 + 无披风
			_add_cyl(plume, 1.4, 2.2, 22.0, Vector3(0, 6.0, 0), _pbr(Color("8a97a6"), 0.8, 0.3), 6)
			var beacon := MeshInstance3D.new()
			var bs := SphereMesh.new()
			bs.radius = 4.2
			bs.height = 8.4
			bs.radial_segments = 8
			bs.rings = 4
			beacon.mesh = bs
			beacon.position = Vector3(0, 18.0, 0)
			beacon.material_override = _unshaded(team_colors[team].lightened(0.3), 2.8)
			plume.add_child(beacon)
			for sd in [-1.0, 1.0]:
				_add_cyl(body, 6.0, 7.0, 30.0, Vector3(27.0 * sd, 52.0, 0), _pbr(Color("5b6672"), 0.7, 0.35), 10)
				_add_box(body, Vector3(12.0, 12.0, 12.0), Vector3(27.0 * sd, 34.0, 0), _team_metal[team])

	# 头顶阵营信标
	var gem := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 4.0
	sm.height = 8.0
	sm.radial_segments = 4
	sm.rings = 2
	gem.mesh = sm
	gem.position.y = 152.0 if style == 7 else 146.0
	gem.material_override = _team_glow[team]
	gem.name = "Gem"
	body.add_child(gem)

	# 绕体灵光：给每个棋子一点持续的微动态，站着也不死板
	var orbit := MeshInstance3D.new()
	var os2 := SphereMesh.new()
	os2.radius = 2.6
	os2.height = 5.2
	os2.radial_segments = 6
	os2.rings = 3
	orbit.mesh = os2
	orbit.material_override = _unshaded(team_colors[team].lightened(0.35), 2.0)
	orbit.name = "Orbit"
	body.add_child(orbit)

	# 棋子随棋盘一起缩放：28 格时棋子更小、52 格时更大，与格子比例保持一致
	_actors.append({
		"root": root, "body": body, "cape": cape, "plume": plume, "banner": banner,
		"gem": gem, "orbit": orbit,
		"phase": randf() * TAU, "style": style,
	})
	return root


func _add_cape_sheet(cape: Node3D, team: int, w: float, h: float) -> void:
	var cape_mat := _pbr(team_colors[team].darkened(0.45), 0.08, 0.7)
	var sheet := _add_box(cape, Vector3(w, h, 3.0), Vector3(0, -h * 0.5, 0), cape_mat)
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cape.rotation.x = 0.12


func _add_banner(banner: Node3D, team: int) -> void:
	var pole := _add_cyl(banner, 1.6, 1.6, 62.0, Vector3(0, 14.0, 0), _gold, 6)
	pole.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flag := _add_box(banner, Vector3(1.6, 18.0, 24.0), Vector3(0, 34.0, 11.0), _team_glow[team])
	flag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _actor_of(node: Node) -> Dictionary:
	for a in _actors:
		if a["root"] == node:
			return a
	return {}


func _drive_of(node: Node) -> PieceAnim:
	var a := _actor_of(node)
	if a.is_empty():
		return null
	var drive: PieceAnim = a.get("drive", null)
	return drive if drive != null and is_instance_valid(drive) else null


## ---- 统一动作入口：Main 只按事件调用，具体姿态全部交给 PieceAnim ----
func piece_step(node: Node3D, heavy := false) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_step(heavy)


func piece_attack(node: Node3D, target: Vector3, on_impact := Callable()) -> void:
	var d := _drive_of(node)
	if d == null:
		return
	var a := _actor_of(node)
	if not a.is_empty() and bool(a.get("rig", {}).get("glb", false)):
		_rig_action(node, "attack", 0.6)
		if on_impact.is_valid():
			await get_tree().create_timer(0.2).timeout
			on_impact.call()
	else:
		d.play_attack(target, on_impact)


func piece_eaten(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_eaten()


func piece_blast(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_blast()


func piece_pushed(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_pushed()


func piece_respawn(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_respawn()


func piece_skill(node: Node3D, variant := 0) -> void:
	var d := _drive_of(node)
	if d == null:
		return
	var a := _actor_of(node)
	if not a.is_empty() and bool(a.get("rig", {}).get("glb", false)):
		# 混元 GLB：按职业 skill 关键帧播放
		_rig_action(node, "skill", PACT.duration(int(a.get("style", 0)), "skill"))
	else:
		d.play_skill(variant)


func piece_victory(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_victory()


func piece_stun(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_stun()


## 原地转身动作（root 偏航由 Main 补间，这里只演身体重心）
func piece_turn(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_turn()


## 定身挣扎动作：锁住时左右扭动后僵住
func piece_bind(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.play_bind()


func reset_piece_visual(node: Node3D) -> void:
	var d := _drive_of(node)
	if d != null:
		d.reset_visual()


## 出剑：向行进方向短促前倾
func piece_lunge(node: Node3D) -> void:
	if node == null:
		return
	var a := _actor_of(node)
	if a.is_empty():
		return
	var body: Node3D = a["body"]
	_rig_action(node, "attack", 0.55)
	play_voice(int(a.get("style", 0)), "skill", -4.0)
	skill_burst(node.position, int(a.get("style", 0)))
	var t := create_tween()
	t.tween_property(body, "position:z", 12.0, 0.10).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(body, "position:z", 0.0, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 受击（道具 / 陷阱）：统一驱动短促后仰 + 整体闪白，不位移（0.25s）
func piece_hit(node: Node3D) -> void:
	if node == null:
		return
	var a := _actor_of(node)
	if a.is_empty():
		return
	play_voice(int(a.get("style", 0)), "hit", -5.0)
	var drive: PieceAnim = a.get("drive", null)
	if drive != null and is_instance_valid(drive):
		drive.play_hit()
		return
	var body: Node3D = a["body"]
	_rig_action(node, "hit", 0.5)
	var t := create_tween()
	t.tween_property(body, "rotation:y", 0.34, 0.07)
	t.tween_property(body, "rotation:y", -0.30, 0.09)
	t.tween_property(body, "rotation:y", 0.20, 0.09)
	t.tween_property(body, "rotation:y", 0.0, 0.12)


## 播放合成音效：sfx 由 Main 注入，缺失时警告一次并静默跳过
func fx_sound(kind: String, vol_db := 0.0, pitch := 1.0) -> void:
	if not local_sfx_enabled and not LOCAL_ONLY_SFX.has(kind):
		return
	if not _fx_sound_play(kind, vol_db, pitch):
		return
	sfx_played.emit(kind, vol_db, pitch)


## 客机回放房主广播的音效：绕过 local_sfx_enabled，也不再二次广播
func fx_sound_remote(kind: String, vol_db := 0.0, pitch := 1.0) -> void:
	_fx_sound_play(kind, vol_db, pitch)


func _fx_sound_play(kind: String, vol_db: float, pitch: float) -> bool:
	if sfx == null or not is_instance_valid(sfx):
		if not _sfx_warned:
			_sfx_warned = true
			push_warning("Arena 音效未注入，已跳过 %s：检查 _make_arena() 是否设置 arena.sfx" % kind)
		return false
	if not sfx.has_method("play"):
		return false
	sfx.play(kind, vol_db, pitch)
	return true


## 道具命中瞬间：棋子本体按道具类型弹出不同力道，避免所有道具一个手感
func _cast_pop(node: Node3D, kind: String) -> void:
	if node == null or not is_instance_valid(node):
		return
	var t := create_tween()
	if kind in ["boost", "double", "warp", "teleport", "moonstep", "inferno", "gale"]:
		# 向上类：先拔高拉长，再回弹
		t.tween_property(node, "scale", Vector3(0.86, 1.24, 0.86), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	elif kind in ["shield", "jadeguard", "freeze", "frostlock"]:
		# 防护类：向外撑开压扁，像罩上护罩
		t.tween_property(node, "scale", Vector3(1.24, 0.84, 1.24), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	elif kind in ["snipe", "swap", "steal", "bomb", "vortex", "voidstep"]:
		# 攻击类：两下急促抖动
		t.tween_property(node, "scale", Vector3(1.16, 1.16, 1.16), 0.06)
		t.tween_property(node, "scale", Vector3(0.92, 0.92, 0.92), 0.07)
	else:
		t.tween_property(node, "scale", Vector3(1.12, 1.12, 1.12), 0.12)
	t.tween_property(node, "scale", Vector3.ONE, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## 胜利 / 吃到棋子：原地旋转 + 弹跳
func piece_celebrate(node: Node3D) -> void:
	if node == null:
		return
	var a := _actor_of(node)
	if a.is_empty():
		return
	var body: Node3D = a["body"]
	_rig_action(node, "attack", 0.9)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(body, "rotation:y", body.rotation.y + TAU, 0.7).set_trans(Tween.TRANS_CUBIC)
	t.tween_property(body, "scale", Vector3(1.15, 1.15, 1.15), 0.18)
	t.chain().tween_property(body, "scale", Vector3.ONE, 0.3).set_trans(Tween.TRANS_BACK)


## 吃棋：统一 0.4s 动作（蓄力下沉 → 前冲 → 下压命中），命中后补受害者被吃演出。
## 职业只决定收尾碎屑类型，不再按角色调动作幅度/时长。
const KILL_FX := ["ring", "rune", "slash", "dome", "slash", "ring",
	"star", "shard", "rune", "star", "slash", "dome"]

func capture_stomp(attacker: Node3D, victim: Node3D, color: Color, on_hit := Callable(),
		style := 0, _variant := 0) -> void:
	if attacker == null or not is_instance_valid(attacker):
		return
	var has_victim := victim != null and is_instance_valid(victim)
	var start := attacker.position
	var vpos := start
	if has_victim:
		vpos = victim.position
	var flat := Vector2(vpos.x - start.x, vpos.z - start.z)
	if flat.length() > 1.0:
		attacker.rotation.y = piece_face_yaw(vpos - start)
	var drive := _drive_of(attacker)
	var vdrive: PieceAnim = _drive_of(victim) if has_victim else null
	var fx_id := String(KILL_FX[posmod(style, KILL_FX.size())])
	fx_sound("cap_charge")
	play_voice(style, "capture")
	if vdrive != null:
		vdrive.play_stun()
	var impact_cb := func() -> void:
		fx_sound("cap_slam")
		fx_sound("hit_" + theme_id, -2.0)
		impact(Vector3(vpos.x, TILE_TOP, vpos.z), color)
		skill_burst(vpos, style)
		hit_flash(attacker)
		scene_impact(vpos, color)
		if has_victim and is_instance_valid(victim):
			hit_flash(victim)
		if on_hit.is_valid():
			on_hit.call()
		if vdrive != null:
			vdrive.play_eaten()
	if drive != null:
		if bool(_actor_of(attacker).get("rig", {}).get("glb", false)):
			# 职业 attack 曲线（0.4s，与后续 0.36s 节奏对齐）
			var atw := create_tween()
			atw.tween_method(_pact_step.bind(drive.body, int(drive.style), "attack"), 0.0, 1.0, 0.40)
			if impact_cb.is_valid():
				var cb := create_tween()
				cb.tween_interval(0.22)
				cb.tween_callback(impact_cb)
			await get_tree().create_timer(0.36).timeout
		else:
			drive.play_attack(vpos, impact_cb)
			await get_tree().create_timer(0.36).timeout
	else:
		# 程序化骨架后备：最小前冲，落点与逻辑一致
		var dash := create_tween()
		dash.tween_property(attacker, "position", vpos, 0.22).set_trans(Tween.TRANS_QUAD)
		await dash.finished
		impact_cb.call()
		await get_tree().create_timer(0.14).timeout
	# 溅开：一滩 + 两圈冲击波 + 碎屑；动作层已经结束，特效只做补充
	fx_sound("cap_splash", -2.0)
	puddle(vpos, color)
	_shockwave(vpos, color, 0.0, 3.2, 0.55)
	_shockwave(vpos, color.lightened(0.25), 0.06, 4.6, 0.55)
	_fx_shards(Vector3(vpos.x, TILE_TOP + 2.0, vpos.z), color.lightened(0.2), 10, 70.0, 90.0, 6.0, 0.55)
	capture_blast(vpos, color)
	var gk := Vector3(vpos.x, TILE_TOP + 2.0, vpos.z)
	match fx_id:
		"rune":
			_fx_runes(gk, color, 46.0, 7)
			_fx_dome(gk, color, 70.0, 0.4)
		"slash":
			_fx_slashes(gk, color, 4)
		"dome":
			_fx_dome(gk, color, 92.0, 0.5)
			_shockwave(vpos, color, 0.0, 6.0, 0.6)
		"star":
			_fx_stars(gk, color)
		"shard":
			_fx_shards(gk, color.lightened(0.35), 12, 96.0, 120.0, 7.0, 0.6)
		_:
			_shockwave(vpos, color, 0.04, 5.4, 0.55)
	# 等受害者完整的 0.5s 被吃动作播完，再由 Main 送回基地重生
	await get_tree().create_timer(0.44).timeout
	fx_sound("cap_win", -2.0)
	if has_victim and is_instance_valid(victim):
		victim.scale = Vector3.ONE
		victim.rotation = Vector3.ZERO


## 命中白闪：一记砸中时，双方周身炸开一圈纯白亮壳（纯视觉，不动材质）
func hit_flash(node: Node3D, radius := 76.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 16
	sm.rings = 8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 0.8)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.material_override = mat
	mi.position = node.position + Vector3(0, 54.0, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(mi)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "scale", Vector3.ONE * 1.85, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.15)
	t.chain().tween_callback(mi.queue_free)


## 残魂：被吃棋子化成一枚同色光点，沿弧线飞回自己的基地（纯视觉）
func piece_soul(from: Vector3, to: Vector3, color: Color) -> void:
	var start := from + Vector3(0, 46.0, 0)
	var end := to + Vector3(0, 46.0, 0)
	_fx_dome(start, color, 54.0, 0.30)
	orb_fly(start, end, color, "spark", 0.55)
	var t := create_tween()
	t.tween_interval(0.55)
	t.tween_callback(func() -> void:
		pulse(end, color)
		_fx_shards(end, color.lightened(0.25), 6, 42.0, 56.0, 5.0, 0.4))


## 场景专属的破碎层：同一记砸落，在 8 个场景里换碎屑材质与颜色
func scene_impact(pos: Vector3, color: Color) -> void:
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	match _scene_id:
		"cozy":
			_fx_shards(g, Color("6fae4e"), 12, 88.0, 110.0, 7.0, 0.62)
			_fx_fire_puffs(g, Color("d8c8a0"), 4)
		"dusk":
			_fx_dome(g, Color("ffd9c0"), 72.0, 0.42)
			_fx_fire_puffs(g, Color("ffcfd8"), 5)
		"frost":
			_fx_shards(g, Color("dff2ff"), 16, 96.0, 132.0, 8.0, 0.64)
			_fx_spikes(g, Color("bfe8ff"), 6, 42.0, 54.0)
		"ember":
			_fx_fire_puffs(g, Color("ff8a3c"), 7)
			_fx_shards(g, Color("ffcf8a"), 12, 96.0, 130.0, 6.0, 0.6)
		"jade":
			_fx_shards(g, Color("8ff0b0"), 14, 92.0, 122.0, 7.0, 0.62)
			_fx_fire_puffs(g, Color("c8f0d8"), 4)
		"void":
			_fx_shards(g, Color("c8b8ff"), 14, 100.0, 140.0, 7.0, 0.64)
			_fx_dome(g, Color("7a5cff"), 82.0, 0.42)
		"dune":
			_fx_fire_puffs(g, Color("e8cc96"), 6)
			_fx_shards(g, Color("d8b87a"), 12, 90.0, 104.0, 6.0, 0.62)
		"clock":
			_fx_shards(g, Color("ffd28a"), 14, 92.0, 122.0, 6.0, 0.62)
			_fx_fire_puffs(g, Color("ffca80"), 4)
		_:
			_fx_shards(g, color.lightened(0.2), 10, 90.0, 112.0, 6.0, 0.6)
	decal_scorch(Vector3(pos.x, TILE_TOP + 0.6, pos.z))


# ---------------------------------------------------------------- 道具演出原语
# 全部围绕“施法动作 → 传递 → 受击反应 → 结果”四段设计：
# 棋子本体真的抬手/后仰/前压/滑退/翻滚，粒子只做辅助。

## 演出期间接管拟人待机动画：锁定后 _process 不再覆盖身体姿态，避免 tween 被待机摆动抵消
func _anim_begin(node: Node3D) -> Dictionary:
	var a := _actor_of(node)
	if not a.is_empty():
		a["anim"] = int(a.get("anim", 0)) + 1
	return a


func _anim_end(a: Dictionary, body: Node3D) -> void:
	if body != null and is_instance_valid(body):
		body.position.z = 0.0
		body.rotation = Vector3.ZERO
	if not a.is_empty():
		a["anim"] = maxi(int(a.get("anim", 1)) - 1, 0)


## 让 rig 棋子播一段动作（attack / hit）：tween 驱动时间轴，结束后回待机
func _rig_action(node: Node3D, action: String, dur := 0.9) -> void:
	if node == null or not is_instance_valid(node):
		return
	var a := _actor_of(node)
	if a.is_empty() or not a.has("rig"):
		return
	var rig: Dictionary = a["rig"]
	a["anim"] = int(a.get("anim", 0)) + 1
	# 3D 资产是整体网格：attack / skill 走各职业参数曲线，hit 保留短促后仰
	if bool(rig.get("glb", false)):
		var h: Node3D = a.get("body", null)
		if h == null:
			a["anim"] = maxi(int(a.get("anim", 1)) - 1, 0)
			return
		var style_i := int(a.get("style", 0))
		if action in ["attack", "skill"]:
			var tw := create_tween()
			tw.tween_method(_pact_step.bind(h, style_i, action), 0.0, 1.0, maxf(dur, 0.2))
			await tw.finished
		else:
			var tw2 := create_tween()
			tw2.set_parallel(true)
			tw2.tween_property(h, "position:z", -9.0, dur * 0.30)
			tw2.tween_property(h, "rotation:x", -0.20, dur * 0.30)
			tw2.chain().tween_property(h, "position:z", 0.0, dur * 0.70)
			tw2.parallel().tween_property(h, "rotation:x", 0.0, dur * 0.70)
			await tw2.finished
		if is_instance_valid(node):
			PACT.idle(h, style_i, 0.0)
		a["anim"] = maxi(int(a.get("anim", 1)) - 1, 0)
		return
	var t := create_tween()
	t.tween_method(_rig_step.bind(node, rig, action), 0.0, 1.0, dur)
	await t.finished
	if is_instance_valid(node):
		PR.apply_pose(rig, "idle", 0.0)
	a["anim"] = maxi(int(a.get("anim", 1)) - 1, 0)


func _rig_step(v: float, node: Node3D, rig: Dictionary, action: String) -> void:
	if is_instance_valid(node):
		PR.apply_pose(rig, action, v)


func _pact_step(v: float, body: Node3D, style: int, action: String) -> void:
	if is_instance_valid(body):
		PACT.play(body, style, action, v)


## 单例语音播放器：同一时间只播一条，避免吃子连击叠成人声墙
func play_voice(style: int, event := "skill", vol_db := -3.0) -> void:
	if not local_sfx_enabled:
		return
	if _play_voice_now(style, event, vol_db):
		voice_played.emit(style, event, vol_db)


## 客机回放房主广播的语音：绕过 local_sfx_enabled，也不再二次广播
func play_voice_remote(style: int, event := "skill", vol_db := -3.0) -> void:
	_play_voice_now(style, event, vol_db)


func _play_voice_now(style: int, event: String, vol_db: float) -> bool:
	var path := PR.voice_event_path(style, event, voice_lang)
	var stream: AudioStream = _voice_cache.get(path)
	if stream == null:
		if not ResourceLoader.exists(path):
			return false
		stream = load(path)
		if stream == null:
			return false
		_voice_cache[path] = stream
	if _voice_player == null or not is_instance_valid(_voice_player):
		_voice_player = AudioStreamPlayer.new()
		_voice_player.name = "PieceVoice"
		add_child(_voice_player)
	_voice_player.stop()
	_voice_player.stream = stream
	_voice_player.volume_db = vol_db
	_voice_player.play()
	return true


## 切换语音语言（普通话 / 粤语）；正在播的语音立即停止，下一条按新语言取文件
func set_voice_lang(lang: String) -> void:
	if lang not in PR.VOICE_LANGS or lang == voice_lang:
		return
	voice_lang = lang
	if _voice_player != null and is_instance_valid(_voice_player):
		_voice_player.stop()


## 技能表现：元素色光环 + 双层冲击波 + 碎屑 + 技能名浮字（0.35s 冷却防刷屏）
func skill_burst(pos: Vector3, style: int) -> void:
	if _skill_fx_cd > 0.0:
		return
	_skill_fx_cd = 0.35
	var sk: Dictionary = PR.skill_meta(style)
	var col := Color(String(sk["color"]))
	var g := Vector3(pos.x, TILE_TOP, pos.z)
	event_ring(g, col)
	_shockwave(g, col, 0.0, 2.8, 0.50)
	_shockwave(g, col.lightened(0.22), 0.07, 4.4, 0.50)
	_fx_shards(g + Vector3(0, 6.0, 0), col, 8, 58.0, 72.0, 5.0, 0.50)
	if _fx != null and is_instance_valid(_fx):
		var lbl := _billboard_label(String(sk["name"]), col, 46.0)
		lbl.position = g + Vector3(0, 118.0, 0)
		_fx.add_child(lbl)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(lbl, "position:y", 178.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(lbl, "modulate:a", 0.0, 0.65).set_delay(0.25)
		t.chain().tween_callback(lbl.queue_free)


## 蓄力：重心后坐 + 身体后仰 + 脚下符文环 + 少量能量粒子
func anim_windup(node: Node3D, color: Color, dur := 0.25) -> void:
	if node == null or not is_instance_valid(node):
		return
	var a := _anim_begin(node)
	var body: Node3D = a.get("body", null)
	var g := Vector3(node.position.x, TILE_TOP, node.position.z)
	var s0 := node.scale
	event_ring(g, color)
	_fx_shards(g + Vector3(0, 2.0, 0), color, 5, 26.0, 52.0, 3.4, 0.42)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(node, "scale", Vector3(s0.x * 0.97, s0.y * 1.03, s0.z * 0.97), dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if body != null:
		t.tween_property(body, "position:z", -8.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(body, "rotation:x", -0.18, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	if is_instance_valid(node):
		node.scale = s0
	_anim_end(a, body)


## 释放：上身猛前压 + 脚下炸开冲击波
func anim_release(node: Node3D, color: Color, dur := 0.12) -> void:
	if node == null or not is_instance_valid(node):
		return
	var a := _anim_begin(node)
	var body: Node3D = a.get("body", null)
	var g := Vector3(node.position.x, TILE_TOP, node.position.z)
	var s0 := node.scale
	_shockwave(g, color, 0.0, 2.5, 0.42)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(node, "scale", Vector3(s0.x * 1.06, s0.y * 0.95, s0.z * 1.06), dur) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if body != null:
		t.tween_property(body, "position:z", 10.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(body, "rotation:x", 0.22, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await t.finished
	if is_instance_valid(node):
		node.scale = s0
	_anim_end(a, body)


## 受击：先压扁 15%，再沿 dir 水平滑出并倾斜，最后回正
func piece_recoil(node: Node3D, dir: Vector3, power := 1.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	var a := _anim_begin(node)
	var body: Node3D = a.get("body", null)
	var start := node.position
	var s0 := node.scale
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.001:
		d = Vector3.BACK
	d = d.normalized()
	var squash := create_tween()
	squash.set_parallel(true)
	squash.tween_property(node, "scale", Vector3(s0.x * 1.15, s0.y * 0.85, s0.z * 1.15), 0.08)
	if body != null:
		squash.tween_property(body, "rotation:x", 0.2, 0.08)
	await squash.finished
	var slide := create_tween()
	slide.set_parallel(true)
	slide.tween_property(node, "position", start + d * 20.0 * power, 0.14) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	slide.tween_property(node, "rotation:z", 0.16 * power, 0.14)
	if body != null:
		slide.tween_property(body, "rotation:x", -0.12, 0.14)
	await slide.finished
	var settle := create_tween()
	settle.set_parallel(true)
	settle.tween_property(node, "position", start, 0.08).set_trans(Tween.TRANS_SINE)
	settle.tween_property(node, "scale", s0, 0.08)
	settle.tween_property(node, "rotation:z", 0.0, 0.08)
	if body != null:
		settle.tween_property(body, "rotation:x", 0.0, 0.08)
	await settle.finished
	_anim_end(a, body)


## 整枚棋子翻滚沿抛物线飞出，落地弹跳一次并扬起灰尘
func piece_launch(node: Node3D, to: Vector3, height := 120.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	var a := _anim_begin(node)
	var body: Node3D = a.get("body", null)
	var start := node.position
	var ctrl := (start + to) * 0.5 + Vector3(0, height, 0)
	var r0 := node.rotation
	var t := create_tween()
	t.set_parallel(true)
	t.tween_method(_launch_step.bind(node, start, ctrl, to), 0.0, 1.0, 0.58) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(node, "rotation:x", r0.x + TAU, 0.58)
	if body != null:
		t.tween_property(body, "scale", Vector3(0.9, 1.12, 0.9), 0.22)
	await t.finished
	if not is_instance_valid(node):
		return
	node.rotation = r0
	if body != null and is_instance_valid(body):
		body.scale = Vector3.ONE
	_fx_shards(Vector3(to.x, TILE_TOP + 2.0, to.z), Color("d8cdb8"), 8, 44.0, 30.0, 4.0, 0.4)
	var bounce := create_tween()
	bounce.tween_property(node, "position:y", to.y + 16.0, 0.08)
	bounce.tween_property(node, "position:y", to.y, 0.09).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await bounce.finished
	_anim_end(a, body)


func _launch_step(v: float, node: Node3D, p0: Vector3, ctrl: Vector3, p1: Vector3) -> void:
	if is_instance_valid(node):
		node.position = _swap_arc_point(v, p0, ctrl, p1)


## 碎裂：24 个小方块从身体位置散开收缩，棋子本体积同步缩到一点
func piece_dissolve(node: Node3D, color := Color("c8b8ff")) -> void:
	if node == null or not is_instance_valid(node):
		return
	var a := _anim_begin(node)
	var body: Node3D = a.get("body", null)
	var s0 := node.scale
	node.set_meta("fx_scale", s0)
	var yaw0 := node.rotation.y
	node.set_meta("fx_yaw", yaw0)
	var g := Vector3(node.position.x, node.position.y + 56.0, node.position.z)
	for i in 24:
		var bm := BoxMesh.new()
		var sz := randf_range(4.0, 9.0)
		bm.size = Vector3(sz, sz, sz)
		var mi := _fx_mesh(bm, g + Vector3(randf_range(-26.0, 26.0), randf_range(-40.0, 40.0), randf_range(-26.0, 26.0)), color, 2.4)
		var a2 := TAU * randf()
		var end := g + Vector3(cos(a2) * randf_range(40.0, 96.0), randf_range(-50.0, 70.0), sin(a2) * randf_range(40.0, 96.0))
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", end, 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "rotation", Vector3(randf() * TAU, randf() * TAU, randf() * TAU), 0.34)
		t.tween_property(mi, "scale", Vector3.ONE * 0.1, 0.34)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.34)
		t.chain().tween_callback(mi.queue_free)
	var shrink := create_tween()
	shrink.set_parallel(true)
	shrink.tween_property(node, "scale", Vector3.ONE * 0.02, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	shrink.tween_property(node, "rotation:y", yaw0 + TAU * 0.5, 0.35)
	await shrink.finished
	_anim_end(a, body)


## 重组：24 个小方块从四周合拢，棋子本体从一点放大回原尺寸
func piece_reassemble(node: Node3D, color := Color("c8b8ff")) -> void:
	if node == null or not is_instance_valid(node):
		return
	var a := _anim_begin(node)
	var body: Node3D = a.get("body", null)
	var s0: Vector3 = node.get_meta("fx_scale", Vector3.ONE)
	var yaw0: float = node.get_meta("fx_yaw", node.rotation.y)
	var g := Vector3(node.position.x, node.position.y + 56.0, node.position.z)
	for i in 24:
		var bm := BoxMesh.new()
		var sz := randf_range(4.0, 9.0)
		bm.size = Vector3(sz, sz, sz)
		var a2 := TAU * float(i) / 24.0 + randf() * 0.3
		var start := g + Vector3(cos(a2) * randf_range(60.0, 110.0), randf_range(-60.0, 90.0), sin(a2) * randf_range(60.0, 110.0))
		var mi := _fx_mesh(bm, start, color, 2.8)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", g, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(mi, "rotation", Vector3(randf() * TAU, randf() * TAU, randf() * TAU), 0.35)
		t.tween_property(mi, "scale", Vector3.ONE * 0.1, 0.35)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.35)
		t.chain().tween_callback(mi.queue_free)
	var grow := create_tween()
	grow.set_parallel(true)
	grow.tween_property(node, "scale", s0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	grow.tween_property(node, "rotation:y", yaw0, 0.35)
	await grow.finished
	_anim_end(a, body)
	if is_instance_valid(node):
		event_ring(Vector3(node.position.x, TILE_TOP, node.position.z), color)


## 发光球沿浅弧线飞行，到达终点即“命中帧”；尾迹可以是火花或烟
func orb_fly(from: Vector3, to: Vector3, color: Color, trail := "spark", dur := 0.35) -> void:
	var ctrl := (from + to) * 0.5 + Vector3(0, maxf(from.distance_to(to) * 0.18, 46.0), 0)
	var sm := SphereMesh.new()
	sm.radius = 9.0
	sm.height = 18.0
	sm.radial_segments = 10
	sm.rings = 6
	var mi := _fx_mesh(sm, from, color, 4.0)
	var t := create_tween()
	t.tween_method(_orb_step.bind(mi, from, ctrl, to), 0.0, 1.0, dur) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for k in 5:
		var at := dur * float(k) / 5.0
		var pt := _swap_arc_point(float(k) / 5.0, from, ctrl, to)
		var tt := create_tween()
		tt.tween_interval(at)
		tt.tween_callback(_spawn_trail_dot.bind(pt, color, trail))
	await t.finished
	_fx_shards(to, color, 4, 26.0, 36.0, 3.4, 0.3)
	if is_instance_valid(mi):
		mi.queue_free()


func _orb_step(v: float, mi: Node3D, p0: Vector3, ctrl: Vector3, p1: Vector3) -> void:
	if is_instance_valid(mi):
		mi.position = _swap_arc_point(v, p0, ctrl, p1)


func _spawn_trail_dot(pos: Vector3, color: Color, trail: String) -> void:
	var sm := SphereMesh.new()
	sm.radius = 6.5
	sm.height = 13.0
	sm.radial_segments = 6
	sm.rings = 3
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	if trail == "smoke":
		mi.material_override = _unshaded(Color(0.14, 0.12, 0.13), 0.2)
		(mi.material_override as StandardMaterial3D).albedo_color = Color(0.16, 0.14, 0.15, 0.5)
	else:
		mi.material_override = _unshaded(color, 2.6)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(mi)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "scale", Vector3.ONE * (2.0 if trail == "smoke" else 0.2), 0.4)
	t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.4)
	t.chain().tween_callback(mi.queue_free)


## 命中特效：ice 冰晶+冰雾 / fire 火柱+焦痕 / hit 闪光+碎屑 / gravity 下压环
func impact_kind(kind: String, pos: Vector3, color: Color) -> void:
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	match kind:
		"ice":
			_fx_spikes(g, color.lightened(0.3), 8, 30.0, 54.0)
			for i in 6:
				var sm := SphereMesh.new()
				sm.radius = 18.0
				sm.height = 36.0
				sm.radial_segments = 8
				sm.rings = 5
				var a := TAU * float(i) / 6.0
				var mi := _fx_mesh(sm, g + Vector3(cos(a) * 30.0, 18.0, sin(a) * 30.0), Color("cfeaff"), 1.0)
				(mi.material_override as StandardMaterial3D).albedo_color = Color(0.82, 0.94, 1.0, 0.28)
				var t := create_tween()
				t.set_parallel(true)
				t.tween_property(mi, "position", g + Vector3(cos(a) * 74.0, 44.0, sin(a) * 74.0), 0.6)
				t.tween_property(mi, "scale", Vector3.ONE * 1.8, 0.6)
				t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.6)
				t.chain().tween_callback(mi.queue_free)
			_shockwave(g, color, 0.0, 3.0, 0.5)
		"fire":
			var cm := CylinderMesh.new()
			cm.top_radius = 8.0
			cm.bottom_radius = 26.0
			cm.height = 150.0
			cm.radial_segments = 12
			var col := _fx_mesh(cm, g + Vector3(0, 20.0, 0), color, 3.0)
			col.scale = Vector3(0.3, 0.08, 0.3)
			var t := create_tween()
			t.set_parallel(true)
			t.tween_property(col, "scale", Vector3(1.0, 1.5, 1.0), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.tween_property(col.material_override, "albedo_color:a", 0.0, 0.36).set_delay(0.28)
			t.chain().tween_callback(col.queue_free)
			_fx_fire_puffs(g, color, 6)
			_fx_shards(g, color.lightened(0.2), 10, 82.0, 120.0, 5.0, 0.5)
			decal_scorch(Vector3(pos.x, 0.0, pos.z))
		"gravity":
			var ring := _glow_ring(color, 36.0, 48.0)
			ring.position = Vector3(g.x, TILE_TOP + 190.0, g.z)
			ring.rotation.x = PI * 0.5
			ring.scale = Vector3(1.4, 1.4, 1.4)
			var t := create_tween()
			t.set_parallel(true)
			t.tween_property(ring, "position:y", TILE_TOP + 4.0, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			t.tween_property(ring, "scale", Vector3(2.2, 2.2, 2.2), 0.28)
			t.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.16)
			t.chain().tween_callback(ring.queue_free)
			_fx_shards(g, color.darkened(0.15), 8, 52.0, 26.0, 5.0, 0.42)
		_:
			impact(pos, color)
			_fx_shards(g, color, 10, 68.0, 82.0, 5.0, 0.42)
	# 命中处飞起本场景的碎屑：同一记道具效果在 8 个场景里手感各不相同
	_scene_dust(g, color)


## 轻量场景碎屑：不写地面焦痕，只给命中点补一层本地材质
func _scene_dust(g: Vector3, color: Color) -> void:
	match _scene_id:
		"cozy":
			_fx_shards(g, Color("6fae4e"), 5, 60.0, 70.0, 5.0, 0.4)
		"dusk":
			_fx_fire_puffs(g, Color("ffcfd8"), 2)
		"frost":
			_fx_shards(g, Color("dff2ff"), 6, 66.0, 80.0, 5.0, 0.42)
		"ember":
			_fx_fire_puffs(g, Color("ff8a3c"), 2)
		"jade":
			_fx_shards(g, Color("8ff0b0"), 5, 60.0, 70.0, 5.0, 0.4)
		"void":
			_fx_shards(g, Color("c8b8ff"), 6, 70.0, 84.0, 5.0, 0.42)
		"dune":
			_fx_fire_puffs(g, Color("e8cc96"), 2)
		"clock":
			_fx_shards(g, Color("ffd28a"), 5, 60.0, 70.0, 4.0, 0.4)
		_:
			_fx_shards(g, color.lightened(0.15), 5, 58.0, 66.0, 5.0, 0.4)


## 施法者手心连向目标的一条逐渐绷直的细光束，结束后自动淡出释放
func tether(from: Node3D, to: Node3D, color: Color, dur := 0.4) -> void:
	if from == null or to == null or not is_instance_valid(from) or not is_instance_valid(to):
		return
	var a := from.position + Vector3(0, 68.0, 0)
	var b := to.position + Vector3(0, 58.0, 0)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 3.2
	cm.bottom_radius = 3.2
	cm.height = maxf(a.distance_to(b), 1.0)
	cm.radial_segments = 8
	mi.mesh = cm
	mi.material_override = _unshaded(color, 3.4)
	mi.position = (a + b) * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(mi)
	mi.look_at(b, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	mi.scale = Vector3(1.0, 0.05, 1.0)
	var t := create_tween()
	t.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.0), dur * 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_interval(maxf(dur * 0.25, 0.05))
	t.tween_property(mi.material_override, "albedo_color:a", 0.0, dur * 0.4)
	t.tween_callback(_free_if_valid.bind(mi))
	await get_tree().create_timer(dur * 0.8).timeout


## 护体：光环从脚底升起收束，随后留一层持续可见的同色边缘光
func aura_bind(node: Node3D, color: Color) -> void:
	if node == null or not is_instance_valid(node):
		return
	var g := Vector3(node.position.x, TILE_TOP + 2.0, node.position.z)
	for k in 2:
		var ring := _glow_ring(color, 34.0 + float(k) * 10.0, 42.0 + float(k) * 10.0)
		ring.position = g + Vector3(0, 4.0, 0)
		ring.scale = Vector3(1.25, 1.0, 1.25)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(ring, "position:y", g.y + 108.0, 0.34).set_delay(0.06 * float(k)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(ring, "scale", Vector3(0.35, 1.0, 0.35), 0.34).set_delay(0.06 * float(k))
		t.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.12 + 0.06 * float(k))
		t.chain().tween_callback(ring.queue_free)
	if node.has_node("AuraBind"):
		(node.get_node("AuraBind") as Node3D).queue_free()
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 62.0
	sm.height = 124.0
	sm.radial_segments = 20
	sm.rings = 10
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r, color.g, color.b, 0.13)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position.y = 56.0
	mi.name = "AuraBind"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)
	await get_tree().create_timer(0.36).timeout


func aura_unbind(node: Node3D) -> void:
	if node == null or not is_instance_valid(node):
		return
	var n := node.get_node_or_null("AuraBind")
	if n:
		n.queue_free()


## 卡牌：一张扁平小方块旋转着沿弧线飞回
func card_arc(from: Vector3, to: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = Vector3(26.0, 2.0, 34.0)
	var mi := _fx_mesh(bm, from, Color("ffd98a"), 2.6)
	var ctrl := (from + to) * 0.5 + Vector3(0, maxf(from.distance_to(to) * 0.16, 70.0), 0)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_method(_launch_step.bind(mi, from, ctrl, to), 0.0, 1.0, 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(mi, "rotation", Vector3(TAU * 1.5, TAU, TAU * 0.5), 0.5)
	await t.finished
	if is_instance_valid(mi):
		var f := create_tween()
		f.set_parallel(true)
		f.tween_property(mi, "scale", Vector3.ONE * 0.2, 0.2)
		f.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.2)
		f.chain().tween_callback(mi.queue_free)
		await f.finished


## 地面焦痕：深色扁圆贴片，6 秒内淡出
func decal_scorch(pos: Vector3) -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.06, 0.045, 0.04, 0.72)
	var root := Node3D.new()
	root.name = "Scorch"
	root.position = Vector3(pos.x, TILE_TOP + 0.5, pos.z)
	root.scale = Vector3(0.6, 1.0, 0.6)
	_fx.add_child(root)
	var disc := _add_cyl(root, 44.0, 44.0, 0.6, Vector3.ZERO, mat, 24)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var t := create_tween()
	t.tween_property(root, "scale", Vector3(1.0, 1.0, 1.0), 0.25)
	t.tween_interval(5.2)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.8)
	t.tween_callback(_free_if_valid.bind(root))


func _free_if_valid(n: Node) -> void:
	if n != null and is_instance_valid(n):
		n.queue_free()


## 施法者头顶升起一个该道具色的小立方，放大 0.25s 后朝 dir 方向飞走
func item_glyph(node: Node3D, item_id: String, color: Color, dir := Vector3.ZERO) -> void:
	if node == null or not is_instance_valid(node):
		return
	var bm := BoxMesh.new()
	bm.size = Vector3(18.0, 18.0, 5.0) if item_id in ["double", "shield"] else Vector3(16.0, 16.0, 16.0)
	var mi := _fx_mesh(bm, node.position + Vector3(0, 148.0, 0), color, 3.0)
	mi.scale = Vector3.ONE * 0.2
	var fly := Vector3(dir.x, 0.0, dir.z)
	if fly.length() < 0.001:
		fly = Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
	fly = fly.normalized()
	var rise := create_tween()
	rise.set_parallel(true)
	rise.tween_property(mi, "scale", Vector3.ONE * 1.5, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	rise.tween_property(mi, "rotation", Vector3(0.3, 1.2, 0.2), 0.25)
	await rise.finished
	if not is_instance_valid(mi):
		return
	var go := create_tween()
	go.set_parallel(true)
	go.tween_property(mi, "position", mi.position + fly * 150.0 + Vector3(0, 26.0, 0), 0.34)
	go.tween_property(mi, "scale", Vector3.ONE * 0.15, 0.34)
	go.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.34)
	go.chain().tween_callback(mi.queue_free)


## 速度线：3 条细长光条从身后掠过（boost / steal 的手影复用）
func speed_lines(node: Node3D, color: Color, count := 3, dur := 0.35, dir := Vector3.ZERO) -> void:
	if node == null or not is_instance_valid(node):
		return
	var forward := Vector3(dir.x, 0.0, dir.z)
	if forward.length() < 0.001:
		forward = Vector3(sin(node.rotation.y), 0.0, cos(node.rotation.y))
	forward = forward.normalized()
	var side := Vector3(-forward.z, 0.0, forward.x)
	for i in count:
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0, 3.0, 58.0)
		var off := side * (float(i) - float(count - 1) * 0.5) * 26.0
		var mi := _fx_mesh(bm, node.position + off - forward * 130.0 + Vector3(0, 26.0 + float(i) * 22.0, 0), color, 3.2)
		mi.rotation.y = atan2(forward.x, forward.z)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", mi.position + forward * 300.0, dur).set_delay(0.04 * float(i)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.8), dur).set_delay(0.04 * float(i))
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, dur).set_delay(0.04 * float(i))
		t.chain().tween_callback(mi.queue_free)
	await get_tree().create_timer(dur + 0.08).timeout


## 护盾拼装：12 块小方块从四周飞来，在身体周围扣合成罩
func shield_build(node: Node3D, color: Color, count := 12, dur := 0.35) -> void:
	if node == null or not is_instance_valid(node):
		return
	var g := Vector3(node.position.x, node.position.y + 56.0, node.position.z)
	for i in count:
		var a := TAU * float(i) / float(count)
		var bm := BoxMesh.new()
		bm.size = Vector3(12.0, 12.0, 5.0)
		var mi := _fx_mesh(bm, g + Vector3(cos(a) * 120.0, randf_range(-40.0, 90.0), sin(a) * 120.0), color, 2.6)
		var home := g + Vector3(cos(a) * 52.0, randf_range(-26.0, 62.0), sin(a) * 52.0)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", home, dur).set_delay(0.02 * float(i)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "rotation", Vector3(0.6, a, 0.3), dur)
		t.chain().tween_property(mi.material_override, "albedo_color:a", 0.0, 0.12)
		t.chain().tween_callback(mi.queue_free)
	await get_tree().create_timer(dur + 0.12).timeout
	_shockwave(Vector3(node.position.x, TILE_TOP, node.position.z), color, 0.0, 2.6, 0.45)


## 冰壳：半透明冰层从脚往上爬到头顶，短暂停留后淡出
func ice_shell(node: Node3D, color: Color, dur := 0.5) -> void:
	if node == null or not is_instance_valid(node):
		return
	# 冰封期间冻结拟人待机，制造“停住”的受击反应
	var aa := _anim_begin(node)
	var abody: Node3D = aa.get("body", null)
	var root := Node3D.new()
	root.name = "IceShell"
	root.position = node.position + Vector3(0, 2.0, 0)
	_fx.add_child(root)
	var cm := CylinderMesh.new()
	cm.top_radius = 34.0
	cm.bottom_radius = 46.0
	cm.height = 118.0
	cm.radial_segments = 16
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r, color.g, color.b, 0.30)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 1.1
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position.y = 59.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(mi)
	root.scale = Vector3(1.0, 0.03, 1.0)
	var t := create_tween()
	t.tween_property(root, "scale", Vector3(1.0, 1.0, 1.0), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	for k in 5:
		var a := TAU * float(k) / 5.0
		var spire := MeshInstance3D.new()
		var scm := CylinderMesh.new()
		scm.top_radius = 0.0
		scm.bottom_radius = 7.0
		scm.height = 34.0
		scm.radial_segments = 5
		spire.mesh = scm
		spire.material_override = _unshaded(color.lightened(0.25), 2.2)
		spire.position = Vector3(cos(a) * 42.0, 12.0, sin(a) * 42.0)
		root.add_child(spire)
	await t.finished
	impact_kind("ice", node.position, color)
	await get_tree().create_timer(0.85 * dur + 0.25).timeout
	_anim_end(aa, abody)
	if is_instance_valid(root):
		var f := create_tween()
		f.set_parallel(true)
		f.tween_property(mat, "albedo_color:a", 0.0, 0.35)
		for ch in root.get_children():
			if ch is MeshInstance3D and ch != mi:
				f.tween_property(ch.material_override, "albedo_color:a", 0.0, 0.35)
		f.chain().tween_callback(root.queue_free)


## 实体定身材质：不受场景逆光影响，保证藤蔓/锁链在任何主题都看得清
func _bind_mat(color: Color, energy := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(color.r, color.g, color.b, 1.0)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## 两节点间生成一段圆管（藤条 / 锁链骨架），返回 MeshInstance3D
func _bind_segment(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r * 1.3
	cm.height = maxf(a.distance_to(b), 0.5)
	cm.radial_segments = 6
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	var dir := b - a
	if dir.length() < 0.001:
		dir = Vector3.UP
	dir = dir.normalized()
	var axis := Vector3.UP.cross(dir)
	if axis.length() < 0.001:
		axis = Vector3.RIGHT
	mi.transform = Transform3D(Basis(axis.normalized(), Vector3.UP.angle_to(dir)), (a + b) * 0.5)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _bind_fade(root: Node3D, meshes: Array) -> void:
	if not is_instance_valid(root):
		return
	var f := create_tween()
	f.set_parallel(true)
	for m in meshes:
		if is_instance_valid(m):
			f.tween_property(m.material_override, "albedo_color:a", 0.0, 0.3)
	f.chain().tween_callback(root.queue_free)


## 盘根定身：6 条实体藤蔓从地面螺旋缠到头顶，带叶片，持续 dur 后淡出
func bind_vines(node: Node3D, color: Color, dur := 2.0) -> void:
	if node == null or not is_instance_valid(node):
		return
	var root := Node3D.new()
	root.name = "BindVines"
	root.position = Vector3(node.position.x, 0.0, node.position.z)
	_fx.add_child(root)
	var vine := _bind_mat(color.darkened(0.08), 0.5)
	var leaf := _bind_mat(color.lightened(0.18), 0.9)
	var meshes: Array = []
	for s in 6:
		var phase := TAU * float(s) / 6.0
		var prev := Vector3(cos(phase) * 68.0, 1.0, sin(phase) * 68.0)
		for k in 10:
			var h := 4.0 + float(k) * 17.0
			var rad := 58.0 - float(k) * 3.2 + sin(float(k) * 1.6 + float(s) * 2.1) * 5.0
			var a := phase + float(k) * 0.46
			var p := Vector3(cos(a) * rad, h, sin(a) * rad)
			meshes.append(_bind_segment(root, prev, p, 3.4, vine))
			if k % 2 == 0:
				var lm := BoxMesh.new()
				lm.size = Vector3(18.0, 2.2, 9.0)
				var leaf_mi := MeshInstance3D.new()
				leaf_mi.mesh = lm
				leaf_mi.material_override = leaf
				leaf_mi.position = p
				leaf_mi.rotation = Vector3(0.35, a + 0.8, 0.5)
				leaf_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(leaf_mi)
				meshes.append(leaf_mi)
			prev = p
	var t := create_tween()
	t.tween_interval(dur)
	t.tween_callback(func(): _bind_fade(root, meshes))


## 时之枷锁：5 条实体锁链螺旋锁身，头顶悬浮时钟环与双指针，持续 dur 后淡出
func bind_chains(node: Node3D, color: Color, dur := 2.2) -> void:
	if node == null or not is_instance_valid(node):
		return
	var root := Node3D.new()
	root.name = "BindChains"
	root.position = Vector3(node.position.x, 0.0, node.position.z)
	_fx.add_child(root)
	var mat := _bind_mat(color, 0.7)
	var meshes: Array = []
	for s in 5:
		var phase := TAU * float(s) / 5.0
		for k in 9:
			var h := 12.0 + float(k) * 21.0
			var rad := 56.0 - float(k) * 2.8
			var a := phase + float(k) * 0.52
			var tm := TorusMesh.new()
			tm.inner_radius = 4.2
			tm.outer_radius = 9.4
			tm.rings = 8
			tm.ring_segments = 6
			var mi := MeshInstance3D.new()
			mi.mesh = tm
			mi.material_override = mat
			mi.position = Vector3(cos(a) * rad, h, sin(a) * rad)
			mi.rotation = Vector3(PI * 0.5 if k % 2 == 0 else 0.0, a, 0.0)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
			meshes.append(mi)
	# 头顶时钟：表盘 + 双指针
	var dm := TorusMesh.new()
	dm.inner_radius = 30.0
	dm.outer_radius = 38.0
	dm.rings = 24
	dm.ring_segments = 5
	var dial := MeshInstance3D.new()
	dial.mesh = dm
	dial.material_override = _bind_mat(color.lightened(0.1), 0.9)
	dial.position = Vector3(0, 218, 0)
	dial.rotation.x = PI * 0.5
	dial.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(dial)
	meshes.append(dial)
	var hands: Array = []
	for hl in [30.0, 18.0]:
		var hm := BoxMesh.new()
		hm.size = Vector3(4.0, 2.6, hl)
		var hand := MeshInstance3D.new()
		hand.mesh = hm
		hand.material_override = _bind_mat(color.lightened(0.25), 1.1)
		hand.position = Vector3(0, 218, 0)
		hand.position.z = hl * 0.5
		hand.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var pivot := Node3D.new()
		pivot.position = Vector3(0, 218, 0)
		pivot.add_child(hand)
		root.add_child(pivot)
		hands.append(pivot)
	var spin := create_tween()
	spin.set_parallel(true)
	spin.tween_property(hands[0], "rotation:y", -TAU, dur + 0.6).from(0.0)
	spin.tween_property(hands[1], "rotation:y", TAU * 2.0, dur + 0.6).from(0.0)
	var t := create_tween()
	t.tween_interval(dur)
	t.tween_callback(func(): _bind_fade(root, meshes))


## 锁定环：目标头顶红色锁定圈收缩闪一下
func lock_on(node: Node3D, color: Color, dur := 0.2) -> void:
	if node == null or not is_instance_valid(node):
		return
	var ring := _glow_ring(color, 30.0, 38.0)
	ring.position = Vector3(node.position.x, node.position.y + 150.0, node.position.z)
	ring.rotation.x = PI * 0.5
	ring.scale = Vector3(2.0, 2.0, 2.0)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(ring, "scale", Vector3(0.45, 0.45, 0.45), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(ring.material_override, "albedo_color:a", 0.0, dur).set_delay(0.08)
	t.chain().tween_callback(ring.queue_free)
	await get_tree().create_timer(dur).timeout


## 旋风：3 个旋转薄环绕身旋转
func wind_rings(node: Node3D, color: Color, count := 3, dur := 0.45) -> void:
	if node == null or not is_instance_valid(node):
		return
	for i in count:
		var ring := _glow_ring(color, 30.0, 38.0)
		ring.position = Vector3(node.position.x, node.position.y + 34.0 + float(i) * 30.0, node.position.z)
		ring.rotation.x = PI * 0.5
		ring.scale = Vector3(0.4, 0.4, 0.4)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(ring, "scale", Vector3(1.5, 1.5, 1.5), dur * 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(ring, "rotation:y", 9.0 + float(i) * 2.0, dur)
		t.chain().tween_property(ring.material_override, "albedo_color:a", 0.0, dur * 0.4)
		t.chain().tween_callback(ring.queue_free)
	await get_tree().create_timer(dur).timeout


## 虚空裂纹：地面裂开黑紫裂隙并向下拉拽
func void_crack(pos: Vector3, color: Color) -> void:
	impact_kind("gravity", pos, color)
	_fx_rift(Vector3(pos.x, TILE_TOP, pos.z), color)
	_fx_spiral(Vector3(pos.x, TILE_TOP + 2.0, pos.z), color, 12, 58.0, 40.0, true)
	await get_tree().create_timer(0.32).timeout


## 投掷炸弹：铁球带着引线旋转抛出，落地弹一下后白闪 + 火球 + 碎片 + 烟尘 + 焦痕
func bomb_throw(from: Vector3, to: Vector3, color: Color) -> void:
	var sm := SphereMesh.new()
	sm.radius = 14.0
	sm.height = 28.0
	sm.radial_segments = 10
	sm.rings = 6
	var ball := MeshInstance3D.new()
	ball.mesh = sm
	ball.material_override = _pbr(Color("2f343c"), 0.6, 0.4)
	ball.position = from + Vector3(0, 70.0, 0)
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(ball)
	var fuse := _fx_mesh(sm, ball.position + Vector3(0, 18.0, 0), Color("ffd166"), 3.6)
	fuse.scale = Vector3(0.22, 0.22, 0.22)
	var ctrl := (ball.position + to) * 0.5 + Vector3(0, 150.0, 0)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_method(_launch_step.bind(ball, ball.position, ctrl, to), 0.0, 1.0, 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(ball, "rotation", Vector3(TAU, TAU * 0.6, TAU), 0.5)
	t.chain().tween_callback(_free_if_valid.bind(fuse))
	await t.finished
	if not is_instance_valid(ball):
		return
	var hop := create_tween()
	hop.tween_property(ball, "position:y", to.y + 26.0, 0.07)
	hop.tween_property(ball, "position:y", to.y, 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await hop.finished
	fx_sound("cap_slam")
	if is_instance_valid(ball):
		ball.queue_free()
	_shockwave(to, Color(1.0, 0.96, 0.86), 0.0, 4.6, 0.4)
	impact_kind("fire", to, color)
	_fx_shards(Vector3(to.x, TILE_TOP + 2.0, to.z), color.lightened(0.3), 12, 120.0, 140.0, 7.0, 0.6)
	for k in 4:
		_spawn_trail_dot(Vector3(to.x, TILE_TOP + 20.0, to.z), color, "smoke")
	await get_tree().create_timer(0.18).timeout


## 换位：两枚棋子同时腾空，沿镜像弧线交叉飞过，中途留残影，落地各炸一圈光环
## a_to / b_to 省略时按“互相飞到对方当前坐标”处理
func piece_swap_arc(a: Node3D, b: Node3D, color: Color, a_to := Vector3.INF, b_to := Vector3.INF) -> void:
	if a == null or b == null or not is_instance_valid(a) or not is_instance_valid(b):
		return
	var a_start := a.position
	var b_start := b.position
	if a_to == Vector3.INF:
		a_to = b_start
	if b_to == Vector3.INF:
		b_to = a_start
	var mid := (a_start + b_start) * 0.5
	# 出发点连线的垂线，用来把两条弧线掰向左右两侧
	var flat := Vector2(b_start.x - a_start.x, b_start.z - a_start.z)
	var perp := Vector3(-flat.y, 0.0, flat.x)
	if perp.length() < 0.001:
		perp = Vector3.RIGHT
	perp = perp.normalized()
	# 两枚棋子都在 y + 70 的高空掠过，高点再错开 18 单位避免穿模
	var ctrl_a := mid + perp * 46.0 + Vector3(0.0, 70.0, 0.0)
	var ctrl_b := mid - perp * 46.0 + Vector3(0.0, 88.0, 0.0)
	_swap_ghost_trail(a, a_start, ctrl_a, a_to, color)
	_swap_ghost_trail(b, b_start, ctrl_b, b_to, color)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_method(_swap_arc_step.bind(a, a_start, ctrl_a, a_to), 0.0, 1.0, 1.2) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_method(_swap_arc_step.bind(b, b_start, ctrl_b, b_to), 0.0, 1.0, 1.2) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await t.finished
	# 落地各炸一圈；节点位置交给主流程按数据设置，这里不改
	if is_instance_valid(a):
		event_ring(a.position, color)
	if is_instance_valid(b):
		event_ring(b.position, color)


## 二次贝塞尔：t = 0 起点、t = 1 终点
func _swap_arc_point(t: float, p0: Vector3, ctrl: Vector3, p1: Vector3) -> Vector3:
	var u := 1.0 - t
	return p0 * (u * u) + ctrl * (2.0 * u * t) + p1 * (t * t)


func _swap_arc_step(t: float, node: Node3D, p0: Vector3, ctrl: Vector3, p1: Vector3) -> void:
	if node == null or not is_instance_valid(node):
		return
	node.position = _swap_arc_point(t, p0, ctrl, p1)


## 飞行途中在弧线上留下 3 个半透明残影，只做视觉，不进 pieces 数据
func _swap_ghost_trail(node: Node3D, p0: Vector3, ctrl: Vector3, p1: Vector3, color: Color) -> void:
	for k in 3:
		var at := 0.30 + 0.18 * float(k)
		var pos := _swap_arc_point(at / 1.2, p0, ctrl, p1)
		var t := create_tween()
		t.tween_interval(at)
		t.tween_callback(_spawn_swap_ghost.bind(node, pos, color))


func _spawn_swap_ghost(node: Node3D, pos: Vector3, color: Color) -> void:
	if node == null or not is_instance_valid(node):
		return
	var ghost := node.duplicate() as Node3D
	if ghost == null:
		return
	ghost.name = "SwapGhost"
	ghost.position = pos
	ghost.rotation = node.rotation
	ghost.scale = node.scale
	var fade_mats: Array = []
	for mi in _mesh_nodes(ghost):
		if String(mi.name).contains("ContactShadow"):
			mi.visible = false
			continue
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var src := mi.material_override as StandardMaterial3D
		var mat: StandardMaterial3D = null
		if src != null:
			mat = src.duplicate() as StandardMaterial3D
			mat.albedo_color = Color(mat.albedo_color.r, mat.albedo_color.g, mat.albedo_color.b, 0.45)
		else:
			mat = _unshaded(color.lightened(0.3), 1.4)
			mat.albedo_color = Color(mat.albedo_color.r, mat.albedo_color.g, mat.albedo_color.b, 0.4)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mi.material_override = mat
		fade_mats.append(mat)
	_fx.add_child(ghost)
	var t := create_tween()
	t.set_parallel(true)
	for mat in fade_mats:
		t.tween_property(mat, "albedo_color:a", 0.0, 0.42)
	t.tween_property(ghost, "scale", ghost.scale * 1.2, 0.42)
	t.chain().tween_callback(ghost.queue_free)


func _mesh_nodes(root: Node) -> Array:
	var out: Array = []
	for child in root.get_children():
		if child is MeshInstance3D:
			out.append(child)
		out.append_array(_mesh_nodes(child))
	return out


func _build_pawn_mesh() -> ArrayMesh:
	var profile: Array[Vector2] = [
		Vector2(0.0, 0.0), Vector2(38.0, 0.0), Vector2(43.0, 5.0), Vector2(43.0, 10.0),
		Vector2(33.0, 14.0), Vector2(20.0, 19.0), Vector2(16.0, 32.0), Vector2(23.0, 40.0),
		Vector2(31.0, 45.0), Vector2(27.0, 51.0), Vector2(15.0, 56.0), Vector2(13.0, 70.0),
		Vector2(17.0, 78.0), Vector2(20.0, 84.0), Vector2(14.0, 91.0), Vector2(0.0, 96.0),
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var segs := 32
	var rings := profile.size()
	for s in segs:
		var a0 := TAU * s / segs
		var a1 := TAU * (s + 1) / segs
		for i in rings - 1:
			var p0 := profile[i]
			var p1 := profile[i + 1]
			var v00 := Vector3(p0.x * cos(a0), p0.y, p0.x * sin(a0))
			var v01 := Vector3(p0.x * cos(a1), p0.y, p0.x * sin(a1))
			var v11 := Vector3(p1.x * cos(a1), p1.y, p1.x * sin(a1))
			var v10 := Vector3(p1.x * cos(a0), p1.y, p1.x * sin(a0))
			var u0 := float(s) / segs
			var u1 := float(s + 1) / segs
			var v0 := float(i) / (rings - 1)
			var v1 := float(i + 1) / (rings - 1)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(v00)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(v11)
			st.set_uv(Vector2(u1, v0))
			st.add_vertex(v01)
			st.set_uv(Vector2(u0, v0))
			st.add_vertex(v00)
			st.set_uv(Vector2(u0, v1))
			st.add_vertex(v10)
			st.set_uv(Vector2(u1, v1))
			st.add_vertex(v11)
	st.index()
	st.generate_normals()
	return st.commit()


func add_shield(node: Node3D) -> void:
	if node.has_node("Shield"):
		return
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 57.0
	sm.height = 114.0
	sm.radial_segments = 20
	sm.rings = 10
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(0.45, 0.85, 1.0, 0.16)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.85, 1.0)
	mat.emission_energy_multiplier = 0.6
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position.y = 56.0
	mi.name = "Shield"
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(mi)


func remove_shield(node: Node3D) -> void:
	var s := node.get_node_or_null("Shield")
	if s:
		s.queue_free()


# ---------------------------------------------------------------- 骰子

func _build_dice() -> void:
	_dice = Node3D.new()
	_dice.name = "Dice"
	_dice.position = _dice_home
	_dice.scale = Vector3.ONE * DICE_SCALE
	add_child(_dice)

	# 立体骰子模型：六块面板 + 12 条倒角棱 + 8 个圆角球，拼成一颗真正圆润的骰子
	# （Godot 没有内置倒角立方体，用基础几何拼反而能得到干净的圆角高光）
	var half := 46.0
	var bevel := 8.0
	var inner := half - bevel
	var face := inner * 2.0
	var ivory := _pbr(Color("ece4d4"), 0.04, 0.34)
	ivory.rim_enabled = true
	ivory.rim = 0.45
	ivory.rim_tint = 0.55

	for axis in 3:
		for s in [-1.0, 1.0]:
			var size := Vector3(6.0, face, face)
			var pos := Vector3((half - 3.0) * s, 0, 0)
			if axis == 1:
				size = Vector3(face, 6.0, face)
				pos = Vector3(0, (half - 3.0) * s, 0)
			elif axis == 2:
				size = Vector3(face, face, 6.0)
				pos = Vector3(0, 0, (half - 3.0) * s)
			_add_box(_dice, size, pos, ivory)

	for axis in 3:
		for sa in [-1.0, 1.0]:
			for sb in [-1.0, 1.0]:
				if axis == 0:
					var ex := _add_cyl(_dice, bevel, bevel, face, Vector3(0, inner * sa, inner * sb), ivory, 12)
					ex.rotation.z = PI * 0.5
				elif axis == 1:
					_add_cyl(_dice, bevel, bevel, face, Vector3(inner * sa, 0, inner * sb), ivory, 12)
				else:
					var ez := _add_cyl(_dice, bevel, bevel, face, Vector3(inner * sa, inner * sb, 0), ivory, 12)
					ez.rotation.x = PI * 0.5

	var corner_mesh := SphereMesh.new()
	corner_mesh.radius = bevel
	corner_mesh.height = bevel * 2.0
	corner_mesh.radial_segments = 12
	corner_mesh.rings = 6
	for sa in [-1.0, 1.0]:
		for sb in [-1.0, 1.0]:
			for sc in [-1.0, 1.0]:
				var corner := MeshInstance3D.new()
				corner.mesh = corner_mesh
				corner.material_override = ivory
				corner.position = Vector3(inner * sa, inner * sb, inner * sc)
				_dice.add_child(corner)

	var pip_mat := _pbr(Color("141821"), 0.25, 0.42)
	var pip_mesh := SphereMesh.new()
	pip_mesh.radius = 7.4
	pip_mesh.height = 13.0
	pip_mesh.radial_segments = 12
	pip_mesh.rings = 6
	pip_mesh.material = pip_mat

	var layouts := {
		1: [Vector2i(0, 0)],
		2: [Vector2i(-1, -1), Vector2i(1, 1)],
		3: [Vector2i(-1, -1), Vector2i(0, 0), Vector2i(1, 1)],
		4: [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)],
		5: [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(0, 0), Vector2i(1, -1), Vector2i(1, 1)],
		6: [Vector2i(-1, -1), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1)],
	}
	for value in DIE_FACES.keys():
		var face_data: Dictionary = DIE_FACES[value]
		var nrm: Vector3 = face_data["n"]
		var uax: Vector3 = face_data["u"]
		var vax: Vector3 = face_data["v"]
		for cell in layouts[value]:
			var off: Vector3 = nrm * (half - 4.0) + uax * (float(cell.x) * 20.0) + vax * (float(cell.y) * 20.0)
			var pip := MeshInstance3D.new()
			pip.mesh = pip_mesh
			pip.position = off
			pip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_dice.add_child(pip)

	# 投掷拖影：一串逐渐变小变淡的光点，跟着骰子飞行
	_dice_trail.clear()
	_dice_trail_pts.clear()
	for i in 6:
		var orb := MeshInstance3D.new()
		var osm := SphereMesh.new()
		osm.radius = 9.0
		osm.height = 18.0
		osm.radial_segments = 10
		osm.rings = 5
		orb.mesh = osm
		var om := _pbr(Color("ffe6b0"), 0.0, 0.4)
		om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		om.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		om.albedo_color = Color(1.0, 0.92, 0.72, 0.5 - 0.06 * float(i))
		orb.material_override = om
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		orb.visible = false
		add_child(orb)
		_dice_trail.append(orb)


## 拖影跟随：掷骰时按轨迹留下光点，停下后立刻隐去
func _update_dice_trail() -> void:
	if _dice == null or _dice_trail.is_empty():
		return
	if _rolling:
		_dice_trail_pts.push_front(_dice.global_position)
		if _dice_trail_pts.size() > _dice_trail.size():
			_dice_trail_pts.pop_back()
	else:
		_dice_trail_pts.clear()
	for i in _dice_trail.size():
		var orb: MeshInstance3D = _dice_trail[i]
		if not is_instance_valid(orb):
			continue
		if _rolling and i < _dice_trail_pts.size():
			var k := 1.0 - float(i) / float(_dice_trail.size())
			orb.visible = true
			orb.global_position = _dice_trail_pts[i]
			orb.scale = Vector3.ONE * (0.3 + 0.55 * k)
		elif orb.visible:
			orb.visible = false


func _dice_rest_euler(value: int) -> Vector3:
	match value:
		1:
			return Vector3(0.0, 0.0, deg_to_rad(90.0))
		2:
			return Vector3.ZERO
		3:
			return Vector3(deg_to_rad(-90.0), 0.0, 0.0)
		4:
			return Vector3(deg_to_rad(90.0), 0.0, 0.0)
		5:
			return Vector3(deg_to_rad(180.0), 0.0, 0.0)
		_:
			return Vector3(0.0, 0.0, deg_to_rad(-90.0))


func dice_world_position() -> Vector3:
	if _dice == null:
		return Vector3.ZERO
	return _dice.global_position


func is_dice_rolling() -> bool:
	return _rolling


## 掷骰：从悬浮位砸进棋盘中央，弹跳三次后亮出点数，再飘回原位
func roll_dice(value: int) -> void:
	if _rolling:
		return
	_rolling = true
	var rest := _dice_rest_euler(value)
	rest.y = randf_range(-0.3, 0.3)
	var land := DICE_LAND + Vector3(randf_range(-34.0, 34.0), 0.0, randf_range(-34.0, 34.0))

	var spin := create_tween()
	spin.tween_property(_dice, "rotation", rest + Vector3(TAU * 3.0, TAU * 4.0, TAU * 2.0), 0.72) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	var drop := create_tween()
	# 抛掷弧线：先抬手蓄力，再朝镜头方向甩出，最后加速砸向中心
	drop.tween_property(_dice, "position", _dice_home + Vector3(0.0, 110.0, 0.0), 0.13) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	drop.tween_property(_dice, "position", land + Vector3(190.0, 150.0, 250.0), 0.18) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	drop.tween_property(_dice, "position", land, 0.22) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_property(_dice, "position:y", land.y + 108.0, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	drop.tween_property(_dice, "position:y", land.y, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drop.tween_property(_dice, "position:y", land.y + 48.0, 0.09)
	drop.tween_property(_dice, "position:y", land.y, 0.09)

	await drop.finished
	if spin.is_valid():
		spin.kill()
	_dice.position = land
	_dice.rotation = rest
	# 落地挤压：骰子砸下来瞬间压扁再弹回，撞击才有重量
	var squash := create_tween()
	squash.tween_property(_dice, "scale", Vector3(DICE_SCALE * 1.2, DICE_SCALE * 0.8, DICE_SCALE * 1.2), 0.07).set_trans(Tween.TRANS_QUAD)
	squash.tween_property(_dice, "scale", Vector3.ONE * DICE_SCALE, 0.20).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	impact(land, Color("ffe6b0"))
	await get_tree().create_timer(0.55).timeout

	var back := create_tween()
	back.set_parallel(true)
	back.tween_property(_dice, "position", _dice_home, 0.5).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	back.tween_property(_dice, "rotation", Vector3(0.0, rest.y, 0.0), 0.5)
	await back.finished
	_dice.position = _dice_home
	_rolling = false


# ---------------------------------------------------------------- 高亮与特效

func mark_tiles(positions: Array, color: Color) -> void:
	clear_marks()
	var k := _tile_size / 100.0
	for p in positions:
		var mi := _glow_ring(color, 34.0 * k, 40.0 * k)
		mi.position = Vector3(p.x, TILE_TOP + 2.0, p.z)
		_marks.append(mi)


func clear_marks() -> void:
	for m in _marks:
		if is_instance_valid(m):
			m.queue_free()
	_marks.clear()


func mark_piece(node: Node3D) -> void:
	if node == null or node.has_node("Mark"):
		return
	var mi := _glow_ring(Color(1, 0.93, 0.7), 40.0, 46.0)
	mi.name = "Mark"
	mi.reparent(node, false)
	mi.position = Vector3(0, 5, 0)
	_piece_marks.append(mi)


func clear_piece_marks() -> void:
	for m in _piece_marks:
		if is_instance_valid(m):
			m.queue_free()
	_piece_marks.clear()


func _glow_ring(color: Color, inner: float, outer: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 32
	tm.ring_segments = 6
	mi.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r, color.g, color.b, 0.85)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(mi)
	return mi


func pulse(pos: Vector3, color: Color) -> void:
	var mi := _glow_ring(color, 30.0, 38.0)
	mi.position = Vector3(pos.x, TILE_TOP + 3.0, pos.z)
	mi.scale = Vector3(0.4, 1.0, 0.4)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "scale", Vector3(2.4, 1.0, 2.4), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.6)
	t.chain().tween_callback(mi.queue_free)


func burst(pos: Vector3, color: Color, count := 14) -> void:
	for i in count:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 5.0
		sm.height = 10.0
		sm.radial_segments = 6
		sm.rings = 3
		mi.mesh = sm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		mat.albedo_color = Color(color.r, color.g, color.b, 1.0)
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 3.0
		mi.material_override = mat
		mi.position = pos + Vector3(0, 30, 0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var a := TAU * float(i) / float(count) + randf_range(-0.2, 0.2)
		var dist := randf_range(45.0, 110.0)
		var target := mi.position + Vector3(cos(a) * dist, randf_range(30.0, 90.0), sin(a) * dist)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", target, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "scale", Vector3(0.1, 0.1, 0.1), 0.55)
		t.tween_property(mat, "albedo_color:a", 0.0, 0.55)
		t.chain().tween_callback(mi.queue_free)


func flash_piece(node: Node3D) -> void:
	if node == null:
		return
	var t := create_tween()
	t.tween_property(node, "scale", Vector3(1.18, 1.18, 1.18), 0.12)
	t.tween_property(node, "scale", Vector3.ONE, 0.22).set_trans(Tween.TRANS_BACK)


func finish_beam(pos: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 16.0
	cm.bottom_radius = 22.0
	cm.height = 420.0
	cm.radial_segments = 16
	cm.cap_top = false
	cm.cap_bottom = false
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r, color.g, color.b, 0.25)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 2.5
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = mat
	mi.position = pos + Vector3(0, 210, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(mi)
	var t := create_tween()
	t.tween_property(mat, "albedo_color:a", 0.0, 1.2).set_delay(0.3)
	t.chain().tween_callback(mi.queue_free)


# ---------------------------------------------------------------- 可移动 / 选中提示

## 可走的棋子：放大 + 头顶旋转箭头 + 脚下光环
func show_movable(nodes: Array, color: Color) -> void:
	clear_movable()
	for node in nodes:
		if node == null or not is_instance_valid(node):
			continue
		var node3d: Node3D = node
		var arrow := Node3D.new()
		arrow.name = "MoveArrow"
		arrow.position = Vector3(0, 172.0, 0)
		node3d.add_child(arrow)

		var cone := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 30.0
		cm.height = 52.0
		cm.radial_segments = 10
		cone.mesh = cm
		cone.rotation.z = PI
		var mat := _unshaded(color.lightened(0.15), 1.7)
		cone.material_override = mat
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arrow.add_child(cone)

		var stem := MeshInstance3D.new()
		var sm2 := CylinderMesh.new()
		sm2.top_radius = 4.0
		sm2.bottom_radius = 4.0
		sm2.height = 30.0
		sm2.radial_segments = 8
		stem.mesh = sm2
		stem.position.y = -40.0
		stem.material_override = _unshaded(color, 2.6)
		stem.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		arrow.add_child(stem)

		var halo := _glow_ring(color, 50.0, 60.0)
		var hp: Node = halo.get_parent()
		if hp:
			hp.remove_child(halo)
		halo.position = Vector3(0, 9.0, 0)
		node3d.add_child(halo)
		_movable_halos.append(halo)
		_movable_fx.append(arrow)

		var tw := create_tween()
		tw.tween_property(node3d, "scale", Vector3(1.16, 1.16, 1.16), 0.18).set_trans(Tween.TRANS_BACK)


func clear_movable() -> void:
	for fx in _movable_fx:
		if is_instance_valid(fx):
			var parent: Node = fx.get_parent()
			if parent is Node3D:
				var p3: Node3D = parent
				var tw := create_tween()
				tw.tween_property(p3, "scale", Vector3.ONE, 0.16)
			fx.queue_free()
	_movable_fx.clear()
	for h in _movable_halos:
		if is_instance_valid(h):
			h.queue_free()
	_movable_halos.clear()


## 选中的棋子：金色双环 + 三颗环绕光球
func select_piece(node: Node3D) -> void:
	clear_selection()
	if node == null or not is_instance_valid(node):
		return
	_selected = node
	var r1 := _add_torus(node, 44.0, 50.0, Vector3(0, 10.0, 0), _gold)
	r1.name = "SelRing"
	var r2 := _add_torus(node, 34.0, 39.0, Vector3(0, 26.0, 0), _gold)
	r2.name = "SelRing2"
	_sel_rings.append(r1)
	_sel_rings.append(r2)
	for k in 3:
		var orb := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 5.0
		sm.height = 10.0
		sm.radial_segments = 6
		sm.rings = 3
		orb.mesh = sm
		orb.material_override = _unshaded(Color("ffd98a"), 3.0)
		orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(orb)
		_sel_orbs.append(orb)


func clear_selection() -> void:
	for r in _sel_rings:
		if is_instance_valid(r):
			r.queue_free()
	_sel_rings.clear()
	for o in _sel_orbs:
		if is_instance_valid(o):
			o.queue_free()
	_sel_orbs.clear()
	_selected = null


func _unshaded(color: Color, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(color.r, color.g, color.b, 0.9)
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat


## 实体材质：不透明、受光照、可投影。特殊地形必须用这个，避免只剩一层发光光影。
func _solid(color: Color, rough := 0.72, metal := 0.0, emission := 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat


## 吃棋：双层冲击波 + 碎片飞散 + 中心闪光
func capture_blast(pos: Vector3, color: Color) -> void:
	_shockwave(pos, color, 0.0, 3.2, 0.55)
	_shockwave(pos, color.lightened(0.4), 0.14, 4.6, 0.62)

	var flash := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 34.0
	sm.height = 68.0
	sm.radial_segments = 12
	sm.rings = 6
	flash.mesh = sm
	flash.material_override = _unshaded(Color(1.0, 0.96, 0.86), 4.0)
	flash.position = pos + Vector3(0, 46.0, 0)
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(flash)
	var ft := create_tween()
	ft.set_parallel(true)
	ft.tween_property(flash, "scale", Vector3(2.4, 1.6, 2.4), 0.28)
	ft.tween_property(flash, "scale", Vector3.ZERO, 0.22).set_delay(0.28)
	ft.chain().tween_callback(flash.queue_free)

	burst(pos, color, 18)
	finish_beam(pos, color)


## 踩成一滩：地面上的独立圆盘（挂在 _fx 下，不跟随棋子），扩散同时淡出
func puddle(pos: Vector3, color: Color) -> void:
	var root := Node3D.new()
	root.name = "Puddle"
	root.position = Vector3(pos.x, TILE_TOP + 0.6, pos.z)
	root.scale = Vector3(0.25, 1.0, 0.25)
	_fx.add_child(root)
	# 主体：比棋子颜色暗一档的扁平圆盘
	var body_mat := StandardMaterial3D.new()
	body_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	body_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	body_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var dark := color.darkened(0.25)
	body_mat.albedo_color = Color(dark.r, dark.g, dark.b, 0.85)
	var disc := _add_cyl(root, 26.0, 26.0, 1.2, Vector3.ZERO, body_mat, 32)
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 外圈：略大一圈的亮色边，勾出“一滩”的轮廓
	var rim_mat := StandardMaterial3D.new()
	rim_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	rim_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	rim_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var bright := color.lightened(0.15)
	rim_mat.albedo_color = Color(bright.r, bright.g, bright.b, 0.55)
	var rim := _add_cyl(root, 29.0, 29.0, 0.8, Vector3(0.0, -0.15, 0.0), rim_mat, 32)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(root, "scale", Vector3(1.7, 1.0, 1.7), 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(body_mat, "albedo_color:a", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(rim_mat, "albedo_color:a", 0.0, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(root.queue_free)


func _shockwave(pos: Vector3, color: Color, delay: float, target: float, life: float) -> void:
	var mi := _glow_ring(color, 30.0, 40.0)
	mi.position = Vector3(pos.x, TILE_TOP + 3.0, pos.z)
	mi.scale = Vector3(0.35, 1.0, 0.35)
	var t := create_tween()
	t.tween_interval(delay)
	t.tween_property(mi, "scale", Vector3(target, 1.0, target), life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_callback(mi.queue_free)


## 事件/道具的扩散光环
func event_ring(pos: Vector3, color: Color) -> void:
	_shockwave(pos, color, 0.0, 2.6, 0.7)
	_shockwave(pos, color.lightened(0.35), 0.1, 3.4, 0.8)


## 道具生效：从棋子向外扩散的环
func item_aura(node: Node3D, color: Color) -> void:
	if node == null:
		return
	for k in 3:
		var mi := _glow_ring(color, 34.0 + float(k) * 8.0, 40.0 + float(k) * 8.0)
		mi.position = Vector3(node.position.x, TILE_TOP + 2.0, node.position.z)
		mi.scale = Vector3(0.4, 1.0, 0.4)
		var t := create_tween()
		t.tween_interval(0.09 * float(k))
		t.tween_property(mi, "scale", Vector3(2.2, 1.0, 2.2), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_callback(mi.queue_free)


## 骰子落地的小冲击
func impact(pos: Vector3, color: Color) -> void:
	var mi := _glow_ring(color, 30.0, 38.0)
	mi.position = Vector3(pos.x, TILE_TOP + 3.0, pos.z)
	mi.scale = Vector3(0.3, 1.0, 0.3)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "scale", Vector3(2.0, 1.0, 2.0), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.34)
	t.chain().tween_callback(mi.queue_free)
	burst(Vector3(pos.x, 0.0, pos.z), color, 8)


## 获得道具：光柱 + 上升火花 + 光环
func item_pickup(pos: Vector3, color: Color) -> void:
	finish_beam(pos, color)
	_shockwave(pos, color, 0.0, 2.2, 0.5)
	burst(Vector3(pos.x, 24.0, pos.z), color, 14)
	for i in 10:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 3.4
		sm.height = 6.8
		sm.radial_segments = 4
		sm.rings = 2
		mi.mesh = sm
		mi.material_override = _unshaded(color.lightened(0.4), 3.0)
		var a := TAU * float(i) / 10.0
		mi.position = Vector3(pos.x + cos(a) * 34.0, 10.0, pos.z + sin(a) * 34.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:y", 150.0, 0.7).set_delay(0.03 * float(i)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "scale", Vector3(0.2, 0.2, 0.2), 0.7)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.7)
		t.chain().tween_callback(mi.queue_free)


## 使用道具：每种道具有自己的专属表现，不再统一套冲击波
func item_cast(node: Node3D, color: Color, kind: String) -> void:
	if node == null or not is_instance_valid(node):
		return
	var p := node.global_position
	var g := Vector3(p.x, TILE_TOP + 2.0, p.z)
	# 每种道具有独立音色，棋子本体同时给出对应力道的弹压反馈
	fx_sound("it_" + kind)
	_cast_pop(node, kind)
	match kind:
		"boost":
			item_aura(node, color)
			_fx_arrows(g, color)
		"double":
			item_aura(node, color)
			_fx_arrows(g, color.lightened(0.25))
			_shockwave(g, color, 0.0, 3.0, 0.5)
			_shockwave(g, color.lightened(0.3), 0.12, 4.4, 0.6)
		"warp":
			_fx_portal(g, color)
		"teleport":
			_fx_portal(g, color.lightened(0.2))
			finish_beam(g, color)
		"snipe":
			_fx_reticle(g, color)
		"swap":
			_fx_link(g, color)
		"freeze":
			freeze_burst(g, color)
		"frostlock":
			freeze_burst(g, color)
			_fx_chains(g, color.lightened(0.2))
		"inferno":
			_fx_geysers(g, color)
		"moonstep":
			_fx_moon(g, color)
		"vortex":
			_fx_spiral(g, color, 22, 96.0, 150.0, true)
		"steal":
			_fx_slashes(g, color, 2)
			_fx_coins(g, color, 8)
		"bomb":
			_fx_bomb(g, color)
		"gale":
			_fx_wind(g, color, 22)
		"jadeguard":
			_fx_dome(g, color, 96.0, 0.9)
			_fx_runes(g, color, 60.0, 10)
		"shield":
			_fx_dome(g, color, 78.0, 0.75)
			_fx_runes(g, color, 46.0, 6)
		"voidstep":
			_fx_rift(g, color)
			_fx_spiral(g, color, 14, 72.0, 110.0, true)
		_:
			item_aura(node, color)
			_shockwave(g, color, 0.0, 2.2, 0.45)


# ---------------------------------------------------------------- 专属特效零件

func _fx_mesh(mesh: Mesh, pos: Vector3, color: Color, energy := 3.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _unshaded(color, energy)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(mi)
	return mi


## 上升箭头（加速类道具）
func _fx_arrows(g: Vector3, color: Color) -> void:
	for k in 3:
		var arrow := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 16.0
		cm.height = 34.0
		cm.radial_segments = 8
		arrow.mesh = cm
		arrow.material_override = _unshaded(color.lightened(0.35), 3.2)
		var a := TAU * float(k) / 3.0
		arrow.position = Vector3(g.x + cos(a) * 40.0, g.y + 18.0, g.z + sin(a) * 40.0)
		arrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(arrow)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(arrow, "position:y", g.y + 188.0, 0.62).set_delay(0.06 * float(k)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(arrow, "scale", Vector3(0.2, 0.2, 0.2), 0.62)
		t.tween_property(arrow.material_override, "albedo_color:a", 0.0, 0.62)
		t.chain().tween_callback(arrow.queue_free)


## 传送门：三重光环从外向内塌缩，带一点旋转
func _fx_portal(g: Vector3, color: Color) -> void:
	for k in 3:
		var ring := _glow_ring(color, 38.0 + float(k) * 12.0, 46.0 + float(k) * 12.0)
		ring.position = g + Vector3(0, 3.0, 0)
		ring.rotation.x = PI * 0.5
		ring.scale = Vector3(2.4, 2.4, 2.4)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(ring, "scale", Vector3(0.1, 0.1, 0.1), 0.55).set_delay(0.08 * float(k)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(ring, "rotation:y", 7.0, 0.55)
		t.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.55)
		t.chain().tween_callback(ring.queue_free)


## 狙击准星：落地光环 + 十字刻度 + 中心亮点
func _fx_reticle(g: Vector3, color: Color) -> void:
	var ring := _glow_ring(color, 46.0, 54.0)
	ring.position = g + Vector3(0, 3.0, 0)
	ring.scale = Vector3(1.6, 1.6, 1.6)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(ring, "scale", Vector3(0.4, 0.4, 0.4), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.1)
	t.chain().tween_callback(ring.queue_free)
	for k in 4:
		var a := TAU * float(k) / 4.0
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0, 34.0, 3.0)
		var tick := _fx_mesh(bm, g + Vector3(cos(a) * 78.0, 16.0, sin(a) * 78.0), color, 3.4)
		tick.rotation.y = -a
		var t2 := create_tween()
		t2.set_parallel(true)
		t2.tween_property(tick, "position", g + Vector3(cos(a) * 30.0, 16.0, sin(a) * 30.0), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t2.tween_property(tick.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.1)
		t2.chain().tween_callback(tick.queue_free)


## 换位：两个相互咬合旋转的光环
func _fx_link(g: Vector3, color: Color) -> void:
	for k in 2:
		var ring := _glow_ring(color if k == 0 else color.lightened(0.3), 34.0, 42.0)
		ring.position = g + Vector3(0, 46.0 + float(k) * 26.0, 0)
		ring.rotation.x = PI * 0.5
		ring.rotation.z = 0.5 if k == 0 else -0.5
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(ring, "rotation:y", 8.0 if k == 0 else -8.0, 0.6)
		t.tween_property(ring, "position:y", g.y + 120.0, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.6).set_delay(0.2)
		t.chain().tween_callback(ring.queue_free)


## 月步：三层月牙向上抬升
func _fx_moon(g: Vector3, color: Color) -> void:
	for k in 3:
		var cres := _glow_ring(color.lightened(0.3), 36.0 + float(k) * 10.0, 42.0 + float(k) * 10.0)
		cres.position = g + Vector3(0, 26.0 + float(k) * 34.0, 0)
		cres.scale = Vector3(0.3, 1.0, 0.3)
		var t := create_tween()
		t.tween_property(cres, "scale", Vector3(1.5, 1.0, 1.5), 0.45).set_delay(0.08 * float(k))
		t.parallel().tween_property(cres, "position:y", g.y + 150.0, 0.5).set_delay(0.08 * float(k))
		t.parallel().tween_property(cres.material_override, "albedo_color:a", 0.0, 0.45).set_delay(0.08 * float(k))
		t.chain().tween_callback(cres.queue_free)


## 炸弹：先亮引信，再炸成碎块与火点
func _fx_bomb(g: Vector3, color: Color) -> void:
	var sm := SphereMesh.new()
	sm.radius = 16.0
	sm.height = 32.0
	sm.radial_segments = 10
	sm.rings = 6
	var bomb := _fx_mesh(sm, g + Vector3(0, 18.0, 0), Color("3a3f4a"), 0.6)
	(bomb.material_override as StandardMaterial3D).shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var fuse := _fx_mesh(sm, g + Vector3(0, 40.0, 0), Color("ffd166"), 4.0)
	fuse.scale = Vector3(0.18, 0.18, 0.18)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(fuse, "position:y", g.y + 52.0, 0.5).set_trans(Tween.TRANS_SINE)
	t.tween_property(fuse, "scale", Vector3(0.05, 0.05, 0.05), 0.5)
	t.chain().tween_callback(func():
		bomb.visible = false
		fuse.visible = false
		burst(g, color, 22)
		_fx_shards(g, color.lightened(0.2), 16, 110.0, 130.0, 7.0, 0.55)
		_fx_fire_puffs(g, color, 6)
		bomb.queue_free()
		fuse.queue_free())


## 火球烟团
func _fx_fire_puffs(g: Vector3, color: Color, count := 6) -> void:
	for i in count:
		var sm := SphereMesh.new()
		sm.radius = 22.0
		sm.height = 44.0
		sm.radial_segments = 8
		sm.rings = 5
		var a := TAU * float(i) / float(count) + randf() * 0.4
		var mi := _fx_mesh(sm, g + Vector3(cos(a) * 26.0, 24.0, sin(a) * 26.0), color if i % 2 == 0 else Color("ffb347"), 2.4)
		mi.scale = Vector3(0.4, 0.4, 0.4)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", g + Vector3(cos(a) * 88.0, 70.0, sin(a) * 88.0), 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "scale", Vector3(1.5, 1.5, 1.5), 0.6)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.6)
		t.chain().tween_callback(mi.queue_free)


## 飞散碎屑
func _fx_shards(g: Vector3, color: Color, count := 12, spread := 90.0, up := 120.0, size := 6.0, life := 0.6) -> void:
	for i in count:
		var bm := BoxMesh.new()
		bm.size = Vector3(size, size, size)
		var mi := _fx_mesh(bm, g + Vector3(0, 8.0, 0), color, 2.6)
		var a := TAU * randf()
		var r := spread * randf_range(0.4, 1.0)
		var end := Vector3(g.x + cos(a) * r, g.y + randf_range(6.0, up), g.z + sin(a) * r)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", end, life).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "rotation", Vector3(randf() * TAU, randf() * TAU, randf() * TAU), life)
		t.tween_property(mi, "scale", Vector3.ONE * 0.1, life)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, life)
		t.chain().tween_callback(mi.queue_free)


## 地面尖刺
func _fx_spikes(g: Vector3, color: Color, count := 8, radius := 32.0, height := 60.0) -> void:
	for i in count:
		var a := TAU * float(i) / float(count) + randf() * 0.2
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 10.0
		cm.height = height
		cm.radial_segments = 6
		var mi := _fx_mesh(cm, Vector3(g.x + cos(a) * radius, g.y - height * 0.5, g.z + sin(a) * radius), color, 2.8)
		mi.rotation.z = randf_range(-0.2, 0.2)
		var t := create_tween()
		t.tween_property(mi, "position:y", g.y + height * 0.34, 0.18).set_delay(0.03 * float(i)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_interval(0.24)
		t.set_parallel(true)
		t.tween_property(mi, "position:y", g.y - height, 0.3)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.3)
		t.chain().tween_callback(mi.queue_free)


## 半透明护罩
func _fx_dome(g: Vector3, color: Color, radius := 90.0, life := 0.7) -> void:
	var sm := SphereMesh.new()
	sm.radius = radius
	sm.height = radius * 2.0
	sm.radial_segments = 20
	sm.rings = 10
	var mi := _fx_mesh(sm, g + Vector3(0, 4.0, 0), color, 1.4)
	var mat := mi.material_override as StandardMaterial3D
	mat.albedo_color = Color(color.r, color.g, color.b, 0.22)
	mi.scale = Vector3(0.2, 0.2, 0.2)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "scale", Vector3.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(mat, "albedo_color:a", 0.0, life).set_delay(0.2)
	t.chain().tween_callback(mi.queue_free)


## 金币雨
func _fx_coins(g: Vector3, color: Color, count := 14) -> void:
	for i in count:
		var cm := CylinderMesh.new()
		cm.top_radius = 7.0
		cm.bottom_radius = 7.0
		cm.height = 1.6
		cm.radial_segments = 10
		var off := Vector3(randf_range(-72.0, 72.0), 0.0, randf_range(-72.0, 72.0))
		var mi := _fx_mesh(cm, Vector3(g.x + off.x, g.y + 250.0, g.z + off.z), color, 2.2)
		mi.rotation.x = PI * 0.5
		var d := 0.04 * float(i)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:y", g.y + 4.0, 0.45 + randf() * 0.3).set_delay(d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(mi, "rotation:z", randf_range(-9.0, 9.0), 0.75)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.22).set_delay(d + 0.42)
		t.chain().tween_callback(mi.queue_free)


## 风：横向掠过的气刃
func _fx_wind(g: Vector3, color: Color, count := 20, speed := 250.0) -> void:
	for i in count:
		var bm := BoxMesh.new()
		bm.size = Vector3(52.0, 1.4, 1.4)
		var mi := _fx_mesh(bm, Vector3(g.x + randf_range(-50.0, 30.0), g.y + randf_range(8.0, 96.0), g.z + randf_range(-46.0, 46.0)), color, 2.4)
		mi.rotation.y = randf_range(-0.45, 0.45)
		var d := 0.025 * float(i)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:x", mi.position.x + speed, 0.32).set_delay(d).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "scale", Vector3(1.6, 1.0, 1.0), 0.32).set_delay(d)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.32).set_delay(d)
		t.chain().tween_callback(mi.queue_free)


## 刀光
func _fx_slashes(g: Vector3, color: Color, count := 3) -> void:
	for i in count:
		var bm := BoxMesh.new()
		bm.size = Vector3(190.0, 2.4, 5.0)
		var mi := _fx_mesh(bm, g + Vector3(0, 56.0 + float(i) * 26.0, 0), color, 3.4)
		mi.rotation.y = TAU * float(i) / float(count) + 0.4
		mi.scale = Vector3(0.1, 1.0, 1.0)
		var d := 0.06 * float(i)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "scale:x", 1.0, 0.16).set_delay(d).set_trans(Tween.TRANS_QUAD)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.3).set_delay(d + 0.18)
		t.chain().tween_callback(mi.queue_free)


## 环绕符文
func _fx_runes(g: Vector3, color: Color, radius := 56.0, count := 8) -> void:
	for i in count:
		var a := TAU * float(i) / float(count)
		var bm := BoxMesh.new()
		bm.size = Vector3(4.0, 14.0, 4.0)
		var mi := _fx_mesh(bm, Vector3(g.x + cos(a) * radius, g.y + 8.0, g.z + sin(a) * radius), color, 3.0)
		var t := create_tween()
		t.tween_property(mi, "position:y", g.y + 42.0, 0.5).set_delay(0.03 * float(i)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.set_parallel(true)
		t.tween_property(mi, "rotation:y", 2.0, 0.5)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.5)
		t.chain().tween_callback(mi.queue_free)


## 螺旋（inward = 吸入，否则上旋外扩）
func _fx_spiral(g: Vector3, color: Color, count := 20, radius := 70.0, height := 150.0, inward := false) -> void:
	for i in count:
		var a := TAU * 2.0 * float(i) / float(count)
		var h := height * float(i) / float(count)
		var sm := SphereMesh.new()
		sm.radius = 4.0
		sm.height = 8.0
		sm.radial_segments = 6
		sm.rings = 3
		var start_r := radius if not inward else 5.0
		var end_r := 5.0 if not inward else radius
		var start_y := g.y + 10.0 + h
		var end_y := (g.y + height + 24.0) if not inward else (g.y + 10.0)
		var mi := _fx_mesh(sm, Vector3(g.x + cos(a) * start_r, start_y, g.z + sin(a) * start_r), color, 3.0)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", Vector3(g.x + cos(a + 3.4) * end_r, end_y, g.z + sin(a + 3.4) * end_r), 0.55).set_delay(0.02 * float(i))
		t.tween_property(mi, "scale", Vector3.ONE * 0.2, 0.55)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.55)
		t.chain().tween_callback(mi.queue_free)


## 空间裂隙：竖立的暗色裂缝 + 被吸入的碎光
func _fx_rift(g: Vector3, color: Color) -> void:
	var qm := QuadMesh.new()
	qm.size = Vector2(96.0, 240.0)
	var mi := _fx_mesh(qm, g + Vector3(0, 120.0, 0), color, 2.6)
	var mat := mi.material_override as StandardMaterial3D
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
	mat.albedo_color = Color(color.r * 0.35, color.g * 0.25, color.b * 0.55, 0.85)
	mi.rotation.y = randf_range(-0.5, 0.5)
	mi.scale = Vector3(0.05, 0.5, 1.0)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.0), 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(mi, "rotation:y", mi.rotation.y + 1.8, 0.8)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.45).set_delay(0.3)
	t.chain().tween_callback(mi.queue_free)


## 铁链（诅咒/霜锁）
func _fx_chains(g: Vector3, color: Color) -> void:
	for i in 5:
		var tm := TorusMesh.new()
		tm.inner_radius = 7.0
		tm.outer_radius = 13.0
		tm.rings = 12
		tm.ring_segments = 5
		var a := TAU * float(i) / 5.0
		var mi := _fx_mesh(tm, Vector3(g.x + cos(a) * 40.0, g.y + 210.0 + float(i) * 26.0, g.z + sin(a) * 40.0), color, 2.6)
		mi.rotation.y = a
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:y", g.y + 6.0, 0.42).set_delay(0.05 * float(i)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(mi, "rotation:x", 6.0, 0.42)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.3).set_delay(0.35 + 0.05 * float(i))
		t.chain().tween_callback(mi.queue_free)


## 彩色混沌球
func _fx_chaos(g: Vector3, count := 12) -> void:
	var palette := [Color("ff6b6b"), Color("ffd93d"), Color("6bcb77"), Color("4d96ff"), Color("c77dff")]
	for i in count:
		var sm := SphereMesh.new()
		sm.radius = 6.0
		sm.height = 12.0
		sm.radial_segments = 8
		sm.rings = 4
		var a := TAU * float(i) / float(count)
		var mi := _fx_mesh(sm, g + Vector3(cos(a) * 30.0, 20.0, sin(a) * 30.0), palette[i % palette.size()], 3.2)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", g + Vector3(cos(a + 4.2) * 92.0, 40.0 + randf_range(-20.0, 110.0), sin(a + 4.2) * 92.0), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "scale", Vector3.ONE * 0.2, 0.7)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.7)
		t.chain().tween_callback(mi.queue_free)


## 星辉：菱形星光缓缓飘落
func _fx_stars(g: Vector3, color: Color, count := 18) -> void:
	for i in count:
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0, 12.0, 3.0)
		var off := Vector3(randf_range(-100.0, 100.0), 0.0, randf_range(-100.0, 100.0))
		var mi := _fx_mesh(bm, g + off + Vector3(0, 240.0, 0), color.lightened(0.35), 3.4)
		mi.rotation = Vector3(0.6, randf_range(0.0, TAU), 0.6)
		var d := 0.03 * float(i)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:y", g.y + randf_range(6.0, 40.0), 0.55).set_delay(d).set_trans(Tween.TRANS_SINE)
		t.tween_property(mi, "rotation:y", randf_range(2.0, 6.0), 0.55)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.3).set_delay(d + 0.3)
		t.chain().tween_callback(mi.queue_free)


## 暴风雪：雪花 + 冰晶
func _fx_snow(g: Vector3, color: Color) -> void:
	freeze_burst(g, color)
	for i in 22:
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0, 3.0, 3.0)
		var off := Vector3(randf_range(-110.0, 110.0), 0.0, randf_range(-110.0, 110.0))
		var mi := _fx_mesh(bm, g + off + Vector3(0, 260.0, 0), Color("dff2ff"), 2.0)
		var d := 0.04 * float(i)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position", Vector3(mi.position.x + randf_range(-60.0, 60.0), g.y + 4.0, mi.position.z + randf_range(-60.0, 60.0)), 0.8).set_delay(d).set_trans(Tween.TRANS_SINE)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.25).set_delay(d + 0.6)
		t.chain().tween_callback(mi.queue_free)


## 火山喷发：三股岩浆柱 + 火星
func _fx_geysers(g: Vector3, color: Color) -> void:
	_shockwave(g, color, 0.0, 3.6, 0.55)
	for i in 3:
		var a := TAU * float(i) / 3.0
		var base := g + Vector3(cos(a) * 44.0, 0.0, sin(a) * 44.0)
		var cm := CylinderMesh.new()
		cm.top_radius = 26.0
		cm.bottom_radius = 8.0
		cm.height = 130.0
		cm.radial_segments = 10
		var col := _fx_mesh(cm, base + Vector3(0, 20.0, 0), color, 2.6)
		col.scale = Vector3(0.35, 0.1, 0.35)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(col, "scale", Vector3(0.85, 1.6, 0.85), 0.42).set_delay(0.06 * float(i)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(col.material_override, "albedo_color:a", 0.0, 0.4).set_delay(0.3 + 0.06 * float(i))
		t.chain().tween_callback(col.queue_free)
		_fx_shards(base, color.lightened(0.25), 6, 38.0, 130.0, 5.0, 0.6)


## 地震：放射状地裂 + 尘土
func _fx_quake(g: Vector3, color: Color) -> void:
	_shockwave(g, color.darkened(0.25), 0.0, 7.0, 0.65)
	_shockwave(g, color, 0.1, 9.0, 0.75)
	for i in 10:
		var a := TAU * float(i) / 10.0 + randf() * 0.22
		var len := randf_range(70.0, 150.0)
		var bm := BoxMesh.new()
		bm.size = Vector3(3.6, 1.2, len)
		var mi := _fx_mesh(bm, g + Vector3(cos(a) * len * 0.5, 1.0, sin(a) * len * 0.5), Color("8a6a4a"), 0.5)
		mi.rotation.y = -a
		mi.scale = Vector3(1.0, 1.0, 0.05)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "scale:z", 1.0, 0.16).set_delay(0.03 * float(i)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.4).set_delay(0.35)
		t.chain().tween_callback(mi.queue_free)
	_fx_shards(g, Color("a08a6c"), 14, 120.0, 60.0, 8.0, 0.7)


## 翠蛇：盘旋而上的蛇形链条
func _fx_serpent(g: Vector3, color: Color) -> void:
	for i in 18:
		var a := 0.55 * float(i)
		var tm := TorusMesh.new()
		tm.inner_radius = 7.0
		tm.outer_radius = 13.0
		tm.rings = 10
		tm.ring_segments = 5
		var mi := _fx_mesh(tm, Vector3(g.x + cos(a) * 54.0, g.y + 12.0 + float(i) * 9.0, g.z + sin(a) * 54.0), color, 2.6)
		mi.rotation.y = a
		var d := 0.02 * float(i)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:y", g.y + 200.0 + float(i) * 4.0, 0.55).set_delay(d).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "scale", Vector3.ONE * 0.2, 0.55).set_delay(d)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.55).set_delay(d)
		t.chain().tween_callback(mi.queue_free)
	_shockwave(g, color, 0.0, 3.0, 0.5)


## 陨石：真实落石砸地
func _fx_meteor(g: Vector3, color: Color) -> void:
	_shockwave(g, color, 0.0, 3.4, 0.55)
	for i in 3:
		var sm := SphereMesh.new()
		sm.radius = 22.0
		sm.height = 44.0
		sm.radial_segments = 8
		sm.rings = 5
		var rock := MeshInstance3D.new()
		rock.mesh = sm
		rock.material_override = _pbr(Color("5a3a26"), 0.1, 0.9)
		var a := randf() * TAU
		var target := Vector3(g.x + cos(a) * randf_range(18.0, 72.0), g.y + 14.0, g.z + sin(a) * randf_range(18.0, 72.0))
		rock.position = target + Vector3(randf_range(-30.0, 30.0), 540.0 + float(i) * 70.0, randf_range(-30.0, 30.0))
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(rock)
		var t := create_tween()
		t.tween_property(rock, "position", target, 0.34 + 0.1 * float(i)).set_delay(0.07 * float(i)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(func():
			impact(target, color)
			_fx_shards(target, Color("8a6a4a"), 8, 56.0, 70.0, 7.0, 0.5)
			rock.queue_free())


## 轮盘大奖的天空法阵：细光柱 + 缓慢旋转的符文环，取代满屏核爆
func sky_sigil(pos: Vector3, color: Color) -> void:
	fx_sound("ev_sigil")
	var ring := _glow_ring(color, 150.0, 168.0)
	ring.position = Vector3(pos.x, 300.0, pos.z)
	ring.rotation.x = PI * 0.5
	ring.scale = Vector3(0.2, 0.2, 0.2)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(ring, "scale", Vector3(1.0, 1.0, 1.0), 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(ring, "rotation:y", 3.2, 1.1)
	t.tween_property(ring.material_override, "albedo_color:a", 0.0, 0.6).set_delay(0.6)
	t.chain().tween_callback(ring.queue_free)
	var bcm := CylinderMesh.new()
	bcm.top_radius = 10.0
	bcm.bottom_radius = 42.0
	bcm.height = 900.0
	bcm.radial_segments = 16
	bcm.cap_top = false
	bcm.cap_bottom = false
	var beam := _fx_mesh(bcm, Vector3(pos.x, 450.0, pos.z), color, 1.2)
	(beam.material_override as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.16)
	var tb := create_tween()
	tb.set_parallel(true)
	tb.tween_property(beam, "scale", Vector3(0.15, 1.0, 0.15), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tb.tween_property(beam.material_override, "albedo_color:a", 0.0, 0.5).set_delay(0.4)
	tb.chain().tween_callback(beam.queue_free)


## 每个随机事件一套独立视觉
## 转向 / 定身事件复用已有事件音色，不新增音频资源
const EVENT_SFX_ALIAS := {
	"turn_about": "ev_chaos",
	"horse_back": "ev_ambush",
	"magnet_spin": "ev_voidrift",
	"time_reverse": "ev_starlight",
	"vine_bind": "ev_jadeserpent",
	"chrono_lock": "ev_curse",
}


func event_fx(id: String, pos: Vector3, color: Color) -> void:
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	fx_sound(String(EVENT_SFX_ALIAS.get(id, "ev_" + id)))
	match id:
		"treasure":
			_fx_runes(g, color, 44.0, 8)
			_fx_coins(g, color, 10)
		"meteor":
			_fx_meteor(g, color)
		"tailwind":
			_fx_wind(g, color, 22)
		"trap":
			_fx_spikes(g, color, 8, 30.0, 64.0)
			_shockwave(g, color, 0.12, 2.4, 0.4)
		"portal":
			_fx_portal(g, color)
		"chaos":
			_fx_chaos(g, 12)
		"bless":
			_fx_dome(g, color, 84.0, 0.8)
			_fx_runes(g, color, 40.0, 6)
		"starlight":
			_fx_stars(g, color)
		"blizzard":
			_fx_snow(g, color)
		"eruption":
			_fx_geysers(g, color)
		"ambush":
			_fx_slashes(g, color, 4)
			_fx_shards(g, color, 10, 80.0, 90.0, 5.0, 0.5)
		"goldrain":
			_fx_coins(g, color, 24)
			_shockwave(g, color, 0.0, 2.2, 0.5)
		"earthquake":
			_fx_quake(g, color)
		"curse":
			_fx_spikes(g, color.darkened(0.1), 6, 26.0, 52.0)
			_fx_chains(g, color)
		"jadeserpent":
			_fx_serpent(g, color)
		"voidrift":
			_fx_rift(g, color)
			_fx_spiral(g, color, 16, 82.0, 130.0, true)
		"lotus_drift":
			_fx_wind(g, color, 26)
			_fx_stars(g, color, 12)
			_fx_runes(g, color, 42.0, 6)
		"dragon_roar":
			_fx_slashes(g, color, 5)
			_shockwave(g, color, 0.0, 3.0, 0.5)
		"rain_lantern":
			_fx_shards(g, color, 14, 70.0, 100.0, 5.0, 0.5)
			_fx_stars(g, color, 10)
		"neon_surge":
			_fx_stars(g, color, 24)
			_fx_spiral(g, color, 14, 60.0, 120.0, true)
		"tide_call":
			_fx_wind(g, color, 28)
			_shockwave(g, color, 0.0, 3.4, 0.6)
		"basalt_echo":
			_fx_quake(g, color)
			_fx_shards(g, color, 16, 90.0, 120.0, 6.0, 0.6)
		# ---- 引导 / 风压类 ----
		"firefly_guide":
			_fx_stars(g, color, 20)
			_fx_spiral(g, color, 12, 50.0, 110.0, true)
		# ---- 转向类：反向旋涡 + 风线 + 冲击波 ----
		"turn_about", "horse_back", "magnet_spin", "time_reverse":
			_fx_spiral(g, color, 18, 52.0, 128.0, true)
			_fx_slashes(g, color, 3)
			_shockwave(g, color, 0.0, 2.6, 0.5)
		# ---- 定身类：盘根藤蔓 / 时之锁链 ----
		"vine_bind":
			_fx_serpent(g, color)
			_fx_spikes(g, color.darkened(0.15), 8, 30.0, 62.0)
			_fx_runes(g, color, 40.0, 6)
		"chrono_lock":
			_fx_dome(g, color, 92.0, 0.8)
			_fx_chains(g, color)
			_fx_spiral(g, color, 14, 60.0, 120.0, true)
		_:
			_shockwave(g, color, 0.0, 2.6, 0.5)


## 冰晶爆发（时长整体放慢 1.4 倍，看得清结冰过程）
func freeze_burst(pos: Vector3, color: Color) -> void:
	var k := 1.4
	for i in 9:
		var a := TAU * float(i) / 9.0
		var spire := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 9.0
		cm.height = 46.0
		cm.radial_segments = 5
		spire.mesh = cm
		spire.material_override = _unshaded(color.lightened(0.25), 2.4)
		spire.position = Vector3(pos.x + cos(a) * 38.0, 18.0, pos.z + sin(a) * 38.0)
		spire.rotation.z = cos(a) * 0.35
		spire.rotation.x = sin(a) * 0.35
		spire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(spire)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(spire, "position:y", 62.0, 0.36 * k).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(spire, "scale", Vector3(0.1, 0.1, 0.1), 0.5 * k).set_delay(0.5 * k)
		t.tween_property(spire.material_override, "albedo_color:a", 0.0, 0.5 * k).set_delay(0.5 * k)
		t.chain().tween_callback(spire.queue_free)
	_shockwave(pos, color, 0.0, 3.6, 0.55 * k)


## 尖刺：六根细锥从地下窜起 → 停留 → 缩回，带一点横向散开
func spike_burst(pos: Vector3, color: Color) -> void:
	fx_sound("cap_slam", -4.0)
	var start_y := TILE_TOP - 20.0
	var end_y := TILE_TOP + 14.0
	for i in 6:
		var a := TAU * float(i) / 6.0
		var off := Vector3(cos(a) * 15.0, 0.0, sin(a) * 15.0)
		var mi := _add_cyl(_fx, 0.0, 6.5, 44.0,
			Vector3(pos.x + off.x, start_y, pos.z + off.z), _unshaded(color, 2.6), 6)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# 每根锥略微歪斜，避免整齐得像栅栏
		mi.rotation.z = randf_range(-0.16, 0.16)
		mi.rotation.x = randf_range(-0.16, 0.16)
		var t := create_tween()
		t.tween_property(mi, "position:y", end_y, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_interval(0.12)
		t.tween_property(mi, "position:y", start_y - 10.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_callback(mi.queue_free)


## 狙击：从施法者到目标的能量射线
func snipe_streak(from: Vector3, to: Vector3, color: Color) -> void:
	var a := Vector3(from.x, 70.0, from.z)
	var b := Vector3(to.x, 70.0, to.z)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 4.0
	cm.bottom_radius = 4.0
	cm.height = a.distance_to(b)
	cm.radial_segments = 8
	mi.mesh = cm
	mi.material_override = _unshaded(color, 4.0)
	mi.position = (a + b) * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(mi)
	# 必须在入树后再 look_at，否则 Godot 会报 "Node not inside tree"
	mi.look_at(b, Vector3.UP)
	mi.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	var t := create_tween()
	t.tween_property(mi, "scale", Vector3(0.2, 1.0, 0.2), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(mi.material_override, "albedo_color:a", 0.0, 0.3)
	t.chain().tween_callback(mi.queue_free)
	impact(Vector3(to.x, 0.0, to.z), color) 


## 俄罗斯轮盘触发事件时的全屏炸裂：天空光柱 + 多重冲击波 + 碎片 + 穹顶闪光
func roulette_blast(pos: Vector3, color: Color) -> void:
	var ground := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	# 三重地面冲击波
	for k in 3:
		_shockwave(ground, color if k != 1 else color.lightened(0.45), 0.0, 9.0 + float(k) * 5.0, 0.7 + 0.12 * float(k))
	# 天降巨型光柱
	var beam := MeshInstance3D.new()
	var bcm := CylinderMesh.new()
	bcm.top_radius = 42.0
	bcm.bottom_radius = 120.0
	bcm.height = 1500.0
	bcm.radial_segments = 20
	bcm.cap_top = false
	bcm.cap_bottom = false
	beam.mesh = bcm
	beam.material_override = _unshaded(color, 1.8)
	(beam.material_override as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.28)
	beam.position = Vector3(pos.x, 740.0, pos.z)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(beam)
	var tb := create_tween()
	tb.tween_property(beam, "scale", Vector3(0.1, 1.0, 0.1), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tb.parallel().tween_property(beam.material_override, "albedo_color:a", 0.8, 0.18)
	tb.tween_property(beam.material_override, "albedo_color:a", 0.0, 0.4)
	tb.chain().tween_callback(beam.queue_free)
	# 穹顶闪光
	var dome := MeshInstance3D.new()
	var dm := SphereMesh.new()
	dm.radius = 100.0
	dm.height = 200.0
	dm.radial_segments = 24
	dm.rings = 12
	dome.mesh = dm
	dome.material_override = _unshaded(color.lightened(0.5), 4.0)
	(dome.material_override as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.55)
	dome.position = ground + Vector3(0, 40.0, 0)
	dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fx.add_child(dome)
	var td := create_tween()
	td.set_parallel(true)
	td.tween_property(dome, "scale", Vector3(9.0, 5.0, 9.0), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	td.tween_property(dome.material_override, "albedo_color:a", 0.0, 0.7)
	td.chain().tween_callback(dome.queue_free)
	# 8 道冲天火柱
	for k in 8:
		var a := TAU * float(k) / 8.0
		var pillar := MeshInstance3D.new()
		var pcm := CylinderMesh.new()
		pcm.top_radius = 6.0
		pcm.bottom_radius = 24.0
		pcm.height = 260.0
		pcm.radial_segments = 10
		pillar.mesh = pcm
		pillar.material_override = _unshaded(color.lightened(0.3), 3.2)
		pillar.position = Vector3(pos.x + cos(a) * 96.0, 130.0, pos.z + sin(a) * 96.0)
		pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(pillar)
		var tp := create_tween()
		tp.set_parallel(true)
		tp.tween_property(pillar, "position:y", 420.0, 0.62).set_delay(0.05 * float(k)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tp.tween_property(pillar, "scale", Vector3(0.15, 1.8, 0.15), 0.62)
		tp.tween_property(pillar.material_override, "albedo_color:a", 0.0, 0.62)
		tp.chain().tween_callback(pillar.queue_free)
	# 碎片飞散
	for i in 34:
		var shard := MeshInstance3D.new()
		var bm := BoxMesh.new()
		var sz := randf_range(6.0, 18.0)
		bm.size = Vector3(sz, sz, sz)
		shard.mesh = bm
		shard.material_override = _unshaded(color.lightened(randf_range(0.1, 0.5)), 2.6)
		shard.position = ground + Vector3(0, 30.0, 0)
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(shard)
		var a2 := randf() * TAU
		var dist := randf_range(110.0, 320.0)
		var target := shard.position + Vector3(cos(a2) * dist, randf_range(90.0, 330.0), sin(a2) * dist)
		var ts := create_tween()
		ts.set_parallel(true)
		ts.tween_property(shard, "position", target, 1.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		ts.tween_property(shard, "rotation", Vector3(randf() * 12.0, randf() * 12.0, randf() * 12.0), 1.0)
		ts.tween_property(shard.material_override, "albedo_color:a", 0.0, 1.0).set_delay(0.35)
		ts.chain().tween_callback(shard.queue_free)
	burst(ground, color, 26)
	impact(ground, color)


## 主题强调色（轮盘、事件、UI 光效统一取色）
func theme_accent() -> Color:
	match theme_id:
		"frost":
			return Color("aef0ff")
		"ember":
			return Color("ff9a3c")
		"jade":
			return Color("8ff0c0")
		"void":
			return Color("b8a0ff")
		"dune":
			return Color("ffcf7a")
		"clock":
			return Color("ffbe66")
		_:
			return Color("ffd166")


# ---------------------------------------------------------------- 主题天灾

## 天灾总入口：只负责“看起来发生了什么”，位移由 Main 计算后逐枚播放
func weather_fx(id: String, color: Color) -> void:
	match id:
		"storm":
			_fx_clouds(Color("4b5468"), 16)
			_fx_lightning(color)
			_fx_rain(color, 64)
			fx_sound("w_storm")
		"tornado":
			_fx_funnel(color)
			fx_sound("w_tornado")
		"flood":
			_fx_clouds(Color("43566e"), 10)
			_fx_flood(color)
			fx_sound("w_flood")
		"sandstorm":
			_fx_clouds(Color("a8814f"), 12)
			_fx_sand(color)
			fx_sound("w_sand")
		"meteor":
			_fx_meteor(Vector3(0.0, TILE_TOP, 0.0), color)
			fx_sound("ev_meteor")
		"blizzard":
			_fx_clouds(Color("8ba6bf"), 14)
			_fx_snow(Vector3(0.0, TILE_TOP, 0.0), color)
			fx_sound("ev_blizzard")
		"eruption":
			_fx_geysers(Vector3(0.0, TILE_TOP, 0.0), color)
			fx_sound("ev_eruption")
		"quicksand":
			_fx_sink(color)
			fx_sound("w_quicksand")
		"geyser":
			_fx_geyser_columns(color)
			fx_sound("w_geyser")
		"aurora":
			_fx_aurora(color)
			fx_sound("ev_bless")
		"starlight":
			_fx_stars(Vector3(0.0, TILE_TOP, 0.0), color)
			fx_sound("ev_starlight")
		"clockwork":
			_fx_gear(color)
			fx_sound("w_clock")
		"voidstorm":
			_fx_rift(Vector3(0.0, TILE_TOP, 0.0), color)
			_fx_spiral(Vector3(0.0, TILE_TOP, 0.0), color, 22, 180.0, 160.0, true)
			fx_sound("w_void")
		"goldwind":
			_fx_wind(Vector3(0.0, TILE_TOP, 0.0), color, 26)
			_fx_coins(Vector3(0.0, TILE_TOP + 60.0, 0.0), color, 18)
			fx_sound("ev_goldrain")
		_:
			_shockwave(Vector3(0.0, TILE_TOP, 0.0), color, 0.0, 3.0, 0.5)


## 单枚棋子被天灾命中：脚下爆点 + 短促震屏素材（震屏由 Main 做）
func weather_strike(pos: Vector3, color: Color) -> void:
	var g := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	_shockwave(g, color, 0.0, 2.2, 0.38)
	_fx_shards(g, color, 8, 60.0, 80.0, 4.0, 0.45)
	# 同帧命中合并：视觉逐枚保留，声音只发一次，音量随命中数轻微上调但封顶
	_w_hit_batch += 1
	if not _w_hit_pending:
		_w_hit_pending = true
		call_deferred("_flush_weather_hits")


func _flush_weather_hits() -> void:
	_w_hit_pending = false
	var n := _w_hit_batch
	_w_hit_batch = 0
	if n <= 0:
		return
	var now := Time.get_ticks_msec()
	if now < _w_hit_cool:
		return
	_w_hit_cool = now + 80
	var vol := -12.0 + minf(float(n - 1) * 0.6, 2.4)
	fx_sound("w_hit", vol, randf_range(0.94, 1.04))


## 天灾云层：压低的深色云盘，先压住天空再落效果
func _fx_clouds(color: Color, count := 12) -> void:
	for k in count:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = randf_range(120.0, 260.0)
		sm.height = sm.radius * 0.42
		sm.radial_segments = 12
		sm.rings = 5
		mi.mesh = sm
		var mat := _unshaded(color, 0.7)
		(mat as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.38)
		mi.material_override = mat
		mi.position = Vector3(randf_range(-820.0, 820.0), randf_range(340.0, 520.0), randf_range(-820.0, 820.0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:x", mi.position.x + randf_range(-260.0, 260.0), 2.2)
		t.tween_property(mi, "position:y", mi.position.y + 60.0, 2.2)
		t.tween_property(mat, "albedo_color:a", 0.0, 0.9).set_delay(1.4)
		t.chain().tween_callback(mi.queue_free)


## 雷暴：俯视角也能看清的雷柱 + 地面电弧 + 雨
func _fx_lightning(color: Color) -> void:
	flash_screen(Color(0.92, 0.96, 1.0), 0.55)
	for k in 6:
		var base := Vector3(randf_range(-460.0, 460.0), 0.0, randf_range(-460.0, 460.0))
		# 雷柱：从上往下拍时依然是一根醒目的白柱
		var pillar := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 3.0
		cm.bottom_radius = 13.0
		cm.height = 460.0
		cm.radial_segments = 10
		pillar.mesh = cm
		var pmat := _unshaded(Color("f4f9ff"), 5.2)
		pillar.material_override = pmat
		pillar.position = base + Vector3(0, 230.0, 0)
		pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(pillar)
		var tp := create_tween()
		tp.tween_property(pmat, "albedo_color:a", 0.0, 0.55).set_delay(0.18 + 0.07 * float(k))
		tp.tween_callback(pillar.queue_free)
		# 地面电弧：三根短折线从落点向外炸开
		for j in 3:
			var a := randf() * TAU
			var length := randf_range(80.0, 190.0)
			var from := Vector3(base.x, TILE_TOP + 4.0, base.z)
			var to := from + Vector3(cos(a), 0.0, sin(a)) * length
			var arc := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(6.0, 3.0, length)
			arc.mesh = bm
			var amat := _unshaded(Color("eaf6ff"), 3.4)
			arc.material_override = amat
			arc.position = (from + to) * 0.5
			arc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_fx.add_child(arc)
			# 入树后再 look_at，避免 "Node not inside tree" 报错
			arc.look_at(to, Vector3.UP)
			var ta := create_tween()
			ta.tween_property(amat, "albedo_color:a", 0.0, 0.4).set_delay(0.16 + 0.06 * float(k))
			ta.tween_callback(arc.queue_free)
		weather_strike(Vector3(base.x, TILE_TOP, base.z), color)


## 雨幕：短时间大量竖直细线
func _fx_rain(color: Color, count := 34) -> void:
	for k in count:
		var x := randf_range(-780.0, 780.0)
		var z := randf_range(-780.0, 780.0)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(3.0, 130.0, 3.0)
		mi.mesh = bm
		mi.material_override = _unshaded(color, 1.8)
		mi.position = Vector3(x, 430.0 + randf() * 220.0, z)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var t := create_tween()
		t.tween_property(mi, "position:y", TILE_TOP - 10.0, 0.95 + randf() * 0.3).set_delay(float(k) * 0.012)
		t.tween_callback(mi.queue_free)


## 洪水：贴地扩张的水环 + 浮沫
func _fx_flood(color: Color) -> void:
	for k in 3:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 60.0
		cm.bottom_radius = 60.0
		cm.height = 6.0
		cm.radial_segments = 48
		mi.mesh = cm
		var mat := _unshaded(Color("7fc8ff"), 1.2)
		(mat as StandardMaterial3D).albedo_color = Color(0.42, 0.72, 1.0, 0.32)
		mi.material_override = mat
		mi.position = Vector3(0.0, TILE_TOP + 2.0, 0.0)
		mi.scale = Vector3(1.0, 1.0, 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "scale", Vector3(8.0 + float(k) * 2.4, 1.0, 8.0 + float(k) * 2.4), 0.95).set_delay(0.14 * float(k)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_property(mat, "albedo_color:a", 0.0, 0.95).set_delay(0.14 * float(k))
		t.chain().tween_callback(mi.queue_free)
	for k in 18:
		var a := TAU * float(k) / 18.0
		var g := Vector3(cos(a) * 340.0, TILE_TOP + 8.0, sin(a) * 340.0)
		_fx_shards(g, Color("bfe6ff"), 4, 30.0, 50.0, 3.0, 0.5)


## 龙卷风：四层漏斗 + 绕柱碎屑
func _fx_funnel(color: Color) -> void:
	var root := Node3D.new()
	root.position = Vector3(randf_range(-260.0, 260.0), TILE_TOP, randf_range(-260.0, 260.0))
	_fx.add_child(root)
	for k in 5:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 150.0 - float(k) * 22.0
		cm.bottom_radius = 120.0 - float(k) * 20.0
		cm.height = 34.0
		cm.radial_segments = 22
		cm.cap_top = false
		cm.cap_bottom = false
		mi.mesh = cm
		var mat := _unshaded(color, 1.2)
		(mat as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.16)
		mi.material_override = mat
		mi.position.y = 30.0 + float(k) * 46.0
		mi.rotation.y = float(k) * 0.5
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
	for k in 14:
		var a := TAU * float(k) / 14.0
		var g := root.position + Vector3(cos(a) * 170.0, 18.0 + randf() * 180.0, sin(a) * 170.0)
		_fx_shards(g, color, 3, 24.0, 60.0, 3.0, 0.6)
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(root, "rotation:y", TAU * 2.0, 1.4)
	t.tween_property(root, "scale", Vector3(0.4, 1.4, 0.4), 1.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.chain().tween_callback(root.queue_free)


## 沙尘暴：横向沙带 + 能见度压暗
func _fx_sand(color: Color) -> void:
	flash_screen(Color(0.78, 0.62, 0.38), 0.22)
	for k in 26:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(120.0, 360.0), randf_range(4.0, 12.0), 5.0)
		mi.mesh = bm
		mi.material_override = _unshaded(color, 1.1)
		mi.position = Vector3(randf_range(-900.0, 900.0), 60.0 + randf() * 360.0, randf_range(-760.0, 760.0))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var dir := -1.0 if randf() < 0.5 else 1.0
		var t := create_tween()
		t.tween_property(mi, "position:x", mi.position.x + dir * randf_range(700.0, 1200.0), 0.9 + randf() * 0.5)
		t.parallel().tween_property(mi.material_override, "albedo_color:a", 0.0, 1.0).set_delay(0.4)
		t.tween_callback(mi.queue_free)


## 流沙：地面旋涡 + 下漏沙粒
func _fx_sink(color: Color) -> void:
	var g := Vector3(0.0, TILE_TOP + 1.0, 0.0)
	for k in 4:
		var ring := _glow_ring(color, 120.0 + float(k) * 58.0, 140.0 + float(k) * 58.0)
		ring.position = g
		ring.rotation.x = PI * 0.5
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(ring, "rotation:z", 6.0, 1.2)
		t.tween_property(ring, "scale", Vector3(0.1, 0.1, 0.1), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(ring.material_override, "albedo_color:a", 0.0, 1.1)
		t.chain().tween_callback(ring.queue_free)
	for k in 16:
		var a := TAU * float(k) / 16.0
		var p := Vector3(cos(a) * randf_range(90.0, 380.0), TILE_TOP + 8.0, sin(a) * randf_range(90.0, 380.0))
		var mi := _fx_mesh(BoxMesh.new(), p, color, 1.4)
		(mi.mesh as BoxMesh).size = Vector3(8, 8, 8)
		var t2 := create_tween()
		t2.tween_property(mi, "position:y", TILE_TOP - 40.0, 0.7 + randf() * 0.4)
		t2.parallel().tween_property(mi.material_override, "albedo_color:a", 0.0, 0.8)
		t2.tween_callback(mi.queue_free)


## 热泉：踏石缝隙喷起多道水柱
func _fx_geyser_columns(color: Color) -> void:
	for k in 9:
		var x := randf_range(-700.0, 700.0)
		var z := randf_range(-700.0, 700.0)
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 3.0
		cm.bottom_radius = 13.0
		cm.height = 150.0
		cm.radial_segments = 10
		mi.mesh = cm
		mi.material_override = _unshaded(Color("bff0ff"), 2.0)
		mi.position = Vector3(x, TILE_TOP + 6.0, z)
		mi.scale = Vector3(1.0, 0.1, 1.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var t := create_tween()
		t.tween_property(mi, "scale", Vector3(1.0, 1.0, 1.0), 0.24).set_delay(0.05 * float(k)).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t.tween_property(mi, "position:y", TILE_TOP + 90.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(mi.material_override, "albedo_color:a", 0.0, 0.4).set_delay(0.18)
		t.tween_callback(mi.queue_free)


## 极光：三层缓慢起伏的半透明光幕
func _fx_aurora(color: Color) -> void:
	for k in 3:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(900.0, 420.0, 4.0)
		mi.mesh = bm
		var mat := _unshaded(color.lightened(0.2), 1.6)
		(mat as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.14)
		mi.material_override = mat
		mi.position = Vector3(0.0, 360.0 + float(k) * 90.0, -700.0 + float(k) * 60.0)
		mi.rotation.x = -0.25
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:x", 180.0 - float(k) * 90.0, 2.2).set_trans(Tween.TRANS_SINE)
		t.tween_property(mat, "albedo_color:a", 0.0, 2.2).set_delay(0.5)
		t.chain().tween_callback(mi.queue_free)


## 齿轮倒转：棋盘上空投下一圈巨大齿轮阴影
func _fx_gear(color: Color) -> void:
	var root := Node3D.new()
	root.position = Vector3(0.0, 620.0, 0.0)
	_fx.add_child(root)
	var mat := _unshaded(color, 0.9)
	(mat as StandardMaterial3D).albedo_color = Color(color.r, color.g, color.b, 0.22)
	var ring := _add_torus(root, 520.0, 600.0, Vector3.ZERO, mat)
	ring.rotation.x = PI * 0.5
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k in 16:
		var a := TAU * float(k) / 16.0
		var tooth := _add_box(root, Vector3(56.0, 18.0, 90.0), Vector3(cos(a) * 600.0, 0.0, sin(a) * 600.0), mat, -a)
		tooth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var t := create_tween()
	t.set_parallel(true)
	t.tween_property(root, "position:y", 140.0, 1.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(root, "rotation:y", -PI * 0.5, 1.5)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.6).set_delay(1.1)
	t.chain().tween_callback(root.queue_free)


# ---------------------------------------------------------------- 胜负演出

## 胜利：彩色纸屑 + 三轮烟花 + 获胜方金色光柱
func victory_fx(team: int, pos: Vector3, color: Color, local_won := true) -> void:
	var ground := Vector3(pos.x, TILE_TOP + 2.0, pos.z)
	fx_sound("victory")
	confetti_burst(Vector3(0.0, 720.0, 0.0), color, 90)
	for k in 3:
		var beam := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 30.0
		cm.bottom_radius = 14.0
		cm.height = 760.0
		cm.radial_segments = 18
		cm.cap_top = false
		cm.cap_bottom = false
		beam.mesh = cm
		var mat := _unshaded(color, 2.2)
		(mat as StandardMaterial3D).albedo_color = Color(color.r * 0.5 + 0.1, color.g * 0.5 + 0.1, color.b * 0.5 + 0.12, 0.24)
		beam.material_override = mat
		beam.position = ground + Vector3(cos(TAU * float(k) / 3.0) * 220.0, 380.0, sin(TAU * float(k) / 3.0) * 220.0)
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(beam)
		var tb := create_tween()
		tb.set_parallel(true)
		tb.tween_property(beam, "scale", Vector3(0.2, 1.0, 0.2), 2.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tb.tween_property(mat, "albedo_color:a", 0.0, 2.0).set_delay(0.6)
		tb.chain().tween_callback(beam.queue_free)
	for k in 3:
		firework(Vector3(randf_range(-620.0, 620.0), 620.0 + randf() * 160.0, randf_range(-620.0, 620.0)),
			[Color("ffd166"), Color("8fe6ff"), Color("8ff0c0"), color][k % 4], 1.3 + 0.55 * float(k))
	if local_won:
		_shockwave(ground, color, 0.0, 4.2, 0.8)


## 失败：冷灰雨 + 低空灰雾，不庆祝
func defeat_fx(pos: Vector3) -> void:
	fx_sound("defeat")
	_fx_rain(Color("98a3b8"), 40)
	for k in 3:
		var g := Vector3(pos.x + randf_range(-200.0, 200.0), TILE_TOP + 2.0, pos.z + randf_range(-200.0, 200.0))
		var ring := _glow_ring(Color("8892a8"), 80.0, 96.0)
		ring.position = g
		ring.rotation.x = PI * 0.5
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(ring, "scale", Vector3(2.6, 2.6, 2.6), 1.6).set_delay(0.2 * float(k))
		t.tween_property(ring.material_override, "albedo_color:a", 0.0, 1.6)
		t.chain().tween_callback(ring.queue_free)


## 纸屑雨：三波彩色小方片从高空落下
func confetti_burst(center: Vector3, color: Color, count := 60) -> void:
	var palette := [Color("ffd166"), Color("ff8f8f"), Color("8fe6ff"), Color("8ff0c0"), Color("b8a0ff"), color]
	for k in count:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(randf_range(6.0, 13.0), 2.0, randf_range(6.0, 13.0))
		mi.mesh = bm
		mi.material_override = _unshaded(palette[k % palette.size()], 1.6)
		mi.position = center + Vector3(randf_range(-900.0, 900.0), randf_range(-80.0, 120.0), randf_range(-900.0, 900.0))
		mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_fx.add_child(mi)
		var dur := 2.2 + randf() * 1.8
		var t := create_tween()
		t.set_parallel(true)
		t.tween_property(mi, "position:y", TILE_TOP + randf_range(-10.0, 40.0), dur).set_delay(randf() * 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.tween_property(mi, "position:x", mi.position.x + randf_range(-220.0, 220.0), dur)
		t.tween_property(mi, "rotation", mi.rotation + Vector3(randf() * 9.0, randf() * 9.0, randf() * 9.0), dur)
		t.tween_property(mi.material_override, "albedo_color:a", 0.0, 0.5).set_delay(dur - 0.5)
		t.chain().tween_callback(mi.queue_free)


## 烟花：中心爆点 + 放射碎片 + 二次闪
func firework(pos: Vector3, color: Color, delay := 0.0) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	var g := Vector3(pos.x, pos.y, pos.z)
	_shockwave(g, color, 0.0, 5.0, 0.7)
	_fx_shards(g, color, 22, 240.0, 220.0, 7.0, 1.1)
	_fx_stars(g, color, 12)
	_shockwave(g, color.lightened(0.3), 0.18, 3.0, 0.5)


## 全屏闪白（Arena 内部只操作自己的全屏色块，不依赖 HUD）
func flash_screen(color: Color, strength: float) -> void:
	if _fx_flash == null or not is_instance_valid(_fx_flash):
		return
	_fx_flash.color = Color(color.r, color.g, color.b, strength)
	var t := create_tween()
	t.tween_property(_fx_flash, "color:a", 0.0, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)



