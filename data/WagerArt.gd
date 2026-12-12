class_name WagerArt
extends RefCounted
## 契约牌 → 木刻版画映射。复用 data/cards 现成的公共领域版画，
## 按「概念贴合」挑选，避免抽象条款配不上插画。孳生体式复用允许。

const ART := {
	"thin_pouch": "fuel",          # 薄囊 → 柴捆（行囊/负重感）
	"tipped_scale": "calamity",    # 失衡的秤 → 灾祸（赌局凶险意象；v0.97 命运骰卡图移除后改此）
	"single_candle": "bee",        # 独烛 → 蜂（孤悬/微弱）
	"hungry_hand": "skeleton",     # 饿手 → 骷髅手（枯瘦）
	"lean_reward": "larva",        # 薄赏 → 幼虫（微薄）
	"red_marker": "rat",           # 赤字 → 鼠（啃食/亏空）
	"marked_battle": "boar",       # 全签战 → 野猪（凶悍）
	"dry_vein": "skunk",           # 枯脉 → 臭鼬（枯竭）
	"brittle_oath": "moth",        # 脆誓 → 飞蛾（脆弱）
	"toll_road": "viper",          # 重税道 → 蝰蛇（盘剥）
	"cursed_start": "raven",       # 诅咒起手 → 渡鸦（不祥）
	"second_silence": "wolf",      # 二缄 → 狼（噤声的猎手）
	"long_night": "stag",          # 长夜 → 雄鹿（长路）
	"final_wager": "boss_death",   # 终局加注 → 死神（终局）
}

static func texture(id: String) -> Texture2D:
	var art_id := String(ART.get(id, ""))
	if art_id.is_empty():
		return null
	var path := "res://data/cards/%s.webp" % art_id
	return load(path) as Texture2D
