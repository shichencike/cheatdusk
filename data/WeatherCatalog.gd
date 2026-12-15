class_name WeatherCatalog
extends RefCounted
## 天气数据表 —— 照搬 JS src/data/weather.js 的天气，不改数值、不造天气。
## 原 7 种；v0.96 恢复设计文档 4.5 本有、但代码此前漏实现的「雨」(rain)，现 8 种。
## 「雨」=叠寒冷1层（寒冷满5层延缓攻击）；与原「酸雨」(acid_rain) 是两种独立天气。
## v0.96.1 移除原「清燃烧2层」——本作无燃烧造物印记，是死代码。
## 每场战斗随机 1 种；难度不影响天气。

static func all() -> Array:
	return [
		{"id": "clear", "name": "晴", "desc": "无天气效果。"},
		{"id": "rain", "name": "雨", "desc": "每回合末给所有造物叠1层寒冷；寒冷满5层则该造物延缓攻击到下回合。", "sigil": "cold"},
		{"id": "acid_rain", "name": "酸雨", "desc": "每回合给所有造物叠腐蚀（防御无效）；因酸雨而死封亡语。", "sigil": "corrosion"},
		{"id": "hail", "name": "冰雹", "desc": "每回合结束冻结未行动的造物（含蒸汽机器）。", "status": "freeze"},
		{"id": "sandstorm", "name": "沙尘暴", "desc": "每回合全场1点范围伤害（可命中无效造物），并覆3层尘埃；尘埃及回合扣ceil(层数/2)伤、减1层。", "kind": "area", "sigil": "dust"},
		{"id": "blizzard", "name": "暴雪", "desc": "全场减速/削攻。", "status": "attackDown"},
		{"id": "thunderstorm", "name": "雷暴", "desc": "随机劈打造物（类引雷针的天气版）。", "kind": "lightning"},
		{"id": "heatwave", "name": "热浪", "desc": "蒸汽机器过热，燃料消耗加倍。", "kind": "machine"},
		# v0.140 用户亲创天气：龙卷风——回合末给全场造物挂空袭(原作 Airborne/本作凌空)，
		# 再全场 1 点伤害；因全体已带空袭，额外再吃 1 点（每只固定 2 点，用户拍板"全体固定2点"）。
		{"id": "tornado", "name": "龙卷风", "desc": "每回合结束给所有造物附上空袭（无视对位攻击），并造成 1 点伤害；带空袭者再受 1 点（全体固定 2 点）。", "sigil": "fly"},
	]

static func by_id(id: String) -> Dictionary:
	for w in all():
		if String(w.get("id", "")) == id:
			return w
	return {}

static func roll(rng: Callable = Callable()) -> Dictionary:
	var list := all()
	var idx: int = 0
	if rng.is_valid():
		idx = int(rng.call(float(list.size()))) % list.size()
	else:
		idx = randi() % list.size()
	return list[idx]
