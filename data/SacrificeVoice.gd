extends RefCounted
## v0.138 献祭体验重做 —— 活物临死低语（台词单一真源）。
##
## 基调严格遵循用户 v0.107 拍板的「诸神黄昏 · 从容赴死」：
## 造物不是滑稽求饶，而是明白自己"本就是为这一刻被带来的"，
## 平静、认命、带着尊严地走向骨坛。呼应黄昏台词与献祭文案。
## 每条均为原创，仅借"卡牌是活的、献祭有情感重量"这一体验内核，
## 不取原作任何具体台词/形象/素材（主权干净铁律）。
##
## 本脚本只产文本，不含任何表现层逻辑，便于 headless 测试逐条核查。

## 按 card_id 精确匹配的临死低语。键为卡牌 id，值为一句原创台词。
const LINES: Dictionary = {
	"rat":       "……这么小的一生，也走到桌边了。",
	"roach":     "不要紧。我会回来的。",            # 呼应 unkillable 回手
	"goat":      "我最配得上这把刀。",              # 呼应 worthy_sacrifice=3 血
	"wolf":      "别替我难过。这一口，我咬过整个世界。",
	"viper":     "毒留在牙上，血还给桌子。",
	"skunk":     "至少这一次，是我自己点头的。",
	"raven":     "飞了那么久，原来是落在这儿。",
	"stag":      "我的角，曾经碰到过天。",
	"boar":      "冲撞了一辈子……这回不挣了。",
	"moth":      "我一直朝光飞……原来光在桌上。",
	"bee":       "针，已经用完了。",
	"skeleton":  "我早就死过一回了。这一回，不算。",
	"bone_lancer": "枪断了，骨头还在。",
	"fuel":      "烧吧。我本来就是干这个的。",
	"larva":     "还没看清这桌子呢……",
	"spawn":     "我们……从没数过自己有几个。",
	"pelt":      "（一张皮，安静地躺下。）",
	"hunger_wraith": "我还饿着……可轮不到我吃。",
	"calamity":  "烫手的东西，终于有人接了。",
	"fire":      "（火苗低了一下，像在让路。）",
}

## 族群兜底：无精确台词时，按族群给一句，仍保持从容基调。
const TRIBE_LINES: Dictionary = {
	"squirrel":  "攒了一整个秋天，就为这一刻。",
	"dog":       "我跟过很多主人。这一个，最安静。",
	"hoof":      "跪着走了一辈子，这一次是站着走的。",
	"feather":   "翅膀收好了。风停在这。",
	"insect":    "短命的东西，不兴盛地活。",
	"reptile":   "冷了一辈子，这下暖和了。",
}

## 全场通用兜底（虚构/构造物/无族造物）。
const FALLBACK: String = "……好。我记住这一下。"

## 取某造物的临死低语：先按 card_id 精确，再按族群，最后兜底。
static func line_for(card_id: String, tribe: String = "") -> String:
	if LINES.has(card_id):
		return String(LINES[card_id])
	if tribe != "" and TRIBE_LINES.has(tribe):
		return String(TRIBE_LINES[tribe])
	return FALLBACK

## 是否值得"留出一句安静"（用于演出层决定气泡停留时长）：
## 有专属台词的造物多停一拍，兜底台词的短停。
static func is_voiced(card_id: String, tribe: String = "") -> bool:
	return LINES.has(card_id) or (tribe != "" and TRIBE_LINES.has(tribe))
