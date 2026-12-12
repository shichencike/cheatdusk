class_name RealWorldStats
extends RefCounted
## 现实数值基准表 + 对数压缩公式（v0.85 起，数值来源的单一真源）。
##
## 设计铁律：不再照搬原作拍脑袋的攻/血，而是按「现实中动物真实是什么样」推出来——
##   攻击 ← 现实危险性（咬合力 / 毒液 / 武器 / 性情）
##   生命 ← 现实体质（体重 / 防御 / 耐力）
## 现实量跨度极大（<1g 到 400kg、危险指数 0.2 到 200，差几百万倍），
## 必须用对数压缩到游戏区间 1-5，否则弱的归零、强的爆表。
##
## 公式（GDScript roundi=四舍五入）：
##   hp  = clampi(roundi(0.5 * log10(体重kg) + 2.8), 1, 5)
##   atk = clampi(roundi(1.2 * log10(危险指数) + 1.0), 1, 5)
##
## 系数来源：0.5/2.8 与 1.2/1.0 经校准，使映射结果落在 1-5 全区间且贴合现实直觉
## （老鼠最弱 1/2、灰狼强守卫 3/4、野猪凶猛 4/4、雄鹿厚实 3/4），不破坏第一章平衡。
##
## 危险指数（相对杀伤力量表，0.1=无害 1=弱咬 10=毒液致死 100=大型猛兽）：
##   依据咬合力 PSI、毒液致死率、历史伤人记录等现实数据标定，见每条 source 注释。
##   来源：Wikiwand 咬合力表（灰狼约700psi）、科普中国北美灰狼（50-80kg/700磅咬合）、
##   a-z-animals 狼vs野猪（野猪175-386磅、獠牙冲撞）、Britannica/动物学界常识（毒蛇、鹿角）。

const LOG10 := 2.302585092994046

## 每种真实动物的现实基准。虚构造物（石傀/骷髅/机器/衍生物/Boss/道具）不在此表，
## 它们的数值沿用设计值，不受现实公式约束——现实里没有对应物，强行套公式是无意义原创。
const REAL: Dictionary = {
	"bee":   {"mass": 0.0001, "danger": 0.5, "source": "蜜蜂 ~0.1g；螫针一次性、螫后死亡"},
	"moth":  {"mass": 0.0005, "danger": 0.2, "source": "飞蛾 <1g；无攻击器官、趋光"},
	"roach": {"mass": 0.01,   "danger": 0.3, "source": "美洲大蠊成虫约10g；几乎无害；「打不死」由不死之虫印记表达，非数值"},
	"rat":   {"mass": 0.03,   "danger": 1.0, "source": "小家鼠 20-40g；咬合力极弱、避人"},
	"viper": {"mass": 0.1,    "danger": 8.0, "source": "蝰蛇 50-200g；毒液致死率高"},
	"skunk": {"mass": 3.0,    "danger": 2.0, "source": "臭鼬 1-5kg；臭液为化学防御、非致命"},
	"raven": {"mass": 1.0,    "danger": 5.0, "source": "渡鸦 0.6-1.6kg；喙+俯冲、杂食"},
	"wolf":  {"mass": 60.0,   "danger": 40.0, "source": "灰狼 50-80kg；咬合约700psi、群体猎杀大型猎物"},
	"boar":  {"mass": 150.0,  "danger": 200.0, "source": "野猪 80-200kg；獠牙冲撞、主动攻击、致死记录多"},
	"stag":  {"mass": 300.0,  "danger": 25.0, "source": "雄鹿/马鹿 200-400kg；鹿角可致命但性情温和食草"},
}

static func has_real(id: String) -> bool:
	return REAL.has(id)

static func log10(v: float) -> float:
	return log(v) / LOG10

## 体质 → 生命：体重对数压缩。
static func hp_from_mass(mass_kg: float) -> int:
	if mass_kg <= 0.0:
		return 1
	return clampi(roundi(0.5 * log10(mass_kg) + 2.8), 1, 5)

## 危险性 → 攻击：危险指数对数压缩。
static func atk_from_danger(danger: float) -> int:
	if danger <= 0.0:
		return 1
	return clampi(roundi(1.2 * log10(danger) + 1.0), 1, 5)

## 某真实卡的推导数值 {attack, health, source}；非真实卡返回空字典。
static func stats_for(id: String) -> Dictionary:
	if not REAL.has(id):
		return {}
	var base: Dictionary = REAL[id]
	var mass := float(base.get("mass", 0.0))
	var danger := float(base.get("danger", 0.0))
	return {
		"attack": atk_from_danger(danger),
		"health": hp_from_mass(mass),
		"mass": mass,
		"danger": danger,
		"source": String(base.get("source", "")),
	}
