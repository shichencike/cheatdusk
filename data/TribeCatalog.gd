class_name TribeCatalog
extends RefCounted
## v0.89 种族(Tribe)单一真源 —— 照搬原作 Inscryption 第一章 7 大队落划分，
## 并按用户规则校准：现实存在的动物按现实种族归类；虚构/虚幻造物归 none(无种族)；
## 神话生物按神话定义（本表暂未收神话生物，保留 none 兜底）。
##
## 原作 7 Tribe（Fandom/NamuWiki 考证）：
##   none 无 / squirrel 松鼠 / dog 犬(狼·狗·郊狼) / hoof 蹄(鹿·驯鹿·黑山羊)
##   reptile 爬行(蛙·蛇·龟) / feather 羽(雀·鸦·鹊) / insect 虫(蚁·螳螂·虫)
## 版权边界：玩法分类(想法)可照搬；本表只存分类规则，不含原作美术/文字资产。

const NONE := "none"
const SQUIRREL := "squirrel"
const DOG := "dog"
const HOOF := "hoof"
const REPTILE := "reptile"
const FEATHER := "feather"
const INSECT := "insect"

## 展示名（中文）——本作自译，不用原作专有美术。
static func name_of(id: String) -> String:
	match id:
		SQUIRREL: return "松鼠"
		DOG: return "犬科"
		HOOF: return "蹄类"
		REPTILE: return "爬行"
		FEATHER: return "羽类"
		INSECT: return "昆虫"
		_: return "无种族"

## 描述（现实依据 / 归类理由）。
static func desc_of(id: String) -> String:
	match id:
		SQUIRREL: return "啮齿目松鼠科，原作基础献祭资源。"
		DOG: return "犬科：狼、狗、郊狼等现实群居猎手。"
		HOOF: return "偶蹄/奇蹄类：鹿、驯鹿、黑山羊等有蹄动物。"
		REPTILE: return "爬行/两栖类：蛇、蛙、龟等冷血动物。"
		FEATHER: return "鸟纲：雀、鸦、鹊等有羽飞禽。"
		INSECT: return "昆虫纲：蚁、螳螂、蟑螂、飞蛾等。"
		_: return "虚构/虚幻造物，现实中不存在，无种族。"

static func all_ids() -> Array:
	return [NONE, SQUIRREL, DOG, HOOF, REPTILE, FEATHER, INSECT]

static func is_valid(id: String) -> bool:
	return all_ids().has(id)
