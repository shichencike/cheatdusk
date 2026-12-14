class_name CardArt
extends RefCounted
## 卡面插画映射 —— 照搬 JS src/view/cardArt.js 的 ART 表。
## 插画为 19 世纪公共领域木刻版画 + AI 木刻风，来源见 assets/cards/SOURCES.md。
## 20 张 webp 覆盖 21 张卡（孳生体复用幼虫插画）。

const DIR := "res://data/cards/"

## card id -> 插画文件名（不含扩展名）。null 表示无插画。
const ART := {
	"rat": "rat", "wolf": "wolf", "viper": "viper", "skunk": "skunk", "raven": "raven",
	"stag": "stag", "boar": "boar", "skeleton": "skeleton",
	"boss_death": "boss_death", "boss_plague": "boss_plague",
	"bee": "bee", "moth": "moth", "golem": "golem", "fuel": "fuel", "larva": "larva",
	# v0.86 新增：蟑螂=American cockroach（公共领域博物学版画）；山羊=Wellcome 长角羊蚀刻（CC BY 4.0，非盈利署名可用）
	"roach": "roach", "goat": "goat",
	"steam_lance": "steam_lance", "boiler": "boiler",
	"boss_war": "boss_war", "boss_famine": "boss_famine",
	"spawn": "larva", # 孳生体复用幼虫插画
	# v0.89 地形卡：程序化木刻风插画（主权干净，非原作资产）
	"terrain_fir": "terrain_fir", "terrain_snowfir": "terrain_snowfir",
	"terrain_stump": "terrain_stump", "terrain_nugget": "terrain_nugget",
	# v0.90 捕兽夹：程序化木刻风插画（主权干净，非原作资产）
	"leaping_trap": "leaping_trap",
	# v0.92 脆骨/哨兵承载卡：程序化木刻风插画（主权干净，非原作资产）
	"bone_lancer": "bone_lancer", "watch_doll": "watch_doll",
	# v0.94 僵尸进程 / D进程：程序化木刻风插画（主权干净，非原作资产）
	"zombie_process": "zombie_process", "d_process": "d_process",
	# v0.95 灾祸：程序化木刻风插画（主权干净，非原作资产）
	"calamity": "calamity",
	# v0.130 审判：程序化木刻「不公天平」（主权干净，非原作资产）
	"judgement": "judgement",
	# v0.131 补齐两张历史缺图：毛皮（钢夹衍生物）、虚无（0/0 印记卡）——程序化木刻线描。
	"pelt": "pelt", "void": "void",
	# v0.132 疲劳饥饿单位：程序化木刻「饥饿幽魂」（主权干净，非原作资产）。
	"hunger_wraith": "hunger_wraith",
}

static var _cache: Dictionary = {}

## 取插画纹理；未映射或加载失败返回 null。
static func texture(card_id: String) -> CompressedTexture2D:
	if _cache.has(card_id):
		return _cache[card_id] as CompressedTexture2D
	var key: String = String(ART.get(card_id, "")) if ART.has(card_id) else ""
	var tex: CompressedTexture2D = null
	if key != "":
		var path := DIR + key + ".webp"
		if ResourceLoader.exists(path):
			tex = load(path) as CompressedTexture2D
	_cache[card_id] = tex
	return tex

## 费用图标颜色（与 JS costIcon 一致）。
static func cost_color(resource: String) -> Color:
	match resource:
		"blood": return Color("a3271e")
		"bone": return Color("efe0bb")
		"energy": return Color("c8912f")
		"fuel": return Color("7a5a34")
		_: return Color("8a8a8a")

## 费用单字标记。
static func cost_mark(resource: String) -> String:
	return String({"blood": "血", "bone": "骨", "energy": "能", "fuel": "燃"}.get(resource, resource))
