extends RefCounted
## 3D 性能兜底 —— 按平台给出画质档位与帧率策略。
## 铁律：gl_compatibility 渲染器（已在 project.godot）；全 Static 烘焙光；无动态阴影。
## 用户关切"30帧会不会卡"：默认跟随设备 vsync（不强制锁 30）；只有明确低端/移动端才降档。
## 桌面/Web 现代设备 → TIER_FULL（全物件）；移动端 → TIER_LITE（减烛光，保桌面/卷轴/棋子/天平）。

enum Tier { TIER_FULL = 0, TIER_LITE = 1, TIER_STATIC = 2 }

static func platform() -> String:
	if OS.has_feature("web"):
		return "web"
	if OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios"):
		return "mobile"
	return "desktop"

## 画质档位：桌面/Web 全画质；移动端减烛光；静态档供极端降级手动开启。
static func tier() -> Tier:
	match platform():
		"mobile":
			return Tier.TIER_LITE
		_:
			return Tier.TIER_FULL

## 帧率策略：默认 0（跟随设备 vsync，不锁帧）。
## 移动端可选锁 30 省电，但回合制卡牌 30fps 够用且用户担心卡——默认仍不锁，留接口。
static func apply_fps_cap(force_30_on_mobile: bool = false) -> void:
	if force_30_on_mobile and platform() == "mobile":
		Engine.max_fps = 30
	else:
		Engine.max_fps = 0

## 该档位下是否渲染精细烛光/次要道具
static func show_fine_props() -> bool:
	return tier() == Tier.TIER_FULL
