class_name SigilRegistry
extends RefCounted
## 印记定义注册表 —— 包装 core/Registry.gd，叠加印记语义查询。
## 复用 Registry 的 id 冲突快速失败 + 稳定 order；本类只加印记专用查询。
## 骨架阶段不含任何具体印记，全部由内容阶段注册。

var _reg: Registry

func _init() -> void:
	_reg = Registry.new("sigils")

func register(def: SigilDef) -> Dictionary:
	if def == null or def.id.is_empty():
		push_error("[SigilRegistry] 印记必须有非空 id")
		return {}
	if not def.is_valid():
		push_error("[SigilRegistry] 印记 %s 的 hook 非法: %s" % [def.id, def.hook])
		return {}
	return _reg.register({
		"id": def.id,
		"def": def,
		"hook": def.hook,
		"category": def.category,
		"exclusive": def.exclusive,
		"environmental": def.environmental,
	})

func register_all(defs: Array) -> bool:
	var built: Array[Dictionary] = []
	for d in defs:
		if d is SigilDef:
			var def: SigilDef = d
			if not def.is_valid():
				return false
			built.append({
				"id": def.id, "def": def, "hook": def.hook, "category": def.category,
				"exclusive": def.exclusive, "environmental": def.environmental,
			})
		elif d is Dictionary:
			built.append(d)
		else:
			return false
	return _reg.register_all(built)

func get_def(id: String) -> SigilDef:
	var rec := _reg.get_record(id)
	if rec.is_empty():
		return null
	return rec.get("def", null) as SigilDef

func has(id: String) -> bool:
	return _reg.has(id)

func count() -> int:
	return _reg.size()

func is_obtainable(id: String) -> bool:
	var def := get_def(id)
	return def != null and def.is_obtainable()

func by_hook(hook: String) -> Array:
	var out: Array = []
	for rec in _reg.all():
		if String(rec.get("hook", "")) == hook:
			out.append(rec.get("def"))
	return out

## 引雷池：所有非专属、非环境的印记 id（闪电不可控、不分级）。
func thunder_pool() -> Array[String]:
	var out: Array[String] = []
	for rec in _reg.all():
		if not bool(rec.get("exclusive", false)) and not bool(rec.get("environmental", false)):
			out.append(String(rec.get("id", "")))
	return out

func all_defs() -> Array:
	var out: Array = []
	for rec in _reg.all():
		out.append(rec.get("def"))
	return out

func clear() -> void:
	_reg.clear()
