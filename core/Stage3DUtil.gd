extends RefCounted
## 2D ↔ 3D 坐标映射工具 —— 战斗棋盘与地图羊皮纸共用。
## 约定：3D 桌面顶面 y=0，正交俯视相机从上方看桌面。
## 一个 2D 逻辑矩形（Rect2）映射到桌面上的一个世界矩形区域，实现"2D UI 贴在 3D 桌面上"。

## 桌面默认可映射范围（宽 14 × 深 9，对应 Stage3DFactory 的桌面）
const DEFAULT_SPAN := Vector2(14.0, 9.0)
const SURFACE_Y := 0.02

## 把 2D 逻辑坐标 p（位于 rect 内）映射到 3D 桌面平面。
## span 为该 rect 对应的世界宽深；y 为离桌面的高度（棋子/纸面可微抬）。
static func map_to_world(p: Vector2, rect: Rect2, span: Vector2 = DEFAULT_SPAN, y: float = SURFACE_Y) -> Vector3:
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return Vector3(0.0, y, 0.0)
	var nx: float = (p.x - rect.position.x) / rect.size.x
	var ny: float = (p.y - rect.position.y) / rect.size.y
	return Vector3((nx - 0.5) * span.x, y, (ny - 0.5) * span.y)

## map_to_world 的逆运算：3D 桌面点 → 2D 逻辑坐标（忽略 y）。
static func world_to_map(w: Vector3, rect: Rect2, span: Vector2 = DEFAULT_SPAN) -> Vector2:
	var nx: float = w.x / span.x + 0.5
	var ny: float = w.z / span.y + 0.5
	return rect.position + Vector2(nx, ny) * rect.size

## 3D 世界点投影到屏幕像素坐标（供 2D 控件对齐 3D 物件位置）。
static func world_to_screen(w: Vector3, camera: Camera3D) -> Vector2:
	if camera == null:
		return Vector2.ZERO
	return camera.unproject_position(w)

## 屏幕像素坐标反投影到桌面平面 y 高度的交点（供点击 3D 纸面定位）。
static func screen_to_world(p: Vector2, camera: Camera3D, y: float = SURFACE_Y) -> Vector3:
	if camera == null:
		return Vector3.ZERO
	var from: Vector3 = camera.project_ray_origin(p)
	var dir: Vector3 = camera.project_ray_normal(p)
	if absf(dir.y) < 0.0001:
		return Vector3.ZERO
	var t: float = (y - from.y) / dir.y
	return from + dir * t

## 把一个 2D 屏幕矩形反投影成桌面平面上的中心+尺寸（供 3D 卡牌 quad 贴合 2D 槽位）。
## 返回 {center: Vector3, size: Vector2}，size.x=世界宽, size.y=世界深。
## 相机必须已更新全局变换；正交相机下屏幕矩形↔桌面矩形是线性映射，贴合精确。
static func screen_rect_to_table(r: Rect2, camera: Camera3D, y: float = SURFACE_Y) -> Dictionary:
	var tl := screen_to_world(r.position, camera, y)
	var br := screen_to_world(r.end, camera, y)
	var tr := screen_to_world(Vector2(r.end.x, r.position.y), camera, y)
	var bl := screen_to_world(Vector2(r.position.x, r.end.y), camera, y)
	var center := (tl + tr + br + bl) * 0.25
	var width: float = maxf(tl.distance_to(tr), bl.distance_to(br))
	var depth: float = maxf(tl.distance_to(bl), tr.distance_to(br))
	return {"center": center, "size": Vector2(width, depth)}

## 世界平面四点直接构造 quad 用（保留四角，透视相机下用），返回 PackedVector3Array。
static func screen_rect_to_quad(r: Rect2, camera: Camera3D, y: float = SURFACE_Y) -> PackedVector3Array:
	return PackedVector3Array([
		screen_to_world(r.position, camera, y),
		screen_to_world(Vector2(r.end.x, r.position.y), camera, y),
		screen_to_world(r.end, camera, y),
		screen_to_world(Vector2(r.position.x, r.end.y), camera, y),
	])
