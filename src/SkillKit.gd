## 国风十二侠 · 职业技能口径（与 design-demos/pieces/a-cn-kit.html 对齐）
## 仅存数据，不含引擎逻辑；12 个 style 与 PieceRig.STYLE_NAMES 下标一一对应。
## timing: pre 掷骰前 / roll 掷骰后移动前 / post 移动后 / any 任意时点
## sfx 直接复用 Sfx.RECIPES 里已有的道具/事件音，不新造音频。
const LIST := [
	{
		"id": "jianke", "style": 0, "role": "剑客", "name": "青锋破阵",
		"passive": "剑意", "timing": "roll", "color": "ff8a6a", "sfx": "it_boost",
		"vfx": "slash", "desc": "本回合移动 +2", 
		"passive_desc": "掷出 6 时，本次移动额外 +1 格",
	},
	{
		"id": "daoshi", "style": 1, "role": "道士", "name": "玄门符箓",
		"passive": "清心", "timing": "pre", "color": "7fc8ff", "sfx": "it_freeze",
		"vfx": "rune", "desc": "指定对手队伍停一轮；已冻结则改为随机敌子后退 2 格",
		"passive_desc": "每轮第一次踩中负面事件，改为获得 1 层护盾",
	},
	{
		"id": "gongshou", "style": 2, "role": "弓手", "name": "百步穿杨",
		"passive": "鹰眼", "timing": "post", "color": "8fe07a", "sfx": "it_snipe",
		"vfx": "arrow", "desc": "6 格内一名敌子：先破盾，无盾则后退 2 格",
		"passive_desc": "每轮第一次成功击退后，自己最前棋子前进 1 格",
	},
	{
		"id": "diwang", "style": 3, "role": "帝王", "name": "天子诏令",
		"passive": "威仪", "timing": "roll", "color": "ffd36a", "sfx": "it_double",
		"vfx": "edict", "desc": "本回合获得 1 次额外掷骰",
		"passive_desc": "每局第一次被吃棋时，改为退回 2 格，不回国基地",
	},
	{
		"id": "yingwei", "style": 4, "role": "影卫", "name": "墨影潜行",
		"passive": "无声", "timing": "pre", "color": "8a8ad8", "sfx": "it_swap",
		"vfx": "shadow", "desc": "与一名对手在场棋子交换位置，不触发落点与吃棋",
		"passive_desc": "踩中弹簧时，弹飞距离 -1 格（最低 1 格）",
	},
	{
		"id": "biaoshi", "style": 5, "role": "镖师", "name": "铁壁押镖",
		"passive": "护镖", "timing": "any", "color": "9fd0ff", "sfx": "it_shield",
		"vfx": "shield", "desc": "本队所有在场棋子获得 1 层护盾",
		"passive_desc": "护盾被吃棋击破时，攻击者后退 1 格",
	},
	{
		"id": "nvjiang", "style": 6, "role": "女将", "name": "红缨陷阵",
		"passive": "军威", "timing": "roll", "color": "ff6a5c", "sfx": "it_warp",
		"vfx": "banner", "desc": "本回合移动 +3；落点吃棋胜利后再前进 1 格",
		"passive_desc": "每次吃棋胜利后，额外前进 1 格",
	},
	{
		"id": "jiguan", "style": 7, "role": "机关傀", "name": "机关逆转",
		"passive": "校准", "timing": "roll", "color": "ffb24a", "sfx": "it_teleport",
		"vfx": "gear", "desc": "本回合点数翻转为 7 - 点数",
		"passive_desc": "每轮第一次掷出 1 时，自动重掷一次",
	},
	{
		"id": "danshi", "style": 8, "role": "丹师", "name": "九转还魂",
		"passive": "药香", "timing": "pre", "color": "7fe0a0", "sfx": "it_warp",
		"vfx": "pill", "desc": "把一枚基地己方棋子直接放到起点格，本回合不能再移动",
		"passive_desc": "每轮第一次抽道具时，额外抽 1 张",
	},
	{
		"id": "yueshi", "style": 9, "role": "乐师", "name": "十面埋伏",
		"passive": "余音", "timing": "any", "color": "66d8c8", "sfx": "it_vortex",
		"vfx": "wave", "desc": "所有对手在场棋子后退 1 格并失去护盾",
		"passive_desc": "每轮第一次掷出 6 时，抽 1 张道具",
	},
	{
		"id": "anqi", "style": 10, "role": "暗器使", "name": "袖里乾坤",
		"passive": "先手", "timing": "post", "color": "b79cff", "sfx": "it_snipe",
		"vfx": "needle", "desc": "4 格内最多 2 名敌子各后退 1 格并失去护盾",
		"passive_desc": "被吃棋时，若攻击者有护盾，先击破其护盾",
	},
	{
		"id": "yulong", "style": 11, "role": "御龙使", "name": "龙吟九霄",
		"passive": "龙威", "timing": "roll", "color": "6fd8c0", "sfx": "it_warp",
		"vfx": "dragon", "desc": "本回合移动 +3，且本次移动不触发落点事件，只结算吃棋",
		"passive_desc": "每次掷出 6，获得 1 层护盾",
	},
]


static func for_style(style: int) -> Dictionary:
	return LIST[clampi(style, 0, LIST.size() - 1)]


static func for_id(id: String) -> Dictionary:
	for row in LIST:
		if String(row["id"]) == id:
			return row
	return {}


static func color(style: int) -> Color:
	return Color(String(for_style(style).get("color", "ffffff")))
