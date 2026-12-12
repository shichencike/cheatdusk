shader_type canvas_item;
render_mode unshaded;

// v0.84 氛围后处理：把 3D 桌面 + 2D 卡牌焊成「昏暗木屋烛光」统一画面。
// 关键：不再用纯黑覆盖，而是给底层画面调色——暖冷分级 + 强暗角聚焦 + 细颗粒 + 轻描边。
// 这是 TapTap 美术日志「二分化光照/描边/低饱和」+ 缸脑评测「昏黄灯光阴暗场景」的落地。
// strength 控制总强度，保证文字可读；可一键关闭。

uniform float strength : hint_range(0.0, 1.0) = 0.35;

void fragment() {
	vec2 uv = UV;

	// 1) 暗角：椭圆聚焦中心棋盘，四角沉入黑暗（比 v0.83 更强、更聚焦）
	vec2 d = (uv - vec2(0.5, 0.47)) * vec2(1.0, 1.25);
	float r2 = dot(d, d);
	float vig = 1.0 - smoothstep(0.10, 0.42, r2) * 0.85;   // 中心 1.0，边角压到 0.15

	// 2) 暖冷分级：中心烛光偏暖金，边角阴影偏冷绿（原作昏黄烛光+暗绿森林）
	vec3 warm = vec3(0.30, 0.20, 0.06);
	vec3 cold = vec3(0.02, 0.06, 0.05);
	vec3 tint = mix(cold, warm, vig);

	// 3) 细颗粒：模拟木刻/胶片噪点，打破纯色低模的塑料感
	float grain = fract(sin(dot(uv * 777.0 + strength, vec2(12.9898, 78.233))) * 43758.5453);
	grain = (grain - 0.5) * 0.06;

	// 4) 扫描线：极轻，避免文字发虚
	float scan = 0.97 + 0.03 * sin(uv.y * 720.0 * 3.14159);

	// 合成：颜色叠加（暖冷）+ 暗角压暗 + 颗粒 + 扫描线
	float shade = clamp(vig * scan + grain, 0.0, 1.0);
	vec3 col = tint;
	float alpha = (1.0 - shade) * 0.85 + 0.06;   // 暗角压暗为黑，暖冷层轻微染色
	COLOR = vec4(col, clamp(alpha * strength / 0.35, 0.0, 0.92));
}
