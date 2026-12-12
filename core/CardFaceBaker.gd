extends RefCounted
## 卡面烘焙器（v0.78）—— 把 2D 卡面绘制烘焙成 ImageTexture，供 3D 桌面卡牌 quad 贴用。
## 与 CardFacePainter 共用同一份绘制逻辑，保证 2D 手牌与 3D 桌面卡面像素级一致。
##
## 设计要点：
##  - 每个「卡面签名」只烘焙一次，缓存复用（场上大量重复卡，如 4 只老鼠）。
##  - 用一次性 SubViewport + UPDATE_ONCE + frame_post_draw 快照，烘焙后释放，Web 友好。
##  - 不烘焙高亮态（选中/献祭/落牌高亮由 2D 层叠加），减少重烘焙频率。
##  - 签名相同但卡面数据变化（攻/血/印记）时签名自然不同，自动重烘焙。

const Painter := preload("res://core/CardFacePainter.gd")

## 烘焙分辨率（卡面在棋盘上约 211×145，2x 超采样保清晰）。
const BAKE_W := 288
const BAKE_H := 200

static var _cache: Dictionary = {}
## headless 使用 dummy 渲染器，SubViewport 无法快照（get_image 抛错）。检测到则短路，
## 卡面由 2D 层兜底绘制；真实像素烘焙由 Web 端到端（SwiftShader）验证。
static var _render_ready: bool = true

## 离屏绘制节点：在 SubViewport 里用 CardFacePainter 画一张卡面。
class BakerDraw extends Control:
	var params: Dictionary = {}
	func setup(p: Dictionary) -> void:
		params = p
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 不依赖 SubViewport 的 size（入树时序导致绘制时 size 可能为 0）；用固定烘焙尺寸。
		var w := 288.0
		var h := 200.0
		size = Vector2(w, h)
		queue_redraw()
	func _draw() -> void:
		if params.is_empty():
			return
		var font: Font = Painter.load_font()
		Painter.paint_face(self, Rect2(0, 0, 288, 200), font,
			String(params.get("card_id", "")), String(params.get("cname", "")),
			int(params.get("atk", 0)), int(params.get("hp", 0)),
			params.get("sigils", []) as Array, params.get("cost", {}) as Dictionary,
			bool(params.get("is_item", false)), false, false, false,
			bool(params.get("broken", false)))

## 卡面签名：决定是否需要重烘焙。只含影响「静态卡面」的字段。
static func signature(params: Dictionary) -> String:
	var sigs: Array = (params.get("sigils", []) as Array).duplicate()
	sigs.sort()
	var cost: Dictionary = params.get("cost", {}) as Dictionary
	return "|".join([
		String(params.get("card_id", "")),
		String(params.get("cname", "")),
		str(int(params.get("atk", 0))),
		str(int(params.get("hp", 0))),
		",".join(PackedStringArray(sigs)) if sigs.size() > 0 else "",
		String(cost.get("resource", "")),
		str(int(cost.get("amount", 0))),
		"1" if bool(params.get("is_item", false)) else "0",
		"1" if (bool(params.get("broken", false)) or String(params.get("card_id", "")) == "boss_death") else "0",
	])

## 同步取纹理：命中缓存直接返回；未命中返回 null（调用方改调 bake_async）。
static func get_cached(params: Dictionary) -> Texture2D:
	var sig := signature(params)
	return _cache.get(sig, null) as Texture2D

## 烘焙入口（同步执行）：命中缓存直接回调；新签名走异步快照；无渲染能力降级回调 null。
## 注意：本函数刻意不含 await，确保调用即同步执行到回调（含 await 的函数会被编译成 coroutine，调用不立即执行）。
static func bake(host: Node, params: Dictionary, done: Callable) -> void:
	var sig := signature(params)
	var hit: Texture2D = _cache.get(sig, null) as Texture2D
	if hit != null:
		done.call(hit)
		return
	# dummy 渲染器（headless）无法快照，短路；真实运行时 DisplayServer 为 x11/window 等
	if DisplayServer.get_name() == "headless":
		_render_ready = false
		done.call(null)
		return
	if not _render_ready or host == null or not host.is_inside_tree():
		done.call(null)
		return
	# 防并发重复烘焙：同一签名正在烘焙时排队，完成后统一回调
	if _cache.has("__pending__" + sig):
		var waiters: Array = _cache.get("__waiters__" + sig, []) as Array
		waiters.append(done)
		_cache["__waiters__" + sig] = waiters
		return
	_cache["__pending__" + sig] = true
	bake_impl(host, params, sig, done)

## 真正的异步快照（含 await，由 bake 调用；调用方不要直接调）。
static func bake_impl(host: Node, params: Dictionary, sig: String, done: Callable) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(BAKE_W, BAKE_H)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.disable_3d = true
	var draw := BakerDraw.new()
	vp.add_child(draw)
	host.add_child(vp)
	draw.call("setup", params)
	# 内容画好后才触发渲染：UPDATE_ALWAYS 保证至少渲染一帧，避免 UPDATE_ONCE 在入树时被提前消费。
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	# 等三帧：确保离屏绘制完成且纹理可读。
	# 用场景树 process_frame 驱动（headless 与 Web 都会派发，RenderingServer.frame_post_draw 在 headless 不触发）。
	var tree: SceneTree = host.get_tree()
	if tree != null:
		await tree.process_frame
		await tree.process_frame
		await tree.process_frame
	else:
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
	var tex: Texture2D = null
	if is_instance_valid(vp):
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var vtex: ViewportTexture = vp.get_texture()
		if vtex != null:
			var img: Image = vtex.get_image()
			if img != null:
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_cache[sig] = tex
	_cache.erase("__pending__" + sig)
	if is_instance_valid(vp):
		vp.queue_free()
	done.call(tex)
	# 唤醒排队者
	var waiters: Array = _cache.get("__waiters__" + sig, []) as Array
	_cache.erase("__waiters__" + sig)
	for w in waiters:
		if w is Callable:
			(w as Callable).call(tex)

static func clear_cache() -> void:
	_cache.clear()
