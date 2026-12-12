class_name SigilDispatcher
extends RefCounted
## hook 分发器 —— 第一套印记系统的触发链。
## 逻辑层在触发时机调用 dispatch(hook, ctx, sigils)，本类按注册表查出印记定义，
## 依 order 顺序调用其 apply(ctx)。ctx 由战斗系统提供，含本次事件所需字段。
## 机制无关：本类不含任何具体印记效果；专属/环境印记同样可被触发（只是不进池）。

var _registry: SigilRegistry
var _logger: Node = null

func _init(registry: SigilRegistry, logger: Node = null) -> void:
	_registry = registry
	_logger = logger

## 返回本次实际触发的印记 id 列表（便于日志/测试）。
func dispatch(hook: String, ctx: Dictionary, sigils: SigilSet) -> Array[String]:
	var fired: Array[String] = []
	for id in sigils.all():
		var def := _registry.get_def(id)
		if def == null:
			_log("warn", "印记 %s 未注册，跳过触发" % id)
			continue
		if def.hook != hook:
			continue
		if def.apply.is_valid():
			def.apply.call(ctx)
		fired.append(id)
	if not fired.is_empty():
		_log("debug", "hook=%s 触发印记: %s" % [hook, str(fired)])
	return fired

func _log(level: String, message: String) -> void:
	if _logger != null:
		_logger.call("write", level, "battle", message)
