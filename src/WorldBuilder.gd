extends Node3D
## 8 个场景的世界构建器：地形 / 远景体量 / 近景道具 / 专属光源 / 环境动画。
## 由 Arena 持有；切换主题时整组重建。棋盘、棋子、相机不在本文件内。

const GY := -70.0          # 草地/冰面/沙地等地面高度，与 Arena.SCENE_GROUND 一致
const CAM_YAW := 34.0      # 默认相机方位角：该方向留空，避免远景挡住棋盘

# 叶片卡片：alpha 透光 + 背光，小卡片成簇，避免整片糊成绿幕
const CARD_CODE := """
shader_type spatial;
render_mode cull_disabled, depth_draw_opaque;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float wind_amp = 1.0;
uniform float quad_h = 100.0;
void vertex() {
	float s = clamp((VERTEX.y + quad_h * 0.5) / max(quad_h, 0.001), 0.0, 1.0);
	s = s * s;
	float ph = VERTEX.x * 0.03 + VERTEX.z * 0.025;
	VERTEX.x += sin(TIME * 1.8 + ph) * 8.0 * wind_amp * s;
	VERTEX.z += cos(TIME * 1.35 + ph) * 5.0 * wind_amp * s;
}
void fragment() {
	vec4 c = texture(albedo_tex, UV);
	float mn = min(c.r, min(c.g, c.b));
	float mx = max(c.r, max(c.g, c.b));
	// 去黑底 + 去白底 + 去灰底：贴图自带的底色不带进画面
	if (c.a < 0.30 || mx < 0.12 || (mn > 0.80 && (mx - mn) < 0.08)) { discard; }
	ALBEDO = c.rgb * tint.rgb;
	ALPHA = c.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	ROUGHNESS = 0.90;
	SPECULAR = 0.10;
	// 逆光穿透：叶片背后透出的暖光
	BACKLIGHT = c.rgb * 0.65;
}
"""

# 黛瓦：用 UV 生成瓦楞明暗与法线，避免纯色屋面
const ROOF_CODE := """
shader_type spatial;
uniform vec3 base_color : source_color = vec3(0.15, 0.17, 0.18);
uniform float ridges = 34.0;
uniform float ridge_depth = 0.6;
void fragment() {
	float u = fract(UV.x * ridges);
	float arc = sin(u * 3.14159265);
	ALBEDO = base_color * (0.45 + 0.85 * arc);
	ROUGHNESS = mix(0.40, 0.86, arc);
	METALLIC = 0.0;
	NORMAL = normalize(NORMAL + vec3((u - 0.5) * ridge_depth * 2.0, 0.0, 0.0));
}
"""

# 金瓦：竖向瓦垄 + 横向瓦行，瓦缝压暗、瓦面高光，远看是琉璃金瓦而不是一块黄板
const GOLD_ROOF_CODE := """
shader_type spatial;
uniform vec3 base_color : source_color = vec3(0.72, 0.52, 0.20);
uniform vec3 dark_color : source_color = vec3(0.24, 0.15, 0.05);
uniform float ridges = 26.0;
uniform float courses = 7.0;
void fragment() {
	float u = fract(UV.x * ridges);
	float v = fract(UV.y * courses);
	float id = floor(UV.x * ridges);
	float rnd = fract(sin(id * 12.9898) * 43758.5453);
	// 瓦垄剖面：中间圆脊、两侧瓦沟。沟底仍保持实体亮度，不能发黑透光
	float t = abs(u * 2.0 - 1.0);
	float ridge = sqrt(max(0.0, 1.0 - t * t));
	// 瓦行叠压：靠檐口一侧压出檐唇阴影（UV.y=0 在檐口，向上到正脊）
	float lip = smoothstep(0.0, 0.16, v);
	// 瓦当：最靠檐口的一排圆头
	float cap = (1.0 - smoothstep(0.006, 0.032, UV.y)) * smoothstep(0.28, 0.58, ridge);
	// 垄心暖金、瓦沟深金，最低处仍保留 72% 亮度，保证是实心瓦面
	vec3 col = mix(dark_color, base_color, 0.72 + 0.28 * ridge);
	col *= mix(0.74, 1.0, ridge);
	col *= mix(0.90, 1.05, rnd);
	col *= mix(0.70, 1.0, lip);
	col *= 1.0 + 0.10 * (1.0 - smoothstep(0.0, 0.09, v));
	col = mix(col, base_color * 1.42 + dark_color * 0.10, cap * 0.60);
	ALBEDO = col;
	ROUGHNESS = mix(0.66, 0.28, ridge);
	METALLIC = 0.18;
	SPECULAR = 0.45;
	NORMAL = normalize(NORMAL + vec3((u * 2.0 - 1.0) * 0.9, 0.0, 0.0));
}
"""

# 格扇门：木底 + 金色格心，近看是连续格眼而不是一块红板
const LATTICE_CODE := """
shader_type spatial;
uniform vec3 base_color : source_color = vec3(0.30, 0.08, 0.06);
uniform vec3 bar_color : source_color = vec3(0.78, 0.62, 0.32);
uniform float cols = 4.0;
uniform float rows = 7.0;
void fragment() {
	vec2 uv = UV;
	float fx = fract(uv.x * cols);
	float fy = fract(uv.y * rows);
	float bx = smoothstep(0.0, 0.09, fx) * smoothstep(1.0, 0.91, fx);
	float by = smoothstep(0.0, 0.09, fy) * smoothstep(1.0, 0.91, fy);
	float bar = clamp(1.0 - min(bx, by), 0.0, 1.0);
	float frame = max(max(step(uv.x, 0.045), step(0.955, uv.x)), max(step(uv.y, 0.035), step(0.965, uv.y)));
	vec3 c = mix(base_color, bar_color, clamp(bar * 0.75 + frame * 0.80, 0.0, 1.0));
	ALBEDO = c;
	ROUGHNESS = 0.55;
	METALLIC = 0.12;
}
"""

var arena: Node3D
var _wb_noise: NoiseTexture2D
## 近相机那座断柱的两级方形础石中心：供柱础特写镜头对准
var leiyu_plinth_pos := Vector3.ZERO

# 夜景楼宇幕墙：世界坐标切窗格。成排成列的窗洞 + 层间横线 + 竖向分格，
# 整层亮/整层暗与局部亮窗叠加，最后用 Fresnel 边缘光把楼体从夜空里分出来。
const WINDOW_CODE := """
shader_type spatial;
uniform vec3 wall_col : source_color = vec3(0.035, 0.045, 0.065);
uniform vec3 warm_col : source_color = vec3(1.0, 0.72, 0.40);
uniform vec3 cool_col : source_color = vec3(0.52, 0.70, 1.0);
uniform vec3 rim_col : source_color = vec3(0.45, 0.62, 0.88);
uniform float cell_w = 26.0;
uniform float cell_h = 34.0;
uniform float lit_ratio = 0.5;
uniform float energy = 2.6;
uniform float floor_band = 0.30;   // 每层下部墙裙（层间带）占格高比例
uniform float mull = 0.10;         // 窗洞两侧竖梃占格宽比例
uniform float rim_strength = 0.55;
varying vec3 wpos;
varying vec3 wnrm;
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
void vertex() {
	vec4 w = MODEL_MATRIX * vec4(VERTEX, 1.0);
	wpos = w.xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wnrm);
	vec2 pl = wpos.xz;
	if (abs(n.y) < 0.55) {
		pl = (abs(n.x) > abs(n.z)) ? vec2(wpos.z, wpos.y) : vec2(wpos.x, wpos.y);
	}
	vec2 g = vec2(pl.x / cell_w, pl.y / cell_h);
	vec2 f = fract(g);
	vec2 id = floor(g);
	// 窗洞：左右留竖梃、下部留层间墙裙，形成整齐的窗格阵列
	float wx = smoothstep(mull, mull + 0.05, f.x) * (1.0 - smoothstep(1.0 - mull - 0.05, 1.0 - mull, f.x));
	float wy = smoothstep(floor_band, floor_band + 0.06, f.y) * (1.0 - smoothstep(0.94, 0.99, f.y));
	float win = wx * wy;
	// 整层亮暗：一部分楼层整层亮、一部分整层暗，再叠单窗随机与局部亮窗
	float fl = hash12(vec2(id.y * 3.17, 7.3));
	float floor_all = step(0.74, fl);      // 约 26% 整层亮
	float floor_dark = step(fl, 0.24);     // 约 24% 整层暗
	float ind = step(1.0 - lit_ratio, hash12(id));
	float on = ind;
	if (floor_all > 0.5) { on = 1.0; }
	if (floor_dark > 0.5) { on = 0.0; }
	// 竖向分区：某些列组整体偏暗，楼体出现明暗分区而不是均匀点阵
	float zone = step(0.30, hash12(vec2(floor(id.x / 4.0), 2.0)));
	on *= mix(0.35, 1.0, zone);
	float warm = step(0.58, hash12(id + vec2(17.0, 3.0)));
	vec3 lc = mix(cool_col, warm_col, warm);
	// 楼层亮度不一：越靠上越亮一点，避免整栋一个亮度
	float fb = mix(0.55, 1.0, hash12(vec2(id.y, 1.7)));
	// 墙体底色：层间带略亮（楼层横线），竖梃压暗（竖向分格）
	vec3 c = wall_col;
	c = mix(c, wall_col * 1.75, (1.0 - smoothstep(0.0, 0.10, f.y)) * step(f.y, floor_band));
	c = mix(c, wall_col * 0.55, 1.0 - smoothstep(0.02, 0.06, min(f.x, 1.0 - f.x)));
	c = mix(c, lc * 0.22, win);
	if (abs(n.y) > 0.55) { c = wall_col * 0.70; win = 0.0; on = 0.0; }
	// 轮廓边缘光：让楼体从夜空里分离
	float fres = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = c;
	EMISSION = lc * win * on * energy * fb + rim_col * fres * rim_strength;
	ROUGHNESS = mix(0.66, 0.16, win);
	METALLIC = mix(0.06, 0.42, win);
	SPECULAR = 0.5;
}
"""

# 湿地面倒影条：躺在地面的加色光带，模拟灯笼在积水里的拉长倒影
const WET_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
void fragment() {
	vec2 uv = UV;
	float edge = smoothstep(0.0, 0.22, uv.x) * smoothstep(1.0, 0.78, uv.x);
	float fade = smoothstep(0.0, 0.30, uv.y) * smoothstep(1.0, 0.55, uv.y);
	float rip = 0.70 + 0.30 * sin(uv.y * 26.0 + TIME * 2.4);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * edge * fade * rip;
}
"""

# 楼体倒影：竖向拉长的楼影，边缘发虚、被横向波纹打碎，越往远端越淡。
# 不做成一条直光带，而是像湿地面/水面上的灯窗倒影。
const REFL_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform float seed = 0.0;
void fragment() {
	vec2 uv = UV;
	float wob = 0.05 * sin(uv.y * 9.0 + seed * 5.1 + TIME * 1.2);
	float edge = smoothstep(0.0, 0.30 + wob, uv.x) * smoothstep(1.0, 0.70 - wob, uv.x);
	float tail = smoothstep(0.0, 0.06, uv.y) * pow(1.0 - uv.y, 1.5);
	float rip = 0.5 + 0.5 * sin(uv.y * 32.0 + seed * 6.28 + TIME * 2.1);
	rip *= 0.75 + 0.25 * sin(uv.y * 71.0 - seed * 2.3 + TIME * 1.4);
	float band = smoothstep(0.28, 0.92, rip);
	float stripe = 0.75 + 0.25 * sin(uv.x * 46.0 + seed * 9.0);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * edge * tail * mix(0.42, 1.0, band) * stripe;
}
"""

# 威尼斯建筑倒影：按该楼真实宽度与开间数对齐，竖向分三段（水线/墙身+拱窗暗孔/红瓦顶）
const REFL_BLDG_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec3 wall_col : source_color = vec3(0.86, 0.80, 0.68);
uniform vec3 roof_col : source_color = vec3(0.88, 0.42, 0.26);
uniform vec3 win_col : source_color = vec3(0.04, 0.05, 0.07);
uniform float bays = 4.0;
uniform float seed = 0.0;
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
void fragment() {
	vec2 uv = UV;
	float wob = 0.02 * sin(uv.y * 6.0 + seed * 4.0 + TIME * 1.0);
	float edge = smoothstep(0.0, 0.05 + wob, uv.x) * smoothstep(1.0, 0.95 - wob, uv.x);
	// 竖向三段：下(基座/水线) 中(墙身 + 拱窗暗孔) 上(红瓦顶)
	float roof_band = smoothstep(0.02, 0.06, uv.y) * (1.0 - smoothstep(0.12, 0.18, uv.y));
	float base_band = smoothstep(0.55, 0.75, uv.y);
	float bx = fract(uv.x * bays);
	float hole_w = 0.34 + 0.14 * hash12(vec2(floor(uv.x * bays), 3.0) + seed);
	float bayhole = step(abs(bx - 0.5), hole_w) * step(0.18, uv.y) * step(uv.y, 0.60);
	vec3 wall = wall_col * (0.82 + 0.30 * hash12(vec2(floor(uv.x * bays), floor(uv.y * 6.0)) + seed));
	vec3 col = wall;
	col = mix(col, win_col, bayhole * 0.97);
	col = mix(col, roof_col * 1.15, roof_band);
	col = mix(col, wall_col * 0.28, base_band);
	// 横向波纹打碎（断开竖直条带）
	float rip = 0.5 + 0.5 * sin(uv.y * 34.0 + seed * 6.28 + TIME * 1.6);
	rip *= 0.6 + 0.4 * sin(uv.y * 79.0 + seed * 2.0 + TIME * 1.1);
	float breakb = smoothstep(0.15, 0.92, rip);
	float fade = pow(clamp(1.0 - uv.y, 0.0, 1.0), 0.6);
	ALBEDO = col * mix(vec3(1.0), tint.rgb, 0.35);
	ALPHA = tint.a * edge * mix(0.42, 1.0, breakb) * (fade * 0.7 + roof_band * 0.6);
}
"""

# 威尼斯临水立面：灰泥墙面 + 楼层腰线 + 拱窗 + 石框 + 百叶 + 暖窗光。
# 用世界坐标切分，整排房子共享同一套韵律；体块/阳台/屋顶/水门由几何件补出。
const FACADE_CODE := """
shader_type spatial;
uniform vec3 plaster_col : source_color = vec3(0.82, 0.78, 0.70);
uniform vec3 stone_col : source_color = vec3(0.92, 0.90, 0.84);
uniform vec3 glass_col : source_color = vec3(0.07, 0.09, 0.11);
uniform vec3 shutter_col : source_color = vec3(0.20, 0.32, 0.26);
uniform vec3 warm_glow : source_color = vec3(1.0, 0.72, 0.42);
uniform float floor_h = 300.0;
uniform float win_step = 440.0;
uniform float win_hw = 92.0;
uniform float win_h = 132.0;
uniform float sill_y = 240.0;
uniform float glow_amt = 0.30;
uniform float seed = 0.0;
varying vec3 wpos;
varying vec3 wnrm;
float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wnrm);
	float flatmask = step(0.7, abs(n.y));
	vec2 f = (abs(n.x) > abs(n.z)) ? vec2(wpos.z, wpos.y) : vec2(wpos.x, wpos.y);
	float fy = f.y - sill_y;
	float fi = floor(fy / floor_h);
	float cy = fy - fi * floor_h;
	float cx = mod(f.x + win_step * 0.5, win_step) - win_step * 0.5;
	float valid = step(sill_y, f.y);
	// 灰泥墙面：粗细两层斑驳 + 竖向水渍 + 层间边缘积污
	float g1 = hash12(floor(f * 0.015) + seed);
	float g2 = hash12(floor(f * 0.06) + seed * 3.7);
	vec3 col = plaster_col * (0.86 + 0.18 * g1 + 0.08 * g2);
	float ws = hash12(vec2(floor(f.x / 20.0), 2.0 + seed));
	col = mix(col, col * 0.74, smoothstep(0.68, 1.0, ws) * 0.55);
	float edge_dirt = smoothstep(34.0, 0.0, cy) + smoothstep(floor_h - 34.0, floor_h, cy);
	col *= 1.0 - 0.20 * clamp(edge_dirt, 0.0, 1.0);
	// 楼层腰线（白石）：逐开间/逐层断开，不做一条到底的通线
	float band = step(cy, 16.0);
	band *= step(0.30, hash12(vec2(floor((f.x + win_step * 0.5) / win_step), fi) + seed * 1.7));
	// 拱窗（矩形 + 真半圆券）与多层石框 / 卷边 / 窗台 / 滴水
	float y0 = floor_h * 0.24;
	float y1 = y0 + win_h;
	float arch_c = distance(vec2(cx, cy), vec2(0.0, y1));
	float win_open = max(step(abs(cx), win_hw) * step(y0, cy) * step(cy, y1),
		step(y1, cy) * step(arch_c, win_hw));
	float fr1 = max(step(abs(cx), win_hw + 20.0) * step(y0 - 20.0, cy) * step(cy, y1),
		step(y1, cy) * step(arch_c, win_hw + 20.0));
	float fr2 = max(step(abs(cx), win_hw + 30.0) * step(y0 - 30.0, cy) * step(cy, y1),
		step(y1, cy) * step(arch_c, win_hw + 30.0));
	float frame = max(fr1 - win_open, 0.0);
	float volute = max(fr2 - fr1, 0.0);
	float vous = step(y1 + 3.0, cy) * step(arch_c, win_hw + 20.0)
		* step(0.72, abs(fract(atan(cx, cy - y1) * 5.0 + 0.5) * 2.0 - 1.0));
	float sill = step(y0 - 24.0, cy) * step(cy, y0 - 2.0) * step(abs(cx), win_hw + 28.0);
	float drip = step(y0 - 32.0, cy) * step(cy, y0 - 25.0) * step(abs(cx), win_hw + 26.0);
	// 百叶：横向叶片（亮叶 + 暗缝）+ 靠窗微开暗缝
	float sh = step(win_hw + 30.0, abs(cx)) * step(abs(cx), win_hw + 120.0) * step(y0 - 16.0, cy) * step(cy, y1 + 34.0);
	float leaf = fract(cy / 16.0);
	float louver = mix(0.26, 1.0, smoothstep(0.06, 0.52, leaf) * smoothstep(1.0, 0.58, leaf));
	vec3 shr = shutter_col * louver;
	float slit = step(win_hw + 30.0, abs(cx)) * step(abs(cx), win_hw + 44.0);
	shr = mix(shr, vec3(0.015, 0.015, 0.02), slit * 0.85);
	// 首层基座：压深一档石裙
	float plinth = (1.0 - valid) * step(0.0, f.y);
	col = mix(col, stone_col * 0.66, plinth);
	// 逐窗/逐层亮灯
	float lit = step(0.74, hash12(vec2(floor(f.x / win_step), fi) + seed * 2.0));
	float floor_lit = step(0.60, hash12(vec2(fi, 7.0) + seed));
	float glow = win_open * max(lit, floor_lit * 0.6) * glow_amt;
	// 组合：卷边→石框→券石缝→窗台→滴水→百叶→玻璃
	col = mix(col, stone_col * 0.70, volute * valid);
	col = mix(col, stone_col, frame * valid);
	col = mix(col, stone_col * 0.62, vous * frame * valid);
	col = mix(col, stone_col * 0.92, sill * valid);
	col = mix(col, stone_col * 0.50, drip * valid);
	col = mix(col, shr, sh * valid);
	col = mix(col, glass_col, win_open * valid);
	col = mix(col, plaster_col * 0.50, flatmask);
	ALBEDO = col;
	EMISSION = warm_glow * glow * (1.0 - flatmask) * 0.7;
	ROUGHNESS = mix(0.94, 0.20, win_open * valid);
	METALLIC = mix(0.0, 0.16, win_open * valid);
	SPECULAR = 0.5;
}
"""

var theme_id := "cozy"
var th: Dictionary = {}
var grow := 1.0

var _t := 0.0
var _spin: Array = []      # {n, axis, s}
var _bob: Array = []       # {n, y, f, a, p}
var _drift: Array = []     # {n, v, lim, axis}
var _rise: Array = []      # {n, s, top, bot}
var _orbit: Array = []     # {n, r, a, s, y, b, bp}
var _pulse: Array = []     # {n, base, amp, f, p}
var _sway: Array = []      # {n, f, a, p, axis} 摆动（摆锤 / 吊灯）
var _near_cull: Array = [] # {n, d} 距相机近于 d 时隐藏（近景遮挡剔除）
## （雷域悬浮石冠已移除） / 近侧升空

# 雨：MultiMesh 一次绘制整片雨丝，逐帧只改实例变换
var _rain_mm: MultiMeshInstance3D
var _rain_drops: Array = []
var _rain_top := 1600.0
## 雨丝统一倾斜角：细长条统一斜向，避免近处像一根竖直白杆
var _rain_basis := Basis(Vector3(0, 0, 1), deg_to_rad(9.0))


func _ready() -> void:
	name = "World"


func build(a: Node3D, id: String, board_scale: float) -> void:
	arena = a
	theme_id = id
	th = arena.THEMES.get(id, {})
	grow = maxf(board_scale, 0.001)
	match id:
		"dusk": _dusk()
		"frost": _frost()
		"ember": _ember()
		"jade": _jade()
		"void": _void()
		"dune": _dune()
		"clock": _clock()
		"suzhou": _suzhou()
		"taihe": _taihe()
		"pingyao": _pingyao()
		"lujiazui": _lujiazui()
		"venice": _venice()
		"iceland": _iceland()
		"camp": _camp()
		"leiyu": _leiyu()
		_: _cozy()


func _process(delta: float) -> void:
	_t += delta
	for d in _spin:
		var n: Node3D = d["n"]
		if not is_instance_valid(n):
			continue
		if String(d["axis"]) == "z":
			n.rotation.z += delta * float(d["s"])
		elif String(d["axis"]) == "x":
			n.rotation.x += delta * float(d["s"])
		else:
			n.rotation.y += delta * float(d["s"])
	for b in _bob:
		var bn: Node3D = b["n"]
		if is_instance_valid(bn):
			bn.position.y = float(b["y"]) + sin(_t * float(b["f"]) + float(b["p"])) * float(b["a"])
	for dr in _drift:
		var dn: Node3D = dr["n"]
		if not is_instance_valid(dn):
			continue
		var v: Vector3 = dr["v"]
		dn.position += v * delta
		var lim: Vector3 = dr["lim"]
		if lim.x > 0.0 and absf(dn.position.x) > lim.x:
			dn.position.x = -signf(dn.position.x) * lim.x
		if lim.z > 0.0 and absf(dn.position.z) > lim.z:
			dn.position.z = -signf(dn.position.z) * lim.z
	for r in _rise:
		var rn: Node3D = r["n"]
		if not is_instance_valid(rn):
			continue
		rn.position.y += delta * float(r["s"])
		if rn.position.y > float(r["top"]):
			rn.position.y = float(r["bot"])
	for o in _orbit:
		var on: Node3D = o["n"]
		if not is_instance_valid(on):
			continue
		var ang := float(o["a"]) + _t * float(o["s"])
		on.position.x = cos(ang) * float(o["r"])
		on.position.z = sin(ang) * float(o["r"])
		on.position.y = float(o["y"]) + sin(_t * float(o["b"]) + float(o["bp"])) * 40.0
	for p in _pulse:
		var pn: Node3D = p["n"]
		if is_instance_valid(pn):
			var s: float = float(p["base"]) + sin(_t * float(p["f"]) + float(p["p"])) * float(p["amp"])
			pn.scale = Vector3(s, s, s)
	for w in _sway:
		var wn: Node3D = w["n"]
		if is_instance_valid(wn):
			var ang: float = sin(_t * float(w["f"]) + float(w["p"])) * float(w["a"])
			if String(w["axis"]) == "x":
				wn.rotation.x = ang
			else:
				wn.rotation.z = ang
	if _rain_mm != null and is_instance_valid(_rain_mm):
		var mm := _rain_mm.multimesh
		for i in _rain_drops.size():
			var d: Dictionary = _rain_drops[i]
			var pos: Vector3 = d["p"]
			pos.y -= delta * float(d["s"])
			pos.x += delta * float(d["w"])
			if pos.y < GY + 2.0:
				pos.y = _rain_top
			d["p"] = pos
			mm.set_instance_transform(i, Transform3D(_rain_basis, pos))
	# 近景遮挡剔除：低机位时贴近镜头的大叶团/内壁背面会糊住棋盘，按到相机的距离整块隐藏。
	# 只登记到青玉/钟表两个主题，其他主题的 _near_cull 为空，不产生额外开销。
	if not _near_cull.is_empty():
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			var cp := cam.global_position
			for e in _near_cull:
				var cn: Node3D = e["n"]
				if is_instance_valid(cn):
					cn.visible = cp.distance_to(cn.global_position) >= float(e["d"])


## 登记近景剔除：n 与相机的距离小于 d 时整块隐藏
func _cull_near(n: Node3D, d: float) -> void:
	if n != null:
		_near_cull.append({"n": n, "d": d})


# ---------------------------------------------------------------- 通用工具

func _mat(c: Color, rough := 1.0, metal := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _glow(c: Color, e := 1.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.45
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


func _alpha(c: Color, a := 0.3, additive := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, a)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.set_meta("no_shadow", true)
	return m


func _shader_mat(code: String, params := {}) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


## 写实材质：真实贴图 + 程序化法线 + 三平面映射，避免纯色块
func _tex_mat(path: String, uv: float, tint: Color, rough: float, metal := 0.0, nscale := 0.55,
		tri := true, normal_path := "", rough_path := "") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if ResourceLoader.exists(path):
		m.albedo_texture = load(path)
	m.albedo_color = tint
	m.roughness = rough
	m.metallic = metal
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.normal_enabled = true
	if normal_path != "" and ResourceLoader.exists(normal_path):
		m.normal_texture = load(normal_path)
		m.normal_scale = nscale
	else:
		m.normal_texture = _tex_normal()
		m.normal_scale = nscale
	if rough_path != "" and ResourceLoader.exists(rough_path):
		m.roughness_texture = load(rough_path)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	if tri:
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(uv, uv, uv)
	else:
		m.uv1_scale = Vector3(uv, uv, 1.0)
	return m


func _tex_normal() -> Texture2D:
	if _wb_noise == null:
		var n := NoiseTexture2D.new()
		var f := FastNoiseLite.new()
		f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		f.frequency = 0.06
		f.fractal_octaves = 4
		n.noise = f
		n.width = 256
		n.height = 256
		n.seamless = true
		n.as_normal_map = true
		n.bump_strength = 2.4
		_wb_noise = n
	return _wb_noise


func _roof_mat(color: Color, ridges := 34.0, depth := 0.6) -> ShaderMaterial:
	return _shader_mat(ROOF_CODE, {"base_color": color, "ridges": ridges, "ridge_depth": depth})


func _gold_roof_mat(color: Color, ridges := 26.0) -> ShaderMaterial:
	return _shader_mat(GOLD_ROOF_CODE, {"base_color": color, "ridges": ridges, "courses": 7.0})


func _lattice_mat(base: Color, bar: Color, cols := 4.0, rows := 7.0) -> ShaderMaterial:
	return _shader_mat(LATTICE_CODE, {"base_color": base, "bar_color": bar, "cols": cols, "rows": rows})


## 夜景幕墙材质：世界坐标窗格 + 随机亮灯，冷暖两色，远看是一栋栋有点灯的高楼
func _window_mat(wall: Color, warm: Color, cool: Color, cw: float, ch: float,
		lit := 0.5, energy := 2.6) -> ShaderMaterial:
	return _shader_mat(WINDOW_CODE, {
		"wall_col": wall, "warm_col": warm, "cool_col": cool,
		"cell_w": cw, "cell_h": ch, "lit_ratio": lit, "energy": energy,
	})


func _card_mat(tex_path: String, tint: Color, quad_h: float, wind := 0.4) -> ShaderMaterial:
	var mat := _shader_mat(CARD_CODE, {"tint": Color(tint.r, tint.g, tint.b, 1.0), "wind_amp": wind, "quad_h": quad_h})
	if ResourceLoader.exists(tex_path):
		mat.set_shader_parameter("albedo_tex", load(tex_path))
	return mat


## 叶簇：小卡片按球形随机分布，单叶接近真实尺度，有 alpha 与背光
func _leaf_cluster(center: Vector3, spread: float, ymin: float, ymax: float, count: int,
		wmin: float, wmax: float, mat: Material, rng: RandomNumberGenerator) -> void:
	for i in count:
		var w := rng.randf_range(wmin, wmax)
		var h := w * rng.randf_range(0.95, 1.35)
		var ang := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * spread
		var at := center + Vector3(cos(ang) * rr, rng.randf_range(ymin, ymax), sin(ang) * rr)
		var yaw := rng.randf() * PI
		# 交叉两张卡片，任何角度都有叶面，不会只剩竖条
		for k in 2:
			var q := QuadMesh.new()
			q.size = Vector2(w, h)
			var mi := MeshInstance3D.new()
			mi.mesh = q
			mi.material_override = mat
			mi.position = at
			mi.rotation.y = yaw + float(k) * PI * 0.5
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)


## 树：树干 + 内深外浅两层小叶簇。卡片尺寸按冠幅比例收小，簇间留缝能看到后面
func _card_tree(pos: Vector3, h: float, tex_path: String, tint: Color, rng: RandomNumberGenerator, trunk_h := 0.4) -> void:
	var th2 := h * trunk_h
	_cyl(8.0, 18.0, th2, pos + Vector3(0, th2 * 0.5, 0), _mat(Color("4A3524"), 0.96), 6)
	var crown := pos + Vector3(0, th2, 0)
	var card_h := h * 0.10
	var mat_d := _card_mat(tex_path, tint.darkened(0.2), card_h, 0.3)
	var mat_l := _card_mat(tex_path, tint, card_h, 0.45)
	_leaf_cluster(crown, h * 0.22, h * 0.16, h * 0.50, 22, card_h * 0.55, card_h * 0.95, mat_d, rng)
	_leaf_cluster(crown, h * 0.28, h * 0.30, h * 0.66, 26, card_h * 0.50, card_h * 0.90, mat_l, rng)


## 夜景体积树：实体树干 + 几个错开的扁球树冠。夜间靠球体轮廓、边缘光（rim）与灯下体积读，
## 不用黑杆加随机点状卡片，避免看成枯枝。
func _night_tree(pos: Vector3, h: float, rng: RandomNumberGenerator, leaf_mat: Material) -> void:
	var trunk_h := h * 0.44
	var tr := maxf(h * 0.022, 2.5)
	var trunk := _cyl(tr * 0.5, tr, trunk_h, pos + Vector3(0, trunk_h * 0.5, 0),
		_mat(Color("2A2118"), 0.94), 8)
	_no_shadow(trunk)
	# 三根主枝从主干上部斜出，枝梢伸到树冠外，读得出分叉
	var fork := pos + Vector3(0, trunk_h * 0.80, 0)
	var tips := [
		pos + Vector3(-h * 0.20, trunk_h + h * 0.10, h * 0.10),
		pos + Vector3(h * 0.21, trunk_h + h * 0.06, -h * 0.06),
		pos + Vector3(h * 0.02, trunk_h + h * 0.20, h * 0.16),
	]
	for tp in tips:
		_no_shadow(_beam(fork, tp, tr * 0.4, _mat(Color("2A2118"), 0.94), 6))
	# 树冠：5 块小团块拉开、块间留缝，不再糊成一个西兰花
	var crown := pos + Vector3(0, trunk_h, 0)
	var leaf2 := leaf_mat.duplicate() as StandardMaterial3D
	leaf2.albedo_color = (leaf_mat as StandardMaterial3D).albedo_color.lightened(0.06)
	var lumps := [
		[Vector3(-0.27, 0.10, 0.14), 0.165, Vector3(1.20, 0.74, 1.05)],
		[Vector3(0.28, 0.08, -0.10), 0.150, Vector3(1.10, 0.66, 1.15)],
		[Vector3(0.00, 0.28, -0.03), 0.145, Vector3(1.05, 0.80, 1.00)],
		[Vector3(-0.13, 0.22, -0.24), 0.115, Vector3(1.00, 0.62, 1.10)],
		[Vector3(0.15, 0.26, 0.21), 0.110, Vector3(1.00, 0.66, 1.00)],
	]
	for k in lumps.size():
		var off: Vector3 = lumps[k][0]
		var rr: float = h * float(lumps[k][1])
		var sc: Vector3 = lumps[k][2]
		var sm := SphereMesh.new()
		sm.radius = rr
		sm.height = rr * 2.0
		sm.radial_segments = 10
		sm.rings = 6
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.material_override = leaf2 if (k % 2 == 1) else leaf_mat
		mi.position = crown + off
		mi.scale = sc * rng.randf_range(0.9, 1.15)
		mi.rotation = Vector3(rng.randf_range(-0.6, 0.6), rng.randf() * TAU, rng.randf_range(-0.6, 0.6))
		_no_shadow(mi)
		add_child(mi)
	# 叶簇卡片铺满外缘：剪影毛糙、边缘不规则，靠天空衬出锯齿状轮廓
	var leafcard := _card_mat("res://assets/textures/tree01a.png", Color("1B3626"), h * 0.09, 0.3)
	for k in lumps.size():
		var off1: Vector3 = lumps[k][0]
		var rr1: float = h * float(lumps[k][1])
		_leaf_cluster(crown + off1, rr1 * 1.45, -rr1 * 0.7, rr1 * 0.7, 12,
			h * 0.06, h * 0.105, leafcard, rng)


## 有退台与顶部造型的塔楼：主体 + 收分/设备层 + 灯冠/天线，天际线不再一排齐头。
## pos 是塔基中心（地面），w/d/h 是体量，mat 是幕墙材质。
func _tower(pos: Vector3, w: float, d: float, h: float, mat: Material,
		rng: RandomNumberGenerator, crown := true) -> void:
	var two_tier := rng.randf() < (0.55 if h > 1500.0 else 0.30)
	if two_tier:
		# 两级退台：下段粗、上段细，腰线处压一道深色收边
		var h1 := h * rng.randf_range(0.60, 0.78)
		_no_shadow(_box(Vector3(w, h1, d), pos + Vector3(0, h1 * 0.5, 0), mat))
		var w2 := w * rng.randf_range(0.62, 0.80)
		var d2 := d * rng.randf_range(0.62, 0.80)
		var h2 := h - h1
		_no_shadow(_box(Vector3(w2, h2, d2), pos + Vector3(0, h1 + h2 * 0.5, 0), mat))
		_no_shadow(_box(Vector3(w * 1.02, 14.0, d * 1.02),
			pos + Vector3(0, h1, 0), _mat(Color("14181F"), 0.72)))
		if crown:
			_no_shadow(_box(Vector3(w2 * 0.62, 10.0, d2 * 0.62),
				pos + Vector3(0, h + 5.0, 0), _glow(Color("8FD8FF"), 0.85)))
	else:
		# 单段 + 顶部设备层 + 天线
		_no_shadow(_box(Vector3(w, h, d), pos + Vector3(0, h * 0.5, 0), mat))
		var cw := w * rng.randf_range(0.48, 0.74)
		var cd := d * rng.randf_range(0.48, 0.74)
		var chh := rng.randf_range(18.0, 56.0)
		_no_shadow(_box(Vector3(cw, chh, cd), pos + Vector3(0, h + chh * 0.5, 0),
			_mat(Color("151920"), 0.62)))
		if rng.randf() < 0.6:
			_no_shadow(_cyl(3.5, 6.0, rng.randf_range(60.0, 170.0),
				pos + Vector3(0, h + chh + 70.0, 0), _mat(Color("2A3038"), 0.5, 0.6), 6))
		if crown:
			_no_shadow(_box(Vector3(cw * 1.06, 6.0, cd * 1.06),
				pos + Vector3(0, h + chh + 3.0, 0), _glow(Color("8FD8FF"), 0.75)))


## 上海中心：真正的螺旋扭转锥体。圆角方形截面沿高度连续旋转 + 收分，生成整块网格，
## 外轮廓是一圈圈错开的棱面，一眼能看出螺旋上升，而不是直筒叠块。
func _twisted_tower(pos: Vector3, h: float, r0: float, r1: float, twist_deg: float,
		rings: int, sides: int, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring_pts: Array = []
	for i in rings + 1:
		var t := float(i) / float(rings)
		var rr := lerpf(r0, r1, pow(t, 0.85))
		var ang := deg_to_rad(twist_deg) * t
		var ca := cos(ang)
		var sa := sin(ang)
		var row: Array = []
		for s in sides:
			var a := TAU * float(s) / float(sides)
			var cx := cos(a)
			var sx := sin(a)
			# 圆角方形（超椭圆 n=4）：扭转时棱面才读得出来
			var kk := pow(pow(absf(cx), 4.0) + pow(absf(sx), 4.0), -0.25)
			var px := cx * kk * rr
			var pz := sx * kk * rr
			row.append(Vector3(px * ca - pz * sa, h * t, px * sa + pz * ca))
		ring_pts.append(row)
	for i in rings:
		for s in sides:
			var s2 := (s + 1) % sides
			var a0: Vector3 = ring_pts[i][s]
			var a1: Vector3 = ring_pts[i][s2]
			var b0: Vector3 = ring_pts[i + 1][s]
			var b1: Vector3 = ring_pts[i + 1][s2]
			st.add_vertex(a0)
			st.add_vertex(b0)
			st.add_vertex(a1)
			st.add_vertex(a1)
			st.add_vertex(b0)
			st.add_vertex(b1)
	# 顶盖
	var top_c := Vector3(0.0, h, 0.0)
	for s in sides:
		var s2 := (s + 1) % sides
		var t0: Vector3 = ring_pts[rings][s]
		var t1: Vector3 = ring_pts[rings][s2]
		st.add_vertex(top_c)
		st.add_vertex(t1)
		st.add_vertex(t0)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


## 远山高度图：宽度 = 周向采样，R = 山脊高度（0=山脚，1=墙顶）。
## 全部用整数倍频正弦，首尾闭合，环带没有接缝；尖齿把圆丘压成山峰。
func _ridge_heights(w: int, seed_v: int, freq: float) -> ImageTexture:
	var img := Image.create(w, 1, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var base := rng.randf_range(0.30, 0.40)
	var amp := rng.randf_range(0.09, 0.13)
	var phase := rng.randf() * TAU
	var fq := maxf(1.0, roundf(freq))
	var envf := maxf(1.0, roundf(fq * 0.25))
	for x in w:
		var t := float(x) / float(w)
		var v := base
		# 频率被低频项调制：峰距时宽时窄，不再是等距尖三角
		var fmod := 1.0 + 0.28 * sin(t * TAU * envf + phase * 0.7)
		v += sin(t * TAU * fq * fmod + phase) * amp
		v += sin(t * TAU * fq * 2.0 + phase * 1.7) * amp * 0.62
		v += sin(t * TAU * fq * 3.0 + phase * 0.6) * amp * 0.34
		v += sin(t * TAU * fq * 7.0 + phase * 2.2) * amp * 0.13
		# 尖峰：|sin| 的高次方压出山尖，局部宽度随噪声变化
		var spike := pow(absf(sin(t * TAU * fq * 2.0 + phase * 2.9 + 0.5 * sin(t * TAU * envf))), 3.0)
		v += (spike - 0.30) * amp * 1.35
		# 高频碎齿：小尺度参差，远看仍是锯齿山脊
		var tooth := absf(sin(t * TAU * fq * 11.0 + phase * 4.1))
		v += (tooth - 0.5) * amp * 0.22
		# 崩塌缺口：偶尔切掉一角，山脊出现断崖与豁口
		var cut := smoothstep(0.72, 0.94, absf(sin(t * TAU * fq * 5.0 + phase * 3.3)))
		v -= cut * amp * 0.55
		# 低频山系起伏：有的方向是高雪山，有的是低垭口
		var env := 0.62 + 0.52 * sin(t * TAU * envf + phase * 0.5)
		env += 0.14 * sin(t * TAU * envf * 2.0 + phase * 1.3)
		v *= env
		img.set_pixel(x, 0, Color(clampf(v, 0.06, 0.95), 0.0, 0.0, 1.0))
	return ImageTexture.create_from_image(img)


## 远山脊环：自定义网格，UV 可控（顶部 v=0 透明天、底部 v=1 山体）；
## 配合 LEIYU_RIDGE_CODE 做「近暗远亮 + 峰脊亮边 + 山脚霾」的分层远景。
func _ridge_ring(radius: float, height: float, color: Color, seed_v: int, freq: float,
		crest := 0.30, haze := 0.20, snow := 0.0, atm := 0.05) -> void:
	var segs := 192
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var b0 := Vector3(cos(a0) * radius, GY, sin(a0) * radius)
		var b1 := Vector3(cos(a1) * radius, GY, sin(a1) * radius)
		var t0 := b0 + Vector3(0.0, height, 0.0)
		var t1 := b1 + Vector3(0.0, height, 0.0)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(t0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(t1)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(b0)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(t1)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(b1)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _shader_mat(LEIYU_RIDGE_CODE, {
		"ridge_h": _ridge_heights(1024, seed_v, freq),
		"layer_col": color,
		"crest_col": color.lightened(0.34),
		"haze_col": Color("C2E2E8"),
		"snow_col": Color("DDF0F5"),
		"base_y": GY,
		"height": height,
		"crest": crest,
		"haze_amt": haze,
		"snow_amt": snow,
		"atm": atm,
		"seed": float(seed_v % 97),
	})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 竹竿唯一参数来源：所有竹丛都从这里取值
const BAMBOO_R_MIN := 0.7
const BAMBOO_R_MAX := 1.7
const BAMBOO_SEGS := 10
const BAMBOO_CULMS_MIN := 14
const BAMBOO_CULMS_MAX := 19


## 竹丛：细竹竿 + 竹节 + 枝叶。竿半径 0.7-1.7（约为棋子宽度的 1/60），
## 一丛 14-19 根，粗细/高矮/位置都有变化；竹青偏灰，阴天下不会黑成铁柱。
func _bamboo_clump(pos: Vector3, h: float, tex_path: String, tint: Color, rng: RandomNumberGenerator) -> void:
	var culm_mat := _mat(Color("87A66A"), 0.88)
	culm_mat.emission_enabled = true
	culm_mat.emission = Color("22301A")
	culm_mat.emission_energy_multiplier = 0.22
	var node_mat := _mat(Color("AFC08C"), 0.82)
	var leaf_mat := _card_mat(tex_path, tint, 30.0, 0.3)
	var tallest := 0.0
	for i in rng.randi_range(BAMBOO_CULMS_MIN, BAMBOO_CULMS_MAX):
		var ba := rng.randf() * TAU
		# 平方根分布：中间密、外圈疏，成丛而不是几根孤杆散着
		var br := sqrt(rng.randf()) * 38.0
		var bh := h * rng.randf_range(0.62, 1.18)
		tallest = maxf(tallest, bh)
		var bp := pos + Vector3(cos(ba) * br, 0, sin(ba) * br)
		var rr := rng.randf_range(BAMBOO_R_MIN, BAMBOO_R_MAX)
		# 10 段圆柱，避免 5 段低模在侧光下出现一条硬黑边
		_cyl(rr * 0.78, rr, bh, bp + Vector3(0, bh * 0.5, 0), culm_mat, BAMBOO_SEGS)
		# 竹节：只在高竿上做 3 道浅色细环，竿身有节而不是一根纯色棍
		if bh > h * 0.86:
			for kk in 3:
				var ky := bh * (0.28 + 0.26 * float(kk))
				_cyl(rr * 1.10, rr * 1.10, 2.6, bp + Vector3(0, ky, 0), node_mat, BAMBOO_SEGS)
		for l in 2:
			_leaf_cluster(bp + Vector3(0, bh * rng.randf_range(0.48, 0.95), 0), 34.0, -20.0, 24.0, 6,
				16.0, 30.0, leaf_mat, rng)
	# 顶部叶冠，压住竹竿的竖条感
	_leaf_cluster(pos + Vector3(0, tallest * 0.94, 0), 52.0, -30.0, 30.0, 16, 18.0, 34.0, leaf_mat, rng)


func _box(size: Vector3, pos: Vector3, mat: Material, yaw := 0.0) -> MeshInstance3D:
	return arena._add_box(self, size, pos, mat, yaw)


## 牌坊专用：挂到独立父节点并写入构件类型，便于建成后按组清点实体
func _pf_add(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, yaw: float, kind: String) -> MeshInstance3D:
	var mi: MeshInstance3D = arena._add_box(parent, size, pos, mat, yaw)
	mi.set_meta("pf_kind", kind)
	return mi


## 牌坊实体自检：按构件类型统计 mesh 数与世界包围盒，输出到日志
func _audit_paifang(root: Node3D) -> void:
	var stats: Dictionary = {}
	var order: Array = []
	for c in root.get_children():
		var kind := String(c.get_meta("pf_kind", "decor"))
		var box := AABB()
		var meshes := 0
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			box = mi.global_transform * mi.get_aabb()
			meshes = 1
		elif c is Node3D:
			var first := true
			for ch in c.get_children():
				if ch is MeshInstance3D:
					var cm := ch as MeshInstance3D
					var cb: AABB = cm.global_transform * cm.get_aabb()
					box = cb if first else box.merge(cb)
					first = false
					meshes += 1
		if meshes == 0:
			continue
		if not stats.has(kind):
			stats[kind] = {"groups": 0, "meshes": 0, "box": box}
			order.append(kind)
		var st: Dictionary = stats[kind]
		st["groups"] = int(st["groups"]) + 1
		st["meshes"] = int(st["meshes"]) + meshes
		st["box"] = (st["box"] as AABB).merge(box)
	for kind in order:
		var st: Dictionary = stats[kind]
		var b: AABB = st["box"]
		print("PAIFANG_AUDIT %-16s groups=%d meshes=%d world_min=(%.0f,%.0f,%.0f) world_max=(%.0f,%.0f,%.0f)" % [
			kind, st["groups"], st["meshes"], b.position.x, b.position.y, b.position.z, b.end.x, b.end.y, b.end.z])
	# 屋顶专项诊断：可见性、父子缩放、全局位置、材质透明度、相机远裁/视锥
	var cam := get_viewport().get_camera_3d()
	for c in root.get_children():
		if not (c is Node3D):
			continue
		var ck := String(c.get_meta("pf_kind", ""))
		if not ck.begins_with("roof"):
			continue
		var pv := c as Node3D
		print("ROOF_DIAG %s visible=%s in_tree=%s origin=%s scale=%s children=%d" % [
			ck, str(pv.visible), str(pv.is_visible_in_tree()), str(pv.global_position),
			str(pv.global_transform.basis.get_scale()), pv.get_child_count()])
		for ch in pv.get_children():
			if ch is MeshInstance3D:
				var cm := ch as MeshInstance3D
				var mat := cm.material_override
				var mcls := "null" if mat == null else mat.get_class()
				var mtr := "n/a"
				if mat is StandardMaterial3D:
					mtr = str((mat as StandardMaterial3D).transparency)
				print("ROOF_MESH aabb_size=%s visible=%s in_tree=%s shadow=%d layers=%d mat=%s transp=%s" % [
					str(cm.get_aabb().size), str(cm.visible), str(cm.is_visible_in_tree()),
					cm.cast_shadow, cm.layers, mcls, mtr])
				break
		if cam != null:
			print("ROOF_CAM far=%.0f dist=%.0f in_frustum=%s" % [
				cam.far, cam.global_position.distance_to(pv.global_position),
				str(cam.is_position_in_frustum(pv.global_position))])


func _cyl(rt: float, rb: float, h: float, pos: Vector3, mat: Material, seg := 20) -> MeshInstance3D:
	return arena._add_cyl(self, rt, rb, h, pos, mat, seg)


## 六棱柱标记：面法线在 BASALT shader 里由屏幕导数重建，这里只做语义标记
func _flat_hex(mi: MeshInstance3D) -> MeshInstance3D:
	return mi


func _torus(inner: float, outer: float, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> MeshInstance3D:
	return arena._add_torus(self, inner, outer, pos, mat, rot)


func _sphere(r: float, pos: Vector3, mat: Material, seg := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.radial_segments = seg
	sm.rings = maxi(seg / 2, 3)
	mi.mesh = sm
	mi.material_override = mat
	mi.position = pos
	if mat != null and mat.has_meta("no_shadow"):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _cone(rb: float, h: float, pos: Vector3, mat: Material, seg := 12) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0
	cm.bottom_radius = rb
	cm.height = h
	cm.radial_segments = seg
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi


## 两点之间的细圆柱：拉索 / 斜撑 / 桥索，避免用悬空盒子拼斜线
func _beam(p0: Vector3, p1: Vector3, r: float, mat: Material, seg := 6) -> MeshInstance3D:
	var d := p1 - p0
	var h := d.length()
	if h < 0.001:
		return null
	var mi := _cyl(r, r, h, (p0 + p1) * 0.5, mat, seg)
	mi.quaternion = Quaternion(Vector3(0, 1, 0), d.normalized())
	return mi


func _plane(size: float, y: float, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(size, size)
	mi.mesh = pm
	mi.position = Vector3(0, y, 0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _disc(r: float, h: float, y: float, mat: Material, seg := 48) -> MeshInstance3D:
	return _cyl(r, r, h, Vector3(0, y, 0), mat, seg)


func _no_shadow(mi: MeshInstance3D) -> MeshInstance3D:
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 相机方向留空
func _blocked(a: float) -> bool:
	return absf(wrapf(a - deg_to_rad(CAM_YAW), -PI, PI)) < 0.34


func _ring(count: int, radius: float, seed_v: int, jitter := 0.12) -> Array:
	var out := []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for i in count:
		var a := TAU * float(i) / float(count) + rng.randf_range(-jitter, jitter)
		out.append({"a": a, "x": cos(a) * radius, "z": sin(a) * radius,
			"r": rng.randf(), "r2": rng.randf()})
	return out


func _tree(pos: Vector3, h: float, rng: RandomNumberGenerator, leaf_a: Material, leaf_b: Material, trunk: Material) -> Array:
	var out: Array = []
	var tht := h * 0.44
	out.append(_cyl(9.0, 22.0, tht, pos + Vector3(0, tht * 0.5, 0), trunk, 7))
	for c in 3:
		var cr := rng.randf_range(h * 0.15, h * 0.23)
		var p := pos + Vector3(rng.randf_range(-h * 0.05, h * 0.05), tht + c * h * 0.14, rng.randf_range(-h * 0.05, h * 0.05))
		var cl := _sphere(cr, p, leaf_a if c % 2 == 0 else leaf_b, 9)
		cl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		out.append(cl)
	return out


## 沿圆弧砌一段石墙：一块块独立石块拼出厚度，jag>0 时高度参差（残墙 / 崖壁）
func _arc_wall(a0: float, a1: float, radius: float, y: float, h: float, thick: float,
		mat: Material, segs: int, jag := 0.0, cull := 0.0) -> void:
	var span := a1 - a0
	var seg_len := absf(span) * radius / float(maxi(segs, 1)) * 1.10
	for i in segs:
		var a := a0 + span * (float(i) + 0.5) / float(segs)
		var hh := h
		if jag > 0.0:
			hh = h * (1.0 - jag * absf(sin(float(i) * 2.37 + a * 3.1)))
		var wb := _box(Vector3(thick, hh, seg_len), Vector3(cos(a) * radius, y + hh * 0.5, sin(a) * radius), mat, -a)
		if cull > 0.0:
			_cull_near(wb, cull)


## 从广场边缘向外铺一条石板道（轴向构图：神庙神道 / 桥面）
func _causeway(a: float, r0: float, r1: float, width: float, y: float, mat: Material, slabs: int) -> void:
	var dir := Vector3(cos(a), 0, sin(a))
	var seg_len := (r1 - r0) / float(maxi(slabs, 1))
	for i in slabs:
		var r := r0 + seg_len * (float(i) + 0.5)
		_box(Vector3(seg_len * 0.90, 24.0, width), dir * r + Vector3(0, y, 0), mat, -a)


func _light(pos: Vector3, color: Color, energy: float, rng: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = color
	l.light_energy = energy
	l.omni_range = rng
	l.shadow_enabled = false
	add_child(l)
	return l


# ---------------------------------------------------------------- 1 晴日牧野

func _cozy() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 6172
	# 草地用带花与枯斑的可平铺贴图，避免整片纯绿
	var gcol := Color(th.get("ground", "8fbf6a"))
	var grass := _tex_mat("res://assets/textures/ground.png", 0.0016, gcol.lightened(0.14), 0.95, 0.0, 0.35, true)
	var grass_dark := _tex_mat("res://assets/textures/ground.png", 0.0011, gcol.darkened(0.22), 0.98, 0.0, 0.35, true)
	var road := _mat(Color(th.get("soil", "9a7a4e")).lightened(0.04), 1.0)

	# 地形：广场坐落在草坡顶上，坡面向外缓降；远处再接一层更低的地面
	_plane(16000.0, GY - 150.0, grass_dark)
	_cyl(3000.0 * grow, 5600.0 * grow, 160.0, Vector3(0, GY - 80.0, 0), grass, 56)

	# 环形草埂：只砌在远半圈，把广场围成院落，远侧地平线被抬起的草坡挡住
	for i in 26:
		var a := 1.22 + 3.72 * float(i) / 25.0
		if _blocked(a):
			continue
		var r := (1760.0 + rng.randf_range(-50.0, 60.0)) * grow
		var s := rng.randf_range(120.0, 190.0)
		var m := _sphere(s, Vector3(cos(a) * r, GY + rng.randf_range(40.0, 90.0), sin(a) * r), grass if i % 3 else grass_dark, 9)
		m.scale = Vector3(1.45, 0.58, 1.30)
		m.rotation.y = rng.randf() * TAU
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# 院墙：远侧两道低石墙，中间留出大门
	var wall := _mat(Color("b8ab90"), 0.95)
	var gate_a := 3.73
	_arc_wall(gate_a + 0.16, gate_a + 1.05, 1622.0 * grow, GY + 46.0, 112.0, 46.0, wall, 8, 0.18)
	_arc_wall(gate_a - 1.05, gate_a - 0.16, 1622.0 * grow, GY + 46.0, 112.0, 46.0, wall, 8, 0.18)
	# 门柱 + 门楣：整套场景的视线焦点
	var pillar_mat := _mat(Color("9c8f74"), 0.92)
	for side in 2:
		var a := gate_a + 0.155 * (1.0 if side == 0 else -1.0)
		var p := Vector3(cos(a) * 1630.0 * grow, GY + 112.0, sin(a) * 1630.0 * grow)
		_box(Vector3(96.0, 224.0, 96.0), p, pillar_mat, -a).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_box(Vector3(130.0, 30.0, 130.0), p + Vector3(0, 118.0, 0), pillar_mat, -a)
		_no_shadow(_sphere(26.0, p + Vector3(0, 152.0, 0), _glow(Color("ffd88a"), 1.5), 7))
	var gate_p := Vector3(cos(gate_a) * 1630.0 * grow, GY + 240.0, sin(gate_a) * 1630.0 * grow)
	_box(Vector3(70.0, 46.0, 520.0), gate_p, _mat(Color("7a5a36"), 0.9), -gate_a).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# 门外的土路：穿过草埂缺口伸向牧场
	_causeway(gate_a, 1670.0 * grow, 2700.0 * grow, 300.0, GY + 2.0, road, 7)

	# 远山：低矮连绵，给地平线一条柔和起伏
	var hill_mat := _mat(Color(th.get("leaf_c", "7ea86a")), 1.0)
	for k in 6:
		var a := TAU * float(k) / 6.0 + 0.37
		var dist := rng.randf_range(4300.0, 5800.0) * grow
		var hr := rng.randf_range(820.0, 1250.0) * grow
		var hill := _sphere(hr, Vector3(cos(a) * dist, GY - hr * 0.34, sin(a) * dist), hill_mat, 14)
		_no_shadow(hill)
		hill.scale.y = 0.62

	# 院外树林：树冠浮在草埂之上，形成第二层遮挡
	for i in 18:
		var a := TAU * float(i) / 18.0 + rng.randf_range(-0.09, 0.09)
		if _blocked(a):
			continue
		var dist := rng.randf_range(2050.0, 2700.0) * grow
		_tree(Vector3(cos(a) * dist, GY + 10.0, sin(a) * dist), rng.randf_range(460.0, 720.0), rng, arena._leaf_a, arena._leaf_b, arena._wood)
	for i in 16:
		var a := TAU * float(i) / 16.0 + rng.randf_range(-0.14, 0.14)
		if _blocked(a):
			continue
		var dist := rng.randf_range(1850.0, 2250.0) * grow
		var rock := _sphere(rng.randf_range(40.0, 82.0), Vector3(cos(a) * dist, GY + 26.0, sin(a) * dist), _mat(Color("9c9484"), 0.9), 7)
		rock.scale = Vector3(1.2, 0.7, 1.0)
		rock.rotation.y = rng.randf() * TAU

	# 棋盘嵌合：草皮从广场石缝里漫出来，边缘不再是一条干净的圆
	var turf := _mat(Color(th.get("leaf_c", "78a85c")).darkened(0.05), 1.0)
	for i in 16:
		var a := TAU * float(i) / 16.0 + 0.13
		if _blocked(a):
			continue
		var r := (1490.0 + float(i % 3) * 20.0) * grow
		var patch := _sphere(rng.randf_range(70.0, 120.0), Vector3(cos(a) * r, 2.0, sin(a) * r), turf, 8)

		patch.scale = Vector3(1.5, 0.20, 1.2)
		patch.rotation.y = -a
		_no_shadow(patch)
	var tuft_mat := _mat(Color(th.get("leaf_b", "78a85c")), 1.0)
	for i in 34:
		var a := TAU * float(i) / 34.0 + 0.13
		var r := (1450.0 + float(i % 4) * 20.0) * grow
		var tuft := _cone(9.0, 22.0, Vector3(cos(a) * r, 9.0, sin(a) * r), tuft_mat, 5)
		_no_shadow(tuft)
		tuft.rotation.z = sin(float(i) * 2.1) * 0.22
	for i in 22:
		var a := TAU * float(i) / 22.0 + 0.4
		var r := rng.randf_range(1540.0, 1760.0) * grow
		var c: Color = [Color("ffd75e"), Color("ff8fb0"), Color("fff3d6")][i % 3]
		_no_shadow(_sphere(9.0, Vector3(cos(a) * r, GY + 96.0, sin(a) * r), _glow(c, 0.8), 5))


# ---------------------------------------------------------------- 2 暮色浮岛

func _dusk() -> void:
	# 悬空岩体：不留石柱，只把广场底部削成一圈破碎的岩唇 + 垂下的岩齿
	var rock := _mat(Color("5a4a52"), 0.95)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2207
	for i in 20:
		var a := TAU * float(i) / 20.0 + 0.1
		var r := rng.randf_range(1440.0, 1530.0) * grow
		var s := rng.randf_range(60.0, 120.0)
		var tooth := _cone(s * 0.55, rng.randf_range(150.0, 300.0),
			Vector3(cos(a) * r, -150.0, sin(a) * r), rock, 6)
		tooth.rotation.z = PI
		_no_shadow(tooth)
	# 底缘：一圈断裂的厚石板，让"切面"有厚度
	_arc_wall(0.0, TAU, 1498.0 * grow, -46.0, 44.0, 54.0, rock, 40, 0.45)

	# 云海：紧贴广场底部，让"悬空"直接可从边缘读出来
	var cloud_low := _alpha(Color("ffd0b0"), 0.22)
	var cloud_up := _alpha(Color("ffe6d2"), 0.15)
	_no_shadow(_disc(6400.0, 5.0, -430.0, cloud_low, 48))
	_no_shadow(_disc(5200.0, 4.0, -270.0, cloud_up, 48))
	# 远侧云墙：云一直堆到广场檐口以上，远侧的"地"其实是云
	for i in 22:
		var a := 1.30 + 3.60 * float(i) / 21.0
		if _blocked(a):
			continue
		var r := (1620.0 + rng.randf_range(-40.0, 120.0)) * grow
		var bank := _sphere(rng.randf_range(150.0, 280.0), Vector3(cos(a) * r, rng.randf_range(-80.0, 40.0), sin(a) * r), _alpha(Color("ffdcc8"), 0.30), 8)
		bank.scale = Vector3(1.7, 0.55, 1.4)
		_no_shadow(bank)
	var puff := _alpha(Color("ffe2cc"), 0.16)
	for i in 16:
		var a := TAU * float(i) / 16.0 + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(2100.0, 4200.0) * grow
		var y := rng.randf_range(-420.0, -240.0)
		var c := _sphere(rng.randf_range(260.0, 520.0), Vector3(cos(a) * r, y, sin(a) * r), puff, 10)
		c.scale = Vector3(1.8, 0.28, 1.4)
		_no_shadow(c)
		_drift.append({"n": c, "v": Vector3(6.0, 0, 3.0), "lim": Vector3(5200.0, 0, 0)})

	# 断裂石拱：不是围成一圈，而是沿一条斜向远处退去的线排布，形成斜向景深与框景
	var stone := _mat(Color("b2a2ac"), 0.85)
	var arch_line := [{"a": 2.26, "r": 1476.0, "h": 300.0, "broken": true},
		{"a": 2.94, "r": 1670.0, "h": 410.0, "broken": false},
		{"a": 3.56, "r": 1890.0, "h": 520.0, "broken": true}]
	for k in 3:
		var a: float = arch_line[k]["a"]
		var r: float = float(arch_line[k]["r"]) * grow
		var hh: float = arch_line[k]["h"]
		var c := Vector3(cos(a) * r, -40.0, sin(a) * r)
		var dir := Vector3(-sin(a), 0, cos(a))
		for side in 2:
			var h := hh if side == 0 else hh * (0.50 if bool(arch_line[k]["broken"]) else 0.96)
			var off := dir * (146.0 * (1.0 if side == 0 else -1.0))
			_box(Vector3(92.0, h, 92.0), c + off + Vector3(0, h * 0.5, 0), stone, -a)
		if bool(arch_line[k]["broken"]):
			# 断掉的拱石倒在地上，缺口朝天
			_box(Vector3(100.0, 58.0, 300.0), c + dir * 215.0 + Vector3(0, 20.0, 0), stone, -a + 0.36)
		else:
			_box(Vector3(112.0, 66.0, 380.0), c + Vector3(0, hh + 33.0, 0), stone, -a)

	# 远端残塔：给地平线一个明确剪影
	var tower_a := 3.73
	var tower_p := Vector3(cos(tower_a) * 2750.0, 0, sin(tower_a) * 2750.0)
	var tower_mat := _mat(Color("7a6a74"), 0.9)
	_no_shadow(_cyl(190.0, 240.0, 1150.0, tower_p + Vector3(0, 505.0, 0), tower_mat, 8))
	_no_shadow(_cyl(230.0, 200.0, 90.0, tower_p + Vector3(0, 1100.0, 0), tower_mat, 8))
	_no_shadow(_box(Vector3(150.0, 120.0, 150.0), tower_p + Vector3(0, 1200.0, 0), tower_mat, 0.4))
	for w in 3:
		_no_shadow(_box(Vector3(34.0, 70.0, 8.0), tower_p + Vector3(0, 620.0 + float(w) * 170.0, 232.0), _glow(Color("ffb066"), 1.6), 0.0))

	# 边缘火盆 + 灯光
	var bowl := _mat(Color("3c333a"), 0.8, 0.2)
	var flame := _glow(Color("ff9a3c"), 2.2)
	var brazier_angles := [1.30, 2.72, 3.58, 5.30]
	for k in 4:
		var a: float = brazier_angles[k]
		var r := 1575.0 * grow
		var p := Vector3(cos(a) * r, 0, sin(a) * r)
		_no_shadow(_cyl(26.0, 40.0, 46.0, p + Vector3(0, 118.0, 0), bowl, 8))
		_no_shadow(_cyl(14.0, 58.0, 18.0, p + Vector3(0, 80.0, 0), bowl, 8))
		_no_shadow(_cyl(14.0, 20.0, 90.0, p + Vector3(0, 40.0, 0), bowl, 6))
		var f := _cone(26.0, 74.0, p + Vector3(0, 172.0, 0), flame, 7)
		_no_shadow(f)
		_pulse.append({"n": f, "base": 1.0, "amp": 0.22, "f": 6.4, "p": float(k)})
		if k % 2 == 0:
			_light(p + Vector3(0, 210.0, 0), Color("ff9a4c"), 1.5, 760.0)

	# 浮空碎岩：两枚大的出现在金字塔上方，其余散在中景
	var float_rock := _mat(Color("6a5a60"), 0.95)
	var hero_rocks := [{"a": 3.73, "r": 1690.0, "y": 110.0, "s": 170.0},
		{"a": 2.30, "r": 2120.0, "y": 330.0, "s": 110.0},
		{"a": 4.92, "r": 2380.0, "y": 520.0, "s": 100.0}]
	for h in hero_rocks:
		var p := Vector3(cos(float(h["a"])) * float(h["r"]) * grow, float(h["y"]), sin(float(h["a"])) * float(h["r"]) * grow)
		var chunk := _sphere(float(h["s"]), p, float_rock, 7)
		chunk.scale = Vector3(1.25, 0.85, 1.05)
		_no_shadow(chunk)
		_bob.append({"n": chunk, "y": p.y, "f": 0.45, "a": 26.0, "p": float(h["a"])})
	for i in 10:
		var a := TAU * float(i) / 10.0 + rng.randf_range(-0.12, 0.12)
		var r := rng.randf_range(2050.0, 2700.0) * grow
		var s := rng.randf_range(50.0, 110.0)
		var p := Vector3(cos(a) * r, rng.randf_range(160.0, 620.0), sin(a) * r)
		var chunk := _sphere(s, p, float_rock, 7)
		chunk.scale = Vector3(1.2, 0.9, 1.0)
		_no_shadow(chunk)
		_bob.append({"n": chunk, "y": p.y, "f": rng.randf_range(0.5, 1.0), "a": rng.randf_range(18.0, 46.0), "p": rng.randf() * TAU})

	# 远方的云山
	var far := _alpha(Color("ffc8a8"), 0.12)
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.3
		var r := 5200.0 * grow
		var m := _sphere(1500.0, Vector3(cos(a) * r, -700.0, sin(a) * r), far, 8)
		m.scale = Vector3(1.6, 0.3, 1.6)
		_no_shadow(m)

	# 棋盘融合：金色镶边 + 云从边缘流过
	_no_shadow(_torus(1480.0 * grow, 1508.0 * grow, Vector3(0, 3.0, 0), _glow(Color("ffc06a"), 1.0), Vector3.ZERO))
	# 与棋盘同高的云带：让"悬空"在画面里成立
	for i in 10:
		var a := TAU * float(i) / 10.0 + 0.12
		var r := 1570.0 * grow
		var cloud := _sphere(rng.randf_range(160.0, 260.0), Vector3(cos(a) * r, rng.randf_range(-10.0, 50.0), sin(a) * r), _alpha(Color("ffe8d8"), 0.24), 8)
		cloud.scale = Vector3(1.9, 0.26, 1.35)
		_no_shadow(cloud)
		_drift.append({"n": cloud, "v": Vector3(-sin(a) * 12.0, 0, cos(a) * 12.0), "lim": Vector3(0, 0, 0)})
	for i in 18:
		var a := TAU * float(i) / 18.0
		var r := 1620.0 * grow
		var w := _alpha(Color("ffe6d2"), 0.10)
		var s := _sphere(rng.randf_range(90.0, 150.0), Vector3(cos(a) * r, 12.0, sin(a) * r), w, 8)
		s.scale = Vector3(1.6, 0.22, 1.0)
		_no_shadow(s)
		_drift.append({"n": s, "v": Vector3(cos(a + 1.57) * 10.0, 0, sin(a + 1.57) * 10.0), "lim": Vector3(2100.0, 0, 2100.0)})


# ---------------------------------------------------------------- 3 霜封冰湖

const ICE_CODE := """
shader_type spatial;
render_mode blend_mix, cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 ice_color : source_color = vec4(0.55, 0.72, 0.88, 1.0);
uniform vec4 crack_color : source_color = vec4(0.86, 0.97, 1.0, 1.0);
varying vec3 wpos;
float h21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = wpos.xz * 0.0011;
	float n = nn(uv * 7.0) * 0.55 + nn(uv * 2.6) * 0.45;
	float crack = smoothstep(0.60, 0.66, n) * smoothstep(0.80, 0.72, n);
	float big = smoothstep(0.66, 0.70, nn(uv * 1.35 + vec2(11.0, 7.0)));
	float sheen = nn(uv * 1.4 + vec2(TIME * 0.02, 0.0));
	ALBEDO = mix(ice_color.rgb * 0.82, crack_color.rgb, crack * 0.9 + big * 0.35);
	ROUGHNESS = 0.14;
	METALLIC = 0.0;
	EMISSION = crack_color.rgb * (crack * 0.9 + big * 0.5) + ice_color.rgb * sheen * 0.14;
}
"""

const AURORA_CODE := """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never;
uniform vec4 col_a : source_color = vec4(0.35, 1.0, 0.72, 1.0);
uniform vec4 col_b : source_color = vec4(0.45, 0.68, 1.0, 1.0);
varying vec2 uv;
void vertex() {
	uv = UV;
}
void fragment() {
	float wob = sin(uv.x * 9.0 + TIME * 0.32) * 0.06 + sin(uv.x * 4.0 - TIME * 0.21) * 0.08;
	float band = smoothstep(0.18, 0.46, uv.y) * (1.0 - smoothstep(0.72, 0.98, uv.y));
	float ribbon = smoothstep(0.26, 0.02, abs(uv.y - 0.55 - wob));
	ALBEDO = mix(col_a.rgb, col_b.rgb, uv.x);
	ALPHA = band * ribbon * 0.45;
}
"""


func _frost() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3311
	# 冰湖
	_no_shadow(_plane(12000.0, GY, _shader_mat(ICE_CODE)))
	# 冰面下的暗水色环，增加层次
	_no_shadow(_disc(3400.0 * grow, 2.0, GY - 2.0, _alpha(Color("2a5a7a"), 0.20), 40))

	# 远侧冰崖：一整面参差的崖壁把地平线封死，空间从"开阔冰原"变成"冰穴"
	var cliff := _mat(Color("7fa8c4"), 0.42)
	var cliff_dark := _mat(Color("4f7a9a"), 0.50)
	_arc_wall(2.34, 5.06, 1790.0 * grow, GY, 660.0, 170.0, cliff, 15, 0.34)
	_arc_wall(2.50, 4.90, 1690.0 * grow, GY, 360.0, 120.0, cliff_dark, 12, 0.40)
	# 崖壁中央的垂直冰隙：整场的唯一亮源与视线焦点
	for side in 2:
		var ca := 3.73 + 0.055 * (1.0 if side == 0 else -1.0)
		var cp := Vector3(cos(ca) * 1660.0 * grow, GY + 330.0, sin(ca) * 1660.0 * grow)
		var shard := _cone(70.0, 660.0, cp, _mat(Color("b8e4f6"), 0.25), 5)
		shard.rotation.z = 0.10 * (1.0 if side == 0 else -1.0)
	_no_shadow(_box(Vector3(10.0, 520.0, 70.0), Vector3(cos(3.73) * 1712.0, GY + 300.0, sin(3.73) * 1712.0), _glow(Color("a8f0ff"), 2.4), -3.73))
	_light(Vector3(cos(3.73) * 1600.0, 160.0, sin(3.73) * 1600.0), Color("9fe8ff"), 2.2, 900.0)

	# 冰峰：贴近边缘的大簇 + 中景散点
	var ice := _mat(Color("a8c8dc"), 0.32, 0.0)
	var ice_deep := _mat(Color("6f9ab8"), 0.42, 0.0)
	var hero_spikes := [{"a": 2.28, "r": 1592.0, "h": 520.0}, {"a": 3.73, "r": 1604.0, "h": 585.0},
		{"a": 5.12, "r": 1588.0, "h": 470.0}, {"a": 1.20, "r": 1570.0, "h": 360.0},
		{"a": 2.95, "r": 1610.0, "h": 420.0}, {"a": 4.45, "r": 1600.0, "h": 400.0}]
	for h in hero_spikes:
		var a: float = h["a"]
		var dist: float = h["r"] * grow
		var hh: float = h["h"]
		var p := Vector3(cos(a) * dist, GY + hh * 0.5, sin(a) * dist)
		var cone := _cone(96.0, hh, p, ice, 6)
		cone.rotation.z = rng.randf_range(-0.06, 0.06)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_no_shadow(_cone(52.0, hh * 0.66, p + Vector3(90.0, -hh * 0.16, 40.0), ice_deep, 6))
	for i in 12:
		var a := TAU * float(i) / 12.0 + rng.randf_range(-0.12, 0.12)
		if _blocked(a):
			continue
		var dist := rng.randf_range(1850.0, 2600.0) * grow
		var hh := rng.randf_range(240.0, 560.0)
		var p := Vector3(cos(a) * dist, GY + hh * 0.5, sin(a) * dist)
		var cone := _cone(rng.randf_range(42.0, 84.0), hh, p, ice if i % 2 == 0 else ice_deep, 6)
		cone.rotation.z = rng.randf_range(-0.08, 0.08)
		cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# 冻结的树
	var frozen_leaf := _mat(Color("e8f6ff"), 0.6)
	for i in 9:
		var a := TAU * float(i) / 9.0 + 0.5
		if _blocked(a):
			continue
		var dist := rng.randf_range(2300.0, 3000.0) * grow
		var p := Vector3(cos(a) * dist, GY, sin(a) * dist)
		var h := rng.randf_range(340.0, 520.0)
		_cyl(7.0, 16.0, h * 0.5, p + Vector3(0, h * 0.25, 0), _mat(Color("5a4a44"), 0.9), 6)
		for c in 3:
			_sphere(rng.randf_range(60.0, 96.0), p + Vector3(rng.randf_range(-30, 30), h * 0.55 + c * 46.0, rng.randf_range(-30, 30)), frozen_leaf, 8)
	# 冰拱
	var arch_mat := _mat(Color("b8dcee"), 0.25)
	for k in 2:
		var a := 1.1 + float(k) * 2.6
		var r := 2200.0 * grow
		var c := Vector3(cos(a) * r, GY, sin(a) * r)
		for side in 2:
			var dir := Vector3(-sin(a), 0, cos(a)) * (130.0 * (1.0 if side == 0 else -1.0))
			_no_shadow(_box(Vector3(64.0, 380.0, 64.0), c + dir + Vector3(0, 190.0, 0), arch_mat, -a))
		_no_shadow(_box(Vector3(330.0, 62.0, 80.0), c + Vector3(0, 400.0, 0), arch_mat, -a))

	# 冰盖：只在远半圈压下来的洞顶，把天空遮掉大半，空间变得封闭
	var roof := _mat(Color("5f88a8"), 0.55)
	_arc_wall(1.86, 5.34, 2420.0 * grow, GY + 800.0, 90.0, 1250.0, roof, 16, 0.16)
	# 洞顶垂冰：内缘一排倒挂冰锥，压低画面的上沿
	var icicle := _mat(Color("cfeaf8"), 0.30)
	for i in 14:
		var a := 1.92 + 3.34 * float(i) / 13.0
		if _blocked(a):
			continue
		var r := (1840.0 + rng.randf_range(-40.0, 60.0)) * grow
		var hh := rng.randf_range(140.0, 340.0)
		var ic := _cone(rng.randf_range(22.0, 44.0), hh, Vector3(cos(a) * r, GY + 800.0 - hh * 0.5, sin(a) * r), icicle, 5)
		ic.rotation.z = PI
		_no_shadow(ic)

	# 冰脊：两条斜穿冰面的挤压脊，把同心圆构图切成斜向
	for ridge in 2:
		var base_a := 1.95 + float(ridge) * 1.52
		for i in 7:
			var a := base_a + float(i) * 0.105
			var r := (1600.0 + float(i) * 132.0) * grow
			var slab := _box(Vector3(214.0, 66.0, 76.0), Vector3(cos(a) * r, GY + 26.0, sin(a) * r), ice_deep, -a + 0.5)
			slab.rotation.z = rng.randf_range(-0.30, 0.30)
			slab.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# 雪堆
	var snow := _mat(Color("eef8ff"), 0.95)
	for i in 20:
		var a := TAU * float(i) / 20.0 + rng.randf_range(-0.15, 0.15)
		if _blocked(a):
			continue
		var r := rng.randf_range(1560.0, 1820.0) * grow
		var m := _sphere(rng.randf_range(130.0, 240.0), Vector3(cos(a) * r, GY - 30.0, sin(a) * r), snow, 9)
		m.scale = Vector3(1.7, 0.30, 1.5)
		_no_shadow(m)

	# 棋盘融合：边缘冰晶冠
	for i in 30:
		var a := TAU * float(i) / 30.0
		var r := (1478.0 + rng.randf_range(-8.0, 16.0)) * grow
		var h := rng.randf_range(46.0, 142.0)
		var crystal := _cone(rng.randf_range(9.0, 18.0), h, Vector3(cos(a) * r, h * 0.5 + 2.0, sin(a) * r), ice, 5)
		crystal.rotation.z = rng.randf_range(-0.16, 0.16)
		_no_shadow(crystal)
	# 踏石积雪
	for i in 24:
		var a := TAU * float(i) / 24.0 + 0.1
		var r := rng.randf_range(420.0, 1400.0) * grow
		var cap := _sphere(rng.randf_range(20.0, 44.0), Vector3(cos(a) * r, 6.5, sin(a) * r), snow, 6)
		cap.scale = Vector3(1.4, 0.16, 1.2)
		_no_shadow(cap)


# ---------------------------------------------------------------- 4 熔火裂谷

const LAVA_CODE := """
shader_type spatial;
render_mode unshaded, cull_back;
uniform vec4 hot : source_color = vec4(1.0, 0.62, 0.14, 1.0);
uniform vec4 deep : source_color = vec4(0.72, 0.12, 0.02, 1.0);
uniform vec4 crust : source_color = vec4(0.16, 0.06, 0.05, 1.0);
varying vec3 wpos;
float h21(vec2 p) {
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = wpos.xz * 0.00085;
	float a = nn(uv + vec2(TIME * 0.035, TIME * 0.018));
	float b = nn(uv * 2.6 - vec2(TIME * 0.052, TIME * 0.024));
	float v = a * 0.66 + b * 0.34;
	vec3 c = mix(deep.rgb, hot.rgb, smoothstep(0.38, 0.86, v));
	c = mix(crust.rgb, c, smoothstep(0.30, 0.52, v));
	ALBEDO = c;
	EMISSION = c * 1.25;
}
"""


func _ember() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5519
	# 熔岩：贴着广场底部，从边缘就能看见流动的光
	_no_shadow(_plane(14000.0, -84.0, _shader_mat(LAVA_CODE)))

	# 玄武岩柱：从熔岩里立起来，顶面略低于广场
	var basalt := _mat(Color("2e2626"), 0.92)
	var basalt_top := _mat(Color("3a3030"), 0.9)

	# 峡谷两壁：左右各一道纵向岩壁，把广场夹在中间，构图从"环形广场"变成"桥"
	_arc_wall(1.02, 1.98, 1770.0 * grow, -84.0, 360.0, 230.0, basalt, 9, 0.26)
	_arc_wall(4.30, 5.28, 1770.0 * grow, -84.0, 330.0, 230.0, basalt, 9, 0.30)
	# 桥身：从广场远侧继续向外延伸，下承两座桥墩，脚下就是熔岩
	var bridge := _mat(Color("4a3a34"), 0.85)
	_causeway(3.73, 1500.0 * grow, 2380.0 * grow, 560.0, 6.0, bridge, 9)
	for i in 3:
		var br := (1760.0 + float(i) * 240.0) * grow
		_cyl(92.0, 160.0, 240.0, Vector3(cos(3.73) * br, -120.0, sin(3.73) * br), basalt, 6).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# 远端火山口壁 + 两道熔岩瀑布：给出明确的地平线与焦点
	_arc_wall(2.52, 4.96, 2980.0 * grow, -84.0, 430.0, 320.0, basalt, 14, 0.24)
	for k in 2:
		var fa := 3.30 + float(k) * 0.72
		var fp := Vector3(cos(fa) * 2840.0 * grow, -84.0 + 260.0, sin(fa) * 2840.0 * grow)
		_no_shadow(_box(Vector3(26.0, 420.0, 110.0), fp, _glow(Color("ff8a3a"), 2.2), -fa))
	for i in 18:
		var a := TAU * float(i) / 18.0 + rng.randf_range(-0.14, 0.14)
		if _blocked(a):
			continue
		var r := rng.randf_range(1560.0, 2320.0) * grow
		var top := rng.randf_range(-46.0, -18.0)
		var h := top + 84.0
		var cr := rng.randf_range(70.0, 140.0)
		_cyl(cr * 0.92, cr, h, Vector3(cos(a) * r, -84.0 + h * 0.5, sin(a) * r), basalt, 6).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_cyl(cr * 0.98, cr * 0.9, 8.0, Vector3(cos(a) * r, top, sin(a) * r), basalt_top, 6)
	# 近景大石柱：撑起右侧与左下的体量
	var hero_pillars := [{"a": 2.30, "r": 1630.0}, {"a": 5.10, "r": 1650.0}, {"a": 3.73, "r": 1780.0}]
	for hp in hero_pillars:
		var ha: float = hp["a"]
		var hr: float = hp["r"] * grow
		_cyl(150.0, 190.0, 96.0, Vector3(cos(ha) * hr, -36.0, sin(ha) * hr), basalt, 7).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_cyl(130.0, 160.0, 16.0, Vector3(cos(ha) * hr, 8.0, sin(ha) * hr), basalt_top, 7)

	# 熔岩喷口
	for i in 5:
		var a := TAU * float(i) / 5.0 + 0.55
		var r := rng.randf_range(1900.0, 2800.0) * grow
		var p := Vector3(cos(a) * r, -66.0, sin(a) * r)
		_no_shadow(_cone(rng.randf_range(90.0, 150.0), rng.randf_range(80.0, 140.0), p, basalt, 7))
		var glow := _sphere(rng.randf_range(34.0, 58.0), p + Vector3(0, 80.0, 0), _glow(Color("ff7a2c"), 2.4), 7)
		_no_shadow(glow)
		_pulse.append({"n": glow, "base": 1.0, "amp": 0.16, "f": 2.4 + float(i) * 0.3, "p": float(i)})
	# 边缘喷火口：左右两侧各一，给画面加两根火柱
	for g in 2:
		var ga: float = [1.25, 5.15][g]
		var gr := 1555.0 * grow
		var gp := Vector3(cos(ga) * gr, -30.0, sin(ga) * gr)
		_no_shadow(_cyl(46.0, 70.0, 60.0, gp, basalt, 7))
		var fire := _cone(52.0, 210.0, gp + Vector3(0, 130.0, 0), _glow(Color("ff8636"), 2.6), 7)
		_no_shadow(fire)
		_pulse.append({"n": fire, "base": 1.0, "amp": 0.26, "f": 4.2, "p": float(g)})
		_light(gp + Vector3(0, 190.0, 0), Color("ff7a2c"), 1.7, 900.0)

	# 烟柱
	var smoke := _alpha(Color("3a2e2c"), 0.20, false)
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.2
		var r := rng.randf_range(2200.0, 3000.0) * grow
		var p := Vector3(cos(a) * r, 300.0, sin(a) * r)
		var col := _sphere(180.0, p, smoke, 8)
		col.scale = Vector3(0.7, 3.4, 0.7)
		_no_shadow(col)
		_drift.append({"n": col, "v": Vector3(0, 9.0, 0), "lim": Vector3(0, 0, 0)})

	# 黑曜石尖刺
	var obsidian := _mat(Color("1c1418"), 0.42, 0.3)
	for i in 12:
		var a := TAU * float(i) / 12.0 + rng.randf_range(-0.2, 0.2)
		if _blocked(a):
			continue
		var r := rng.randf_range(1600.0, 2100.0) * grow
		var h := rng.randf_range(90.0, 240.0)
		var shard := _cone(rng.randf_range(26.0, 52.0), h, Vector3(cos(a) * r, h * 0.5, sin(a) * r), obsidian, 5)
		shard.rotation.z = rng.randf_range(-0.22, 0.22)
		_no_shadow(shard)

	# 地底光：熔岩把广场底部照亮
	_light(Vector3(0, -110.0, 0), Color("ff5c22"), 3.0, 2500.0)
	_light(Vector3(1500.0, -130.0, 900.0), Color("ff7a2c"), 1.8, 1500.0)
	_light(Vector3(-1400.0, -130.0, -1100.0), Color("ff6a28"), 1.6, 1400.0)

	# 棋盘融合：边缘裂缝透光 + 两道斜切广场的熔岩裂口
	for i in 26:
		var a := TAU * float(i) / 26.0 + 0.05
		var r := 1478.0 * grow
		var crack := _box(Vector3(48.0, 4.0, 6.0), Vector3(cos(a) * r, 3.0, sin(a) * r), _glow(Color("ff8a34"), 1.8), -a)
		_no_shadow(crack)
		crack.rotation.z = 0.0
	for k in 2:
		var a := 2.06 + float(k) * 2.86
		var p := Vector3(cos(a), 0, sin(a)) * (1330.0 * grow)
		_no_shadow(_box(Vector3(280.0, 6.0, 46.0), Vector3(p.x, 9.4, p.z), _mat(Color("1c1418"), 0.5), -a + 0.42))
		_no_shadow(_box(Vector3(250.0, 4.0, 12.0), Vector3(p.x, 10.6, p.z), _glow(Color("ff7a2c"), 2.0), -a + 0.42))


# ---------------------------------------------------------------- 5 翠玉雨林

func _jade() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7731
	# 近景剔除半径：低机位（16°）下贴镜头的大叶团/树冠按此距离整块隐藏，保证棋盘完整
	var cull_r := 2600.0 * grow
	# 两级台地：广场是一座高出泻湖两百多单位的雨林台地，水在脚下而不在四周
	var lagoon := _mat(Color("14484a"), 0.08, 0.40)
	lagoon.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lagoon.albedo_color = Color(0.07, 0.28, 0.26, 0.92)
	lagoon.emission_enabled = true
	lagoon.emission = Color("1f8a80")
	lagoon.emission_energy_multiplier = 0.12
	_plane(15000.0, -210.0, lagoon)
	_no_shadow(_disc(4600.0 * grow, 4.0, -206.0, lagoon, 52))
	# 台地岩壁：广场外沿直接垂落进水里
	var mesa := _mat(Color("42543f"), 0.96)
	var moss := _mat(Color("5f8a50"), 0.95)
	_cyl(1556.0 * grow, 1636.0 * grow, 214.0, Vector3(0, -108.0, 0), mesa, 56)
	_no_shadow(_torus(1524.0 * grow, 1584.0 * grow, Vector3(0, -6.0, 0), moss, Vector3.ZERO))

	# 远端雨林崖壁：唯一焦点是一座从崖顶跌进泻湖的瀑布
	var cliff_mat := _mat(Color("38483a"), 0.96)
	_arc_wall(2.44, 5.04, 2080.0 * grow, -210.0, 800.0, 280.0, cliff_mat, 14, 0.26)
	var fall := _glow(Color("d8fff6"), 0.55)
	_no_shadow(_box(Vector3(26.0, 700.0, 190.0), Vector3(cos(3.73) * 1900.0, -210.0 + 350.0, sin(3.73) * 1900.0), fall, -3.73))
	_no_shadow(_box(Vector3(22.0, 600.0, 84.0), Vector3(cos(3.58) * 1930.0, -210.0 + 300.0, sin(3.58) * 1930.0), fall, -3.58))
	for i in 9:
		var t := float(i) / 8.0
		var mist := _sphere(rng.randf_range(70.0, 140.0),
			Vector3(cos(3.73) * 1860.0 + rng.randf_range(-140, 140), -170.0 + t * 80.0,
				sin(3.73) * 1860.0 + rng.randf_range(-140, 140)), _alpha(Color("d8fff4"), 0.15), 7)
		mist.scale = Vector3(1.7, 0.7, 1.3)
		_no_shadow(mist)
	_light(Vector3(cos(3.73) * 1760.0, 240.0, sin(3.73) * 1760.0), Color("b8ffe8"), 1.6, 1100.0)
	# 浮萍
	for i in 24:
		var a := TAU * float(i) / 24.0 + rng.randf_range(-0.12, 0.12)
		var r := rng.randf_range(1700.0, 1970.0) * grow
		var pad := _cyl(rng.randf_range(40.0, 80.0), rng.randf_range(40.0, 80.0), 2.0, Vector3(cos(a) * r, -204.0, sin(a) * r), _mat(Color("4f8a3f"), 1.0), 9)
		_no_shadow(pad)

	# 石柱廊
	var stone := _mat(Color("9a9a84"), 0.9)
	for i in 10:
		var a := TAU * float(i) / 10.0 + 0.24
		if _blocked(a):
			continue
		var r := 1665.0 * grow
		var h := rng.randf_range(260.0, 430.0)
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		_cull_near(_no_shadow(_box(Vector3(96.0, 22.0, 96.0), p + Vector3(0, 11.0, 0), stone, -a)), cull_r)
		var pillar := _cyl(36.0, 46.0, h, p + Vector3(0, h * 0.5 + 22.0, 0), stone, 10)
		pillar.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_cull_near(pillar, cull_r)
		if i % 2 == 0:
			_cull_near(_no_shadow(_box(Vector3(120.0, 26.0, 120.0), p + Vector3(0, h + 34.0, 0), stone, -a)), cull_r)
		# 藤蔓
		for v in 2:
			var vine := _box(Vector3(8.0, h * 0.7, 8.0), p + Vector3(rng.randf_range(-40, 40), h * 0.45, rng.randf_range(-40, 40)), moss, -a)
			_no_shadow(vine)

	# 巨树：只种在远半圈，避免树冠怼到镜头糊成一块；贴到最低机位时按距离剔除
	for i in 7:
		var a := 2.00 + 2.70 * float(i) / 6.0
		var dist := rng.randf_range(1900.0, 2200.0) * grow
		for tn in _tree(Vector3(cos(a) * dist, -2.0, sin(a) * dist), rng.randf_range(620.0, 900.0), rng, arena._leaf_a, arena._leaf_b, arena._wood):
			_cull_near(tn, cull_r)

	# 近岸蕨叶：贴着广场边缘向外张开，深绿剪影让雨林一眼可辨
	var fern := _mat(Color("2f6a34"), 0.95)
	for i in 26:
		var a := TAU * float(i) / 26.0 + 0.09
		var r := (1520.0 + float(i % 3) * 26.0) * grow
		var blade := _cone(34.0, rng.randf_range(120.0, 210.0), Vector3(cos(a) * r, 6.0, sin(a) * r), fern, 5)
		blade.rotation = Vector3(rng.randf_range(0.5, 0.9), -a, rng.randf_range(-0.2, 0.2))
		blade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# 残破雕像
	for k in 4:
		var a := TAU * float(k) / 4.0 + 0.66
		var r := 1555.0 * grow
		var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
		_no_shadow(_box(Vector3(130.0, 60.0, 130.0), p + Vector3(0, 30.0, 0), stone, -a))
		_no_shadow(_box(Vector3(80.0, 150.0, 80.0), p + Vector3(0, 135.0, 0), stone, -a))
		_no_shadow(_sphere(52.0, p + Vector3(0, 236.0, 0), moss, 8))

	# 树冠：远侧高位压下来的叶团，在画面上沿形成天然遮幅
	for i in 10:
		var a := 2.00 + 2.70 * float(i) / 9.0
		if _blocked(a):
			continue
		var r := (1680.0 + rng.randf_range(-60.0, 200.0)) * grow
		var leaf := _sphere(rng.randf_range(180.0, 300.0),
			Vector3(cos(a) * r, rng.randf_range(520.0, 760.0), sin(a) * r), arena._leaf_b, 8)
		leaf.scale = Vector3(1.5, 0.65, 1.3)
		_no_shadow(leaf)
		_cull_near(leaf, cull_r)

	# 前景框叶：近侧左下方压过来的深色叶团，为构图加一层前景遮挡
	var frame_leaf := _mat(Color("2b5530"), 0.95)
	for i in 5:
		var a := 4.86 + float(i) * 0.16
		var r := (1720.0 + float(i) * 55.0) * grow
		var fl := _sphere(rng.randf_range(210.0, 300.0),
			Vector3(cos(a) * r, rng.randf_range(70.0, 210.0), sin(a) * r), frame_leaf, 8)
		fl.scale = Vector3(1.45, 0.52, 1.25)
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_cull_near(fl, cull_r)

	# 板根：粗壮的气根从广场外沿爬上石面，成为"棋盘长在林子里"的实证
	var root_mat := _mat(Color("4a3a24"), 0.95)
	for i in 7:
		var a := 1.45 + 3.90 * float(i) / 6.0
		var r := 1510.0 * grow
		var root := _cyl(30.0, 62.0, 190.0, Vector3(cos(a) * r, 70.0, sin(a) * r), root_mat, 6)
		root.rotation.y = -a
		root.rotation.z = 0.95
		root.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# 棋盘融合：藤蔓爬上广场边缘 + 萤火
	var vine_mat := _mat(Color("4f8040"), 0.95)
	for i in 28:
		var a := TAU * float(i) / 28.0
		var r := 1492.0 * grow
		var h := rng.randf_range(16.0, 62.0)
		var v := _box(Vector3(10.0, h, 10.0), Vector3(cos(a) * r, 4.0 - h * 0.5, sin(a) * r), vine_mat, -a)
		_no_shadow(v)
	for i in 14:
		var a := TAU * float(i) / 14.0 + 0.21
		var r := rng.randf_range(1580.0, 2100.0) * grow
		var f := _sphere(8.0, Vector3(cos(a) * r, rng.randf_range(30.0, 200.0), sin(a) * r), _glow(Color("b6ff8a"), 1.6), 5)
		_no_shadow(f)
		_bob.append({"n": f, "y": f.position.y, "f": rng.randf_range(0.8, 1.6), "a": rng.randf_range(10.0, 34.0), "p": rng.randf() * TAU})
	_light(Vector3(0, 520.0, 0), Color("a8ffc0"), 0.9, 2400.0)


# ---------------------------------------------------------------- 9 拙政园·曲廊

func _suzhou() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261129
	# 石台外沿：环道半径 + 外扩，随 40/52/64 一起缩放（与 Arena.PLATFORM_EXT 同步）
	var deck := 940.0 * grow + 200.0
	var ground := _tex_mat("res://assets/textures/lawn.png", 0.004, Color("6F8A58"), 1.0, 0.0, 0.35)
	# CC0 PBR 贴图（ambientCG 2K）：青砖 / 屋面瓦 / 白灰泥 / 老木，各带 albedo+normal+roughness
	var b_c := "res://assets/pbr/bricks/Bricks075A_2K-JPG_Color.jpg"
	var b_n := "res://assets/pbr/bricks/Bricks075A_2K-JPG_NormalGL.jpg"
	var b_r := "res://assets/pbr/bricks/Bricks075A_2K-JPG_Roughness.jpg"
	var r_c := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_Color.jpg"
	var r_n := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_NormalGL.jpg"
	var r_r := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_Roughness.jpg"
	var p_c := "res://assets/pbr/plaster/Plaster001_2K-JPG_Color.jpg"
	var p_n := "res://assets/pbr/plaster/Plaster001_2K-JPG_NormalGL.jpg"
	var p_r := "res://assets/pbr/plaster/Plaster001_2K-JPG_Roughness.jpg"
	var w_c := "res://assets/pbr/wood/Wood066_2K-JPG_Color.jpg"
	var w_n := "res://assets/pbr/wood/Wood066_2K-JPG_NormalGL.jpg"
	var w_r := "res://assets/pbr/wood/Wood066_2K-JPG_Roughness.jpg"
	var court := _tex_mat(b_c, 0.007, Color(0.50, 0.58, 0.70), 0.95, 0.0, 0.65, true, b_n, b_r)
	var stone := _tex_mat("res://assets/textures/stone_light.png", 0.020, Color("B9B6A6"), 0.78, 0.0, 0.5)
	var bank := _tex_mat(b_c, 0.006, Color(0.62, 0.70, 0.80), 0.96, 0.0, 0.75, true, b_n, b_r)
	# 券边砖：与白墙同色系的浅灰砖，券圈不再是灰色乱石
	var arch_brick := _tex_mat(b_c, 0.014, Color(0.79, 0.77, 0.72), 0.92, 0.0, 0.55, true, b_n, b_r)
	var wood := _tex_mat(w_c, 0.010, Color(0.78, 0.72, 0.62), 0.90, 0.0, 0.55, true, w_n, w_r)
	var darkwood := _tex_mat(w_c, 0.014, Color(0.48, 0.42, 0.36), 0.92, 0.0, 0.55, true, w_n, w_r)
	var plaster := _tex_mat(p_c, 0.005, Color(0.93, 0.92, 0.88), 0.90, 0.0, 0.35, true, p_n, p_r)
	var tile := _tex_mat(r_c, 0.006, Color(0.36, 0.67, 0.97), 0.82, 0.0, 0.7, true, r_n, r_r)
	var bamboo := _mat(Color("5E8A4A"), 0.95)
	var bamboo_dk := _mat(Color("3F6536"), 0.95)
	var rock := _tex_mat("res://assets/textures/rock.png", 0.026, Color("C0C0B4"), 0.95, 0.0, 0.8)
	var moss := _mat(Color("4F6E3E"), 0.95)
	var pad_mat := _mat(Color("4F7A44"), 1.0)
	var bud_mat := _mat(Color("E8A0B8"), 0.90)
	var hill_mat := _mat(Color("8A9A78"), 1.0)
	var petal_mat := _glow(Color("FFD8E0"), 1.1)
	var water := _mat(Color("4E8A84"), 0.14, 0.12)
	water.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	water.albedo_color = Color(0.24, 0.42, 0.40, 0.90)
	water.emission_enabled = true
	water.emission = Color("24564F")
	water.emission_energy_multiplier = 0.12
	water.normal_enabled = true
	water.normal_texture = _tex_normal()
	water.normal_scale = 0.35
	_plane(22000.0, GY, ground)
	_no_shadow(_disc(deck + 360.0, 4.0, GY + 2.0, water, 96))
	# 庭院青砖：贴在石台顶面，把广场变成园林铺地
	_no_shadow(_disc(deck - 6.0, 2.0, 1.0, court, 96))
	_no_shadow(_torus(deck - 10.0, deck + 10.0, Vector3(0, 3.2, 0), bank))
	# 台沿外一圈湿石，压住庭院与池水的接缝
	for i in 84:
		var a := TAU * float(i) / 84.0 + rng.randf_range(-0.02, 0.02)
		var r := deck + 18.0 + rng.randf_range(-8.0, 26.0)
		_no_shadow(_box(Vector3(rng.randf_range(36.0, 78.0), rng.randf_range(16.0, 34.0), 42.0),
			Vector3(cos(a) * r, GY + 12.0, sin(a) * r), bank, -a + rng.randf_range(-0.25, 0.25)))
	# 白墙黛瓦：院墙外扩到园景之外，降低墙高，四向机位都能越过墙看到月洞门/荷池/太湖石
	var wall_r := deck + 620.0
	var wa0 := 0.0
	var wa1 := TAU
	var wsegs := 56
	var gate_a := 3.35
	var gate_angles := [PI * 0.25, PI * 0.75, PI * 1.25, PI * 1.75]
	for i in wsegs:
		var a := wa0 + (wa1 - wa0) * (float(i) + 0.5) / float(wsegs)
		var seg := (wa1 - wa0) / float(wsegs)
		var skip := absf(wrapf(a - gate_a, -PI, PI)) < seg * 0.9
		for ga: float in gate_angles:
			if absf(wrapf(a - ga, -PI, PI)) < seg * 0.9:
				skip = true
		if skip:
			continue
		var p := Vector3(cos(a) * wall_r, 0, sin(a) * wall_r)
		var hh := 150.0 + (20.0 if i % 4 == 0 else 0.0)
		var ww := absf(seg) * wall_r * 1.10
		_no_shadow(_box(Vector3(28.0, hh, ww), p + Vector3(0, GY + hh * 0.5, 0), plaster, -a))
		_no_shadow(_box(Vector3(44.0, 18.0, ww + 4.0), p + Vector3(0, GY + hh + 7.0, 0), tile, -a))
		_no_shadow(_box(Vector3(34.0, 24.0, ww), p + Vector3(0, GY + 12.0, 0), bank, -a))
		# 墙面水痕与污渍：打破白墙发光感
		var inward := Vector3(-cos(a), 0.0, -sin(a))
		var tang := Vector3(-sin(a), 0.0, cos(a))
		for st in 2:
			var off := (float(st) - 0.5) * ww * 0.55
			_no_shadow(_box(Vector3(2.5, hh * rng.randf_range(0.32, 0.60), rng.randf_range(14.0, 30.0)),
				p + inward * 15.0 + tang * off + Vector3(0, GY + hh * rng.randf_range(0.32, 0.48), 0),
				_alpha(Color("5E5C4E"), 0.24)))
		# 瓦当：檐口下一排小圆瓦头
		for wt in 4:
			var toff := (float(wt) - 1.5) / 4.0 * ww
			_no_shadow(_cyl(7.0, 7.0, 10.0, p + inward * 17.0 + tang * toff + Vector3(0, GY + hh - 4.0, 0), tile, 6))
		if i % 4 == 1:
			_no_shadow(_box(Vector3(8.0, 150.0, 96.0), p + Vector3(cos(a) * 17.0, GY + 300.0, sin(a) * 17.0), plaster, -a))
	# 四向月洞门：斜向各开一座，四向机位都能看到至少两座
	for ga: float in gate_angles:
		_suzhou_gate_panel(ga, wall_r, plaster, tile, bank, stone, arch_brick)
	# 月洞门：先在完整墙身上开洞，再在洞口做砖券 —— 洞左右和上方都有墙，不是悬空拱圈
	var gp := Vector3(cos(gate_a) * wall_r, 0, sin(gate_a) * wall_r)
	var gate_node := Node3D.new()
	gate_node.position = gp + Vector3(0, GY, 0)
	add_child(gate_node)
	gate_node.look_at(Vector3(0, GY, 0), Vector3.UP)
	var gw := 560.0
	var gh := 360.0
	var gr := 112.0
	var gcy := 168.0
	var gth := 44.0
	var gstrips := 14
	# 竖条拼出整面墙：洞口范围内只保留拱顶以上的墙，洞口两侧保留到地
	for si in gstrips:
		var lx := (float(si) + 0.5) / float(gstrips) * gw - gw * 0.5
		var bot_y := 0.0
		if absf(lx) < gr:
			# 洞口范围内只保留拱券以上的墙，洞口下方留空（原来整条实心柱把洞堵死了）
			bot_y = gcy + sqrt(gr * gr - lx * lx)
		var hgt := gh - bot_y
		if hgt <= 0.1:
			continue
		var strip: MeshInstance3D = arena._add_box(gate_node,
			Vector3(gw / float(gstrips) * 1.04, hgt, gth),
			Vector3(lx, bot_y + hgt * 0.5, 0.0), plaster)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 墙面雨痕：白墙不发光，靠近地面压几条脏污
	for st2 in 3:
		var sx := rng.randf_range(-gw * 0.42, gw * 0.42)
		arena._add_box(gate_node, Vector3(rng.randf_range(18.0, 34.0), rng.randf_range(90.0, 180.0), 2.0),
			Vector3(sx, rng.randf_range(80.0, 200.0), gth * 0.5 + 1.2),
			_alpha(Color("5E5C4E"), 0.14))
	# 墙顶压瓦檐，与院墙连成一体
	_no_shadow(arena._add_box(gate_node, Vector3(gw + 24.0, 18.0, gth + 16.0),
		Vector3(0, gh + 9.0, 0.0), tile))
	# 砖券：前后两面各两圈逐层收口，浅灰砖与白墙同色系，券边凸出墙面有厚度
	for face: float in [-1.0, 1.0]:
		for layer in 2:
			var rr2 := gr + 12.0 + float(layer) * 10.0
			var bw2 := 27.0 - float(layer) * 5.0
			var bd := 30.0 - float(layer) * 6.0
			for vi in 17:
				var va := PI * float(vi) / 16.0
				var vb: MeshInstance3D = arena._add_box(gate_node,
					Vector3(bw2, bd, 18.0),
					Vector3(cos(va) * rr2, gcy + sin(va) * rr2,
						face * (gth * 0.5 + 4.0 - float(layer) * 3.0)), arch_brick)
				vb.rotation.z = va + PI * 0.5
				vb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# 门套 / 抱框 + 门槛石
	for side: float in [-1.0, 1.0]:
		_no_shadow(arena._add_box(gate_node, Vector3(24.0, gcy + gr * 0.55, gth + 10.0),
			Vector3(side * (gr + 10.0), (gcy + gr * 0.55) * 0.5, 0.0), stone))
	_no_shadow(arena._add_box(gate_node, Vector3(gr * 2.0 + 44.0, 16.0, gth + 28.0),
		Vector3(0, 8.0, 0.0), bank))
	# 洞内小院：铺地 + 太湖石 + 竹丛 + 影壁，保证从门洞看进去有景而不是空场
	_no_shadow(arena._add_box(gate_node, Vector3(1100.0, 8.0, 920.0), Vector3(0, 4.0, -440.0), court))
	for k in 5:
		var s := _sphere(rng.randf_range(32.0, 54.0),
			gate_node.to_global(Vector3(-96.0 + rng.randf_range(-36.0, 36.0),
				rng.randf_range(42.0, 150.0), -150.0 + rng.randf_range(-26.0, 26.0))), rock, 8)
		s.scale = Vector3(rng.randf_range(0.8, 1.2), rng.randf_range(1.4, 2.2), rng.randf_range(0.7, 1.1))
		s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_bamboo_clump(gate_node.to_global(Vector3(150.0, 0.0, -150.0)), 500.0,
		"res://assets/textures/tree01a.png", Color("8FB06B"), rng)
	_bamboo_clump(gate_node.to_global(Vector3(-166.0, 0.0, -205.0)), 420.0,
		"res://assets/textures/tree01a.png", Color("7FA05E"), rng)
	# 门内正对一道影壁做底景：宽度足以挡住整个门洞的透视锥，把棋盘与远景白墙都挡在外面
	var scr_z := -300.0
	_no_shadow(arena._add_box(gate_node, Vector3(1460.0, 40.0, 70.0), Vector3(0, 20.0, scr_z), bank))
	_no_shadow(arena._add_box(gate_node, Vector3(1400.0, 310.0, 44.0), Vector3(0, 195.0, scr_z), plaster))
	# 影壁瓦顶：压顶出檐 + 一排瓦当，顶面有厚度
	_no_shadow(arena._add_box(gate_node, Vector3(1500.0, 30.0, 86.0), Vector3(0, 365.0, scr_z), tile))
	_no_shadow(arena._add_box(gate_node, Vector3(1512.0, 12.0, 26.0), Vector3(0, 346.0, scr_z + 32.0), tile))
	for k in 15:
		_no_shadow(arena._add_box(gate_node, Vector3(18.0, 18.0, 8.0),
			Vector3(-630.0 + float(k) * 90.0, 348.0, scr_z + 50.0), tile))
	# 影壁中心：石框 + 深色匾心，远看不是一块大白板
	_no_shadow(arena._add_box(gate_node, Vector3(520.0, 190.0, 6.0), Vector3(0, 190.0, scr_z + 24.0), stone))
	_no_shadow(arena._add_box(gate_node, Vector3(470.0, 150.0, 6.0), Vector3(0, 190.0, scr_z + 28.0),
		_mat(Color("4A4A3C"), 0.9)))
	# 院墙上的雨痕与苔痕，避免又是一块白板
	for st3 in 5:
		arena._add_box(gate_node, Vector3(rng.randf_range(20.0, 40.0), rng.randf_range(70.0, 160.0), 2.0),
			Vector3(rng.randf_range(-600.0, 600.0), rng.randf_range(80.0, 380.0), scr_z + 23.0),
			_alpha(Color("5E5C4E"), 0.20))
	for st4 in 4:
		_no_shadow(arena._add_box(gate_node, Vector3(rng.randf_range(80.0, 160.0), rng.randf_range(14.0, 28.0), 3.0),
			Vector3(rng.randf_range(-620.0, 620.0), rng.randf_range(8.0, 24.0), scr_z + 24.0),
			_alpha(Color("4E5A34"), 0.30)))
	# 石灯：座 + 柱 + 灯室 + 小顶
	_no_shadow(arena._add_box(gate_node, Vector3(58.0, 20.0, 58.0), Vector3(150.0, 10.0, -170.0), stone))
	_no_shadow(arena._add_box(gate_node, Vector3(22.0, 96.0, 22.0), Vector3(150.0, 68.0, -170.0), stone))
	_no_shadow(arena._add_box(gate_node, Vector3(54.0, 46.0, 54.0), Vector3(150.0, 139.0, -170.0), _mat(Color("6A4A22"), 0.6, 0.2)))
	_no_shadow(arena._add_box(gate_node, Vector3(70.0, 16.0, 70.0), Vector3(150.0, 170.0, -170.0), stone))
	# 门洞正中偏左立一块高太湖石，和竹丛一起挡住直望
	var rk := _sphere(56.0, gate_node.to_global(Vector3(-84.0, 108.0, -198.0)), rock, 8)
	rk.scale = Vector3(0.9, 2.2, 0.8)
	rk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# 曲廊：木柱、栏杆、格扇、双坡瓦顶
	var corridor_r := deck + 90.0
	var ca0 := 5.15
	var ca1 := 5.95
	var bays := 7
	for i in bays:
		var a := ca0 + (ca1 - ca0) * (float(i) + 0.5) / float(bays)
		var p := Vector3(cos(a) * corridor_r, 0, sin(a) * corridor_r)
		var yaw := -a
		var dir := Vector3(cos(a), 0.0, sin(a))
		var tang := Vector3(-sin(a), 0.0, cos(a))
		_no_shadow(_box(Vector3(150.0, 22.0, 190.0), p + Vector3(0, GY + 11.0, 0), bank, yaw))
		for side: float in [-1.0, 1.0]:
			_cyl(11.0, 13.0, 214.0, p + dir * float(side) * 70.0 + Vector3(0, GY + 107.0, 0), wood, 8)
		# 外侧后墙 + 木裙，内侧做通透栏杆：是廊，不是贴在墙外的黑纱窗
		_no_shadow(_box(Vector3(18.0, 246.0, 182.0), p + dir * 62.0 + Vector3(0, GY + 123.0, 0), plaster, yaw))
		_no_shadow(_box(Vector3(6.0, 58.0, 182.0), p + dir * 50.0 + Vector3(0, GY + 29.0, 0), wood, yaw))
		for bi in 9:
			var bt := (float(bi) - 4.0) * 20.0
			_no_shadow(_box(Vector3(4.0, 62.0, 4.0),
				p + tang * bt - dir * 58.0 + Vector3(0, GY + 31.0, 0), wood, yaw))
		_no_shadow(_box(Vector3(7.0, 7.0, 180.0), p - dir * 58.0 + Vector3(0, GY + 65.0, 0), wood, yaw))
		# 连檐单坡顶：后墙压到内侧檐口，整条连成一片，不再是一块块悬空板
		var r_depth := 172.0
		var r_rise := 56.0
		var r_slope := sqrt(r_depth * r_depth + r_rise * r_rise)
		var r_ang := atan2(r_rise, r_depth)
		var slope_in := _box(Vector3(r_slope, 10.0, 206.0),
			p + Vector3(0, GY + 232.0, 0), tile, yaw)
		slope_in.rotation.z = r_ang
		_no_shadow(_box(Vector3(10.0, 10.0, 200.0), p - dir * 92.0 + Vector3(0, GY + 222.0, 0), tile, yaw))
	# 太湖石：瘦高嶙峋的岩峰，带苔点
	for ca: float in [0.15, 1.58, 2.50, 4.75, 5.95]:
		if _blocked(ca):
			continue
		var cr := deck + rng.randf_range(-2.0, 50.0)
		for k in 4:
			var s := _sphere(rng.randf_range(22.0, 40.0),
				Vector3(cos(ca) * cr + rng.randf_range(-40.0, 40.0), GY + rng.randf_range(34.0, 130.0),
					sin(ca) * cr + rng.randf_range(-34.0, 34.0)), rock, 8)
			s.scale = Vector3(rng.randf_range(0.75, 1.3), rng.randf_range(1.3, 2.2), rng.randf_range(0.7, 1.15))
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_moss_patch(cos(ca) * cr, GY + 30.0, sin(ca) * cr, moss, rng)
	# 竹林：成丛、按真实高度，叶片是小卡片
	for ca: float in [0.12, 1.55, 1.98, 2.38, 5.52, 5.92, 6.10]:
		if _blocked(ca):
			continue
		var cr := deck + rng.randf_range(70.0, 150.0)
		var ba := ca + rng.randf_range(-0.08, 0.08)
		var br := cr + rng.randf_range(-24.0, 24.0)
		_bamboo_clump(Vector3(cos(ba) * br, GY, sin(ba) * br), rng.randf_range(440.0, 620.0),
			"res://assets/textures/tree01a.png", Color("8FB06B"), rng)
	# 垂柳：水边三株。树干收细、冠层下移，不再在 270° 露出两根孤立粗棕光杆
	for ca: float in [2.15, 5.80, 2.62]:
		var wr := deck + 46.0 + rng.randf_range(-6.0, 22.0)
		var wp := Vector3(cos(ca) * wr, GY, sin(ca) * wr)
		_no_shadow(_cyl(22.0, 26.0, 6.0, wp + Vector3(0, 3.0, 0), moss, 10))
		_cyl(9.0, 13.0, 300.0, wp + Vector3(0, 150.0, 0), wood, 10)
		var strand_mat := _card_mat("res://assets/textures/tree01a.png", Color("9BC07A"), 30.0, 0.55)
		var wmat := _card_mat("res://assets/textures/tree01a.png", Color("9BC07A"), 36.0, 0.55)
		for s in 14:
			# 柳条：从冠层向下垂的细叶簇，替代原来的竖条
			var sa := TAU * float(s) / 14.0
			var hp := wp + Vector3(cos(sa) * rng.randf_range(38.0, 88.0),
				rng.randf_range(95.0, 175.0), sin(sa) * rng.randf_range(38.0, 88.0))
			_leaf_cluster(hp, 24.0, -80.0, -18.0, 4, 8.0, 16.0, strand_mat, rng)
		_leaf_cluster(wp + Vector3(0, 120.0, 0), 44.0, -40.0, 40.0, 10, 14.0, 26.0, wmat, rng)
		_leaf_cluster(wp + Vector3(0, 190.0, 0), 62.0, -30.0, 60.0, 20, 18.0, 34.0, wmat, rng)
	# 荷池：水面荷叶、花苞
	for i in 62:
		var la := rng.randf() * TAU
		var lr := deck + rng.randf_range(16.0, 170.0)
		var lp := Vector3(cos(la) * lr, GY + 4.0, sin(la) * lr)
		_no_shadow(_cyl(rng.randf_range(24.0, 56.0), rng.randf_range(24.0, 56.0), 2.0, lp, pad_mat, 10))
		if i % 6 == 0:
			var bud := _cone(rng.randf_range(8.0, 14.0), rng.randf_range(34.0, 62.0), lp + Vector3(0, 24.0, 0), bud_mat, 6)
			bud.rotation.z = rng.randf_range(-0.12, 0.12)
	# 石桥：斜跨水面
	var bridge_a := 2.62
	for i in 8:
		var t := float(i) / 7.0
		var rr := lerpf(deck + 30.0, deck + 300.0, t)
		var bp2 := Vector3(cos(bridge_a) * rr, GY + 26.0 + sin(t * PI) * 22.0, sin(bridge_a) * rr)
		_no_shadow(_box(Vector3(120.0, 14.0, 78.0), bp2, stone, -bridge_a))
		if i % 2 == 0:
			_no_shadow(_box(Vector3(8.0, 48.0, 8.0),
				bp2 + Vector3(cos(bridge_a + PI * 0.5) * 50.0, 26.0, sin(bridge_a + PI * 0.5) * 50.0), wood, -bridge_a))
	# 墙后密林：卡片树冠连成起伏的绿带，压住天际线
	# ---- 中景：墙后的树，叶簇小卡片 ----
	for i in 12:
		var ta2 := 1.75 + 3.35 * float(i) / 11.0 + rng.randf_range(-0.05, 0.05)
		var tr := deck + rng.randf_range(250.0, 520.0)
		var tp2 := Vector3(cos(ta2) * tr, GY, sin(ta2) * tr)
		_card_tree(tp2, rng.randf_range(520.0, 820.0),
			"res://assets/textures/tree01a.png",
			Color("86A868"), rng, 0.38)
	# ---- 远景树线：更小更灰，压住镇子轮廓（推到相机轨道之外，避免贴脸成绿幕） ----
	var far_leaf := _card_mat("res://assets/textures/tree01a.png", Color("7E9A88"), 64.0, 0.12)
	for i in 34:
		var fa2 := TAU * float(i) / 34.0 + rng.randf_range(-0.04, 0.04)
		var fr2 := deck + rng.randf_range(1700.0, 2500.0)
		var fp2 := Vector3(cos(fa2) * fr2, GY, sin(fa2) * fr2)
		var fh2 := rng.randf_range(480.0, 760.0)
		_leaf_cluster(fp2 + Vector3(0, fh2 * 0.45, 0), fh2 * 0.24, -fh2 * 0.18, fh2 * 0.45,
			6, fh2 * 0.05, fh2 * 0.08, far_leaf, rng)
	# ---- 中景：墙外水乡民居，白墙黛瓦 + 马头墙，而不是白盒子 ----
	for i in 16:
		var fa := TAU * float(i) / 16.0 + 0.10 + rng.randf_range(-0.035, 0.035)
		var fr := deck + rng.randf_range(640.0, 1160.0)
		var fp := Vector3(cos(fa) * fr, GY, sin(fa) * fr)
		var fw := rng.randf_range(250.0, 360.0)
		var fd := fw * rng.randf_range(0.66, 0.88)
		var fh := rng.randf_range(200.0, 290.0)
		_jiangnan_house(fp, fw, fd, fh, -fa - PI * 0.5 + rng.randf_range(-0.30, 0.30),
			plaster, tile, darkwood, stone, bank, rng)
		# 院墙：几户人家围出小院，让镇子有院落感
		if i % 2 == 0:
			_arc_wall(fa - 0.075, fa + 0.075, fr + fw * 0.78, GY, 130.0, 16.0, plaster, 7)
			_arc_wall(fa - 0.045, fa + 0.045, fr + fw * 0.98, GY, 110.0, 14.0, bank, 6)
	# ---- 远塔剪影：两座，前后错开 ----
	for pi in 2:
		var pa: float = float([4.85, 2.55][pi])
		var pr: float = float([deck + 2100.0, deck + 2900.0][pi])
		var tp3 := Vector3(cos(pa) * pr, GY, sin(pa) * pr)
		var tw := 150.0 if pi == 0 else 120.0
		var tint := Color("C8D2CE") if pi == 0 else Color("BCCACB")
		for tier in 6:
			_no_shadow(_cyl(tw * 0.82, tw, 90.0, tp3 + Vector3(0, GY + 45.0 + float(tier) * 108.0, 0), _mat(tint, 1.0), 8))
			_no_shadow(_cyl(4.0, tw * 1.22, 30.0, tp3 + Vector3(0, GY + 108.0 + float(tier) * 108.0, 0), _mat(tint.darkened(0.25), 1.0), 8))
			tw *= 0.82
		_no_shadow(_cone(16.0, 100.0, tp3 + Vector3(0, GY + 745.0, 0), _mat(tint, 1.0), 6))
	# ---- 远山：三层剪影环，越远越灰蓝 ----
	_ridge_ring(deck + 2600.0, 900.0, Color("4A6258"), 3101, 6.0)
	_ridge_ring(deck + 3700.0, 1200.0, Color("5A767C"), 1707, 5.0)
	_ridge_ring(deck + 4900.0, 1600.0, Color("6F8F98"), 4404, 4.0)
	# ---- 地被：墙外草地补灌木、草簇与树丛，不再是一块空绿毯 ----
	var bush_a := _mat(Color("557A44"), 0.95)
	var bush_b := _mat(Color("435F36"), 0.96)
	var tuft := _mat(Color("6E9450"), 0.94)
	for i in 46:
		var ba := rng.randf() * TAU
		var br := deck + rng.randf_range(400.0, 1350.0)
		var bp := Vector3(cos(ba) * br, GY, sin(ba) * br)
		var bs := rng.randf_range(26.0, 58.0)
		var bush := _sphere(bs, bp + Vector3(0, bs * 0.45, 0), bush_a if i % 2 == 0 else bush_b, 7)
		bush.scale = Vector3(1.25, 0.72, 1.05)
		_no_shadow(bush)
		for t in 3:
			var tp := bp + Vector3(rng.randf_range(-60.0, 60.0), 0, rng.randf_range(-60.0, 60.0))
			_no_shadow(_cone(rng.randf_range(7.0, 13.0), rng.randf_range(26.0, 44.0),
				tp + Vector3(0, 16.0, 0), tuft, 4))
	# 院外的树丛：比墙内竹林低一层，给草地加竖向量感
	for i in 7:
		var ta3 := TAU * float(i) / 7.0 + rng.randf_range(-0.25, 0.25)
		var tr3 := deck + rng.randf_range(520.0, 1200.0)
		_card_tree(Vector3(cos(ta3) * tr3, GY, sin(ta3) * tr3), rng.randf_range(420.0, 620.0),
			"res://assets/textures/tree01a.png", Color("7FA060"), rng, 0.42)
	# ---- 远雾：只留在镇子后方的高处，别在草地上压出白斑 ----
	for i in 10:
		var ma2 := rng.randf() * TAU
		var mr := deck + rng.randf_range(1500.0, 2400.0)
		var mist := _sphere(rng.randf_range(260.0, 420.0),
			Vector3(cos(ma2) * mr, GY + rng.randf_range(220.0, 380.0), sin(ma2) * mr),
			_alpha(Color("EAF2EA"), 0.045), 16)
		mist.scale = Vector3(2.2, 0.30, 1.8)
		_no_shadow(mist)
	# ---- 逆光暖灯 + 冷色补光 ----
	_light(Vector3(cos(3.35) * (deck + 320.0), 460.0, sin(3.35) * (deck + 320.0)), Color("ffe0b8"), 1.6, 1900.0)
	_light(Vector3(cos(0.70) * (deck - 420.0), 240.0, sin(0.70) * (deck - 420.0)), Color("cfe8d8"), 0.45, 1100.0)
	# ---- 飘落花瓣 ----
	for i in 18:
		var pa2 := rng.randf() * TAU
		var pr := deck + rng.randf_range(60.0, 620.0)
		var petal := _sphere(4.5, Vector3(cos(pa2) * pr, GY + rng.randf_range(80.0, 280.0), sin(pa2) * pr), petal_mat, 4)
		_no_shadow(petal)
		_drift.append({"n": petal, "v": Vector3(rng.randf_range(-18.0, 18.0), rng.randf_range(-6.0, 4.0), rng.randf_range(-18.0, 18.0)),
			"lim": Vector3(deck + 900.0, 0.0, deck + 900.0)})


# ---------------------------------------------------------------- 9 太和殿·金砖广场

## 在建筑坐标系里摆盒子：lx 沿檐口方向，lz 沿进深（+z 朝棋盘），ly 为离地高
func _ob(size: Vector3, center: Vector3, f: Vector3, r: Vector3, lx: float, ly: float, lz: float,
		mat: Material, yaw: float) -> MeshInstance3D:
	return _box(size, center + r * lx + f * lz + Vector3(0, ly, 0), mat, yaw)


## 四坡瓦顶：自建四个梯形瓦面，UV 明确沿檐口 / 沿坡向给出。
## 旧实现用 CylinderMesh + 父节点非等比缩放，瓦垄 UV 被拉成斜向，远看像编织席。
func _hip_roof(center: Vector3, f: Vector3, r: Vector3, lx: float, lz: float, y: float,
		w: float, d: float, h: float, yaw: float, mat: Material, ridge_mat: Material,
		parent: Node3D = null) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = center + r * lx + f * lz + Vector3(0, y, 0)
	pivot.rotation.y = yaw
	var host: Node3D = parent if parent != null else self
	host.add_child(pivot)
	var hw := w * 0.5
	var hd := d * 0.5
	var tw := w * 0.07
	var td := d * 0.07
	# 四个坡面：底边两点 + 顶边两点，从外向内看逆时针
	var quads := [
		[Vector3(-hw, 0.0, hd), Vector3(hw, 0.0, hd), Vector3(tw, h, td), Vector3(-tw, h, td)],
		[Vector3(hw, 0.0, hd), Vector3(hw, 0.0, -hd), Vector3(tw, h, -td), Vector3(tw, h, td)],
		[Vector3(hw, 0.0, -hd), Vector3(-hw, 0.0, -hd), Vector3(-tw, h, -td), Vector3(tw, h, -td)],
		[Vector3(-hw, 0.0, -hd), Vector3(-hw, 0.0, hd), Vector3(-tw, h, td), Vector3(-tw, h, -td)],
	]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for q in quads:
		var a: Vector3 = q[0]
		var b: Vector3 = q[1]
		var c: Vector3 = q[2]
		var e: Vector3 = q[3]
		# UV 直接用真实尺寸：横向每 70 一道瓦垄，纵向每 90 一行瓦
		var du := a.distance_to(b) / 70.0
		var dv := a.distance_to(e) / 90.0
		var uvs: Array = [Vector2(0.0, 0.0), Vector2(du, 0.0), Vector2(du, dv), Vector2(0.0, dv)]
		var vs: Array = [a, b, c, e]
		# Godot 正面按顺时针判定：0-2-1 / 0-3-2 才是外朝向
		for idx: int in [0, 2, 1, 0, 3, 2]:
			st.set_uv(uvs[idx])
			st.add_vertex(vs[idx])
	# 顶面封口
	var cap: Array = [Vector3(tw, h, td), Vector3(tw, h, -td), Vector3(-tw, h, -td), Vector3(-tw, h, td)]
	var capuv: Array = [Vector2(tw / 70.0, td / 90.0), Vector2(tw / 70.0, -td / 90.0),
		Vector2(-tw / 70.0, -td / 90.0), Vector2(-tw / 70.0, td / 90.0)]
	for idx: int in [0, 2, 1, 0, 3, 2]:
		st.set_uv(capuv[idx])
		st.add_vertex(cap[idx])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	# UV 已是"瓦垄/瓦行"单位，材质里的计数统一按 1 处理
	var m := mat
	if mat is ShaderMaterial:
		var sm := (mat as ShaderMaterial).duplicate() as ShaderMaterial
		sm.set_shader_parameter("ridges", 1.0)
		sm.set_shader_parameter("courses", 1.0)
		m = sm
	mi.material_override = m
	pivot.add_child(mi)
	# 檐口瓦当：每条瓦垄端头一颗半圆瓦头（短圆柱端面），逐垄对齐，封住檐口
	if w > 560.0:
		var cup := CylinderMesh.new()
		cup.top_radius = 9.5
		cup.bottom_radius = 9.5
		cup.height = 7.0
		cup.radial_segments = 14
		for q in quads:
			var qa: Vector3 = q[0]
			var qb: Vector3 = q[1]
			var qe: Vector3 = q[3]
			var nr := int(maxf(2.0, roundf(qa.distance_to(qb) / 70.0)))
			var ed := (qb - qa).normalized()
			var sd := (qe - qa).normalized()
			# 正交基：X 沿檐口、Y 沿坡向、Z 为瓦面法线；旧版直接用 ed/sd 当 X/Y，
			# 两者不垂直会把瓦当剪切成斜置，看起来离开瓦面悬空。
			var bz2 := ed.cross(sd).normalized()
			var bx2 := sd.cross(bz2).normalized()
			var by2 := sd
			for wr in nr:
				var t2 := (float(wr) + 0.5) / float(nr)
				# 瓦当整颗压进瓦面（沿坡向内移 6），圆头一半露出，端面与檐口齐平，缝隙为 0
				var pp: Vector3 = qa + ed * (qa.distance_to(qb) * t2) + sd * 6.0
				var wd := MeshInstance3D.new()
				wd.mesh = cup
				wd.material_override = ridge_mat
				wd.transform = Transform3D(Basis(bx2, by2, bz2), pp)
				wd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				pivot.add_child(wd)
	# 正脊
	var bm := BoxMesh.new()
	bm.size = Vector3(w * 0.32, maxf(h * 0.09, 6.0), 24.0)
	var ridge := MeshInstance3D.new()
	ridge.mesh = bm
	ridge.material_override = ridge_mat
	ridge.position = Vector3(0, h, 0)
	pivot.add_child(ridge)
	# 四角起翘
	for sx: float in [-1.0, 1.0]:
		for sz: float in [-1.0, 1.0]:
			var tb := BoxMesh.new()
			tb.size = Vector3(w * 0.08, maxf(h * 0.12, 6.0), 18.0)
			var tip := MeshInstance3D.new()
			tip.mesh = tb
			tip.material_override = ridge_mat
			# 内端埋进瓦面，外端沿两个方向翘起；旧版只绕 Z 转且中心落在角点上，
			# 侧后方那两根会整体悬在轮廓外，像两根黑棒飘在空中。
			tip.position = Vector3(sx * (hw - w * 0.03), h * 0.05, sz * (hd - d * 0.03))
			tip.rotation = Vector3(-sz * 0.30, 0.0, sx * 0.34)
			pivot.add_child(tip)
	return pivot


## 江南民居：石基 + 白墙 + 木裙板门窗 + 双坡黛瓦 + 马头墙，远看是院落而不是白盒子
func _jiangnan_house(pos: Vector3, w: float, d: float, h: float, yaw: float,
		wall_mat: Material, roof_mat: Material, wood_mat: Material, stone_mat: Material,
		base_mat: Material, rng: RandomNumberGenerator) -> void:
	var front := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := Vector3(cos(yaw), 0.0, -sin(yaw))
	# 台基
	_no_shadow(_box(Vector3(w * 1.08, 22.0, d * 1.08), pos + Vector3(0, 11.0, 0), base_mat, yaw))
	# 白墙
	_no_shadow(_box(Vector3(w, h, d), pos + Vector3(0, 22.0 + h * 0.5, 0), wall_mat, yaw))
	# 面向院子的一面：木裙板、门槛、窗
	_no_shadow(_box(Vector3(w * 0.96, h * 0.18, 8.0),
		pos + front * (d * 0.5 + 4.0) + Vector3(0, 22.0 + h * 0.09, 0), wood_mat, yaw))
	for k in 3:
		var off := (float(k) - 1.0) * w * 0.27
		_no_shadow(_box(Vector3(w * 0.15, h * 0.38, 5.0),
			pos + front * (d * 0.5 + 7.0) + side * off + Vector3(0, 22.0 + h * 0.30, 0), wood_mat, yaw))
		_no_shadow(_box(Vector3(w * 0.16, 4.0, 6.0),
			pos + front * (d * 0.5 + 9.0) + side * off + Vector3(0, 22.0 + h * 0.30, 0),
			_mix_toward(wood_mat, Color("E8DCC4"), 0.35), yaw))
		_no_shadow(_box(Vector3(4.0, h * 0.40, 6.0),
			pos + front * (d * 0.5 + 9.0) + side * off + Vector3(0, 22.0 + h * 0.30, 0),
			_mix_toward(wood_mat, Color("E8DCC4"), 0.35), yaw))
	# 硬山山墙：两端加高，压出封火山墙的轮廓
	for s: float in [-1.0, 1.0]:
		var gc := pos + side * (s * w * 0.5)
		_no_shadow(_box(Vector3(16.0, h * 1.66, d * 0.94), gc + Vector3(0, 22.0 + h * 0.83, 0), wall_mat, yaw))
		_no_shadow(_box(Vector3(22.0, 15.0, d * 0.96), gc + Vector3(0, 22.0 + h * 1.66, 0), roof_mat, yaw))
		for e: float in [-1.0, 1.0]:
			var wc := gc + front * (e * d * 0.34)
			_no_shadow(_box(Vector3(15.0, h * 1.30, d * 0.22), wc + Vector3(0, 22.0 + h * 0.65, 0), wall_mat, yaw))
			_no_shadow(_box(Vector3(20.0, 12.0, d * 0.24), wc + Vector3(0, 22.0 + h * 1.30, 0), roof_mat, yaw))
	# 双坡黛瓦：两片斜面 + 正脊
	var roof_y := 22.0 + h * 1.06
	var rise := h * 0.44
	var half := d * 0.60
	var ang := atan2(rise, half)
	for s: float in [-1.0, 1.0]:
		var slab := _box(Vector3(w * 1.22, 11.0, sqrt(half * half + rise * rise) * 1.06),
			pos + front * (s * half * 0.5) + Vector3(0, roof_y + rise * 0.5, 0), roof_mat, yaw)
		slab.rotation = Vector3(s * ang, yaw, 0.0)
	_no_shadow(_box(Vector3(w * 1.10, 15.0, 20.0), pos + Vector3(0, roof_y + rise + 3.0, 0), wood_mat, yaw))
	for s: float in [-1.0, 1.0]:
		_no_shadow(_box(Vector3(24.0, 26.0, 16.0),
			pos + side * (s * w * 0.52) + Vector3(0, roof_y + rise + 12.0, 0), wood_mat, yaw))


## 值房 / 廊庑：石台基 + 后墙与山墙 + 前檐柱列 + 木门窗 + 灰瓦顶
func _court_house(pos: Vector3, yaw: float, w: float, d: float, h: float, bays: int,
		wall_mat: Material, roof_mat: Material, wood_mat: Material, stone_mat: Material,
		window_mat: Material, ridge_mat: Material) -> void:
	var front := Vector3(sin(yaw), 0.0, cos(yaw))
	var side := Vector3(cos(yaw), 0.0, -sin(yaw))
	_no_shadow(_box(Vector3(w * 1.05, 26.0, d * 1.10), pos + Vector3(0, 13.0, 0), stone_mat, yaw))
	# 后墙 + 两山墙：不是一根柱子顶个顶，而是有围合的房身
	_box(Vector3(w, h, 26.0), pos - front * (d * 0.5) + Vector3(0, 26.0 + h * 0.5, 0), wall_mat, yaw)
	for s: float in [-1.0, 1.0]:
		_box(Vector3(26.0, h, d), pos + side * (s * w * 0.5) + Vector3(0, 26.0 + h * 0.5, 0), wall_mat, yaw)
	# 前檐柱列
	for i in bays + 1:
		var off := (float(i) / float(bays) - 0.5) * w * 0.94
		_cyl(13.0, 15.0, h * 0.80,
			pos + side * off + front * (d * 0.5 - 12.0) + Vector3(0, 26.0 + h * 0.40, 0), wood_mat, 10)
	# 开间：裙板 + 窗 + 中间一间做门
	for i in bays:
		var off := ((float(i) + 0.5) / float(bays) - 0.5) * w * 0.94
		var bw := w * 0.94 / float(bays)
		_box(Vector3(bw * 0.86, h * 0.30, 8.0),
			pos + side * off + front * (d * 0.5 - 5.0) + Vector3(0, 26.0 + h * 0.15, 0), wood_mat, yaw)
		_box(Vector3(bw * 0.50, h * 0.30, 6.0),
			pos + side * off + front * (d * 0.5 - 3.0) + Vector3(0, 26.0 + h * 0.54, 0), window_mat, yaw)
		if i == bays / 2:
			_box(Vector3(bw * 0.40, h * 0.46, 10.0),
				pos + side * off + front * (d * 0.5 - 1.0) + Vector3(0, 26.0 + h * 0.23, 0),
				_mat(Color("3A2418"), 0.9), yaw)
	# 额枋 + 灰瓦顶
	_box(Vector3(w * 1.02, 26.0, 20.0),
		pos + front * (d * 0.5 - 10.0) + Vector3(0, 26.0 + h * 0.84, 0), wood_mat, yaw)
	_hip_roof(pos, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 26.0 + h * 0.88,
		w * 1.14, d * 1.26, h * 0.42, yaw, roof_mat, ridge_mat)


func _suzhou_gate_panel(a: float, wall_r: float, plaster: Material, tile: Material,
		bank: Material, stone: Material, arch_brick: Material) -> void:
	var gp := Vector3(cos(a) * wall_r, 0, sin(a) * wall_r)
	var node := Node3D.new()
	node.position = gp + Vector3(0, GY, 0)
	add_child(node)
	node.look_at(Vector3(0, node.position.y, 0), Vector3.UP)
	var gw := 620.0
	var gh := 520.0
	var gr := 150.0
	var gcy := 260.0
	var gth := 44.0
	var gstrips := 16
	for si in gstrips:
		var lx := (float(si) + 0.5) / float(gstrips) * gw - gw * 0.5
		var bot := 0.0
		if absf(lx) < gr:
			bot = gcy + sqrt(maxf(0.0, gr * gr - lx * lx))
		var hgt := gh - bot
		if hgt <= 0.1:
			continue
		var strip: MeshInstance3D = arena._add_box(node,
			Vector3(gw / float(gstrips) * 1.04, hgt, gth),
			Vector3(lx, bot + hgt * 0.5, 0.0), plaster)
		strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for face: float in [-1.0, 1.0]:
		for layer in 2:
			var rr2 := gr + 12.0 + float(layer) * 10.0
			var bw2 := 27.0 - float(layer) * 5.0
			var bd := 30.0 - float(layer) * 6.0
			for vi in 17:
				var va := PI * float(vi) / 16.0
				var vb: MeshInstance3D = arena._add_box(node,
					Vector3(bw2, bd, 18.0),
					Vector3(cos(va) * rr2, gcy + sin(va) * rr2,
						face * (gth * 0.5 + 4.0 - float(layer) * 3.0)), arch_brick)
				vb.rotation.z = va + PI * 0.5
				vb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for side: float in [-1.0, 1.0]:
		_no_shadow(arena._add_box(node, Vector3(24.0, gh * 0.55, gth + 10.0),
			Vector3(side * (gr + 10.0), gh * 0.275, 0.0), stone))
	_no_shadow(arena._add_box(node, Vector3(gr * 2.0 + 44.0, 14.0, gth + 26.0),
		Vector3(0, 7.0, 0.0), bank))
	_no_shadow(arena._add_box(node, Vector3(gw + 30.0, 20.0, gth + 18.0),
		Vector3(0, gh + 10.0, 0.0), tile))


func _taihe() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261130
	var g := grow
	var hs := pow(g, 0.55)
	var ring_r := 940.0 * g
	var deck := ring_r + 700.0 * g + 200.0
	# CC0 PBR 贴图（与拙政园共用）：砖 / 瓦 / 灰泥 / 木
	var b_c := "res://assets/pbr/bricks/Bricks075A_2K-JPG_Color.jpg"
	var b_n := "res://assets/pbr/bricks/Bricks075A_2K-JPG_NormalGL.jpg"
	var b_r := "res://assets/pbr/bricks/Bricks075A_2K-JPG_Roughness.jpg"
	var r_c := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_Color.jpg"
	var r_n := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_NormalGL.jpg"
	var r_r := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_Roughness.jpg"
	var p_c := "res://assets/pbr/plaster/Plaster001_2K-JPG_Color.jpg"
	var p_n := "res://assets/pbr/plaster/Plaster001_2K-JPG_NormalGL.jpg"
	var p_r := "res://assets/pbr/plaster/Plaster001_2K-JPG_Roughness.jpg"
	var w_c := "res://assets/pbr/wood/Wood066_2K-JPG_Color.jpg"
	var w_n := "res://assets/pbr/wood/Wood066_2K-JPG_NormalGL.jpg"
	var w_r := "res://assets/pbr/wood/Wood066_2K-JPG_Roughness.jpg"
	# 广场灰砖：比棋盘冷、压暗一档，和金砖圆盘拉开明暗
	var ground_far := _tex_mat(b_c, 0.0018, Color(0.40, 0.41, 0.43), 1.0, 0.0, 0.35, true, b_n, b_r)
	var plaza := _tex_mat(b_c, 0.0028, Color(0.60, 0.62, 0.65), 0.96, 0.0, 0.55, true, b_n, b_r)
	# 金砖：暖褐带包浆，细密砖缝
	var brick := _tex_mat(b_c, 0.0022, Color(0.78, 0.66, 0.50), 0.84, 0.0, 0.62, true, b_n, b_r)
	var seam := _mat(Color("4A4236"), 1.0)
	# 汉白玉 / 红墙 / 红柱 / 金瓦
	var marble := _tex_mat(p_c, 0.0058, Color(0.86, 0.85, 0.81), 0.88, 0.0, 0.35, true, p_n, p_r)
	var marble_dk := _tex_mat(p_c, 0.0080, Color(0.68, 0.66, 0.61), 0.90, 0.0, 0.40, true, p_n, p_r)
	var redwall := _tex_mat(p_c, 0.0050, Color(0.58, 0.17, 0.13), 0.86, 0.0, 0.40, true, p_n, p_r)
	var redcol := _tex_mat(w_c, 0.0075, Color(0.80, 0.24, 0.16), 0.62, 0.0, 0.45, true, w_n, w_r)
	var door := _lattice_mat(Color("5A1E14"), Color("CFA85E"), 4.0, 7.0)
	var goldroof := _gold_roof_mat(Color("9E6E2A"), 40.0)
	var goldtrim := _mat(Color("D8A94E"), 0.32, 0.58)
	# 值房 / 库房：灰瓦，避免外圈全被金瓦包成一圈
	var greyroof := _mat(Color("4E5459"), 0.62, 0.10)
	var teal := _tex_mat(p_c, 0.010, Color(0.13, 0.30, 0.31), 0.80, 0.0, 0.30, true, p_n, p_r)
	var bronze := _mat(Color("6E6A52"), 0.44, 0.72)
	var bronze_dk := _mat(Color("4A4A3A"), 0.56, 0.62)
	var leaf_far := _card_mat("res://assets/textures/tree01a.png", Color("5A7050"), 120.0, 0.10)

	# ---- 地面与铺装 ----
	_plane(26000.0, GY, ground_far)
	# 广场灰砖
	_no_shadow(_disc(4200.0 * g, 3.6, 1.4, plaza, 96))
	# 中央金砖圆盘：比环道外扩一圈，环道条石嵌在里面
	var disc_r := ring_r + 300.0 * g
	_no_shadow(_disc(disc_r, 4.0, 3.0, brick, 96))
	_no_shadow(_torus(disc_r - 20.0, disc_r + 6.0, Vector3(0, 5.0, 0), marble_dk))
	# 金砖缝：放射线 + 同心圈
	for k in 24:
		var a := TAU * float(k) / 24.0
		_no_shadow(_box(Vector3(disc_r * 0.98, 1.0, 1.6),
			Vector3(cos(a) * disc_r * 0.49, 5.2, sin(a) * disc_r * 0.49), seam, -a))
	var sr := 320.0 * g
	while sr < disc_r - 60.0:
		_no_shadow(_torus(sr - 1.6, sr + 1.6, Vector3(0, 5.2, 0), seam))
		sr += 320.0 * g
	# 广场外沿：汉白玉矮缘 + 排水沟暗线
	_no_shadow(_torus(deck - 54.0, deck - 26.0, Vector3(0, 4.0, 0), marble))
	_no_shadow(_torus(deck - 20.0, deck - 8.0, Vector3(0, 3.2, 0), seam))

	# ---- 太和殿主体（正对棋盘） ----
	var a_h := -PI * 0.5 - deg_to_rad(CAM_YAW)
	var f := Vector3(-cos(a_h), 0.0, -sin(a_h))   # 指向棋盘
	var rr := Vector3(-sin(a_h), 0.0, cos(a_h))   # 檐口方向
	var yaw := -a_h - PI * 0.5
	var tc := Vector3(cos(a_h), 0.0, sin(a_h))
	var hr := ring_r + 500.0 * g + 1400.0 * g
	var hc := tc * hr
	var tw := 2700.0 * g
	var td := 1600.0 * g
	var t1h := 70.0 * hs
	var t2h := 62.0 * hs
	var t3h := 52.0 * hs
	var ter_top := t1h + t2h + t3h
	# 三层汉白玉台基
	_ob(Vector3(tw, t1h, td), hc, f, rr, 0, t1h * 0.5, 0, marble, yaw)
	_ob(Vector3(tw * 0.90, t2h, td * 0.90), hc, f, rr, 0, t1h + t2h * 0.5, 0, marble, yaw)
	_ob(Vector3(tw * 0.80, t3h, td * 0.80), hc, f, rr, 0, t1h + t2h + t3h * 0.5, 0, marble, yaw)
	# 丹陛石阶：从广场正中向上收进
	var stw := tw * 0.28
	var steps := 9
	var step_h := ter_top / float(steps)
	for s in steps:
		var sh := float(steps - s) * step_h
		var sz := td * 0.5 + 12.0 * g + (float(s) + 0.5) * 34.0 * g
		_ob(Vector3(stw, sh, 34.0 * g), hc, f, rr, 0, sh * 0.5, sz, marble, yaw)
	# 御道：从丹陛直铺到金砖圆盘，强化中轴
	var p0 := hr - td * 0.5 - 20.0 * g
	var p1 := ring_r + 340.0 * g
	if p0 > p1 + 40.0:
		var pn := 10
		var plen := (p0 - p1) / float(pn)
		for k in pn:
			var rp := p1 + (float(k) + 0.5) * plen
			var pp := tc * rp
			_no_shadow(_box(Vector3(stw * 1.04, 6.0, plen * 0.94), pp + Vector3(0, 6.0, 0), marble_dk, yaw))
			_box(Vector3(stw * 0.86, 4.0, plen * 0.86), pp + Vector3(0, 9.0, 0), marble, yaw)
	# 汉白玉栏杆：三层台基的前沿与两侧，中间给石阶留口
	var tiers := [[tw * 0.5, td * 0.5, t1h], [tw * 0.45, td * 0.45, t1h + t2h],
		[tw * 0.40, td * 0.40, ter_top]]
	for ti in 3:
		var hw: float = tiers[ti][0]
		var hd: float = tiers[ti][1]
		var ty: float = tiers[ti][2]
		var gap := stw * 0.62
		var seg := hw - gap
		if seg > 24.0:
			_ob(Vector3(seg, 9.0, 12.0), hc, f, rr, -(hw + gap) * 0.5, ty + 30.0, hd, marble, yaw)
			_ob(Vector3(seg, 9.0, 12.0), hc, f, rr, (hw + gap) * 0.5, ty + 30.0, hd, marble, yaw)
			# 栏板：上枋下补一道花板，别只剩一排孤柱
			_ob(Vector3(seg, 26.0, 8.0), hc, f, rr, -(hw + gap) * 0.5, ty + 17.0, hd, marble_dk, yaw)
			_ob(Vector3(seg, 26.0, 8.0), hc, f, rr, (hw + gap) * 0.5, ty + 17.0, hd, marble_dk, yaw)
		_ob(Vector3(12.0, 9.0, hd * 2.0 - 24.0), hc, f, rr, -hw, ty + 30.0, 0, marble, yaw)
		_ob(Vector3(12.0, 9.0, hd * 2.0 - 24.0), hc, f, rr, hw, ty + 30.0, 0, marble, yaw)
		_ob(Vector3(8.0, 26.0, hd * 2.0 - 30.0), hc, f, rr, -hw, ty + 17.0, 0, marble_dk, yaw)
		_ob(Vector3(8.0, 26.0, hd * 2.0 - 30.0), hc, f, rr, hw, ty + 17.0, 0, marble_dk, yaw)
		var n := maxi(int(hw / 110.0), 4)
		for k in n:
			var px := -hw + (float(k) + 0.5) * (2.0 * hw) / float(n)
			if absf(px) > gap:
				_ob(Vector3(16.0, 54.0, 16.0), hc, f, rr, px, ty + 30.0, hd, marble, yaw)
		var ns := maxi(int(hd / 110.0), 3)
		for k in ns:
			var pz := -hd + (float(k) + 0.5) * (2.0 * hd) / float(ns)
			_ob(Vector3(16.0, 54.0, 16.0), hc, f, rr, -hw, ty + 30.0, pz, marble, yaw)
			_ob(Vector3(16.0, 54.0, 16.0), hc, f, rr, hw, ty + 30.0, pz, marble, yaw)
	# 殿身：红墙、红柱、格扇门
	var bw := tw * 0.74
	var bd := td * 0.56
	var bh := 300.0 * hs
	_ob(Vector3(bw, bh, bd), hc, f, rr, 0, ter_top + bh * 0.5, 0, redwall, yaw)
	var cols := 11
	var col_span := (bw - 80.0 * g) / float(cols - 1)
	for k in cols:
		var px := -bw * 0.5 + 40.0 * g + float(k) * col_span
		_cyl(18.0 * g, 21.0 * g, bh, hc + rr * px + f * (bd * 0.5 + 14.0 * g)
			+ Vector3(0, ter_top + bh * 0.5, 0), redcol, 8)
		if k < cols - 1:
			_ob(Vector3(col_span * 0.62, bh * 0.60, 6.0), hc, f, rr,
				px + col_span * 0.5, ter_top + bh * 0.32, bd * 0.5 + 8.0, door, yaw)
	# 额枋与匾额：让殿身正面有横向分层
	_ob(Vector3(bw * 0.92, 20.0 * hs, 9.0), hc, f, rr, 0, ter_top + bh * 0.80, bd * 0.5 + 16.0,
		goldtrim, yaw)
	_ob(Vector3(320.0 * g, 90.0 * hs, 6.0), hc, f, rr, 0, ter_top + bh * 0.72, bd * 0.5 + 14.0,
		goldtrim, yaw)
	_ob(Vector3(296.0 * g, 74.0 * hs, 10.0), hc, f, rr, 0, ter_top + bh * 0.72, bd * 0.5 + 19.0,
		_mat(Color("1E2A4A"), 0.5), yaw)
	# 斗拱层：青绿额枋 + 金线
	var band_y := ter_top + bh
	_ob(Vector3(bw + 74.0, 32.0 * hs, bd + 74.0), hc, f, rr, 0, band_y + 16.0 * hs, 0, teal, yaw)
	_ob(Vector3(bw + 92.0, 8.0, bd + 92.0), hc, f, rr, 0, band_y + 3.0, 0, goldtrim, yaw)
	# 斗拱：重复的小斗单元，两层错开，近看不再是整块青绿额枋
	for k in 30:
		var bx := -(bw + 60.0) * 0.5 + (float(k) + 0.5) * (bw + 60.0) / 30.0
		_ob(Vector3(26.0, 16.0, 22.0), hc, f, rr, bx, band_y - 6.0, bd * 0.5 + 48.0, goldtrim, yaw)
		_ob(Vector3(46.0, 12.0, 30.0), hc, f, rr, bx, band_y + 6.0, bd * 0.5 + 54.0, teal, yaw)
	# 下层金瓦重檐
	var roof_y := band_y + 32.0 * hs
	_ob(Vector3(tw * 0.97, 20.0, td * 0.76), hc, f, rr, 0, roof_y - 10.0, 0, _mat(Color("3A1A12"), 0.9), yaw)
	_hip_roof(hc, f, rr, 0, 0, roof_y, tw * 0.96, td * 0.74, 120.0 * hs, yaw, goldroof, goldtrim)
	# 下层檐口：金线 + 一排瓦当
	_ob(Vector3(tw * 0.96, 16.0 * hs, 13.0 * g), hc, f, rr, 0, roof_y + 4.0 * hs, td * 0.37 + 4.0 * g,
		goldtrim, yaw)
	for k in 17:
		var ex := -tw * 0.44 + float(k) * (tw * 0.88 / 16.0)
		var te := _cyl(11.0 * g, 11.0 * g, 10.0 * g,
			hc + rr * ex + f * (td * 0.37 + 15.0 * g) + Vector3(0, roof_y + 10.0 * hs, 0), goldtrim, 8)
		te.rotation.x = PI * 0.5
	# 上层殿身与上层金瓦
	var cy := roof_y + 120.0 * hs
	_ob(Vector3(tw * 0.60, 55.0 * hs, td * 0.46), hc, f, rr, 0, cy + 27.5 * hs, 0, redwall, yaw)
	_ob(Vector3(tw * 0.64, 10.0, td * 0.50), hc, f, rr, 0, cy + 55.0 * hs + 5.0, 0, goldtrim, yaw)
	_hip_roof(hc, f, rr, 0, 0, cy + 65.0 * hs, tw * 0.78, td * 0.58, 118.0 * hs, yaw, goldroof, goldtrim)
	var uy := cy + 65.0 * hs
	# 上层檐口金线与瓦当
	_ob(Vector3(tw * 0.78, 14.0 * hs, 11.0 * g), hc, f, rr, 0, uy + 3.0 * hs, td * 0.29 + 3.0 * g,
		goldtrim, yaw)
	for k in 13:
		var ux := -tw * 0.35 + float(k) * (tw * 0.70 / 12.0)
		var ute := _cyl(9.0 * g, 9.0 * g, 9.0 * g,
			hc + rr * ux + f * (td * 0.29 + 12.0 * g) + Vector3(0, uy + 8.0 * hs, 0), goldtrim, 8)
		ute.rotation.x = PI * 0.5
	# 正脊两端鎏金吻兽，压在正脊端点
	for sx: float in [-1.0, 1.0]:
		_ob(Vector3(44.0, 78.0 * hs, 40.0), hc, f, rr, sx * tw * 0.105, uy + 118.0 * hs + 39.0 * hs, 0,
			goldtrim, yaw)

	# ---- 广场东西两翼：体仁阁（东） / 弘义阁（西） ----
	for side: float in [-1.0, 1.0]:
		var pa := a_h + PI + side * 1.02
		var ppr := 2280.0 * g
		var pc := Vector3(cos(pa) * ppr, 0.0, sin(pa) * ppr)
		var pf := Vector3(-cos(pa), 0.0, -sin(pa))
		var pv := Vector3(-sin(pa), 0.0, cos(pa))
		var pyaw := -pa - PI * 0.5
		_ob(Vector3(960.0 * g, 56.0 * hs, 620.0 * g), pc, pf, pv, 0, 28.0 * hs, 0, marble_dk, pyaw)
		var gh1 := 240.0 * hs
		_ob(Vector3(880.0 * g, gh1, 540.0 * g), pc, pf, pv, 0, 56.0 * hs + gh1 * 0.5, 0, redwall, pyaw)
		for k in 7:
			var ppx := -350.0 * g + float(k) * 700.0 * g / 6.0
			_cyl(13.0 * g, 15.0 * g, gh1, pc + pv * ppx + pf * (270.0 * g + 10.0 * g)
				+ Vector3(0, 56.0 * hs + gh1 * 0.5, 0), redcol, 8)
		_ob(Vector3(960.0 * g, 24.0 * hs, 620.0 * g), pc, pf, pv, 0, 56.0 * hs + gh1 + 12.0 * hs, 0, teal, pyaw)
		_hip_roof(pc, pf, pv, 0, 0, 56.0 * hs + gh1 + 24.0 * hs,
			1100.0 * g, 760.0 * g, 150.0 * hs, pyaw, goldroof, goldtrim)
		var up_y := 56.0 * hs + gh1 + 150.0 * hs
		_ob(Vector3(660.0 * g, 140.0 * hs, 400.0 * g), pc, pf, pv, 0, up_y + 70.0 * hs, 0, redwall, pyaw)
		for k in 4:
			var ux := -230.0 * g + float(k) * 460.0 * g / 3.0
			_cyl(9.0 * g, 11.0 * g, 140.0 * hs, pc + pv * ux + pf * (200.0 * g + 8.0 * g)
				+ Vector3(0, up_y + 70.0 * hs, 0), redcol, 6)
		_hip_roof(pc, pf, pv, 0, 0, up_y + 140.0 * hs,
			820.0 * g, 540.0 * g, 130.0 * hs, pyaw, goldroof, goldtrim)
		_ob(Vector3(220.0 * g, 64.0 * hs, 8.0), pc, pf, pv, 0, up_y + 72.0 * hs,
			200.0 * g + 12.0 * g, goldtrim, pyaw)

	# ---- 太和门：广场正南，三券门洞 + 单檐门楼 ----
	# 门楼挪到玩家最大机位（cam_dist 4600）之外：正面取景时它落在相机身后，
	# 不再有一片金瓦从画面下缘压进来；环视/拉近时仍能正常看到。
	var gate_r := 4750.0 * g
	var gc2 := f * gate_r
	var gw2 := 1400.0 * g
	var gd2 := 320.0 * g
	var gbase2 := 66.0 * hs
	# 门前月台铺装：门楼已挪到广场砖地之外，补一段砖地承托，避免立在荒地上
	_no_shadow(_box(Vector3(2600.0 * g, 6.0, 1600.0 * g), gc2 + Vector3(0, 3.0, 0), plaza, yaw))
	_ob(Vector3(gw2 * 1.16, gbase2, gd2 * 1.9), gc2, f, rr, 0, gbase2 * 0.5, 0, marble, yaw)
	for k in 3:
		var sp2 := gd2 * 0.95 + 26.0 * g + float(k) * 28.0 * g
		_ob(Vector3(gw2 * 1.02, 20.0, 26.0 * g), gc2, f, rr, 0, 10.0 + float(k) * 20.0, sp2, marble_dk, yaw)
		_ob(Vector3(gw2 * 1.02, 20.0, 26.0 * g), gc2, f, rr, 0, 10.0 + float(k) * 20.0, -sp2, marble_dk, yaw)
	var gh2 := 212.0 * hs
	_ob(Vector3(gw2, gh2, gd2), gc2, f, rr, 0, gbase2 + gh2 * 0.5, 0, redwall, yaw)
	for face: float in [-1.0, 1.0]:
		for dx: float in [-1.0, 0.0, 1.0]:
			_ob(Vector3(240.0 * g, gh2 * 0.76, 8.0), gc2, f, rr, dx * 430.0 * g,
				gbase2 + gh2 * 0.38, face * (gd2 * 0.5 + 3.0), _mat(Color("1A120E"), 0.9), yaw)
			_ob(Vector3(284.0 * g, 36.0 * hs, 6.0), gc2, f, rr, dx * 430.0 * g,
				gbase2 + gh2 * 0.90, face * (gd2 * 0.5 + 6.0), goldtrim, yaw)
	for k in 6:
		var gx2 := -gw2 * 0.42 + float(k) * gw2 * 0.84 / 5.0
		_cyl(14.0 * g, 16.0 * g, gh2, gc2 + rr * gx2 + f * (gd2 * 0.5 + 12.0 * g)
			+ Vector3(0, gbase2 + gh2 * 0.5, 0), redcol, 8)
	_hip_roof(gc2, f, rr, 0, 0, gbase2 + gh2, gw2 * 1.16, gd2 * 1.90, 118.0 * hs, yaw, goldroof, goldtrim)
	for face: float in [-1.0, 1.0]:
		_ob(Vector3(360.0 * g, 92.0 * hs, 6.0), gc2, f, rr, 0, gbase2 + gh2 * 0.82,
			face * (gd2 * 0.5 + 10.0), goldtrim, yaw)
		_ob(Vector3(330.0 * g, 74.0 * hs, 8.0), gc2, f, rr, 0, gbase2 + gh2 * 0.82,
			face * (gd2 * 0.5 + 14.0), _mat(Color("1E2A4A"), 0.5), yaw)
	# 门前石狮
	for side: float in [-1.0, 1.0]:
		var lp2 := gc2 + rr * (side * gw2 * 0.62) + f * (gd2 * 0.95 + 96.0 * g)
		_ob(Vector3(96.0 * g, 86.0 * g, 96.0 * g), lp2, f, rr, 0, 43.0 * g, 0, marble_dk, yaw)
		_sphere(38.0 * g, lp2 + Vector3(0, 120.0 * g, 0), bronze, 8)

	# ---- 内金水河：广场正南的弧形水面 + 五座金水桥 ----
	var river_r := 1980.0 * g
	var river_a := a_h + PI
	var river_span := 0.40
	var wtr := _mat(Color("3E7A7E"), 0.10, 0.05)
	wtr.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wtr.albedo_color = Color(0.22, 0.40, 0.40, 0.92)
	wtr.emission_enabled = true
	wtr.emission = Color("24564F")
	wtr.emission_energy_multiplier = 0.12
	wtr.normal_enabled = true
	wtr.normal_texture = _tex_normal()
	wtr.normal_scale = 0.30
	var river_segs := 28
	for k in river_segs:
		var rt := -river_span + 2.0 * river_span * (float(k) + 0.5) / float(river_segs)
		var ra2 := river_a + rt
		var rc2 := Vector3(cos(ra2) * river_r, 0.0, sin(ra2) * river_r)
		var ryaw2 := -ra2 - PI * 0.5
		var seglen2 := 2.0 * river_span * river_r / float(river_segs) * 1.14
		_no_shadow(_box(Vector3(120.0 * g, 8.0, seglen2), rc2 + Vector3(0, 4.0, 0), wtr, ryaw2))
		for bs: float in [-1.0, 1.0]:
			var bc2 := rc2 + Vector3(cos(ra2), 0.0, sin(ra2)) * (bs * 72.0 * g)
			_no_shadow(_box(Vector3(30.0 * g, 30.0, seglen2), bc2 + Vector3(0, 15.0, 0), marble_dk, ryaw2))
	for bi in 5:
		var boff := (float(bi) - 2.0) * 0.082
		var ba2 := river_a + boff
		var bdir := Vector3(cos(ba2), 0.0, sin(ba2))
		var btan := Vector3(-sin(ba2), 0.0, cos(ba2))
		var brw := 220.0 * g if bi == 2 else (150.0 * g if absf(boff) < 0.10 else 120.0 * g)
		for k in 7:
			var bt := float(k) / 6.0
			var br2 := river_r - 110.0 * g + bt * 220.0 * g
			var by := 24.0 + sin(bt * PI) * 22.0
			_no_shadow(_box(Vector3(220.0 * g, 12.0, brw), bdir * br2 + Vector3(0, by, 0), marble, -ba2))
		for bs: float in [-1.0, 1.0]:
			var railp := bdir * river_r + btan * (bs * brw * 0.46) + Vector3(0, 40.0, 0)
			_no_shadow(_box(Vector3(230.0 * g, 34.0, 14.0), railp, marble, -ba2))

	# ---- 御道南段：从金砖圆盘铺到太和门 ----
	var sq0 := ring_r + 340.0 * g
	var sq1 := gate_r - gd2 * 0.95 - 20.0 * g
	var sqn := 12
	for k in sqn:
		var rp2 := sq0 + (float(k) + 0.5) * (sq1 - sq0) / float(sqn)
		var pp2 := f * rp2
		_no_shadow(_box(Vector3(stw * 1.04, 6.0, (sq1 - sq0) / float(sqn) * 0.94), pp2 + Vector3(0, 6.0, 0), marble_dk, yaw))
		_box(Vector3(stw * 0.86, 4.0, (sq1 - sq0) / float(sqn) * 0.86), pp2 + Vector3(0, 9.0, 0), marble, yaw)

	# ---- 十八鼎：丹陛前御道两侧各九尊 ----
	var ding0 := ring_r + 410.0 * g
	var ding1 := river_r - 80.0 * g
	for side: float in [-1.0, 1.0]:
		for k in 9:
			var dr2 := ding0 + (ding1 - ding0) * float(k) / 8.0
			var dp2 := f * dr2 + rr * (side * (stw * 0.5 + 72.0 * g))
			_cyl(44.0 * g, 34.0 * g, 46.0 * g, dp2 + Vector3(0, 23.0 * g, 0), bronze, 12)
			_cyl(30.0 * g, 40.0 * g, 74.0 * g, dp2 + Vector3(0, 83.0 * g, 0), bronze, 12)
			for leg in 3:
				var la2 := TAU * float(leg) / 3.0
				_cyl(7.0 * g, 7.0 * g, 26.0 * g,
					dp2 + Vector3(cos(la2) * 30.0 * g, 13.0 * g, sin(la2) * 30.0 * g), bronze_dk, 6)
	# 嘉量 / 铜龟：丹陛前御道两侧，与日晷、铜鹤错开
	for side: float in [-1.0, 1.0]:
		var jp := tc * (p0 - 120.0 * g) + rr * (side * (stw * 0.5 + 260.0 * g))
		_ob(Vector3(110.0 * g, 76.0 * g, 110.0 * g), jp, f, rr, 0, 38.0 * g, 0, marble, yaw)
		_ob(Vector3(64.0 * g, 54.0 * g, 64.0 * g), jp, f, rr, 0, 76.0 * g + 27.0 * g, 0, bronze, yaw)
		var tp4 := tc * (p0 - 120.0 * g) + rr * (side * (stw * 0.5 + 430.0 * g))
		_ob(Vector3(120.0 * g, 56.0 * g, 120.0 * g), tp4, f, rr, 0, 28.0 * g, 0, marble_dk, yaw)
		var turtle := _sphere(44.0 * g, tp4 + Vector3(0, 78.0 * g, 0), bronze, 10)
		turtle.scale = Vector3(1.15, 0.55, 1.35)
		_cyl(16.0 * g, 18.0 * g, 42.0 * g, tp4 + Vector3(0, 96.0 * g, 36.0 * g), bronze, 8)

	# ---- 两翼廊庑：连续后墙 + 前檐柱列 + 坐凳栏杆 + 连檐单坡顶，围出真实廊子 ----
	var corr_r := 2900.0 * g
	var corr_h := 210.0 * hs
	var corr_a0 := 0.42
	var corr_a1 := 1.50
	var corr_bays := 7
	var bay_a := (corr_a1 - corr_a0) / float(corr_bays)
	for side: float in [-1.0, 1.0]:
		# 后墙沿弧连续砌出，不再是每开间一段独立小红墙
		_arc_wall(a_h + PI + side * corr_a0, a_h + PI + side * corr_a1,
			corr_r + 62.0 * g, 0.0, corr_h, 30.0 * g, redwall, 30)
		for k in corr_bays:
			var ct := corr_a0 + bay_a * (float(k) + 0.5)
			var ca3 := a_h + PI + side * ct
			var cc := Vector3(cos(ca3) * corr_r, 0.0, sin(ca3) * corr_r)
			var cf := Vector3(-cos(ca3), 0.0, -sin(ca3))   # 指向棋盘（廊内侧）
			var cyaw := -ca3 - PI * 0.5                    # 局部 X 沿廊、局部 Z 为进深
			var bay := bay_a * corr_r * 1.06
			# 台基
			_no_shadow(_box(Vector3(bay, 22.0, 180.0 * g), cc + Vector3(0, 11.0, 0), marble_dk, cyaw))
			# 前檐柱列：每开间一根，与相邻开间连成柱廊
			_cyl(14.0 * g, 16.0 * g, corr_h,
				cc + cf * (70.0 * g) + Vector3(0, 22.0 + corr_h * 0.5, 0), redcol, 8)
			# 柱间坐凳栏杆
			_no_shadow(_box(Vector3(bay * 0.86, 56.0 * hs, 14.0 * g),
				cc + cf * (70.0 * g) + Vector3(0, 22.0 + 28.0 * hs, 0), redcol, cyaw))
			# 额枋：柱头一道连梁
			_box(Vector3(bay * 1.04, 30.0 * hs, 28.0 * g),
				cc + cf * (70.0 * g) + Vector3(0, 22.0 + corr_h - 4.0 * hs, 0), teal, cyaw)
			# 单坡瓦顶：后墙高、檐口低，整条连成一片
			var depth := 200.0 * g
			var rise := 64.0 * hs
			var slope := sqrt(depth * depth + rise * rise)
			var ang := atan2(rise, depth)
			var slab := _box(Vector3(bay * 1.04, 16.0, slope),
				cc + Vector3(0, 22.0 + corr_h + 26.0 * hs, 0), goldroof, cyaw)
			slab.rotation.x = ang
			# 檐口金线
			_box(Vector3(bay * 1.04, 14.0 * hs, 20.0 * g),
				cc + cf * (100.0 * g) + Vector3(0, 22.0 + corr_h - 6.0 * hs, 0), goldtrim, cyaw)

	# ---- 后寝宫墙：后左门 / 后右门、连廊，替掉原来一圈复制的主殿金瓦顶 ----
	var rear_wall_r := 4050.0 * g
	_arc_wall(a_h - 1.62, a_h + 1.62, rear_wall_r, GY, 60.0 * hs, 62.0 * g, marble_dk, 64)
	_arc_wall(a_h - 1.62, a_h + 1.62, rear_wall_r, GY + 60.0 * hs, 210.0 * hs, 50.0 * g, redwall, 64)
	for i in 64:
		var wa2 := a_h - 1.62 + 3.24 * (float(i) + 0.5) / 64.0
		_no_shadow(_box(Vector3(54.0 * g, 22.0 * hs, absf(3.24 / 64.0) * rear_wall_r * 1.15),
			Vector3(cos(wa2) * rear_wall_r, GY + 280.0 * hs, sin(wa2) * rear_wall_r), goldroof, -wa2))
	# 后左门 / 后右门
	for side: float in [-1.0, 1.0]:
		var ga2 := a_h + side * 0.56
		var gp2 := Vector3(cos(ga2) * rear_wall_r, 0.0, sin(ga2) * rear_wall_r)
		_box(Vector3(120.0 * g, 330.0 * hs, 360.0 * g), gp2 + Vector3(0, 165.0 * hs, 0), redwall, -ga2)
		_no_shadow(_box(Vector3(20.0 * g, 210.0 * hs, 150.0 * g), gp2 + Vector3(0, 105.0 * hs, 0), _mat(Color("1A120E"), 0.9), -ga2))
		_hip_roof(gp2, Vector3.ZERO, Vector3.ZERO, 0, 0, 330.0 * hs, 520.0 * g, 240.0 * g, 110.0 * hs, -ga2, goldroof, goldtrim)
	# 后廊：同样是有后墙、有柱列、有连檐的廊子，接住两座后门
	var corr2_r := 3800.0 * g
	var corr2_h := 190.0 * hs
	var corr2_a0 := 0.56
	var corr2_a1 := 1.04
	var corr2_bays := 5
	var bay2_a := (corr2_a1 - corr2_a0) / float(corr2_bays)
	for side: float in [-1.0, 1.0]:
		_arc_wall(a_h + side * corr2_a0, a_h + side * corr2_a1,
			corr2_r + 58.0 * g, 0.0, corr2_h, 26.0 * g, redwall, 24)
		for k in corr2_bays:
			var ct2 := corr2_a0 + bay2_a * (float(k) + 0.5)
			var ca4 := a_h + side * ct2
			var cc2 := Vector3(cos(ca4) * corr2_r, 0.0, sin(ca4) * corr2_r)
			var cf2 := Vector3(-cos(ca4), 0.0, -sin(ca4))
			var cyaw2 := -ca4 - PI * 0.5
			var bay2 := bay2_a * corr2_r * 1.06
			_no_shadow(_box(Vector3(bay2, 20.0, 160.0 * g), cc2 + Vector3(0, 10.0, 0), marble_dk, cyaw2))
			_cyl(12.0 * g, 14.0 * g, corr2_h,
				cc2 + cf2 * (62.0 * g) + Vector3(0, 20.0 + corr2_h * 0.5, 0), redcol, 7)
			_no_shadow(_box(Vector3(bay2 * 0.86, 50.0 * hs, 12.0 * g),
				cc2 + cf2 * (62.0 * g) + Vector3(0, 20.0 + 25.0 * hs, 0), redcol, cyaw2))
			_box(Vector3(bay2 * 1.04, 26.0 * hs, 24.0 * g),
				cc2 + cf2 * (62.0 * g) + Vector3(0, 20.0 + corr2_h - 4.0 * hs, 0), teal, cyaw2)
			var depth2 := 180.0 * g
			var rise2 := 56.0 * hs
			var slope2 := sqrt(depth2 * depth2 + rise2 * rise2)
			var ang2 := atan2(rise2, depth2)
			var slab2 := _box(Vector3(bay2 * 1.04, 14.0, slope2),
				cc2 + Vector3(0, 20.0 + corr2_h + 24.0 * hs, 0), goldroof, cyaw2)
			slab2.rotation.x = ang2
			_box(Vector3(bay2 * 1.04, 12.0 * hs, 18.0 * g),
				cc2 + cf2 * (90.0 * g) + Vector3(0, 20.0 + corr2_h - 6.0 * hs, 0), goldtrim, cyaw2)
	# 东西侧墙：把廊庑两端和宫墙连成闭合院落
	for side: float in [-1.0, 1.0]:
		var sa3 := a_h + side * 1.62
		var smid := Vector3(cos(sa3), 0.0, sin(sa3)) * (0.5 * (2900.0 + 4050.0) * g)
		_box(Vector3((4050.0 - 2900.0) * g, 230.0 * hs, 46.0 * g), smid + Vector3(0, 115.0 * hs, 0), redwall, -sa3)
		_no_shadow(_box(Vector3((4050.0 - 2900.0) * g, 20.0 * hs, 54.0 * g), smid + Vector3(0, 240.0 * hs, 0), goldroof, -sa3))

	# ---- 宫墙外的值房：沿外圈排成真正的廊庑，而不是一排小伞 ----
	var vhouse_wood := _mat(Color("5B3A22"), 0.82)
	var vhouse_stone := _mat(Color("9C9689"), 0.90)
	var vhouse_win := _glow(Color("E8C88A"), 0.35)
	var vhouse_ridge := _mat(Color("5A5A58"), 0.5, 0.6)
	var vhouses: Array[Vector3] = []
	var vang: Array = [-1.34, -0.98, -0.62, 0.62, 0.98, 1.34]
	var vsz: Array = [
		[760.0, 360.0, 240.0, 4], [980.0, 400.0, 280.0, 5], [1120.0, 430.0, 320.0, 6],
		[1120.0, 430.0, 320.0, 6], [980.0, 400.0, 280.0, 5], [760.0, 360.0, 240.0, 4]]
	for vi in vang.size():
		var va: float = a_h + PI + float(vang[vi])
		var vc := Vector3(cos(va), 0.0, sin(va)) * (3520.0 * g)
		var vs: Array = vsz[vi]
		_court_house(vc, atan2(-cos(va), -sin(va)), float(vs[0]) * g, float(vs[1]) * g,
			float(vs[2]) * hs, int(vs[3]), redwall, greyroof, vhouse_wood, vhouse_stone, vhouse_win, vhouse_ridge)
		vhouses.append(vc)
	for i in 26:
		var ca5 := rng.randf() * TAU
		var cr5 := rng.randf_range(3600.0, 4250.0) * g
		var ctp := Vector3(cos(ca5) * cr5, 0.0, sin(ca5) * cr5)
		var too_close := false
		for vp in vhouses:
			if Vector2(vp.x - ctp.x, vp.z - ctp.z).length() < 460.0 * g:
				too_close = true
				break
		if too_close:
			continue
		var ch5 := rng.randf_range(420.0, 680.0) * hs
		_cyl(10.0 * g, 16.0 * g, ch5 * 0.42, ctp + Vector3(0, ch5 * 0.21, 0), _mat(Color("4A3A28"), 0.95), 6)
		_leaf_cluster(ctp + Vector3(0, ch5 * 0.62, 0), ch5 * 0.20, -ch5 * 0.12, ch5 * 0.26,
			6, ch5 * 0.07, ch5 * 0.11, leaf_far, rng)
	# ---- 墙外树线：整圈柏树冠，任何朝向的天际线都不空 ----
	for i in 84:
		var ta := TAU * float(i) / 84.0 + rng.randf_range(-0.02, 0.02)
		var tr := deck + 3600.0 * g + rng.randf_range(-160.0, 320.0)
		var th2 := rng.randf_range(520.0, 780.0) * hs
		var tp := Vector3(cos(ta) * tr, 0.0, sin(ta) * tr)
		_leaf_cluster(tp + Vector3(0, th2 * 0.42, 0), th2 * 0.24, -th2 * 0.40, th2 * 0.50,
			7, th2 * 0.07, th2 * 0.11, leaf_far, rng)

	# ---- 远山：两层带岩层明暗的山脊环，压在树线之后 ----
	_ridge_ring(deck + 4600.0 * hs, 1000.0 * hs, Color("6A7A82"), 7711, 5.0)
	_ridge_ring(deck + 5800.0 * hs, 1300.0 * hs, Color("7E8E96"), 8813, 4.0)

	# ---- 铜缸、日晷、铜鹤 ----
	for side: float in [-1.0, 1.0]:
		var vp := hc + rr * (760.0 * g * side) + f * (td * 0.5 + 190.0 * g)
		_cyl(74.0 * g, 58.0 * g, 108.0 * g, vp + Vector3(0, 54.0 * g, 0), bronze, 16)
		_torus(68.0 * g, 80.0 * g, vp + Vector3(0, 105.0 * g, 0), goldtrim)
		_no_shadow(_cyl(60.0 * g, 60.0 * g, 3.0 * g, vp + Vector3(0, 104.0 * g, 0),
			_mat(Color("2E3A32"), 0.5, 0.2), 16))
	var sund := hc + rr * (-420.0 * g) + f * (td * 0.5 + 250.0 * g)
	_ob(Vector3(96.0 * g, 116.0 * g, 96.0 * g), sund, f, rr, 0, 58.0 * g, 0, marble, yaw)
	var dial := Node3D.new()
	dial.position = sund + Vector3(0, 126.0 * g, 0)
	dial.rotation.y = yaw
	add_child(dial)
	var dm: MeshInstance3D = arena._add_cyl(dial, 74.0 * g, 74.0 * g, 9.0 * g, Vector3.ZERO, marble_dk, 16)
	dm.rotation.x = deg_to_rad(-38.0)
	for side: float in [-1.0, 1.0]:
		var cp := hc + rr * (1280.0 * g * side) + f * (td * 0.5 + 300.0 * g)
		_ob(Vector3(96.0 * g, 90.0 * g, 96.0 * g), cp, f, rr, 0, 45.0 * g, 0, marble_dk, yaw)
		var body := _sphere(38.0 * g, cp + Vector3(0, 122.0 * g, 0), bronze, 10)
		body.scale = Vector3(1.0, 1.35, 1.55)
		_cyl(9.0 * g, 11.0 * g, 96.0 * g, cp + Vector3(0, 186.0 * g, -18.0 * g), bronze, 6)
		_sphere(14.0 * g, cp + Vector3(0, 238.0 * g, -18.0 * g), bronze, 8)

	# ---- 殿前暖补光：把檐下暗部提起来，不压过日光 ----
	_light(hc + f * (td * 0.5 + 420.0 * g) + Vector3(0, 420.0 * hs, 0), Color("ffe2b8"), 1.4, 3000.0 * g)


# ---------------------------------------------------------------- 10 平遥古城·雨街

## 雨丝：MultiMesh 一次绘制，实例变换在 _process 里下落与回收
func _rain_volume(radius: float, count: int, top: float) -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.9, 52.0, 0.9)
	box.material = _alpha(Color("CFDDE4"), 0.13)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box
	mm.instance_count = count
	_rain_mm = MultiMeshInstance3D.new()
	_rain_mm.multimesh = mm
	_rain_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_mm)
	_rain_top = top
	_rain_drops.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 7717
	for i in count:
		var a := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * radius
		var p := Vector3(cos(a) * rr, GY + rng.randf_range(40.0, top - GY), sin(a) * rr)
		_rain_drops.append({"p": p, "s": rng.randf_range(1500.0, 2500.0), "w": rng.randf_range(-40.0, 40.0)})
		mm.set_instance_transform(i, Transform3D(_rain_basis, p))


## 红灯笼：纸面发光 + 上下木盖，是阴天里唯一的暖色源
func _lantern(pos: Vector3, s := 1.0) -> void:
	var cap := _mat(Color("6A4A22"), 0.42, 0.55)
	var body := _sphere(26.0 * s, pos, _glow(Color("ff5a32"), 1.5), 10)
	body.scale = Vector3(1.0, 1.28, 1.0)
	_no_shadow(body)
	# 上下圈 + 提梁
	_no_shadow(_cyl(11.0 * s, 11.0 * s, 6.0 * s, pos + Vector3(0, 34.0 * s, 0), cap, 10))
	_no_shadow(_cyl(11.0 * s, 11.0 * s, 6.0 * s, pos - Vector3(0, 34.0 * s, 0), cap, 10))
	_no_shadow(_cyl(1.6 * s, 1.6 * s, 26.0 * s, pos + Vector3(0, 48.0 * s, 0), cap, 6))
	# 骨架线：八根竖向竹骨贴着灯身
	for ri in 8:
		var ra := TAU * float(ri) / 8.0
		var rb := _box(Vector3(3.2 * s, 62.0 * s, 3.2 * s),
			pos + Vector3(cos(ra) * 27.0 * s, 0.0, sin(ra) * 27.0 * s), cap, -ra)
		_no_shadow(rb)
	# 流苏
	_no_shadow(_cyl(1.8 * s, 1.8 * s, 18.0 * s, pos - Vector3(0, 48.0 * s, 0), cap, 6))
	_no_shadow(_cyl(5.0 * s, 0.6 * s, 16.0 * s, pos - Vector3(0, 64.0 * s, 0), _mat(Color("B8321E"), 0.7), 8))


## 湿地面上的灯笼倒影：一条朝相机方向的拉长光带，补 SSR 抓不到的部分
func _wet_streak(ground: Vector3, h: float, color: Color, width: float) -> void:
	var to_cam := Vector2(sin(deg_to_rad(CAM_YAW)), cos(deg_to_rad(CAM_YAW))).normalized()
	var length := h * 1.8
	var mat := _shader_mat(WET_CODE, {"tint": color})
	var q := QuadMesh.new()
	q.size = Vector2(width, length)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = ground + Vector3(to_cam.x * length * 0.5, 0.0, to_cam.y * length * 0.5)
	mi.rotation = Vector3(-PI * 0.5, atan2(-to_cam.x, -to_cam.y), 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 任意方向的湿地/水面倒影光带：从 ground 沿 dir 拉出一段加色光条
func _refl_streak(ground: Vector3, dir: Vector3, length: float, width: float, color: Color) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var mat := _shader_mat(WET_CODE, {"tint": color})
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position = ground + d * (length * 0.5)
	mi.rotation.y = atan2(d.x, d.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 楼体倒影条：与楼一一对应的竖向楼影，碎波纹、虚边、随距离衰减
func _refl_wet(ground: Vector3, dir: Vector3, length: float, width: float, color: Color, seed: float = 0.0) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var mat := _shader_mat(REFL_CODE, {"tint": color, "seed": seed})
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position = ground + d * (length * 0.5)
	mi.rotation.y = atan2(d.x, d.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 建筑物倒影：按该楼实际宽度与开间数铺一段水面倒影（与楼同位、同宽、同开间对齐）
func _refl_bldg(ground: Vector3, dir: Vector3, length: float, width: float, tint: Color, seed: float,
		bays: float, wall_col := Color(0.86, 0.80, 0.68), roof_col := Color(0.60, 0.29, 0.20)) -> void:
	var d := Vector3(dir.x, 0.0, dir.z).normalized()
	var mat := _shader_mat(REFL_BLDG_CODE, {"tint": tint, "seed": seed, "bays": bays, "wall_col": wall_col, "roof_col": roof_col})
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, length)
	var mi := MeshInstance3D.new()
	mi.mesh = pm
	mi.material_override = mat
	mi.position = ground + d * (length * 0.5)
	mi.rotation.y = atan2(d.x, d.z)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# ---------------------------------------------------------------- 10 威尼斯·晨运河

## 一栋威尼斯临水宅：灰泥立面（拱窗/百叶/层线由 shader 出）+ 石基座 + 屋顶瓦 + 烟囱 + 阳台 + 可选水门台阶
func _venice_house(pos: Vector3, w: float, d: float, h: float, yaw: float,
		body_mat: Material, stone: Material, roof_mat: Material, rng: RandomNumberGenerator,
		balcony := true, water_door := false) -> void:
	var f := Vector3(sin(yaw), 0.0, cos(yaw))
	var tg := Vector3(cos(yaw), 0.0, -sin(yaw))
	_box(Vector3(w, h, d), pos + Vector3(0, h * 0.5, 0), body_mat, yaw)
	# 石基座（厚重）+ 底部暗影
	_no_shadow(_box(Vector3(w + 16.0, 86.0, d + 16.0), pos + Vector3(0, 43.0, 0), stone, yaw))
	_no_shadow(_box(Vector3(w + 20.0, 12.0, d + 20.0), pos + Vector3(0, 4.0, 0), _mat(Color("4E463A"), 0.9), yaw))
	var levels := clampi(int(round(h / 300.0)), 3, 5)
	var line_shadow := _mat(Color("5A5044"), 0.9)
	for lv in range(1, levels):
		var ly := h * float(lv) / float(levels) + rng.randf_range(-8.0, 8.0)
		# 线脚分段：每层断成 3 段并留缝，避免一条横线从楼这头拉到那头
		var segs := 3
		var segw := (w + 30.0) / float(segs)
		for s in segs:
			var gapw := rng.randf_range(10.0, 34.0)
			var sx := -w * 0.5 + segw * (float(s) + 0.5)
			_no_shadow(_box(Vector3(segw - gapw, 30.0, d + 30.0), pos + tg * sx + Vector3(0, ly, 0), stone, yaw))
			_no_shadow(_box(Vector3(segw - gapw - 4.0, 14.0, d + 26.0), pos + tg * sx + Vector3(0, ly - 22.0, 0), line_shadow, yaw))
	# 檐口石 + 投影
	_no_shadow(_box(Vector3(w + 44.0, 30.0, d + 44.0), pos + Vector3(0, h - 12.0, 0), stone, yaw))
	_no_shadow(_box(Vector3(w + 40.0, 14.0, d + 40.0), pos + Vector3(0, h - 32.0, 0), line_shadow, yaw))
	# 双坡瓦顶（含挑檐），屋脊压一道深色瓦脊
	var hn := Node3D.new()
	hn.position = pos + Vector3(0, h, 0)
	hn.rotation.y = yaw
	add_child(hn)
	var rise := d * 0.44
	var halfd := d * 0.60
	var slope := sqrt(halfd * halfd + rise * rise)
	var ang := atan2(rise, halfd)
	for sgn: float in [1.0, -1.0]:
		var sl := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(w * 1.16, 18.0, slope)
		sl.mesh = bm
		sl.material_override = roof_mat
		sl.position = Vector3(0, rise * 0.5 + 8.0, sgn * d * 0.30)
		sl.rotation.x = sgn * ang
		hn.add_child(sl)
	_no_shadow(arena._add_box(hn, Vector3(w * 1.12, 16.0, 24.0), Vector3(0, rise + 9.0, 0), _mat(Color("7A3A2A"), 0.9)))
	# 烟囱
	if rng.randf() < 0.85:
		var cxx := rng.randf_range(-w * 0.30, w * 0.30)
		_no_shadow(arena._add_box(hn, Vector3(52.0, 190.0, 52.0), Vector3(cxx, rise * 0.55 + 95.0, -d * 0.12), stone))
		_no_shadow(arena._add_box(hn, Vector3(74.0, 24.0, 74.0), Vector3(cxx, rise * 0.55 + 198.0, -d * 0.12), _mat(Color("7A3A2A"), 0.9)))
	# 阳台：石挑台 + 栏杆柱 + 扶手
	if balcony:
		var by := 250.0 + 300.0 + 36.0
		var bz := d * 0.5 + 78.0
		_no_shadow(_box(Vector3(w * 0.46, 18.0, 156.0), pos + f * bz + Vector3(0, by, 0), stone, yaw))
		_no_shadow(_box(Vector3(w * 0.46, 10.0, 12.0), pos + f * (bz + 70.0) + Vector3(0, by + 94.0, 0), stone, yaw))
		for bp in 7:
			var bx := (float(bp) - 3.0) / 3.0 * (w * 0.21)
			_no_shadow(_box(Vector3(9.0, 94.0, 9.0), pos + f * (bz + 70.0) + tg * bx + Vector3(0, by + 47.0, 0), stone, yaw))
	# 窗台石（与 shader 的拱窗列对齐）：立面外再挑一道白石窗台
	if absf(f.z) > 0.7:
		var fz := pos.z + f.z * (d * 0.5)
		var k0 := int(ceil((pos.x - w * 0.44) / 440.0))
		var k1 := int(floor((pos.x + w * 0.44) / 440.0))
		for fl in levels:
			for k in range(k0, k1 + 1):
				var sx := float(k) * 440.0
				var sy := 240.0 + 300.0 * float(fl) + 64.0
				_no_shadow(_box(Vector3(236.0, 26.0, 60.0), Vector3(sx, sy, fz) + f * 20.0, stone, yaw))
				_no_shadow(_box(Vector3(244.0, 8.0, 52.0), Vector3(sx, sy - 19.0, fz) + f * 24.0, _mat(Color("5A5044"), 0.9), yaw))
	# 水门：暗门洞 + 壁柱 + 半圆券 + 入水石阶
	if water_door:
		var fz2 := pos.z + f.z * (d * 0.5)
		# 券内暗背板（很薄，贴墙）
		_no_shadow(_box(Vector3(206.0, 264.0, 10.0), Vector3(pos.x, 132.0, fz2) + f * 2.0, _mat(Color("14100C"), 0.8), yaw))
		# 双扇木门（略内凹，中缝 + 横档 + 门环）
		var door_wood := _mat(Color("3C2A1A"), 0.82)
		var door_rail := _mat(Color("241A10"), 0.9)
		for dh: float in [-1.0, 1.0]:
			var dx := pos.x + dh * 52.0
			_no_shadow(_box(Vector3(98.0, 236.0, 18.0), Vector3(dx, 120.0, fz2) + f * 10.0, door_wood, yaw))
			for r in 3:
				_no_shadow(_box(Vector3(94.0, 14.0, 7.0), Vector3(dx, 56.0 + 74.0 * float(r), fz2) + f * 20.0, door_rail, yaw))
		_no_shadow(_box(Vector3(12.0, 12.0, 12.0), Vector3(pos.x + 16.0, 118.0, fz2) + f * 22.0, _mat(Color("B08A48"), 0.35, 0.6), yaw))
		# 石壁柱 + 半圆券
		for sgn2: float in [-1.0, 1.0]:
			_no_shadow(_box(Vector3(46.0, 286.0, 46.0), Vector3(pos.x, 143.0, fz2) + tg * (sgn2 * 132.0) + f * 20.0, stone, yaw))
		var arch_r := 106.0
		var aseg := 9
		for i2 in aseg:
			var th := PI * (float(i2) + 0.5) / float(aseg)
			var vs := _box(Vector3(42.0, 48.0, 36.0),
				Vector3(pos.x + cos(th) * arch_r, 270.0 + sin(th) * arch_r, fz2) + f * 20.0, stone, yaw)
			vs.rotation.z = th - PI * 0.5
		# 入水石阶：越往下越湿（压深）
		var stone_wet := _mat(Color("6E6558"), 0.72)
		for st in 5:
			var sm: Material = stone if st < 2 else stone_wet
			_no_shadow(_box(Vector3(200.0, 28.0, 74.0),
				Vector3(pos.x, -float(st) * 26.0, fz2) + f * (92.0 + float(st) * 66.0), sm, yaw))
		# 水面接触处的湿痕暗线
		_no_shadow(_box(Vector3(206.0, 6.0, 90.0),
			Vector3(pos.x, -18.0, fz2) + f * 150.0, _mat(Color("4E463A"), 0.7), yaw))


## 跨运河的三孔石拱桥：桥台/桥墩入水，真券石拱圈+拱腹，桥面+石栏杆+望柱，两端石阶落地
func _venice_bridge(xc: float, zA: float, zB: float, width: float,
		stone: Material, stone_dk: Material) -> void:
	var z0 := minf(zA, zB)
	var z1 := maxf(zA, zB)
	var span := z1 - z0
	var spring := -20.0
	var deck_y := 330.0
	var abut := 240.0
	var pier := 260.0
	var inner := span - 2.0 * abut
	var arch_span := (inner - 2.0 * pier) / 3.0
	var rise := minf(arch_span * 0.42, deck_y - spring - 70.0)
	# 桥台（两端入水，接住岸面）
	for ez: float in [z0 + abut * 0.5, z1 - abut * 0.5]:
		_no_shadow(_box(Vector3(width + 70.0, deck_y + 190.0, abut + 30.0),
			Vector3(xc, (deck_y - 90.0) * 0.5 - 50.0, ez), stone_dk))
	# 两座桥墩（入水）+ 分水尖
	var pz1 := z0 + abut + arch_span + pier * 0.5
	var pz2 := z1 - abut - arch_span - pier * 0.5
	for pz: float in [pz1, pz2]:
		_no_shadow(_box(Vector3(width + 50.0, deck_y + 180.0, pier),
			Vector3(xc, (deck_y - 90.0) * 0.5 - 50.0, pz), stone_dk))
		_no_shadow(_box(Vector3(width + 26.0, 340.0, 64.0),
			Vector3(xc, 110.0, pz - pier * 0.5 - 30.0), stone))
		_no_shadow(_box(Vector3(width + 26.0, 340.0, 64.0),
			Vector3(xc, 110.0, pz + pier * 0.5 + 30.0), stone))
	# 三孔拱券 + 拱腹
	var centers := [z0 + abut + arch_span * 0.5, pz1 + pier * 0.5 + arch_span * 0.5, z1 - abut - arch_span * 0.5]
	for cz: float in centers:
		_venice_arch(xc, cz, arch_span * 0.5, rise, spring, width, deck_y, stone)
	# 桥面板
	_no_shadow(_box(Vector3(width, 30.0, span - 16.0), Vector3(xc, deck_y, (z0 + z1) * 0.5), stone))
	# 两端石阶下到岸（桥面高于岸边）
	for endz: float in [z0 + 30.0, z1 - 30.0]:
		var dir := 1.0 if endz < (z0 + z1) * 0.5 else -1.0
		for st in 10:
			var sy := deck_y - 15.0 - 34.0 * float(st)
			_no_shadow(_box(Vector3(width + 20.0, 30.0, 74.0),
				Vector3(xc, maxf(sy, 16.0), endz - dir * (float(st) + 0.4) * 62.0), stone))
	# 两侧石栏杆：栏板 + 扶手 + 望柱
	for sx2: float in [-1.0, 1.0]:
		var rx := xc + sx2 * (width * 0.5 - 24.0)
		_no_shadow(_box(Vector3(22.0, 74.0, span - 40.0), Vector3(rx, deck_y + 52.0, (z0 + z1) * 0.5), stone_dk))
		_no_shadow(_box(Vector3(44.0, 22.0, span - 30.0), Vector3(rx, deck_y + 96.0, (z0 + z1) * 0.5), stone))
		var npost := maxi(2, int(span / 560.0))
		for pi2 in npost + 1:
			var pzz := z0 + 34.0 + (span - 68.0) * float(pi2) / float(npost)
			_no_shadow(_box(Vector3(60.0, 168.0, 60.0), Vector3(rx, deck_y + 92.0, pzz), stone))
			_no_shadow(_box(Vector3(74.0, 22.0, 74.0), Vector3(rx, deck_y + 182.0, pzz), stone))


## 单孔椭圆拱：券石拱圈 + 拱背到桥面的拱腹填充（开口下方透水）
func _venice_arch(xc: float, cz: float, R: float, rise: float, spring: float,
		width: float, deck_y: float, stone: Material) -> void:
	var yscale := rise / maxf(R, 1.0)
	var segs := 13
	var seg_len := PI * R / float(segs)
	for i in segs:
		var a := -PI * 0.5 + PI * (float(i) + 0.5) / float(segs)
		var ry := spring + R * cos(a) * yscale
		var rz := cz + R * sin(a)
		var seg := _box(Vector3(width, 120.0, seg_len * 1.12), Vector3(xc, ry, rz), stone)
		seg.rotation.x = atan2(sin(a) * yscale, cos(a))
		_no_shadow(seg)
	# 拱腹填充：沿 z 切片，从拱背顶到桥面底
	var slices := 11
	var top := deck_y - 16.0
	for s in slices:
		var t := (float(s) + 0.5) / float(slices)
		var zz := cz + (t - 0.5) * 2.0 * R
		var yy := spring + rise * sqrt(maxf(0.0, 1.0 - pow((zz - cz) / R, 2.0)))
		if top > yy + 2.0:
			_no_shadow(_box(Vector3(width, top - yy, (2.0 * R / float(slices)) * 1.04),
				Vector3(xc, (top + yy) * 0.5, zz), stone))


## 贡多拉：黑漆船体 + 翘头翘尾 + 船头铁饰 + 红座 + 船桨
func _gondola(pos: Vector3, yaw: float, sc := 1.0) -> Node3D:
	var g := Node3D.new()
	g.position = pos
	g.rotation.y = yaw
	add_child(g)
	var hull := _mat(Color("141720"), 0.40, 0.22)
	var steel := _mat(Color("C6CCD2"), 0.30, 0.65)
	var red := _mat(Color("6E1C22"), 0.72)
	var gold := _glow(Color("D8B060"), 0.5)
	arena._add_box(g, Vector3(150.0 * sc, 64.0 * sc, 780.0 * sc), Vector3(0, 42.0 * sc, 0), hull)
	# 船舷上缘的一道木压条，勾出船体上沿，避免整块黑
	for gs: float in [-1.0, 1.0]:
		arena._add_box(g, Vector3(14.0 * sc, 12.0 * sc, 740.0 * sc), Vector3(gs * 71.0 * sc, 74.0 * sc, 0), _mat(Color("2C1F16"), 0.55))
	var bow: MeshInstance3D = arena._add_box(g, Vector3(118.0 * sc, 40.0 * sc, 300.0 * sc), Vector3(0, 74.0 * sc, 436.0 * sc), hull)
	bow.rotation.x = deg_to_rad(-19.0)
	var stn: MeshInstance3D = arena._add_box(g, Vector3(130.0 * sc, 40.0 * sc, 260.0 * sc), Vector3(0, 70.0 * sc, -426.0 * sc), hull)
	stn.rotation.x = deg_to_rad(17.0)
	# 船头铁饰 ferro
	arena._add_box(g, Vector3(10.0 * sc, 158.0 * sc, 26.0 * sc), Vector3(0, 172.0 * sc, 566.0 * sc), steel)
	for k in 3:
		arena._add_box(g, Vector3(8.0 * sc, 12.0 * sc, 42.0 * sc),
			Vector3(0, 118.0 * sc + 36.0 * sc * float(k), 572.0 * sc), steel)
	arena._add_box(g, Vector3(112.0 * sc, 12.0 * sc, 360.0 * sc), Vector3(0, 76.0 * sc, -30.0 * sc), red)
	arena._add_box(g, Vector3(160.0 * sc, 6.0 * sc, 520.0 * sc), Vector3(0, 71.0 * sc, 0), gold)
	var oar: MeshInstance3D = arena._add_box(g, Vector3(6.0 * sc, 6.0 * sc, 560.0 * sc), Vector3(118.0 * sc, 82.0 * sc, 80.0 * sc), _mat(Color("6A4A2A"), 0.9))
	oar.rotation = Vector3(deg_to_rad(18.0), deg_to_rad(16.0), deg_to_rad(-22.0))
	return g


## 系船桩（briccola）：三根木桩捆在一起，露出水面的部分带白/红环
func _briccola(pos: Vector3, wood: Material, stripe: Material, rng: RandomNumberGenerator) -> void:
	for k in 3:
		var a := TAU * float(k) / 3.0 + rng.randf_range(-0.35, 0.35)
		var p := pos + Vector3(cos(a) * rng.randf_range(18.0, 62.0), 0.0, sin(a) * rng.randf_range(18.0, 62.0))
		var hh := rng.randf_range(230.0, 360.0)
		var pole := _cyl(15.0, 19.0, hh, p + Vector3(0, hh * 0.5, 0), wood, 8)
		pole.rotation.z = rng.randf_range(-0.10, 0.10)
		for s in 2:
			_no_shadow(_cyl(20.0, 20.0, 26.0, p + Vector3(0, hh - 70.0 - float(s) * 74.0, 0), stripe, 8))


## 威尼斯式街灯：铸铁柱 + 玻璃灯室 + 暖光
func _venice_lamp(pos: Vector3) -> void:
	_cyl(7.0, 11.0, 300.0, pos + Vector3(0, 150.0, 0), _mat(Color("1E2024"), 0.55, 0.55), 8)
	_no_shadow(_cyl(16.0, 10.0, 24.0, pos + Vector3(0, 12.0, 0), _mat(Color("1E2024"), 0.55, 0.55), 8))
	var lant := _box(Vector3(46.0, 62.0, 46.0), pos + Vector3(0, 324.0, 0), _glow(Color("FFD9A0"), 1.7))
	_no_shadow(lant)
	_no_shadow(_cone(40.0, 34.0, pos + Vector3(0, 372.0, 0), _mat(Color("1E2024"), 0.5, 0.6), 6))
	_light(pos + Vector3(0, 300.0, 0), Color("FFD2A0"), 1.4, 760.0)


## 水面涟漪：几圈压扁的细环，落在水面上做桩脚/船行的扩散水纹
func _ripple(pos: Vector3, r0: float, rng: RandomNumberGenerator) -> void:
	# 多圈同心、半透明、边缘渐隐、越外越细越淡
	var rr := r0
	for k in 5:
		var a := 0.26 * (1.0 - float(k) / 5.0) + 0.03
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.78, 0.88, 0.92, a)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		var tube := 2.6 - 0.36 * float(k)
		var ring := _torus(rr, rr + tube * 2.0, pos + Vector3(rng.randf_range(-2.0, 2.0), 0.0, rng.randf_range(-2.0, 2.0)), m)
		_no_shadow(ring)
		rr += rng.randf_range(40.0, 58.0) * (1.0 - 0.12 * float(k))


## 船尾迹：船后一道细亮水痕，末端散两圈涟漪
func _wake(pos: Vector3, yaw: float, rng: RandomNumberGenerator) -> void:
	var back := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var wm := _glow(Color(0.66, 0.80, 0.85), 0.08)
	var line := _box(Vector3(24.0, 2.0, 1000.0), pos + back * 760.0, wm)
	line.rotation.y = yaw
	_no_shadow(line)
	for k in 2:
		_ripple(pos + back * (1080.0 + float(k) * 520.0), 90.0 + float(k) * 55.0, rng)


func _venice() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261205
	# 布局尺寸：中央石岸岛 + 前后运河 + 对岸立面
	var quay_z := 2600.0      # 岛前后半深（岛顶 y=0，棋盘落其上）
	var wy := -30.0           # 运河水面高度（贴近地面，正面可见）
	var fac_z := 5600.0       # 对岸立面所在 z，运河净宽≈3000
	var bank_w := 1000.0      # 对岸石岸进深
	# 材质
	var stone := _tex_mat("res://assets/textures/stone_light.png", 0.012, Color("D9CEBB"), 0.84, 0.0, 0.45)
	var stone_dk := _tex_mat("res://assets/textures/stone_light.png", 0.016, Color("A99C86"), 0.88, 0.0, 0.55)
	var pave := _tex_mat("res://assets/textures/stone_light.png", 0.007, Color("63696E"), 0.95, 0.0, 0.62)
	var pave_seam := _mat(Color("3C4247"), 0.95)
	var wood := _mat(Color("4A3220"), 0.92)
	var stripe_w := _mat(Color("E8E2D2"), 0.85)
	var roof_mat := _roof_mat(Color("A85A40"), 40.0, 1.15)
	# 运河水面
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.10, 0.26, 0.30)
	water.roughness = 0.075
	water.metallic = 0.30
	water.normal_enabled = true
	water.normal_texture = _tex_normal()
	water.normal_scale = 0.45
	water.emission_enabled = true
	water.emission = Color("16323A")
	water.emission_energy_multiplier = 0.10
	water.uv1_scale = Vector3(0.05, 0.09, 0.05)
	# 立面材质：白/粉/赭三种灰泥
	var sh := Shader.new()
	sh.code = FACADE_CODE
	var facades: Array = []
	for fc: Color in [Color("DCD2C0"), Color("D8B6A6"), Color("CBA478")]:
		var fm := ShaderMaterial.new()
		fm.shader = sh
		fm.set_shader_parameter("plaster_col", fc)
		fm.set_shader_parameter("stone_col", Color("EDE6D6"))
		fm.set_shader_parameter("shutter_col", Color("2E5E44") if rng.randf() < 0.5 else Color("33506E"))
		fm.set_shader_parameter("seed", rng.randf_range(0.0, 10.0))
		facades.append(fm)
	# 中央石岸岛：棋盘落在上面；前后是运河，两侧石岸向远处延伸
	_no_shadow(_box(Vector3(60000.0, 130.0, quay_z * 2.0), Vector3(0, -65.0, 0), pave))
	# 岛顶铺装分缝 + 边缘磨损收边（平台之外那一圈）
	for rr2: float in [1720.0, 1840.0, 1960.0, 2080.0, 2200.0, 2320.0, 2440.0, 2560.0, 2680.0, 2800.0, 2920.0]:
		_no_shadow(_torus(rr2 - 3.0, rr2 + 3.0, Vector3(0, 0.6, 0), pave_seam))
	for k in 36:
		var ra := TAU * float(k) / 36.0
		_no_shadow(_box(Vector3(1320.0, 1.8, 7.0),
			Vector3(cos(ra) * 2300.0, 0.65, sin(ra) * 2300.0), pave_seam, -ra))
	_no_shadow(_torus(2510.0, 2570.0, Vector3(0, 0.4, 0), _mat(Color("44494E"), 0.96)))
	# 岛沿压顶石 + 落水护岸（前后两条运河的内岸）
	for sz: float in [-1.0, 1.0]:
		_no_shadow(_box(Vector3(60000.0, 30.0, 64.0), Vector3(0, 5.0, sz * (quay_z - 26.0)), stone))
		_no_shadow(_box(Vector3(60000.0, 130.0, 48.0), Vector3(0, -60.0, sz * (quay_z + 8.0)), stone_dk))
	# 运河水面：前后各一条，紧贴岛沿一直铺到对岸
	for sz: float in [-1.0, 1.0]:
		_no_shadow(_box(Vector3(60000.0, 8.0, 16000.0), Vector3(0, wy, sz * (quay_z + 8000.0)), water))
	# 对岸石岸（堤岸）：顶面 y=0，临水面做落水护岸
	for sz2: float in [-1.0, 1.0]:
		_no_shadow(_box(Vector3(60000.0, 130.0, bank_w * 2.0), Vector3(0, -65.0, sz2 * (fac_z + bank_w)), pave))
		_no_shadow(_box(Vector3(60000.0, 30.0, 70.0), Vector3(0, 5.0, sz2 * (fac_z + 20.0)), stone))
		_no_shadow(_box(Vector3(60000.0, 130.0, 46.0), Vector3(0, -60.0, sz2 * (fac_z - 8.0)), stone_dk))
	# 对岸立面排：正对运河、面向棋盘，带水门台阶；每栋在水里落一条对应倒影
	for sz3: float in [-1.0, 1.0]:
		var x3 := -30000.0
		while x3 < 30000.0:
			var hw := rng.randf_range(1000.0, 2000.0)
			var hd := rng.randf_range(900.0, 1400.0)
			var lv3 := rng.randi_range(3, 5)
			var hh := 120.0 + 300.0 * float(lv3) + rng.randf_range(-20.0, 30.0)
			var yaw3 := 0.0 if sz3 < 0.0 else PI
			var fz3 := sz3 * fac_z
			var cz3 := fz3 + sz3 * hd * 0.5
			# 部分楼退后，楼与楼之间露出窄巷的进深
			if rng.randf() < 0.42:
				cz3 += sz3 * rng.randf_range(120.0, 360.0)
			var bm3: Material = facades[int(rng.randi_range(0, 2))]
			_venice_house(Vector3(x3 + hw * 0.5, 0.0, cz3), hw, hd, hh, yaw3, bm3, stone, roof_mat, rng,
				rng.randf() < 0.50, rng.randf() < 0.85)
			# 水中倒影：与该楼同宽、同开间，朝棋盘方向铺一段（三段色带）
			var wcol := Color(1.0, 0.82, 0.55, 0.42) if rng.randf() < 0.5 else Color(0.66, 0.82, 1.0, 0.34)
			var rlen := clampf(hh * 1.5, 2200.0, 3600.0)
			var bays := maxf(2.0, round(hw / 440.0))
			_refl_bldg(Vector3(x3 + hw * 0.5, wy + 9.0, fz3 + sz3 * 14.0), Vector3(0.0, 0.0, -sz3),
				rlen, hw * 0.98, wcol, float(x3) * 0.01, bays)
			x3 += hw + rng.randf_range(280.0, 820.0)
	# 岛沿两排房：中央留出运河视野缺口，两侧成排并留巷口
	var gapx := 4800.0
	for sz4: float in [-1.0, 1.0]:
		var x4 := -30000.0
		while x4 < 30000.0:
			var hw4 := rng.randf_range(1000.0, 1600.0)
			var hd4 := rng.randf_range(800.0, 1150.0)
			var lv4 := rng.randi_range(3, 5)
			var hh4 := 120.0 + 300.0 * float(lv4) + rng.randf_range(-20.0, 25.0)
			var cx4 := x4 + hw4 * 0.5
			if absf(cx4) < gapx:
				x4 += 320.0
				continue
			var yaw4 := 0.0 if sz4 < 0.0 else PI
			var cz4 := sz4 * (quay_z - 30.0) - sz4 * hd4 * 0.5
			_venice_house(Vector3(cx4, 0.0, cz4), hw4, hd4, hh4, yaw4,
				facades[int(rng.randi_range(0, 2))], stone, roof_mat, rng, rng.randf() < 0.4, false)
			x4 += hw4 + rng.randf_range(260.0, 720.0)
	# 岛两端的封口房 + 巷口拱（侧向不空）
	for sx: float in [-1.0, 1.0]:
		for i5 in 4:
			var ex := sx * (13500.0 + rng.randf_range(-200.0, 400.0))
			var ez := -1500.0 + 1000.0 * float(i5)
			var ew := rng.randf_range(900.0, 1300.0)
			var eh := 120.0 + 300.0 * float(rng.randi_range(3, 5))
			var yaw5 := -PI * 0.5 if sx > 0.0 else PI * 0.5
			_venice_house(Vector3(ex, 0.0, ez), ew, ew * 0.8, eh, yaw5,
				facades[int(rng.randi_range(0, 2))], stone, roof_mat, rng, false, false)
	# 前后运河上的石拱桥：横跨中央缺口，落在两岸桥墩上
	_venice_bridge(-3600.0, -quay_z, -fac_z, 720.0, stone, stone_dk)
	_venice_bridge(3700.0, -quay_z, -fac_z, 720.0, stone, stone_dk)
	_venice_bridge(-3300.0, quay_z, fac_z, 700.0, stone, stone_dk)
	_venice_bridge(3500.0, quay_z, fac_z, 700.0, stone, stone_dk)
	# 系船桩沿内岸，桩脚带一圈扩散涟漪
	for i6 in 16:
		var bx6 := -26000.0 + 3400.0 * float(i6)
		if absf(bx6) < 4300.0:
			continue
		var bzf := -(quay_z + 240.0)
		_briccola(Vector3(bx6, wy, bzf), wood, stripe_w, rng)
		_ripple(Vector3(bx6, wy + 9.0, bzf), 95.0, rng)
		var bzb := quay_z + 240.0
		_briccola(Vector3(bx6 + 700.0, wy, bzb), wood, stripe_w, rng)
		_ripple(Vector3(bx6 + 700.0, wy + 9.0, bzb), 95.0, rng)
	# 街灯立在岛沿
	for i7 in 10:
		var lx7 := -18000.0 + 4000.0 * float(i7)
		_venice_lamp(Vector3(lx7, 0.0, -(quay_z - 120.0)))
		_venice_lamp(Vector3(lx7 + 900.0, 0.0, quay_z - 120.0))
	# 贡多拉：停在内外运河的静水里，随水轻晃，船尾拖一道细尾迹
	var gys := wy - 8.0
	for i8 in 5:
		var gx := -3600.0 + 1700.0 * float(i8) + rng.randf_range(-140.0, 140.0)
		var gz := -(quay_z + 700.0) - rng.randf_range(0.0, 1500.0)
		var gyaw := PI * 0.5 + rng.randf_range(-0.3, 0.3)
		var gg := _gondola(Vector3(gx, gys, gz), gyaw, rng.randf_range(0.9, 1.08))
		_bob.append({"n": gg, "y": gys, "f": rng.randf_range(0.7, 1.2), "a": 7.0, "p": rng.randf() * TAU})
		_wake(Vector3(gx, wy + 9.0, gz), gyaw, rng)
	for i8b in 2:
		var gx2 := -2400.0 + 3200.0 * float(i8b) + rng.randf_range(-120.0, 120.0)
		var gz2 := quay_z + 900.0 + rng.randf_range(0.0, 900.0)
		var gyaw2 := -PI * 0.5 + rng.randf_range(-0.3, 0.3)
		var gg2 := _gondola(Vector3(gx2, gys, gz2), gyaw2, rng.randf_range(0.9, 1.05))
		_bob.append({"n": gg2, "y": gys, "f": rng.randf_range(0.7, 1.2), "a": 7.0, "p": rng.randf() * TAU})
		_wake(Vector3(gx2, wy + 9.0, gz2), gyaw2, rng)
	# 远景封天际：对岸后排屋顶、钟楼
	for sz6: float in [-1.0, 1.0]:
		var fzr := sz6 * (fac_z + 2600.0)
		for i9 in 12:
			var fx := -26000.0 + 4600.0 * float(i9) + rng.randf_range(-400.0, 400.0)
			var fh := rng.randf_range(1500.0, 2800.0)
			var fw := rng.randf_range(1500.0, 2600.0)
			_no_shadow(_box(Vector3(fw, fh, 1200.0), Vector3(fx, fh * 0.5, fzr),
				facades[int(rng.randi_range(0, 2))]))
			_no_shadow(_box(Vector3(fw * 1.08, 26.0, 1300.0), Vector3(fx, fh + 8.0, fzr), roof_mat))
	# 威尼斯钟楼（圣马可式）：红砖方塔 + 白石柱廊钟亭 + 绿铜尖顶，两侧各一座
	var brick_c := "res://assets/pbr/bricks/Bricks075A_2K-JPG_Color.jpg"
	var brick_n := "res://assets/pbr/bricks/Bricks075A_2K-JPG_NormalGL.jpg"
	var brick_r := "res://assets/pbr/bricks/Bricks075A_2K-JPG_Roughness.jpg"
	var brick := _tex_mat(brick_c, 0.012, Color(0.64, 0.36, 0.29), 0.9, 0.0, 0.7, true, brick_n, brick_r)
	var copper := _mat(Color("5E8C74"), 0.55, 0.35)
	var dark_niche := _mat(Color("241F19"), 0.92)
	for cxs: float in [-14000.0, 14000.0]:
		var camp := Vector3(cxs, 0.0, -(fac_z + 3200.0))
		# 红砖塔身 + 四角白石壁柱
		_no_shadow(_box(Vector3(700.0, 3000.0, 700.0), camp + Vector3(0, 1500.0, 0), brick))
		for cs: float in [-1.0, 1.0]:
			for cc: float in [-1.0, 1.0]:
				_no_shadow(_box(Vector3(58.0, 3000.0, 58.0), camp + Vector3(cs * 338.0, 1500.0, cc * 338.0), stone))
		# 檐口白石
		_no_shadow(_box(Vector3(780.0, 64.0, 780.0), camp + Vector3(0, 3032.0, 0), stone))
		# 钟亭：白石亭身 + 四面暗拱 + 四角白石柱
		_no_shadow(_box(Vector3(700.0, 440.0, 700.0), camp + Vector3(0, 3284.0, 0), stone))
		for side in 4:
			var aa := PI * 0.5 * float(side)
			var off := Vector3(cos(aa), 0.0, sin(aa)) * 352.0
			_no_shadow(_box(Vector3(300.0, 320.0, 30.0), camp + Vector3(0, 3276.0, 0) + off, dark_niche, aa))
		for cs2: float in [-1.0, 1.0]:
			for cc2: float in [-1.0, 1.0]:
				_no_shadow(_box(Vector3(56.0, 460.0, 56.0), camp + Vector3(cs2 * 352.0, 3284.0, cc2 * 352.0), stone))
		_no_shadow(_box(Vector3(790.0, 70.0, 790.0), camp + Vector3(0, 3548.0, 0), stone))
		# 绿铜金字塔尖顶 + 顶饰
		var spire := _cone(430.0, 700.0, camp + Vector3(0, 3930.0, 0), copper, 4)
		spire.rotation.y = PI * 0.25
		_no_shadow(_box(Vector3(36.0, 150.0, 36.0), camp + Vector3(0, 4320.0, 0), copper))
	# 暖光：左后低角度晨光给立面勾暖边，对岸补一盏暖灯，水面留冷背光
	_light(Vector3(-9000.0, 700.0, 5000.0), Color("FFD2A0"), 1.8, 7000.0)
	_light(Vector3(-4000.0, 520.0, -7000.0), Color("FFC890"), 0.9, 6000.0)
	_light(Vector3(9000.0, 320.0, -3000.0), Color("BFD6E8"), 0.45, 5000.0)
	_light(Vector3(6000.0, 320.0, 6000.0), Color("C8D8E8"), 0.4, 4500.0)


# ---------------------------------------------------------------- 6 冰岛黑沙滩·玄武岩

# 黑沙：颗粒感 + 风蚀横纹 + 湿/干明暗差，近景用高度场扰动法线
const SAND_CODE := """
shader_type spatial;
render_mode cull_back;
uniform vec4 dry_col : source_color = vec4(0.055, 0.058, 0.062, 1.0);
uniform vec4 wet_col : source_color = vec4(0.020, 0.022, 0.025, 1.0);
uniform float dry_z = -3600.0;
uniform float wet_z = -5500.0;
uniform float seed = 0.0;
varying vec3 wpos;

float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float grain(vec2 p) {
	float g = nn(p * 0.55 + seed) * 0.55;
	g += nn(p * 2.1 - seed * 1.7) * 0.28;
	g += nn(p * 7.5 + seed * 3.3) * 0.17;
	return g;
}
// 风蚀沙脊高度：沿 X 拉长的横向波纹，相位被低频噪声扰动
float hgt(vec2 p) {
	float warp = nn(p * 0.0040 + seed) * 13.8;
	float r1 = 0.5 + 0.5 * sin(p.y * 0.062 + warp);
	float r2 = 0.5 + 0.5 * sin(p.y * 0.165 + warp * 1.7 + 1.3);
	return grain(p * 6.0) * 0.5 + pow(r1, 2.4) * 0.34 + pow(r2, 3.0) * 0.07;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 p = wpos.xz;
	float g = grain(p);
	float warp = nn(p * 0.0040 + seed) * 13.8;
	float r1 = 0.5 + 0.5 * sin(p.y * 0.062 + warp);
	float r2 = 0.5 + 0.5 * sin(p.y * 0.165 + warp * 1.7 + 1.3);
	float wind = pow(r1, 2.4) * 0.76 + pow(r2, 3.0) * 0.24;
	// 风蚀纹只做轻度明暗，主要靠法线在掠射光下读起伏；再用低频遮罩让部分区域变平
	float rmask = smoothstep(0.30, 0.70, nn(p * 0.011 + 2.0));
	wind = mix(0.55, wind, rmask);
	float wet_n = nn(vec2(p.x * 0.0016, 3.7));
	float wet = smoothstep(dry_z - 700.0 * wet_n, wet_z, wpos.z);
	// 冲上沙滩的湿舌：不规则地往干沙区伸进去
	float tongue = smoothstep(0.52, 0.84, nn(vec2(p.x * 0.0021, 7.3)));
	wet = max(wet, tongue * smoothstep(-3300.0, -4300.0, wpos.z) * 0.75);
	vec3 col = mix(dry_col.rgb, wet_col.rgb, wet * 0.88);
	col *= 0.58 + 0.90 * g;
	col *= 0.90 + 0.18 * wind;
	col *= 0.92 + 0.16 * nn(p * 0.030 + 5.0);
	col = mix(col, col * 0.50 + vec3(0.010, 0.014, 0.018), wet * 0.60);
	float pebble = smoothstep(0.78, 0.92, nn(p * 0.9 + vec2(3.1, 7.7)));
	col = mix(col, vec3(0.030, 0.032, 0.035), pebble * 0.50);
	ALBEDO = col;
	ROUGHNESS = mix(0.98, 0.32, wet);
	METALLIC = 0.0;
	// 高度场中心差分 → 世界法线 → 视空间法线，颗粒与沙脊有起伏
	float e = 7.0;
	float dx = hgt(p + vec2(e, 0.0)) - hgt(p - vec2(e, 0.0));
	float dz = hgt(p + vec2(0.0, e)) - hgt(p - vec2(0.0, e));
	vec3 wn = normalize(vec3(-dx * 0.75, 1.0, -dz * 0.75));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
}
"""

# 玄武岩：柱身节理横纹 + 顶面六道径向柱状节理 + 顶面苔斑
const BASALT_CODE := """
shader_type spatial;
render_mode cull_back;
uniform vec4 rock_col : source_color = vec4(0.30, 0.32, 0.35, 1.0);
uniform vec4 seam_col : source_color = vec4(0.082, 0.090, 0.100, 1.0);
uniform vec4 moss_col : source_color = vec4(0.36, 0.39, 0.28, 1.0);
uniform float seed = 0.0;
uniform float water_y = -34.0;
varying vec3 wpos;
varying vec3 wnorm;

float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}
void fragment() {
	// 硬棱：屏幕导数重建几何法线，六个面各自平直
	vec3 fdx = dFdx(wpos);
	vec3 fdy = dFdy(wpos);
	vec3 n = normalize(cross(fdx, fdy));
	if (dot(n, normalize(CAMERA_POSITION_WORLD - wpos)) < 0.0) {
		n = -n;
	}
	float sid = fract(sin(seed * 12.9898) * 43758.5453);
	// 细密颗粒底：低频颗粒 + 高频微噪，只做细微明暗起伏，绝不形成条纹
	float g1 = nn(wpos.xz * 0.30 + wpos.y * 0.26 + seed);
	float g2 = nn(wpos.xz * 0.85 + wpos.y * 0.72 - seed);
	float grain = g1 * 0.62 + g2 * 0.38;
	vec3 base = rock_col.rgb * (0.60 + 1.10 * grain);
	// 气孔麻点：2–6px 深色小坑，成片/分散、密度不均
	float pmask = smoothstep(0.26, 0.70, nn(wpos.xz * 0.009 + seed * 1.7));
	float pit1 = smoothstep(0.66, 0.78, nn(wpos.xz * 0.30 + wpos.y * 0.27 + seed * 5.0));
	float pit2 = smoothstep(0.76, 0.86, nn(wpos.xz * 0.12 + wpos.y * 0.105 + seed * 9.0));
	float pit = max(pit1, pit2 * 0.85) * (0.30 + 0.70 * pmask);
	base *= 1.0 - pit * 0.82;
	// 水平节理：疏密不均、断续，不形成等距横纹
	float period = mix(72.0, 190.0, sid);
	float jn = nn(wpos.xz * 0.004 + seed * 2.3);
	float joint = abs(fract(wpos.y / period + jn * 0.05 + sid) - 0.5);
	float seg = smoothstep(0.42, 0.68, nn(wpos.xz * 0.010 + seed * 3.7));
	float band = (1.0 - smoothstep(0.0, 0.030, joint)) * seg;
	base = mix(base, seam_col.rgb * (0.7 + 0.5 * grain), band * 0.75);
	// 垂直水流痕：从顶向下的很淡浅纵条，不横向扭曲
	float flow = smoothstep(0.60, 0.86, nn(vec2(wpos.x * 0.070, wpos.z * 0.070) + seed));
	base = mix(base, base * 1.75 + vec3(0.004, 0.005, 0.006), flow * 0.16);
	// 零星白色矿物斑点
	float fleck = smoothstep(0.975, 0.993, nn(wpos.xz * 0.70 + wpos.y * 0.62 + seed * 11.0));
	base += vec3(0.20, 0.21, 0.22) * fleck;
	// 顶面：断面放射节理（弱化）
	float topw = smoothstep(0.72, 0.88, abs(n.y));
	vec2 cuv = UV - vec2(0.5, 0.5);
	float ang = atan(cuv.y, cuv.x) / 6.28318 + 0.5;
	float crack = smoothstep(0.020, 0.085, abs(fract(ang * 6.0) - 0.5));
	float ring = smoothstep(0.020, 0.075, abs(fract(length(cuv) * 8.0 + sid) - 0.5));
	float topshade = mix(0.55, 1.05, min(crack, ring));
	base = mix(base, base * topshade, topw);
	float moss = topw * smoothstep(0.68, 0.90, nn(wpos.xz * 0.0032 + seed * 3.1));
	base = mix(base, moss_col.rgb * 0.6, moss * 0.35);
	float splash = 1.0 - smoothstep(water_y + 90.0, water_y + 420.0, wpos.y);
	base *= 1.0 + splash * 0.22;
	ALBEDO = base;
	// 整体哑光；只有水线附近略微降粗糙度，出一点湿反光
	ROUGHNESS = mix(0.94, 0.58, splash);
	METALLIC = 0.0;
	SPECULAR = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
"""

# 海浪泡沫：多道平行浪线向沙滩推进，前缘泡沫 + 拖尾 + 碎斑；退浪湿痕由 SAND_CODE 湿区承担
const WAVE_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, unshaded;
uniform vec4 foam_col : source_color = vec4(0.82, 0.87, 0.90, 1.0);
uniform float speed = 240.0;
uniform float spacing = 520.0;
uniform float alpha = 0.85;
uniform float inland_fade = 1.0;
uniform float seed = 0.0;
varying vec3 wpos;

float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float x = wpos.x;
	float wob = (nn(vec2(x * 0.0035, 1.7 + seed)) - 0.5) * 240.0;
	float phase = (wpos.z - TIME * speed + wob) / spacing;
	float f = fract(phase);
	float row = floor(phase);
	float edge_w = mix(0.008, 0.032, nn(vec2(x * 0.010, row * 1.7 + seed)));
	float edge = smoothstep(edge_w, edge_w * 0.22, f);
	float tail = (1.0 - smoothstep(0.0, 0.16, f)) * 0.18;
	// 碎白斑块 + 孔洞 + 气泡颗粒：泡沫不是一条实线
	float patch = smoothstep(0.32, 0.62, nn(vec2(x * 0.020, wpos.z * 0.014) + TIME * 0.02 + seed * 4.0));
	float holes = step(0.18, nn(vec2(x * 0.030, f * 9.0 + seed)));
	float bubbles = nn(vec2(x * 0.090, wpos.z * 0.090) + TIME * 0.05 + seed);
	float foam = (edge + tail) * (0.35 + 0.65 * patch) * holes * (0.50 + 0.60 * bubbles);
	float thin = smoothstep(0.985, 1.0, f) * 0.22;
	foam = max(foam, thin * patch * bubbles);
	// 海滩实例：向沙滩方向淡出，避免泡沫爬上干沙
	float inland = mix(1.0, smoothstep(-5700.0, -4200.0, wpos.z) * (1.0 - smoothstep(-3400.0, -2700.0, wpos.z)), inland_fade);
	ALBEDO = foam_col.rgb;
	EMISSION = foam_col.rgb * 0.16;
	ALPHA = clamp(foam * inland * alpha, 0.0, 1.0);
}
"""

# 风暴天空：fbm 云层 + 横向风带 + 地平线海天雾带（盖住程序化天空）
## 海天霾环：贴在海面上方的一整片水平雾靄，按到场景中心的半径渐浓。
## 近距离（9km 内）完全透明，不影响棋盘与近海；向外渐浓到接近实色，
## 在远海/远岸与天空之间铺出一条连续霾带，取代原来的硬亮地平线。
const HORIZON_HAZE_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix, shadows_disabled;
uniform vec4 haze_col : source_color = vec4(0.340, 0.375, 0.410, 1.0);
uniform float strength = 0.97;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float r = length(wpos.xz);
	if (r < 9000.0) {
		discard;
	}
	float a = smoothstep(9000.0, 56000.0, r) * strength;
	ALBEDO = haze_col.rgb;
	ALPHA = a;
}
"""

const STORM_SKY_CODE := """
shader_type sky;

float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += nn(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void sky() {
	vec3 vdir = EYEDIR;
	float h = clamp(vdir.y, -0.02, 1.0);
	vec3 zen = vec3(0.100, 0.120, 0.148);
	vec3 hor = vec3(0.470, 0.515, 0.550);
	vec3 base = mix(hor, zen, pow(clamp(h, 0.0, 1.0), 0.42));
	// 云层：用方位角/仰角的球面坐标取样，低仰角也有可读的横向云带
	float az = atan(vdir.z, vdir.x) / 6.28318;
	float el = clamp(asin(clamp(vdir.y, -1.0, 1.0)), -0.05, 1.5708);
	vec2 suv = vec2(az * 70.0, el * 26.0);
	float n1 = fbm(suv * 0.75 + vec2(TIME * 0.004, 0.0));
	float n2 = fbm(suv * 2.60 + vec2(-TIME * 0.008, 4.3));
	float cloud = smoothstep(0.26, 0.60, n1 * 0.62 + n2 * 0.38);
	// 横向风带把云吹成长条
	float band = 0.5 + 0.5 * sin(suv.y * 1.5 + n1 * 4.0);
	cloud *= 0.40 + 0.60 * band;
	vec3 ccol = mix(vec3(0.085, 0.105, 0.140), vec3(0.760, 0.778, 0.792), pow(n2, 1.1));
	// 低空云带：低仰角也有结构，不再被地平线雾整片抹平
	float lowband = (1.0 - smoothstep(0.0, 0.20, h)) * smoothstep(0.18, 0.56, fbm(vec2(az * 26.0, el * 16.0) + 17.3));
	vec3 lcol = mix(vec3(0.170, 0.200, 0.260), vec3(0.680, 0.700, 0.715), n2);
	vec3 col = mix(base, ccol, cloud * smoothstep(-0.01, 0.02, h) * 0.96);
	col = mix(col, lcol, lowband * 1.0);
	// 地平线不再叠平白横带：整片低空向海面雾色连续压暗，形成柔和过渡
	col *= mix(0.20, 1.0, smoothstep(0.0, 0.18, h));
	// 低空加横向雾纹，避免地平线区域横向一片平（横向标准差过低会被读成贴图边）
	float hztex = fbm(vec2(az * 46.0, el * 7.0 + 3.7));
	col *= 1.0 + 1.10 * (hztex - 0.5) * (1.0 - smoothstep(0.0, 0.16, h));
	// 低空冷银散射（压低，避免在地平线压出一条亮线）
	col += vec3(0.015, 0.018, 0.021) * pow(1.0 - clamp(h, 0.0, 1.0), 3.0);
	COLOR = col;
}
"""


## 雷域风暴天：冷青钢蓝云墙 + 旋卷风暴眼 + 云隙电丝 + 周期雷光脉冲。
## 纯 shader 天空，不依赖贴图；云层结构与闪电都随时间流动。
const LEIYU_SKY_CODE := """
shader_type sky;

uniform vec3 zen_col : source_color = vec3(0.006, 0.008, 0.016);
uniform vec3 hor_col : source_color = vec3(0.045, 0.048, 0.075);
uniform vec3 cloud_deep : source_color = vec3(0.008, 0.010, 0.018);
uniform vec3 cloud_lit : source_color = vec3(0.115, 0.130, 0.190);
uniform vec3 cloud_under : source_color = vec3(0.10, 0.05, 0.17);
uniform vec3 cloud_ambient : source_color = vec3(0.030, 0.034, 0.058);
uniform vec3 bolt_col : source_color = vec3(0.66, 0.72, 1.0);
uniform vec3 rim_col : source_color = vec3(0.13, 0.13, 0.21);
uniform vec3 shelf_col : source_color = vec3(0.035, 0.036, 0.058);
uniform vec3 sun_col : source_color = vec3(1.0, 0.62, 0.28);
uniform vec3 sun_dir = vec3(0.0, 0.34, -1.0);
uniform float sun_amt = 0.0;
uniform float density = 1.0;
uniform float bolt_gain = 1.0;
uniform float low_dark = 0.35;

float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.56;
	for (int i = 0; i < 5; i++) {
		v += nn(p) * a;
		p = p * 2.07 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
float wrap_angle(float a) {
	return atan(sin(a), cos(a));
}
void sky() {
	vec3 vdir = EYEDIR;
	float h = clamp(vdir.y, -0.06, 1.0);
	vec3 base = mix(hor_col, zen_col, pow(clamp(h, 0.0, 1.0), 0.28));
	float az = atan(vdir.z, vdir.x) / 6.2831853;
	float el = clamp(asin(clamp(vdir.y, -1.0, 1.0)), -0.06, 1.5708);
	float t = TIME;
	// 太阳方位的暖光渐变：黄昏画风的低空金橙、云缘暖边都由它给
	float sd = max(dot(normalize(vdir), normalize(sun_dir + vec3(0.0, 0.0001, 0.0))), 0.0);
	base += sun_col * (pow(sd, 6.0) * 0.60 + pow(sd, 64.0) * 0.40) * sun_amt;
	// 风暴眼螺旋采样
	float dx = wrap_angle((az - 0.18) * 6.2831853);
	float dy = el - 0.20;
	float rad = length(vec2(dx * 0.85, dy * 1.55));
	float ang = atan(dy, dx) + rad * 2.8 - t * 0.03;
	vec2 reg = vec2(az * 46.0, el * 18.0);
	vec2 spiral = vec2(ang * 4.2 + rad * 9.0, rad * 11.0 - t * 0.05);
	float swirl_mask = 1.0 - smoothstep(0.0, 0.60, rad);
	vec2 suv = mix(reg, spiral, swirl_mask * 0.72);
	float n1 = fbm(suv * 0.55 + vec2(t * 0.012, 0.0));
	float n2 = fbm(suv * 1.85 + vec2(-t * 0.020, 4.3));
	float n3 = fbm(suv * 4.60 + vec2(t * 0.036, 9.1));
	float cloud = smoothstep(0.24, 0.66, n1 * 0.56 + n2 * 0.31 + n3 * 0.13);
	cloud *= mix(1.15, 0.55, smoothstep(0.0, 0.8, h));
	cloud *= 0.55 + 0.45 * smoothstep(0.12, 0.82, fbm(vec2(az * 17.0 - t * 0.01, el * 7.0 + 3.1)));
	cloud = clamp(cloud * density, 0.0, 1.0);
	vec3 ccol = mix(cloud_deep, cloud_lit, pow(clamp(n2 * 1.15, 0.0, 1.0), 1.35));
	ccol += cloud_under * pow(clamp(1.0 - h * 2.0, 0.0, 1.0), 3.0) * (0.30 + 0.70 * n3);
	// 迎光云缘：黄昏时云团下沿被夕阳染成金边
	ccol += sun_col * sun_amt * pow(sd, 2.2) * (0.22 + 0.78 * n3) * 0.55;
	vec3 col = mix(base, ccol, cloud * smoothstep(-0.02, 0.035, h) * 0.98);
	float rim = smoothstep(0.15, 0.95, n3) * smoothstep(0.0, 0.35, rad) * (1.0 - smoothstep(0.35, 1.0, rad));
	col += rim_col * rim * cloud;
	// 低空云台
	float shelf = smoothstep(0.0, 0.04, h) * (1.0 - smoothstep(0.12, 0.38, h));
	float shelfN = smoothstep(0.18, 0.82, fbm(vec2(az * 30.0 + t * 0.018, el * 10.0 + 7.0)));
	col = mix(col, shelf_col + rim_col * 0.55 * n3, shelf * shelfN * 0.90);
	col += cloud_ambient * cloud;
	// 三层雷光
	float bolt1 = pow(max(0.0, sin(t * 1.15 + n1 * 9.0)), 18.0);
	float bolt2 = pow(max(0.0, sin(t * 0.47 + 2.1 + n2 * 6.0)), 34.0);
	float sheet = pow(max(0.0, sin(t * 0.83 + 0.7)), 16.0);
	col += bolt_col * (bolt1 * 0.85 + bolt2 * 0.55 + sheet * 0.40) * cloud * bolt_gain;
	// 云隙电丝
	float fil = smoothstep(0.82, 0.995, sin(suv.x * 0.65 + n2 * 23.0) * 0.5 + 0.5);
	fil *= smoothstep(0.55, 0.92, n3) * cloud * smoothstep(0.03, 0.30, h);
	col += bolt_col * fil * 0.40 * bolt_gain;
	float eye = exp(-pow(rad * 2.4, 2.0));
	col += bolt_col * 0.16 * eye * (0.40 + 0.60 * bolt1) * bolt_gain;
	col *= mix(low_dark, 1.0, smoothstep(-0.02, 0.14, h));
	// 低空地平线辉光：远山背后有一层亮青灰，形成近暗远亮的大气层次
	float hg = exp(-pow(max(h, 0.0) * 2.2, 2.0)) * smoothstep(-0.06, 0.02, h);
	col += hor_col * hg * 0.90;
	// 冷青校正：把钢蓝暗部推向参照的青蓝（hue≈203°）
	col = mix(col, col * vec3(0.86, 1.12, 1.0), 0.70);
	// 太阳本体与光晕最后叠加，保证云隙里能看见落日
	col += sun_col * (pow(sd, 900.0) * 2.2 + pow(sd, 24.0) * 0.16) * sun_amt;
	COLOR = col;
}
"""


## 雷域天空参数：冷青白雷暴。sun_dir 由 apply_leiyu_sky 按当前镜头方位补上。
const LEIYU_SKY_PARAMS := {
	"zen_col": Color(0.035, 0.070, 0.085), "hor_col": Color(0.160, 0.300, 0.340),
	"cloud_deep": Color(0.045, 0.085, 0.100), "cloud_lit": Color(0.190, 0.320, 0.360),
	"cloud_under": Color(0.060, 0.120, 0.140), "cloud_ambient": Color(0.035, 0.080, 0.095),
	"bolt_col": Color(0.72, 0.92, 1.0), "rim_col": Color(0.200, 0.360, 0.400),
	"shelf_col": Color(0.045, 0.095, 0.110),
	"sun_col": Color(0.72, 0.86, 1.0), "sun_amt": 0.045, "sun_elev": 0.40,
	"density": 1.0, "bolt_gain": 1.15, "low_dark": 0.85,
}


## 雷域低空雾：贴地水平雾片，近相机扇区铺一层浓雾，遮住远景高柱的空侧
const LEIYU_MIST_CODE := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.72, 0.83, 0.92, 0.34);
uniform float seed = 0.0;
float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
void fragment() {
	vec2 uv = UV;
	float edge = smoothstep(0.0, 0.20, uv.x) * smoothstep(1.0, 0.80, uv.x)
		* smoothstep(0.0, 0.24, uv.y) * smoothstep(1.0, 0.76, uv.y);
	float n = nn(uv * vec2(7.0, 5.0) + vec2(seed, TIME * 0.015));
	n = mix(n, nn(uv * vec2(19.0, 13.0) - vec2(TIME * 0.02, seed)), 0.45);
	ALBEDO = tint.rgb;
	ALPHA = tint.a * edge * (0.45 + 0.75 * n);
}
"""


## 远景脊环：受光实体山体。法线由世界位置 + 程序化沟壑重建，
## 受主光方向影响；逐层颜色与大气自发光保证「近暗远亮」单调递升。
const LEIYU_RIDGE_CODE := """
shader_type spatial;
render_mode cull_disabled, shadows_disabled;
uniform sampler2D ridge_h : filter_linear_mipmap, repeat_disable;
uniform vec4 layer_col : source_color = vec4(0.09, 0.15, 0.18, 1.0);
uniform vec4 crest_col : source_color = vec4(0.55, 0.75, 0.82, 1.0);
uniform vec4 haze_col : source_color = vec4(0.55, 0.76, 0.82, 1.0);
uniform vec4 snow_col : source_color = vec4(0.82, 0.92, 0.96, 1.0);
uniform vec4 rim_col : source_color = vec4(0.30, 0.62, 0.78, 1.0);
uniform float base_y = -70.0;
uniform float height = 2000.0;
uniform float crest = 0.35;
uniform float haze_amt = 0.30;
uniform float snow_amt = 0.0;
uniform float atm = 0.06;
uniform float seed = 0.0;
varying vec3 wpos;
float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += nn(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// ridge_h：沿方位角的山脊高度（0=山脚，1=墙顶）；山脊以上透出天空。
	float ridge = texture(ridge_h, vec2(UV.x, 0.5)).r;
	float h = clamp((wpos.y - base_y) / max(height, 1.0), 0.0, 1.0);
	if (h > ridge) { discard; }
	float rel = clamp(h / max(ridge, 0.001), 0.0, 1.0);
	float ang = atan(wpos.z, wpos.x);
	// 几何法线：每个三角面独立受光，山体不再是平墙
	vec3 N = normalize(cross(dFdx(wpos), dFdy(wpos)));
	vec3 vdir = normalize(CAMERA_POSITION_WORLD - wpos);
	if (dot(N, vdir) < 0.0) { N = -N; }
	// 沟壑 / 崩塌面：用角向 × 高度噪声扰动法线
	float g1 = fbm(vec2(ang * 26.0, rel * 10.0) + seed * 1.3);
	float g2 = fbm(vec2(ang * 83.0, rel * 32.0) + seed * 2.7);
	float bump = g1 * 0.65 + g2 * 0.35;
	vec3 tX = normalize(dFdx(wpos));
	vec3 tY = normalize(cross(N, tX));
	N = normalize(N - tX * dFdx(bump * 55.0) * 0.50 - tY * dFdy(bump * 55.0) * 0.50);
	// 岩层 / 碎石 / 崩塌明暗：受光之外再多一层漫反射层次
	float strata = 0.80 + 0.20 * sin(rel * 46.0 + ang * 11.0 + seed);
	float scree = 0.76 + 0.24 * fbm(vec2(ang * 120.0, rel * 58.0) + seed * 4.0);
	float face = 0.86 + 0.14 * g2;
	vec3 base = layer_col.rgb * strata * scree * face;
	// 峰脊亮边（不规则）
	float rim = smoothstep(0.80, 1.0, rel + (g2 - 0.5) * 0.10) * crest;
	base = mix(base, crest_col.rgb, clamp(rim, 0.0, 1.0));
	// 不规则雪线：噪声咬边 + 0.14 的厚度，只在远层出现
	float sn = fbm(vec2(ang * 19.0, rel * 7.0) + seed * 7.0);
	float line = 0.72 + 0.11 * sn + 0.05 * sin(ang * 43.0 + seed);
	float snow = smoothstep(line, line + 0.14, rel + 0.06 * sn) * snow_amt;
	snow *= smoothstep(0.48, 0.70, rel);
	base = mix(base, snow_col.rgb * (0.84 + 0.24 * g2), snow);
	// 山脚大气霾（自发光，避免被光照压黑）
	vec3 haze = haze_col.rgb * pow(1.0 - rel, 3.0) * haze_amt;
	// 轮廓冷光：把山体从风暴天空里分离出来
	float fres = pow(1.0 - clamp(dot(N, vdir), 0.0, 1.0), 3.0);
	ALBEDO = base;
	EMISSION = layer_col.rgb * atm + haze + rim_col.rgb * fres * (0.08 + 0.22 * rim);
	ROUGHNESS = 0.96;
	METALLIC = 0.0;
	SPECULAR = 0.04;
	NORMAL = normalize((VIEW_MATRIX * vec4(N, 0.0)).xyz);
}
"""


## 地平线辉光：远山背后的低空亮雾墙，用加色把远景抬亮，
## 与近处暗山形成「近暗远亮」的大气透视。
const LEIYU_HORIZON_CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled;
uniform vec4 glow_col : source_color = vec4(0.30, 0.52, 0.60, 1.0);
uniform float strength = 0.40;
uniform float seed = 0.0;
float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += nn(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void fragment() {
	// 不再是一条均匀渐变：顶边被噪声切成起伏的雾墙，内部有横向雾丝
	float n = fbm(vec2(UV.x * 72.0, seed));
	float top = 0.24 + 0.15 * n + 0.07 * sin(UV.x * 6.2831853 * 9.0 + seed);
	float v = clamp((UV.y - top) / max(1.0 - top, 0.001), 0.0, 1.0);
	float a = pow(v, 2.4) * strength;
	float streak = 0.55 + 0.45 * fbm(vec2(UV.x * 180.0, UV.y * 9.0 + seed * 3.0));
	ALBEDO = glow_col.rgb * (0.82 + 0.34 * n);
	ALPHA = a * streak;
}
"""


## 平遥雨天天空：铅灰天顶 + 低云层 + 地平线雨幕。
## 旧程序化天空只有一条均匀浅灰，灰瓦屋顶贴上去就糊成一片；
## 这里把低仰角云压暗、加横向云带，让屋脊和瓦面在正常天空下也有明度差。
const RAIN_SKY_CODE := """
shader_type sky;

float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += nn(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void sky() {
	vec3 vdir = EYEDIR;
	float h = clamp(vdir.y, -0.02, 1.0);
	vec3 zen = vec3(0.255, 0.300, 0.350);
	vec3 hor = vec3(0.620, 0.645, 0.630);
	vec3 base = mix(hor, zen, pow(clamp(h, 0.0, 1.0), 0.48));
	float az = atan(vdir.z, vdir.x) / 6.28318;
	float el = clamp(asin(clamp(vdir.y, -1.0, 1.0)), -0.05, 1.5708);
	vec2 suv = vec2(az * 80.0, el * 30.0);
	float n1 = fbm(suv * 0.62 + vec2(TIME * 0.004, 0.0));
	float n2 = fbm(suv * 2.10 + vec2(-TIME * 0.009, 5.3));
	float cl = smoothstep(0.18, 0.55, n1 * 0.66 + n2 * 0.34);
	// 低云层：越接近地平线越厚，压成一条条雨云带
	float low = 1.0 - smoothstep(0.02, 0.44, h);
	float n3 = fbm(vec2(az * 30.0 + TIME * 0.01, el * 10.0) + 11.7);
	float cl2 = smoothstep(0.26, 0.62, n3) * low;
	float band = 0.5 + 0.5 * sin(suv.y * 1.9 + n1 * 5.2);
	cl *= 0.48 + 0.52 * band;
	vec3 ccol = mix(vec3(0.175, 0.210, 0.245), vec3(0.610, 0.640, 0.650), pow(n2, 1.1));
	vec3 lcol = mix(vec3(0.230, 0.265, 0.300), vec3(0.520, 0.550, 0.560), n3);
	vec3 col = mix(base, ccol, cl * smoothstep(0.0, 0.05, h));
	col = mix(col, lcol, cl2 * 0.90);
	// 地平线雨幕：远山、屋脊和天空融成湿雾，不再是一块灰布
	float haze = 1.0 - smoothstep(0.0, 0.13, h);
	col = mix(col, vec3(0.680, 0.700, 0.685), haze * 0.86);
	col += vec3(0.022, 0.028, 0.034) * pow(1.0 - clamp(h, 0.0, 1.0), 3.0);
	COLOR = col;
}
"""


## 柱顶破碎断面：先盖一块大斜板压掉平顶，再叠几块宽而扁的碎断块。
## 早期只加小碎块，柱顶整体仍是水平平顶，远景读成一栋栋平顶楼；这里让顶面整体倾斜。
func _broken_top(p: Vector3, r: float, mat: Material, rng: RandomNumberGenerator) -> void:
	var roof := _box(Vector3(r * 1.62, r * 0.30, r * 1.42), p, mat)
	roof.rotation = Vector3(
		rng.randf_range(0.22, 0.55) * (1.0 if rng.randf() < 0.5 else -1.0),
		rng.randf_range(0.0, PI),
		rng.randf_range(-0.40, 0.40))
	_no_shadow(roof)
	var cnt := rng.randi_range(2, 4)
	for i in cnt:
		var rr := r * rng.randf_range(0.42, 0.82)
		var hh := r * rng.randf_range(0.10, 0.28)
		var off := Vector3(rng.randf_range(-r * 0.55, r * 0.55), rng.randf_range(0.0, r * 0.14),
			rng.randf_range(-r * 0.55, r * 0.55))
		var s := _flat_hex(_cyl(rr * 0.50, rr, hh, p + off, mat, rng.randi_range(4, 6)))
		s.rotation = Vector3(rng.randf_range(-0.55, 0.55), rng.randf_range(0.0, PI),
			rng.randf_range(-0.55, 0.55))
		_no_shadow(s)


func _iceland() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261206
	var g := grow
	var ring_r := 940.0 * g
	var deck_r := ring_r + 760.0 * g
	var sand_y := -12.0
	var sea_y := -34.0
	# 黑沙：干/湿两档 + 风蚀纹 + 颗粒，干湿分界随水线
	var sand := _shader_mat(SAND_CODE, {
		"dry_col": Color(0.055, 0.058, 0.062),
		"wet_col": Color(0.020, 0.022, 0.025),
		"dry_z": -3600.0, "wet_z": -5500.0, "seed": 1.7})
	# 玄武岩：近黑基色 + 气孔/水渍/节理；不同 seed 让每簇纹理不同
	var rock_a := _shader_mat(BASALT_CODE, {
		"rock_col": Color(0.185, 0.195, 0.210), "seam_col": Color(0.055, 0.062, 0.072),
		"moss_col": Color(0.135, 0.150, 0.100), "seed": 1.3})
	var rock_b := _shader_mat(BASALT_CODE, {
		"rock_col": Color(0.215, 0.225, 0.240), "seam_col": Color(0.062, 0.068, 0.078),
		"moss_col": Color(0.150, 0.165, 0.110), "seed": 4.1})
	var rock_c := _shader_mat(BASALT_CODE, {
		"rock_col": Color(0.150, 0.160, 0.175), "seam_col": Color(0.045, 0.050, 0.058),
		"moss_col": Color(0.110, 0.125, 0.085), "seed": 7.9})
	# 单柱特写专用：比整片柱略亮一档，近距离才看得清颗粒与气孔
	var rock_hero := _shader_mat(BASALT_CODE, {
		"rock_col": Color(0.260, 0.270, 0.285), "seam_col": Color(0.070, 0.076, 0.086),
		"moss_col": Color(0.150, 0.165, 0.110), "seed": 4.1})
	# 海面：暗青黑 + 低粗糙 + 法线涟漪，交给 SSR 映天光
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.045, 0.075, 0.086)
	water.roughness = 0.62
	water.metallic = 0.0
	water.normal_enabled = true
	water.normal_texture = _tex_normal()
	water.normal_scale = 0.55
	water.emission_enabled = true
	water.emission = Color("14242A")
	water.emission_energy_multiplier = 0.12
	water.uv1_scale = Vector3(0.018, 0.018, 0.018)
	var far_rock := _mat(Color("252D35"), 0.97)
	var foam_rim := _glow(Color("B9CDD6"), 0.55)

	# ---- 地面：黑沙铺满 360°，海滩坡下探到海面 ----
	# 主沙面：近边 z=-3350，向棋盘后方与两侧铺开
	_no_shadow(_box(Vector3(200000.0, 8.0, 160000.0), Vector3(0, sand_y - 4.0, 76650.0), sand))
	# 海滩坡：从 z=-3350 的 -12 降到 z=-6050 的 -34
	var slope_len := 2700.0
	var slope_drop := 22.0
	var slope := _box(Vector3(200000.0, 4.0, slope_len),
		Vector3(0, sand_y - slope_drop * 0.5 - 2.0, -3350.0 - slope_len * 0.5), sand)
	slope.rotation.x = -atan2(slope_drop, slope_len)
	_no_shadow(slope)
	# 海面：一直铺到远裁面之外，靠雾与海天雾带收边；放独立图层，避免补光在水面拉出高光带
	var sea := _no_shadow(_box(Vector3(200000.0, 6.0, 180000.0),
		Vector3(0, sea_y - 3.0, -93000.0), water))
	sea.layers = 2
	# 海天霾环：9km 外整片渐浓的水平雾靄，把远海/远岸与天空接成一条连续霾带
	var haze_mesh := PlaneMesh.new()
	haze_mesh.size = Vector2(160000.0, 160000.0)
	var haze := MeshInstance3D.new()
	haze.mesh = haze_mesh
	haze.material_override = _shader_mat(HORIZON_HAZE_CODE, {
		"haze_col": Color(0.340, 0.375, 0.410), "strength": 0.97})
	haze.position = Vector3(0, sea_y + 150.0, 0)
	haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(haze)
	# 平台黑沙覆面：压在石台顶上，低于棋格顶面
	_no_shadow(_disc(deck_r - 30.0, 1.2, 0.55, sand, 64))

	# ---- 海浪泡沫：海滩坡上一组、远海面一组，多道平行浪线向岸推进 ----
	var foam_beach := _shader_mat(WAVE_CODE, {
		"foam_col": Color(0.58, 0.63, 0.66), "speed": 210.0, "spacing": 520.0,
		"alpha": 0.18, "inland_fade": 1.0, "seed": 3.0})
	var foam_sea := _shader_mat(WAVE_CODE, {
		"foam_col": Color(0.62, 0.67, 0.70), "speed": 300.0, "spacing": 1600.0,
		"alpha": 0.02, "inland_fade": 0.0, "seed": 6.5})
	var fp := _plane(200000.0, 0.0, foam_beach)
	fp.position = Vector3(0, sand_y - slope_drop * 0.5 + 2.0, -3350.0 - slope_len * 0.5)
	fp.scale = Vector3(1.0, 1.0, 3300.0 / 200000.0)
	fp.rotation.x = -atan2(slope_drop, slope_len)
	_no_shadow(fp)
	_no_shadow(_plane(200000.0, sea_y + 1.4, foam_sea))
	# 坡面碎石：湿沙上的小石子，给近景加尺度参照
	for i in 40:
		var px := rng.randf_range(-12000.0, 12000.0)
		var pz := rng.randf_range(-5600.0, -3000.0)
		var py := sand_y + (pz + 3350.0) * (slope_drop / slope_len) + 1.5
		_no_shadow(_sphere(rng.randf_range(5.0, 14.0), Vector3(px, py, pz), far_rock, 6))

	# ---- 背面：柱状节理崖壁（成簇、前后错落、整簇倾斜、破碎顶，不成一排墙）----
	var cliff_z := 7000.0
	var cluster_xs := [-21000.0, -16300.0, -11500.0, -6700.0, -2000.0,
		2700.0, 7400.0, 12100.0, 16800.0, 21400.0]
	for ci in cluster_xs.size():
		var cx: float = cluster_xs[ci] + rng.randf_range(-350.0, 350.0)
		if rng.randf() < 0.10:
			continue
		var cz := cliff_z + rng.randf_range(-400.0, 700.0)
		var spread := rng.randf_range(1000.0, 1600.0)
		var base_h := rng.randf_range(240.0, 560.0)
		var tilt_dir := rng.randf_range(0.0, TAU)
		var tilt_amt := rng.randf_range(8.0, 20.0)
		var ncol := rng.randi_range(30, 46)
		# 簇基座：一整块矮而宽的不规则岩体，柱子都从这块岩体里长出来，
		# 避免一簇柱子各自露出柱脚、读成一排独立建筑
		var mass_h := base_h * rng.randf_range(0.22, 0.34)
		var mass := _flat_hex(_cyl(spread * 0.92, spread * 1.02, mass_h,
			Vector3(cx, sand_y - 70.0 + mass_h * 0.5, cz), rock_c, 7))
		mass.rotation = Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(0.0, PI),
			rng.randf_range(-0.05, 0.05))
		_no_shadow(mass)
		# 脚部矮柱：沿簇前沿散一排断桩，形成起伏的碎石基座
		for k in rng.randi_range(5, 9):
			var bx3 := cx + rng.randf_range(-spread, spread)
			var bz3 := cz - spread * 0.55 + rng.randf_range(-160.0, 120.0)
			var br3 := rng.randf_range(120.0, 280.0)
			var bh3 := rng.randf_range(120.0, 420.0)
			var st := _flat_hex(_cyl(br3 * 0.80, br3, bh3,
				Vector3(bx3, sand_y + bh3 * 0.40, bz3), rock_c if k % 2 == 0 else rock_a, 6))
			st.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf_range(0.0, PI),
				rng.randf_range(-0.12, 0.12))
			_no_shadow(st)
		for k in ncol:
			var ang := rng.randf() * TAU
			var rad := sqrt(rng.randf()) * spread
			var cr := rng.randf_range(150.0, 310.0)
			# 簇心高、外缘矮，再叠 0.45~1.85 的随机倍率 → 一簇内 2~4 倍高差，破除等高直立方块
			var hf: float = lerp(1.0, 0.35, rad / spread) * rng.randf_range(0.45, 1.85)
			var h: float = base_h * hf
			var px := cx + cos(ang) * rad
			var pz := cz + sin(ang) * rad * 0.62
			var cmat: Material = rock_a
			var pick := absi(ci * 3 + k) % 3
			if pick == 1:
				cmat = rock_b
			elif pick == 2:
				cmat = rock_c
			var col := _flat_hex(_cyl(cr * 0.93, cr, h,
				Vector3(px, sand_y - 90.0 + h * 0.5, pz), cmat, 6))
			# 整簇同向倾斜，个体角度带差异
			var tr := deg_to_rad(tilt_amt * rng.randf_range(0.65, 1.25))
			col.rotation = Vector3(sin(tilt_dir) * tr, rng.randf_range(0.0, PI), cos(tilt_dir) * tr)
			col.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			# 破碎/斜切顶：所有柱子顶部都接斜板断口，不再留一块块平顶
			_broken_top(Vector3(px, sand_y + h * 0.96, pz), cr, cmat, rng)
		# 后排：错位半格补中景，避免整片只见一排孤塔
		for k in rng.randi_range(7, 12):
			var ang2 := rng.randf() * TAU
			var rad2 := sqrt(rng.randf()) * spread * 1.15
			var cr2 := rng.randf_range(140.0, 280.0)
			var h2 := base_h * rng.randf_range(0.30, 1.05)
			var px2 := cx + cos(ang2) * rad2 + spread * 0.35
			var pz2 := cz + 900.0 + sin(ang2) * rad2 * 0.50
			var c2 := _flat_hex(_cyl(cr2 * 0.93, cr2, h2,
				Vector3(px2, sand_y - 90.0 + h2 * 0.5, pz2), rock_c if k % 2 == 0 else rock_a, 6))
			var tr2 := deg_to_rad(tilt_amt * 0.70 * rng.randf_range(0.6, 1.2))
			c2.rotation = Vector3(sin(tilt_dir + 0.6) * tr2, rng.randf_range(0.0, PI),
				cos(tilt_dir + 0.6) * tr2)
			_no_shadow(c2)
			_broken_top(Vector3(px2, sand_y + h2 * 0.96, pz2), cr2, rock_c if k % 2 == 0 else rock_a, rng)
	# 崖脚碎石：滚落的柱块与乱石，遮住柱脚与沙面的接缝
	for i in 48:
		var bx := rng.randf_range(-21500.0, 21500.0)
		var bz := cliff_z - rng.randf_range(120.0, 900.0)
		var br := rng.randf_range(45.0, 190.0)
		var bh := rng.randf_range(40.0, 260.0)
		var blk := _flat_hex(_cyl(br * 0.80, br, bh,
			Vector3(bx, sand_y + bh * 0.35, bz), rock_c if i % 2 == 0 else rock_a, 6))
		blk.rotation = Vector3(rng.randf_range(-0.18, 0.18), rng.randf_range(0.0, PI),
			rng.randf_range(-0.18, 0.18))
		blk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# ---- 两侧：黑沙脊 + 散落岩块 + 冷灰远山 ----
	for sx: float in [-1.0, 1.0]:
		for i in 7:
			var ridge_r := rng.randf_range(4000.0, 7000.0)
			var rx := sx * rng.randf_range(12500.0, 23000.0)
			var rz := rng.randf_range(-3000.0, 3400.0)
			var dune := _sphere(ridge_r, Vector3(rx, sand_y - ridge_r * 0.04, rz), sand, 24)
			dune.scale = Vector3(rng.randf_range(0.8, 1.0), rng.randf_range(0.10, 0.17),
				rng.randf_range(0.42, 0.66))
			dune.rotation.y = rng.randf_range(0.0, PI)
			_no_shadow(dune)
		for i in 26:
			var bx2 := sx * rng.randf_range(4200.0, 17000.0)
			var bz2 := rng.randf_range(-4200.0, 4200.0)
			var br2 := rng.randf_range(35.0, 130.0)
			var bh2 := rng.randf_range(50.0, 300.0)
			var rock2 := _flat_hex(_cyl(br2 * 0.82, br2, bh2,
				Vector3(bx2, sand_y + bh2 * 0.40, bz2), rock_a if i % 2 == 0 else rock_c, 6))
			rock2.rotation.y = rng.randf_range(0.0, PI)
			rock2.rotation.z = rng.randf_range(-0.10, 0.10)
			_no_shadow(rock2)
		for i in 8:
			var mx := sx * rng.randf_range(46000.0, 72000.0)
			var mz := rng.randf_range(-30000.0, 30000.0)
			var mh := rng.randf_range(700.0, 1400.0)
			var mr := rng.randf_range(9000.0, 14000.0)
			# 远处山脊用压扁的球体，比圆锥更接近冰岛平缓的山体轮廓
			var mnt := _sphere(mr, Vector3(mx, sand_y, mz), far_rock, 24)
			mnt.scale = Vector3(1.0, mh / mr, rng.randf_range(0.60, 1.0))
			mnt.rotation.y = rng.randf_range(0.0, PI)
			_no_shadow(mnt)

	# 海蚀柱群：矮粗、密集、簇内参差、整簇倾斜，顶面一律破碎，读成一片岩体而不是楼群
	var stacks := [Vector3(-6000.0, 0, -6300.0), Vector3(3400.0, 0, -7200.0),
		Vector3(-1300.0, 0, -8400.0), Vector3(7600.0, 0, -9400.0)]
	for si in stacks.size():
		var sc: Vector3 = stacks[si]
		var spread := rng.randf_range(460.0, 700.0)
		var base_h := rng.randf_range(180.0, 420.0)
		var tilt_dir := rng.randf_range(0.0, TAU)
		var tilt_amt := rng.randf_range(8.0, 18.0)
		# 岩基：整簇下方一块矮而宽的玄武岩礁体，柱子从礁体里长出，连成一片岩体
		var shoal_h := base_h * rng.randf_range(0.30, 0.45)
		var shoal := _flat_hex(_cyl(spread * 0.95, spread * 1.08, shoal_h,
			Vector3(sc.x, sea_y - 40.0 + shoal_h * 0.5, sc.z), rock_c, 7))
		shoal.rotation = Vector3(rng.randf_range(-0.04, 0.04), rng.randf_range(0.0, PI),
			rng.randf_range(-0.04, 0.04))
		_no_shadow(shoal)
		# 礁缘白沫：柱子不再是悬在海面上的黑方块
		_no_shadow(_flat_hex(_cyl(spread * 1.04, spread * 1.12, 26.0,
			Vector3(sc.x, sea_y + 2.0, sc.z), foam_rim, 7)))
		for k in rng.randi_range(26, 38):
			var ang := rng.randf() * TAU
			var rad := sqrt(rng.randf()) * spread
			var cr := rng.randf_range(170.0, 320.0)
			var hf: float = lerp(1.0, 0.42, rad / spread) * rng.randf_range(0.45, 1.70)
			var hh: float = base_h * hf
			var px := sc.x + cos(ang) * rad
			var pz := sc.z + sin(ang) * rad * 0.70
			var cmat2: Material = rock_b if k % 2 == 0 else rock_c
			var c3 := _flat_hex(_cyl(cr * 0.93, cr, hh,
				Vector3(px, sea_y - 150.0 + hh * 0.5, pz), cmat2, 6))
			# 柱脚浪花圈：柱身嵌入海面以下 150，再加一道白沫，杜绝悬浮黑楼
			_no_shadow(_flat_hex(_cyl(cr * 1.20, cr * 1.24, 90.0,
				Vector3(px, sea_y - 30.0, pz), rock_c, 6)))
			_no_shadow(_flat_hex(_cyl(cr * 1.10, cr * 1.13, 26.0,
				Vector3(px, sea_y + 5.0, pz), foam_rim, 6)))
			var tr3 := deg_to_rad(tilt_amt * rng.randf_range(0.70, 1.30))
			c3.rotation = Vector3(sin(tilt_dir) * tr3, rng.randf_range(0.0, PI), cos(tilt_dir) * tr3)
			c3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			# 浪蚀凹口：水线附近一圈更细更黑的腰，读成被掏进去的基部
			_no_shadow(_flat_hex(_cyl(cr * 0.70, cr * 0.72, 130.0,
				Vector3(px, sea_y + 65.0, pz), rock_c, 6)))
			# 顶面全部做破碎/斜坡断口，不再留平顶
			_broken_top(Vector3(px, sea_y + hh * 0.97, pz), cr, cmat2, rng)
	# 孤柱：矮粗主体，顶面破碎，作为近景特写
	var hero_h := 430.0
	var hero := _flat_hex(_cyl(360.0, 378.0, hero_h,
		Vector3(-2200.0, sea_y - 160.0 + hero_h * 0.5, -7250.0), rock_hero, 6))
	_no_shadow(_flat_hex(_cyl(420.0, 430.0, 100.0,
		Vector3(-2200.0, sea_y - 34.0, -7250.0), rock_c, 6)))
	_no_shadow(_flat_hex(_cyl(388.0, 398.0, 28.0,
		Vector3(-2200.0, sea_y + 6.0, -7250.0), foam_rim, 6)))
	hero.rotation = Vector3(deg_to_rad(8.0), 0.4, deg_to_rad(-5.5))
	hero.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_no_shadow(_flat_hex(_cyl(378.0 * 0.70, 380.0 * 0.72, 150.0,
		Vector3(-2200.0, sea_y + 75.0, -7250.0), rock_c, 6)))
	_broken_top(Vector3(-2200.0, sea_y + hero_h * 0.96, -7250.0), 360.0, rock_hero, rng)

	# 崖后远山：压住崖顶背后的地平线，避免一条生硬的亮边
	for i in 7:
		var hx := rng.randf_range(-26000.0, 26000.0)
		var hh2 := rng.randf_range(340.0, 760.0)
		var hr := rng.randf_range(9000.0, 15000.0)
		var hill := _sphere(hr, Vector3(hx, sand_y,
			40000.0 + rng.randf_range(-4000.0, 4000.0)), far_rock, 20)
		hill.scale = Vector3(1.0, hh2 / hr, 0.70)
		_no_shadow(hill)
	# ---- 海天雾幕：远处海面与天空交界的横向雾带 ----
	# 海天交界交给天空 shader 的雾带与场景雾统一过渡，不再放硬边雾幕板
	# ---- 风暴天空：直接替换环境 Sky（天空 shader 无限远，不参与几何遮挡）----
	apply_storm_sky()
	# 冷银补光：海面反照 + 崖后轮廓光
	_light(Vector3(-9000.0, 900.0, -4000.0), Color("BCD0DC"), 0.70, 4500.0)
	_light(Vector3(6000.0, 1800.0, 9000.0), Color("9FB4C4"), 0.45, 4500.0)
	# 冷银补光只照岩石与舞台；水面在图层 2，剔除后不会出现镜面亮带
	if arena._fill_light != null:
		arena._fill_light.light_cull_mask = 0xFFFFF & ~2


## 冰岛风暴天：把环境 Sky 换成云层 shader（set_theme 覆盖程序化天空后调用）
func apply_storm_sky() -> void:
	if arena == null or arena._env == null or arena._env.sky == null:
		return
	arena._env.sky.sky_material = _shader_mat(STORM_SKY_CODE)


## 平遥雨天天空：替换掉均匀浅灰的程序化天空
func apply_rain_sky() -> void:
	if arena == null or arena._env == null or arena._env.sky == null:
		return
	arena._env.sky.sky_material = _shader_mat(RAIN_SKY_CODE)


## 雷域天空：冷青风暴云墙 + 旋卷云带 + 周期雷光；由 Arena.set_theme 覆盖程序化天空后调用。
func apply_leiyu_sky() -> void:
	if arena == null or arena._env == null or arena._env.sky == null:
		return
	var p: Dictionary = LEIYU_SKY_PARAMS.duplicate()
	var cam := arena.get_viewport().get_camera_3d()
	if cam != null:
		var fwd := -cam.global_transform.basis.z
		p["sun_dir"] = Vector3(fwd.x, float(p.get("sun_elev", 0.40)), fwd.z).normalized()
	arena._env.sky.sky_material = _shader_mat(LEIYU_SKY_CODE, p)


func _pingyao() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261201
	var g := grow
	var hs := pow(g, 0.55)
	var ring_r := 940.0 * g
	var deck := ring_r + 620.0 * g
	# CC0 PBR：青砖 / 屋面瓦 / 灰泥 / 老木
	var b_c := "res://assets/pbr/bricks/Bricks075A_2K-JPG_Color.jpg"
	var b_n := "res://assets/pbr/bricks/Bricks075A_2K-JPG_NormalGL.jpg"
	var b_r := "res://assets/pbr/bricks/Bricks075A_2K-JPG_Roughness.jpg"
	var r_c := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_Color.jpg"
	var r_n := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_NormalGL.jpg"
	var r_r := "res://assets/pbr/roof/RoofingTiles012A_2K-JPG_Roughness.jpg"
	var p_c := "res://assets/pbr/plaster/Plaster001_2K-JPG_Color.jpg"
	var p_n := "res://assets/pbr/plaster/Plaster001_2K-JPG_NormalGL.jpg"
	var p_r := "res://assets/pbr/plaster/Plaster001_2K-JPG_Roughness.jpg"
	var w_c := "res://assets/pbr/wood/Wood066_2K-JPG_Color.jpg"
	var w_n := "res://assets/pbr/wood/Wood066_2K-JPG_NormalGL.jpg"
	var w_r := "res://assets/pbr/wood/Wood066_2K-JPG_Roughness.jpg"
	# 湿青石街面：粗糙度压低，反照率偏冷，留出 SSR 的镜面感
	var street := _tex_mat(b_c, 0.0022, Color(0.50, 0.56, 0.60), 0.26, 0.16, 0.35, true, b_n, b_r)
	var far_ground := _tex_mat(b_c, 0.0015, Color(0.26, 0.30, 0.33), 0.96, 0.0, 0.25, true, b_n, b_r)
	var seam := _mat(Color("2C3438"), 1.0)
	var puddle := _mat(Color(0.22, 0.26, 0.30), 0.03, 0.0)
	puddle.normal_enabled = true
	puddle.normal_texture = _tex_normal()
	puddle.normal_scale = 0.12
	# 积水自带一点天光，阴天下才像一面水膜而不是地上挖的洞
	puddle.emission_enabled = true
	puddle.emission = Color("8C9CA6")
	puddle.emission_energy_multiplier = 0.16
	var brick_wall := _tex_mat(b_c, 0.0026, Color(0.66, 0.68, 0.70), 0.92, 0.0, 0.45, true, b_n, b_r)
	# 城墙砖：单独放大 UV 密度，砖块约为人的 1/6～1/8 高，不再是大石块
	var wall_brick := _tex_mat(b_c, 0.0105, Color(0.60, 0.62, 0.65), 0.94, 0.0, 0.50, true, b_n, b_r)
	var shop_gold := _mat(Color("C89A48"), 0.38, 0.55)
	var rammed := _tex_mat(p_c, 0.0032, Color(0.62, 0.58, 0.50), 0.96, 0.0, 0.42, true, p_n, p_r)
	var tile := _roof_mat(Color(0.40, 0.44, 0.46), 30.0)
	var tile_ridge := _mat(Color("2E3236"), 0.72, 0.10)
	var wood := _tex_mat(w_c, 0.010, Color(0.72, 0.54, 0.38), 0.88, 0.0, 0.50, true, w_n, w_r)
	var wood_warm := _tex_mat(w_c, 0.008, Color(0.82, 0.62, 0.40), 0.84, 0.0, 0.45, true, w_n, w_r)
	var awning := _mat(Color("6E3428"), 0.92)
	var stone := _tex_mat("res://assets/textures/stone_light.png", 0.020, Color("8E9AA0"), 0.12, 0.10, 0.40)
	var win_warm := _glow(Color("ffb066"), 0.85)
	var leaf_far := _card_mat("res://assets/textures/tree01a.png", Color("6E8478"), 120.0, 0.08)

	# ---- 地面：湿青石铺到远处，雨把整条街压成一面暗镜 ----
	_plane(26000.0, GY, far_ground)
	# 街道主轴：与默认视角同向，从棋盘穿过去直抵城门
	var a_h := -PI * 0.5 - deg_to_rad(CAM_YAW)
	var tc := Vector3(cos(a_h), 0.0, sin(a_h))
	var rv := Vector3(-sin(a_h), 0.0, cos(a_h))
	var syaw := -a_h
	var pyaw := -a_h - PI * 0.5
	# 街线：环道外侧留出的街道铺装带，建筑只能立在这条线以外
	var street_edge := deck + 240.0 * g
	var street_w := street_edge * 2.0
	for k in 26:
		var d := (-4400.0 + 350.0 * float(k)) * hs
		_no_shadow(_box(Vector3(350.0 * g, 10.0, street_w), tc * d + Vector3(0, GY + 5.0, 0), street, syaw))
		_no_shadow(_box(Vector3(6.0, 2.0, street_w), tc * d + Vector3(0, GY + 11.0, 0), seam, syaw))
	# 街面积水：一片片不规则的镜面，映出灯笼与天光
	for i in 26:
		var d := rng.randf_range(-4000.0, 4300.0) * hs
		var lat := rng.randf_range(-street_edge + 60.0, street_edge - 60.0)
		var pp := tc * d + rv * lat + Vector3(0, GY + 12.0, 0)
		var pud := _disc(rng.randf_range(70.0, 190.0) * g, 1.4, GY + 12.0, puddle, 20)
		pud.position = pp
		pud.scale = Vector3(1.0, 1.0, rng.randf_range(0.5, 0.8))
		_no_shadow(pud)
	# 广场上的积水：贴着环道外沿，映出灯笼与灰瓦的倒影
	for i in 40:
		var pa2 := rng.randf() * TAU
		var pr2 := ring_r + rng.randf_range(240.0, 590.0)
		var pud2 := _disc(rng.randf_range(45.0, 150.0) * g, 1.2, 1.2, puddle, 18)
		pud2.position = Vector3(cos(pa2) * pr2, 1.2, sin(pa2) * pr2)
		pud2.scale = Vector3(1.0, 1.0, rng.randf_range(0.55, 0.85))
		_no_shadow(pud2)
	# 灯笼落在湿石上的暖色反光：贴着外圈地面，补足近景的湿意
	for i in 12:
		var aa := rng.randf() * TAU
		var ar := ring_r + rng.randf_range(360.0, 560.0)
		_wet_streak(Vector3(cos(aa) * ar, 1.6, sin(aa) * ar), rng.randf_range(70.0, 140.0),
			Color(1.0, 0.44, 0.24, 0.32), rng.randf_range(16.0, 28.0))

	# ---- 两排灰瓦商铺：夹着石板街，占地严格在街线以外 ----
	var shop_rects: Array[Rect2] = []
	var eave_ok := true
	for dir: float in [-1.0, 1.0]:
		for side: float in [-1.0, 1.0]:
			var inward := -rv * side
			var sw := syaw + (PI if side > 0.0 else 0.0)
			var along := 700.0 * g
			for k in 8:
				var w := rng.randf_range(250.0, 430.0) * g
				var dep := rng.randf_range(210.0, 340.0) * g
				var two := rng.randf() < 0.34
				var h := (rng.randf_range(300.0, 380.0) if not two else rng.randf_range(470.0, 570.0)) * hs
				var roof_kind := rng.randi_range(0, 2)
				var overh := dep * (0.13 if roof_kind != 1 else 0.11)
				var setb := overh + rng.randf_range(4.0, 26.0) * g
				var cpos := along + w * 0.5
				var half_d := street_edge + setb + dep * 0.5
				var p := tc * (dir * cpos) + rv * (half_d * side) + Vector3(0, GY, 0)
				if half_d - overh < street_edge - 0.5:
					eave_ok = false
				# 台基
				_no_shadow(_box(Vector3(w * 1.04, 22.0, dep * 1.06), p + Vector3(0, 11.0, 0), stone, sw))
				# 主体
				_box(Vector3(w, h, dep), p + Vector3(0, 22.0 + h * 0.5, 0), brick_wall, sw)
				# 真木门：暗门洞 + 深色门框 + 双扇竖板 + 门钉/铺首
				var door_off := 0.0
				var dw := w * 0.46
				var dh := h * 0.43
				var d_face := dep * 0.5 + 26.0
				var d_base := 22.0
				var fr_w := w * 0.042
				var frame_wood := _mat(Color("33210F"), 0.82)
				var rail_wood := _mat(Color("6A4826"), 0.86)
				var doorwood := _tex_mat(w_c, 0.020, Color(0.76, 0.56, 0.35), 0.84, 0.0, 0.4, true, w_n, w_r)
				var doorwood2 := _tex_mat(w_c, 0.016, Color(0.60, 0.43, 0.27), 0.84, 0.0, 0.4, true, w_n, w_r)
				# 门洞内的暗底
				_box(Vector3(dw, dh, 6.0), p + inward * (dep * 0.5 + 14.0) + tc * door_off
					+ Vector3(0, d_base + dh * 0.5, 0), _mat(Color("4A3220"), 0.92), sw)
				# 门框：贴门洞两侧、落到门槛石、上接门枋；退到门板之后，不再挡在门面正前
				for dj2: float in [-1.0, 1.0]:
					_box(Vector3(fr_w, dh + 34.0, 16.0),
						p + inward * (d_face - 7.0) + tc * (door_off + dj2 * (dw * 0.5 + fr_w * 0.5))
						+ Vector3(0, (dh + 34.0) * 0.5, 0), frame_wood, sw)
				_box(Vector3(dw + fr_w * 2.0, 30.0, 18.0),
					p + inward * (d_face - 7.0) + tc * door_off
					+ Vector3(0, dh + 15.0, 0), frame_wood, sw)
				# 门槛石
				_no_shadow(_box(Vector3(dw + fr_w * 2.0 + 10.0, 14.0, 34.0),
					p + inward * (d_face + 2.0) + tc * door_off + Vector3(0, 7.0, 0), stone, sw))
				# 双扇门板：每扇两块竖板，中间留 4 的板缝露暗底
				var leaf_w := dw * 0.5
				for leaf: float in [-1.0, 1.0]:
					var lcx := door_off + leaf * leaf_w * 0.5
					for pi in 2:
						var pcx := lcx + (float(pi) - 0.5) * leaf_w * 0.5
						var pm: Material = doorwood if int(pi + (1 if leaf > 0.0 else 0)) % 2 == 0 else doorwood2
						_box(Vector3(leaf_w * 0.5 - 4.0, dh - 10.0, 9.0),
							p + inward * (d_face + 2.0) + tc * pcx
							+ Vector3(0, d_base + (dh - 10.0) * 0.5, 0), pm, sw)
						# 木纹：每块竖板压 2 条浅色纹线 + 1 条深色纹线，纹路沿板长走向
						for gr in 3:
							var goff := (float(gr) - 1.0) * leaf_w * 0.10
							_box(Vector3(1.0, dh - 16.0, 2.0),
								p + inward * (d_face + 7.0) + tc * (pcx + goff)
								+ Vector3(0, d_base + (dh - 16.0) * 0.5, 0),
								_mat(Color("4E3620") if gr != 1 else Color("7A5A38"), 0.9), sw)
					# 板缝：在门板前压一道深色缝条，保证分格在阴影里也能看清
					_box(Vector3(5.0, dh - 12.0, 3.0),
						p + inward * (d_face + 6.0) + tc * (lcx + leaf_w * 0.25)
						+ Vector3(0, d_base + (dh - 12.0) * 0.5, 0), _mat(Color("2A1B10"), 0.9), sw)
					# 门钉 3×3：按本扇局部坐标均分行列，贴板面（半径 5.0，中心贴板前 8.0）
					for di in 3:
						for dj in 3:
							_sphere(5.0, p + inward * (d_face + 8.0)
								+ tc * (lcx + (float(di) - 1.0) * leaf_w * 0.30)
								+ Vector3(0, d_base + dh * (0.56 + float(dj) * 0.15), 0), shop_gold, 8)
					# 铺首：每扇单独居中偏上，避开 3×3 门钉
					var rg2 := TorusMesh.new()
					rg2.inner_radius = 6.0
					rg2.outer_radius = 9.2
					var rmi2 := MeshInstance3D.new()
					rmi2.mesh = rg2
					rmi2.material_override = shop_gold
					rmi2.position = p + inward * (d_face + 8.6) + tc * lcx + Vector3(0, d_base + dh * 0.44, 0)
					rmi2.rotation.y = atan2(inward.x, inward.z)
					add_child(rmi2)
				# 门洞补光：檐下门板太暗，给一盏暖光把门框/门钉照出来
				var dlight := OmniLight3D.new()
				dlight.position = p + inward * (dep * 0.5 + 150.0) + Vector3(0, 150.0, 0)
				dlight.light_color = Color(1.0, 0.82, 0.60)
				dlight.light_energy = 1.1
				dlight.omni_range = 460.0
				dlight.shadow_enabled = false
				add_child(dlight)
				# 店招：不同底色、不同高度，避免一排骨牌
				var sign_col: Color = [Color("6E2A1E"), Color("1E3A2E"), Color("2A2A46"), Color("5A3A16")][k % 4]
				var sign_w := w * rng.randf_range(0.34, 0.44)
				var sign_pos := p + inward * (dep * 0.5 + 26.0) + Vector3(0, 22.0 + h * rng.randf_range(0.74, 0.84), 0)
				_box(Vector3(sign_w + 18.0, 62.0 * hs, 10.0), sign_pos, shop_gold, sw)
				_box(Vector3(sign_w, 46.0 * hs, 13.0), sign_pos + inward * 2.0,
					_mat(sign_col.darkened(0.18), 0.62), sw)
				var lbl := Label3D.new()
				lbl.text = ["茶", "酒", "布", "药"][k % 4]
				lbl.font = load("res://assets/fonts/NotoSansSC-Regular.otf") as Font
				lbl.font_size = 96
				lbl.pixel_size = 0.42 * hs
				lbl.modulate = Color("E9C972")
				lbl.outline_size = 10
				lbl.outline_modulate = Color("2A1608")
				lbl.shaded = false
				lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
				lbl.double_sided = true
				lbl.position = sign_pos + inward * 13.0
				lbl.rotation.y = atan2(inward.x, inward.z)
				add_child(lbl)
				# 二层：腰檐 + 上层窗 + 栏杆
				if two:
					_box(Vector3(w * 1.08, 14.0, dep * 1.10),
						p + Vector3(0, 22.0 + h * 0.52, 0), wood_warm, sw)
					for wi in 3:
						var off2 := (float(wi) - 1.0) * w * 0.26
						# 上层窗：木板窗（不发光），木格分件，避免整条米色板
						_box(Vector3(w * 0.205, h * 0.225, 5.0),
							p + inward * (dep * 0.5 + 7.0) + tc * off2 + Vector3(0, 22.0 + h * 0.70, 0),
							_mat(Color("24170E"), 0.9), sw)
						_box(Vector3(w * 0.17, h * 0.175, 6.0),
							p + inward * (dep * 0.5 + 9.0) + tc * off2 + Vector3(0, 22.0 + h * 0.70, 0),
							doorwood, sw)
						for mj in 2:
							_box(Vector3(w * 0.011, h * 0.175, 4.0),
								p + inward * (dep * 0.5 + 11.0) + tc * (off2 + (float(mj) - 0.5) * w * 0.056)
								+ Vector3(0, 22.0 + h * 0.70, 0), wood_warm, sw)
						_box(Vector3(w * 0.17, h * 0.014, 4.0),
							p + inward * (dep * 0.5 + 11.0) + tc * off2 + Vector3(0, 22.0 + h * 0.70, 0),
							wood_warm, sw)
					# 二层挑台：托板从墙面挑出，栏杆立在托板上，不再悬空
					_box(Vector3(w * 0.96, 9.0, 36.0),
						p + inward * (dep * 0.5 + 12.0) + Vector3(0, 22.0 + h * 0.555, 0),
						rail_wood, sw)
					_box(Vector3(w * 0.94, h * 0.045, 8.0),
						p + inward * (dep * 0.5 + 26.0) + Vector3(0, 22.0 + h * 0.58, 0),
						rail_wood, sw)
					# 栏杆望柱：把一根光板拆成有分件的栏杆
					for bal in 9:
						_box(Vector3(5.0, h * 0.045, 5.0),
							p + inward * (dep * 0.5 + 26.0) + tc * ((float(bal) - 4.0) * w * 0.10)
							+ Vector3(0, 22.0 + h * 0.557, 0), rail_wood, sw)
					# 牛腿：托板下的两根斜撑
					for bk in 2:
						var bpos := p + inward * (dep * 0.5 + 6.0) + tc * ((float(bk) - 0.5) * w * 0.62) \
							+ Vector3(0, 22.0 + h * 0.52, 0)
						_box(Vector3(12.0, h * 0.075, 16.0), bpos, rail_wood, sw)
				# 屋顶三种形式错落：歇山 / 单坡女墙 / 重檐
				if roof_kind == 1:
					var slab3 := _box(Vector3(w * 1.10, 10.0, dep * 1.22),
						p + inward * (-dep * 0.06) + Vector3(0, 22.0 + h + 4.0, 0), tile, sw)
					slab3.rotation = Vector3(-0.12, sw, 0.0)
					_box(Vector3(w * 1.12, 34.0 * hs, 12.0),
						p + inward * (dep * 0.56) + Vector3(0, 22.0 + h + 17.0 * hs, 0), brick_wall, sw)
				elif roof_kind == 2:
					_hip_roof(p, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 22.0 + h * 0.54,
						w * 1.16, dep * 1.22, 54.0 * hs, sw, tile, tile_ridge)
					_hip_roof(p, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 22.0 + h + 6.0,
						w * 1.12, dep * 1.18, 86.0 * hs, sw, tile, tile_ridge)
				else:
					_box(Vector3(w * 1.10, 14.0, dep * 1.10),
						p + Vector3(0, 22.0 + h + 7.0, 0), wood_warm, sw)
					_hip_roof(p, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, 22.0 + h + 12.0,
						w * 1.14, dep * 1.24, 92.0 * hs, sw, tile, tile_ridge)
				# 檐口滴水：沿前檐一排小瓦头，檐下不再只是一根光板
				for eh in 13:
					var eoff := (float(eh) - 6.0) / 13.0 * w * 1.02
					_no_shadow(_box(Vector3(16.0, 18.0, 10.0),
						p + inward * (dep * 0.60) + tc * eoff + Vector3(0, 22.0 + h + 8.0, 0), tile, sw))
				# 遮雨布：贴墙挑出，下面两根挑梁托住，不再是一块飘着的红板
				if k % 2 == 0:
					_box(Vector3(w * 0.96, 6.0, 84.0 * g),
						p + inward * (dep * 0.5 + 42.0 * g) + Vector3(0, 22.0 + h + 6.0, 0), awning, sw)
					for cb in 2:
						_box(Vector3(9.0, 9.0, 78.0 * g),
							p + inward * (dep * 0.5 + 39.0 * g) + tc * ((float(cb) - 0.5) * w * 0.60)
							+ Vector3(0, 22.0 + h + 1.0, 0), rail_wood, sw)
				if k % 3 != 2:
					# 灯笼挂到牌匾两侧的檐下角，正面不再压住匾额文字
					for lside: float in [-1.0, 1.0]:
						var lp: Vector3 = p + inward * (dep * 0.5 + 58.0 * g) + tc * (lside * w * 0.38) \
							+ Vector3(0, 22.0 + h * 0.74, 0)
						_lantern(lp, 0.86 if two else 0.72)
					if k < 2:
						_light(p + inward * (dep * 0.5 + 110.0 * g) + Vector3(0, 22.0 + h * 0.62, 0),
							Color("ff8a4a"), 0.8, 600.0 * g)
				shop_rects.append(Rect2(dir * cpos - w * 0.50, half_d * side - dep * 0.50, w, dep))
				along += w + rng.randf_range(10.0, 30.0) * g
			# 街心一串灯笼，前后都压出纵深
			for j in 6:
				var d2 := dir * (street_edge + 260.0 * g + 620.0 * float(j))
				var lp2 := tc * d2 + rv * (street_edge * side * 0.52) + Vector3(0, GY + 300.0 * hs, 0)
				_lantern(lp2, 0.82)
				_wet_streak(Vector3(lp2.x, GY + 13.0, lp2.z), 170.0 * hs, Color(1.0, 0.42, 0.22, 0.38), 22.0 * g)

	# 占地检查：檐口不越街线，建筑包围盒两两不交叠
	var shop_overlaps := 0
	for i in shop_rects.size():
		for j in range(i + 1, shop_rects.size()):
			if shop_rects[i].intersects(shop_rects[j]):
				shop_overlaps += 1
	if not eave_ok:
		push_warning("pingyao: 檐口越过街线")
	if shop_overlaps > 0:
		push_warning("pingyao: %d 处建筑包围盒交叠" % shop_overlaps)
	print("pingyao layout: shops=%d overlaps=%d street_edge=%.0f" % [shop_rects.size(), shop_overlaps, street_edge])

	# ---- 街口牌坊：四柱三间、额枋、匾额、斗拱、重檐歇山 ----
	# 旧版屋顶进深只有 200/160，正面看坡面几乎缩成一条边，远看只剩红横梁；
	# 现把柱高抬到 600，下檐底世界 y≈670，高于实测最高的两层铺面屋脊（世界 y≈626），
	# 整座牌坊连同下檐都压在街边铺面之上，不再被背后铺面的屋顶盖住。
	var pf_d := street_edge + 700.0 * g
	var pf_c := tc * pf_d + Vector3(0, GY, 0)
	var pcol_h := 600.0 * hs
	var redcol := _mat(Color("A03828"), 0.72)
	var plaque := _mat(Color("223050"), 0.55, 0.10)
	var dougong := _mat(Color("5E7A60"), 0.76, 0.08)
	dougong.emission_enabled = true
	dougong.emission = Color("1A2418")
	dougong.emission_energy_multiplier = 0.18
	var pf_root := Node3D.new()
	pf_root.name = "Paifang"
	add_child(pf_root)
	# 四柱三间：外柱/内柱各两根，柱脚各配夹杆石
	var col_off: Array[float] = [street_edge * 0.58, street_edge * 0.22]
	for s: float in [-1.0, 1.0]:
		for co: float in col_off:
			var cp: Vector3 = pf_c + rv * s * co
			_pf_add(pf_root, Vector3(58.0 * g, pcol_h, 58.0 * g), cp + Vector3(0, pcol_h * 0.5, 0), redcol, pyaw, "column")
			# 柱身铜箍：两根内柱在红梁前也能读出竖向柱身
			for b in 2:
				_pf_add(pf_root, Vector3(66.0 * g, 10.0 * g, 66.0 * g),
					cp + Vector3(0, pcol_h * (0.56 + 0.20 * float(b)), 0), shop_gold, pyaw, "column_band")
			# 夹杆石：压面石 + 抱鼓石盖
			_pf_add(pf_root, Vector3(116.0 * g, 58.0 * g, 116.0 * g), cp + Vector3(0, 29.0 * g, 0), stone, pyaw, "clamp_base")
			_pf_add(pf_root, Vector3(138.0 * g, 16.0 * g, 138.0 * g), cp + Vector3(0, 66.0 * g, 0), tile_ridge, pyaw, "clamp_cap")
	# 额枋：通长上枋 + 三间小额枋
	_pf_add(pf_root, Vector3(street_edge * 1.22, 58.0 * hs, 62.0 * g), pf_c + Vector3(0, pcol_h * 0.84, 0), redcol, pyaw, "architrave_upper")
	_pf_add(pf_root, Vector3(street_edge * 0.44, 32.0 * hs, 54.0 * g), pf_c + Vector3(0, pcol_h * 0.68, 0), redcol, pyaw, "architrave_bay")
	for s: float in [-1.0, 1.0]:
		_pf_add(pf_root, Vector3(street_edge * 0.36, 32.0 * hs, 54.0 * g),
			pf_c + rv * s * (street_edge * 0.40) + Vector3(0, pcol_h * 0.68, 0), redcol, pyaw, "architrave_bay")
	# 匾额：夹在内柱之间、上枋之上，顶到柱头；金框 + 深蓝匾心 + 四字位
	var pb_y := pcol_h - 60.0 * hs
	_pf_add(pf_root, Vector3(392.0 * g, 120.0 * hs, 20.0 * g), pf_c - tc * 30.0 * g + Vector3(0, pb_y, 0), shop_gold, pyaw, "plaque_frame")
	_pf_add(pf_root, Vector3(352.0 * g, 96.0 * hs, 12.0 * g), pf_c - tc * 42.0 * g + Vector3(0, pb_y, 0), plaque, pyaw, "plaque_core")
	_pf_add(pf_root, Vector3(320.0 * g, 68.0 * hs, 6.0 * g), pf_c - tc * 49.0 * g + Vector3(0, pb_y, 0),
		_glow(Color("e8c88a"), 0.6), pyaw, "plaque_glow")
	for ci in 4:
		var cx := (float(ci) - 1.5) * 74.0 * g
		_pf_add(pf_root, Vector3(46.0 * g, 48.0 * hs, 5.0 * g),
			pf_c - tc * 53.0 * g + rv * cx + Vector3(0, pb_y, 0), shop_gold, pyaw, "plaque_char")
	# 斗拱层：青绿垫板 + 22 组两排斗
	var dg_y := pcol_h + 95.0 * hs
	_pf_add(pf_root, Vector3(street_edge * 1.28, 34.0 * hs, 80.0 * g), pf_c + Vector3(0, dg_y, 0), dougong, pyaw, "dougong_band")
	for i in 22:
		var dx := (float(i) / 21.0 - 0.5) * street_edge * 1.16
		_pf_add(pf_root, Vector3(26.0 * g, 36.0 * hs, 68.0 * g), pf_c + rv * dx + Vector3(0, dg_y + 26.0 * hs, 0), wood_warm, pyaw, "dougong_block")
		_pf_add(pf_root, Vector3(42.0 * g, 18.0 * hs, 92.0 * g), pf_c + rv * dx + Vector3(0, dg_y + 47.0 * hs, 0), shop_gold, pyaw, "dougong_cap")
	# 檐口枋 + 檐椽：把瓦顶和下层斗拱连成一体，不再像一块盖子浮在上面
	_pf_add(pf_root, Vector3(street_edge * 1.30, 30.0 * hs, 106.0 * g), pf_c + Vector3(0, dg_y + 58.0 * hs, 0), redcol, pyaw, "eave_beam")
	_pf_add(pf_root, Vector3(street_edge * 1.30, 8.0 * hs, 112.0 * g), pf_c + Vector3(0, dg_y + 43.0 * hs, 0), shop_gold, pyaw, "eave_trim")
	for i in 18:
		var rx := (float(i) / 17.0 - 0.5) * street_edge * 1.18
		for s: float in [-1.0, 1.0]:
			_pf_add(pf_root, Vector3(20.0 * g, 12.0 * hs, 110.0 * g),
				pf_c + rv * rx + tc * s * 260.0 * g + Vector3(0, dg_y + 42.0 * hs, 0), wood_warm, pyaw, "rafter")
	# 重檐歇山：下檐宽、上檐收；瓦垄/正脊/四角起翘由 _hip_roof 统一处理
	var roof_low := _hip_roof(pf_c, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, dg_y + 73.0 * hs,
		street_edge * 1.26, 420.0 * g, 160.0 * hs, pyaw, tile, tile_ridge, pf_root)
	roof_low.name = "RoofLower"
	roof_low.set_meta("pf_kind", "roof_lower")
	var roof_up := _hip_roof(pf_c, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, dg_y + 233.0 * hs,
		street_edge * 0.74, 280.0 * g, 100.0 * hs, pyaw, tile, tile_ridge, pf_root)
	roof_up.name = "RoofUpper"
	roof_up.set_meta("pf_kind", "roof_upper")
	# 重檐之间的围脊承台：上层檐口是架在下层屋面上的，必须有实体过渡。
	# 旧版上檐直接悬在下层瓦面上方约 100 高，整排瓦当看着像悬空；
	# 这里用青绿围脊 + 金边把楔形空隙填实，上檐瓦当落在承台檐口上，缝隙为 0。
	# 围脊用瓦面同色系的石灰灰，近看是实体瓦带，远看不会读成一条黑缝
	var skirt_tile := _mat(Color("6E777E"), 0.82, 0.04)
	_pf_add(pf_root, Vector3(street_edge * 0.70, 130.0 * hs, 260.0 * g),
		pf_c + Vector3(0, dg_y + 168.0 * hs, 0), skirt_tile, pyaw, "upper_skirt")
	_pf_add(pf_root, Vector3(street_edge * 0.74, 10.0 * hs, 280.0 * g),
		pf_c + Vector3(0, dg_y + 230.0 * hs, 0), shop_gold, pyaw, "upper_skirt_trim")
	# 正脊宝顶：让牌坊的屋脊在整条街的铺面屋脊里有一眼可辨的顶点
	_pf_add(pf_root, Vector3(44.0 * g, 52.0 * hs, 44.0 * g),
		pf_c + Vector3(0, dg_y + 348.0 * hs, 0), shop_gold, pyaw, "finial")
	_lantern(pf_c + rv * (street_edge * 0.40) + Vector3(0, pcol_h * 0.52, 0), 1.3)
	_lantern(pf_c - rv * (street_edge * 0.40) + Vector3(0, pcol_h * 0.52, 0), 1.3)
	_light(pf_c - tc * 30.0 * g + Vector3(0, pcol_h * 0.55, 0), Color("ff9a5a"), 1.8, 1400.0 * g)
	# 实体自检：仅在 --audit-paifang 时输出，避免正常日志刷屏
	var _al := OS.get_cmdline_args()
	_al.append_array(OS.get_cmdline_user_args())
	if _al.has("--audit-paifang"):
		_audit_paifang(pf_root)

	# ---- 外圈民居：绕场一圈，给四面兜底；街道口留空 ----
	for i in 28:
		var ha := TAU * float(i) / 28.0 + 0.05
		var hp2 := Vector3(cos(ha) * 3700.0 * g, GY, sin(ha) * 3700.0 * g)
		if absf(hp2.dot(rv)) < street_edge + 500.0 * g and absf(hp2.dot(tc)) < 5200.0 * g:
			continue
		var hw := rng.randf_range(240.0, 360.0) * g
		var hh2 := rng.randf_range(165.0, 235.0) * hs
		var hyaw := -ha - PI * 0.5
		_box(Vector3(hw, hh2, hw * 0.72), hp2 + Vector3(0, hh2 * 0.5, 0), brick_wall, hyaw)
		_hip_roof(hp2, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, hh2, hw * 1.16, hw * 0.86,
			56.0 * hs, hyaw, tile, tile_ridge)

	# ---- 夯土城墙：在街道两端各开一座城门洞，街两头都有收口 ----
	var wall_r := deck + 3400.0 * hs
	var gate_open := 1080.0 * g
	var gap := (gate_open * 0.5 + 440.0 * g) / wall_r
	for i in 120:
		var a := TAU * (float(i) + 0.5) / 120.0
		var da := wrapf(a - a_h, -PI, PI)
		var da2 := absf(absf(da) - PI)
		if absf(da) < gap or da2 < gap:
			continue
		var wpos := Vector3(cos(a) * wall_r, GY, sin(a) * wall_r)
		# yaw 必须是 -a：局部 X 指向径向（墙厚），局部 Z 沿切向（墙段长度）。
		# 原来写成 -a-PI/2，墙段被转了 90°，62 厚的面朝切向、弧长面朝径向，
		# 整圈就散成一排薄板"骨牌"，段与段之间还留着弧长空隙。
		_box(Vector3(62.0 * g, 360.0 * hs, TAU * wall_r / 120.0 * 1.16), wpos + Vector3(0, 180.0 * hs, 0), wall_brick, -a)
		# 压顶比墙身宽、向下压 8，盖住墙身顶面，消除墙顶那条白亮缝
		_no_shadow(_box(Vector3(88.0 * g, 52.0 * hs, TAU * wall_r / 120.0 * 1.10),
			wpos + Vector3(0, 378.0 * hs, 0), tile_ridge, -a))
		# 外沿压条：深灰石条压在压顶外缘，打断顶部那条反光亮带
		_no_shadow(_box(Vector3(30.0 * g, 16.0 * hs, TAU * wall_r / 120.0 * 1.10),
			Vector3(cos(a) * (wall_r + 28.0 * g), GY + 408.0 * hs, sin(a) * (wall_r + 28.0 * g)), tile_ridge, -a))
		# 垛口：每三段的墙顶立一块，城墙轮廓不再是一条平线
		if i % 3 == 0:
			_no_shadow(_box(Vector3(54.0 * g, 92.0 * hs, 150.0 * g),
				Vector3(cos(a) * (wall_r + 14.0 * g), GY + 404.0 + 46.0 * hs, sin(a) * (wall_r + 14.0 * g)),
				wall_brick, -a))
		if i % 4 == 1:
			# 墙外壁柱：贴在外侧做结构起伏，顶面低于压顶，不会穿出墙顶
			_no_shadow(_box(Vector3(44.0 * g, 300.0 * hs, 74.0 * g),
				Vector3(cos(a) * (wall_r + 22.0 * g), GY + 150.0 * hs, sin(a) * (wall_r + 22.0 * g)), wall_brick, -a))
	# 两座城门楼：门洞是真开口，门额、门钉、双檐灰瓦压在门洞上方
	for gside: float in [0.0, 1.0]:
		var ga := a_h + PI * gside
		var gdir := Vector3(cos(ga), 0.0, sin(ga))
		var gtan := Vector3(-sin(ga), 0.0, cos(ga))
		var gyaw := -ga - PI * 0.5
		var gc := gdir * wall_r + Vector3(0, GY, 0)
		var pier := 440.0 * g
		var open_h := 300.0 * hs
		var body_h := 430.0 * hs
		for s: float in [-1.0, 1.0]:
			# 门墩
			_box(Vector3(pier, body_h, 340.0 * g),
				gc + gtan * (s * (gate_open * 0.5 + pier * 0.5)) + Vector3(0, body_h * 0.5 + 20.0 * hs, 0), brick_wall, gyaw)
		# 门洞上方过梁与门楼墙体
		_box(Vector3(gate_open, body_h - open_h, 340.0 * g),
			gc + Vector3(0, open_h + (body_h - open_h) * 0.5 + 20.0 * hs, 0), brick_wall, gyaw)
		# 门洞内壁：压暗，让开口有进深
		for s: float in [-1.0, 1.0]:
			_no_shadow(_box(Vector3(30.0 * g, open_h, 330.0 * g),
				gc + gtan * (s * gate_open * 0.5) + Vector3(0, open_h * 0.5 + 20.0 * hs, 0),
				_mat(Color("181410"), 0.95), gyaw))
		_no_shadow(_box(Vector3(gate_open, 26.0 * g, 330.0 * g),
			gc + Vector3(0, open_h + 13.0 * g + 20.0 * hs, 0), _mat(Color("141210"), 0.95), gyaw))
		# 门扇：敞开的两扇暗红木门 + 门钉
		for s: float in [-1.0, 1.0]:
			var door_c := gc + gtan * (s * (gate_open * 0.5 - 30.0 * g)) + gdir * (165.0 * g)
			var door := _box(Vector3(64.0 * g, open_h * 0.92, 18.0 * g),
				door_c + Vector3(0, open_h * 0.46 + 22.0 * hs, 0), _mat(Color("4A1E18"), 0.72), gyaw)
			door.rotation = Vector3(0.0, gyaw, s * 1.15)
			for ri in 5:
				for ci in 3:
					_sphere(9.0 * g, door_c + Vector3(0, 70.0 * hs + float(ri) * 46.0 * hs, 0)
						+ gtan * (s * (float(ci) - 1.0) * 18.0 * g) + gdir * (11.0 * g),
						_mix_toward(_mat(Color("8A6A32"), 0.5, 0.6), Color("E8C07A"), 0.5), 6)
		# 门额：压在门洞上方
		_box(Vector3(420.0 * g, 96.0 * hs, 26.0 * g),
			gc + Vector3(0, open_h + 96.0 * hs + 20.0 * hs, 0) - gdir * (176.0 * g), plaque, gyaw)
		_box(Vector3(390.0 * g, 78.0 * hs, 8.0 * g),
			gc + Vector3(0, open_h + 96.0 * hs + 20.0 * hs, 0) - gdir * (190.0 * g),
			_glow(Color("e8c88a"), 0.55), gyaw)
		# 双檐灰瓦城楼
		_hip_roof(gc, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, body_h + 30.0 * hs,
			(gate_open + pier * 2.0) * 1.10, 470.0 * g, 150.0 * hs, gyaw, tile, tile_ridge)
		_box(Vector3(gate_open + pier * 1.2, 86.0 * hs, 300.0 * g),
			gc + Vector3(0, body_h + 130.0 * hs, 0), brick_wall, gyaw)
		_hip_roof(gc, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, body_h + 190.0 * hs,
			(gate_open + pier * 1.6) * 1.04, 390.0 * g, 120.0 * hs, gyaw, tile, tile_ridge)
		for s: float in [-1.0, 1.0]:
			_lantern(gc + gtan * (s * gate_open * 0.62) - gdir * (190.0 * g)
				+ Vector3(0, open_h + 60.0 * hs, 0), 1.5)
		_light(gc - gdir * (260.0 * g) + Vector3(0, 240.0 * hs, 0), Color("ff9a5a"), 1.4, 1500.0 * g)
	# ---- 墙外的镇子：灰瓦屋顶群 + 塔（环形铺满，背面也有内容） ----
	for i in 44:
		var ra := TAU * float(i) / 44.0 + rng.randf_range(-0.04, 0.04)
		var rr2 := wall_r + rng.randf_range(260.0, 980.0) * hs
		var rc := Vector3(cos(ra) * rr2, GY, sin(ra) * rr2)
		var rw := rng.randf_range(260.0, 460.0) * g
		var rh := rng.randf_range(520.0, 760.0) * hs
		_box(Vector3(rw, rh, rw * 0.7), rc + Vector3(0, rh * 0.5, 0),
			_mix_toward(brick_wall, Color("6E767C"), 0.35), -ra)
		_hip_roof(rc, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, rh, rw * 1.2, rw * 0.84,
			rng.randf_range(80.0, 120.0) * hs, -ra, _mix_toward(tile, Color("6E767C"), 0.35), tile_ridge)
	# 市楼 / 塔：层层收分的灰瓦剪影
	var pa := a_h - 0.80
	var pr := wall_r + 620.0 * hs
	var pt := Vector3(cos(pa) * pr, GY, sin(pa) * pr)
	var tw := 210.0 * g
	for tier in 5:
		_box(Vector3(tw, 170.0 * hs, tw), pt + Vector3(0, (float(tier) + 0.5) * 170.0 * hs, 0),
			_mix_toward(brick_wall, Color("6E767C"), 0.45), -pa)
		_hip_roof(pt, Vector3.ZERO, Vector3.ZERO, 0.0, 0.0, (float(tier) + 1.0) * 170.0 * hs,
			tw * 1.5, tw * 1.5, 70.0 * hs, -pa, _mix_toward(tile, Color("6E767C"), 0.45), tile_ridge)
		tw *= 0.84

	# ---- 远景：树线 + 两层山脊，越远越灰 ----
	for i in 56:
		var ta := TAU * float(i) / 56.0 + rng.randf_range(-0.03, 0.03)
		var tr := wall_r + rng.randf_range(1100.0, 1900.0) * hs
		var th2 := rng.randf_range(420.0, 680.0) * hs
		_leaf_cluster(Vector3(cos(ta) * tr, GY + th2 * 0.42, sin(ta) * tr), th2 * 0.24,
			-th2 * 0.30, th2 * 0.42, 6, th2 * 0.07, th2 * 0.11, leaf_far, rng)
	var hill_col: Color = Color(th.get("hill", "66747C"))
	_ridge_ring(wall_r + 2000.0 * hs, 900.0 * hs, hill_col.darkened(0.05), 5101, 5.0)
	_ridge_ring(wall_r + 3100.0 * hs, 1200.0 * hs, hill_col.lightened(0.10), 6203, 4.0)

	# ---- 雨 ----
	_rain_volume(2600.0 * g, 420, GY + 1800.0 * hs)
	# 雨天低云天空：替换掉均匀浅灰的程序化天空，屋脊与瓦面才有明度差
	apply_rain_sky()
	# 檐下与街心的暖补光，给阴天留一条暖色层次
	_light(Vector3(cos(a_h) * (deck + 400.0 * g), GY + 460.0 * hs, sin(a_h) * (deck + 400.0 * g)),
		Color("ffb27a"), 1.2, 1800.0 * g)


## 陆家嘴·滨江台：蓝调时刻的湿花岗岩江台。临江栏杆/灯柱/长椅/导览牌全部落地，
## 江面外是外滩灯带与对岸楼群，背后是陆家嘴三件套与 CBD，四向都有实体内容。
func _lujiazui() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261230
	var g := grow
	var hs := pow(g, 0.55)
	var ring_r := 940.0 * g
	var plat_r := ring_r + 780.0 * g

	# ---- 材质：湿花岗岩 / 金属 / 暖灯 / 夜景幕墙 / 江水 ----
	var granite := _tex_mat("res://assets/textures/stone_albedo.png", 0.030,
		Color(0.40, 0.45, 0.53), 0.72, 0.0, 0.35, true, "", "res://assets/textures/stone_rough.png")
	granite.emission_enabled = true
	granite.emission = Color("1E2A3A")
	granite.emission_energy_multiplier = 0.30
	var granite_dark := _tex_mat("res://assets/textures/stone_albedo.png", 0.016,
		Color(0.14, 0.18, 0.25), 0.24, 0.10, 0.55, true, "", "res://assets/textures/stone_rough.png")
	var granite_light := _tex_mat("res://assets/textures/stone_albedo.png", 0.010,
		Color(0.54, 0.60, 0.68), 0.10, 0.14, 0.45, true, "", "res://assets/textures/stone_rough.png")
	# 陆侧城市地面：沥青/铺装，刻意做粗糙，避免像江面一样反光
	var land_mat := _tex_mat("res://assets/textures/stone_albedo.png", 0.004,
		Color(0.32, 0.36, 0.42), 0.92, 0.0, 0.35, true, "", "res://assets/textures/stone_rough.png")
	land_mat.emission_enabled = true
	land_mat.emission = Color("16202E")
	land_mat.emission_energy_multiplier = 0.9
	var seam := _mat(Color("0A1018"), 0.55)
	var metal := _mat(Color("67727F"), 0.24, 0.88)
	# 栏杆立柱：夜色里要读出浅色轮廓，不能跟着金属反射一起压黑
	var rail_post := _mat(Color("C3CAD1"), 0.42, 0.06)
	rail_post.rim_enabled = true
	rail_post.rim = 0.55
	rail_post.rim_tint = 0.60
	rail_post.emission_enabled = true
	rail_post.emission = Color("2C3642")
	rail_post.emission_energy_multiplier = 0.45
	# 裙台：湿石但粗糙，避免低角度看成一片近黑镜面
	var skirt_stone := _tex_mat("res://assets/textures/stone_albedo.png", 0.012,
		Color(0.42, 0.47, 0.55), 0.78, 0.02, 0.45, true, "", "res://assets/textures/stone_rough.png")
	skirt_stone.emission_enabled = true
	skirt_stone.emission = Color("26333F")
	skirt_stone.emission_energy_multiplier = 0.16
	var dark_metal := _mat(Color("1F252D"), 0.38, 0.82)
	var brass := _mat(Color("8A7440"), 0.32, 0.72)
	var wood := _tex_mat("res://assets/pbr/wood/Wood066_2K-JPG_Color.jpg", 0.004,
		Color(0.42, 0.28, 0.16), 0.72, 0.0, 0.4)
	var lamp_glow := _glow(Color("FFD9A0"), 2.6)
	var led_cool := _glow(Color("BFE2FF"), 1.9)
	# 夜景树冠：深绿实体 + Fresnel 边缘光，夜里靠轮廓读体积，不像黑杆黑点
	var leaf_night := _mat(Color("16301F"), 0.88, 0.0)
	leaf_night.rim_enabled = true
	leaf_night.rim = 1.10
	leaf_night.rim_tint = 0.55
	leaf_night.emission_enabled = true
	leaf_night.emission = Color("1C3526")
	leaf_night.emission_energy_multiplier = 1.0
	var window_warm := _window_mat(Color("1A120C"), Color("FFBE6E"), Color("FFDCA8"), 36.0, 48.0, 0.50, 2.2)
	var window_cool := _window_mat(Color("0A1018"), Color("8FD8FF"), Color("DCEBFF"), 46.0, 62.0, 0.30, 2.0)
	var window_luj := _window_mat(Color("101C2A"), Color("7FC8FF"), Color("CFE8FF"), 80.0, 108.0, 0.32, 2.6)
	# 近处街区用的暗一档幕墙：靠近相机也不至于变成一块白色发光板
	var window_near := _window_mat(Color("0C1118"), Color("9FC8E8"), Color("CFE8FF"), 40.0, 54.0, 0.20, 1.10)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.55, 0.72, 0.90, 0.13)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.08
	glass.metallic = 0.20
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.rim_enabled = true
	glass.rim = 0.4
	glass.emission_enabled = true
	glass.emission = Color("1B3550")
	glass.emission_energy_multiplier = 0.30
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.035, 0.08, 0.14)
	water.roughness = 0.09
	water.metallic = 0.06
	water.normal_enabled = true
	water.normal_texture = _tex_normal()
	water.normal_scale = 0.12
	water.emission_enabled = true
	water.emission = Color("16294A")
	water.emission_energy_multiplier = 0.9
	var puddle := _mat(Color(0.05, 0.08, 0.13), 0.38, 0.0)
	puddle.normal_enabled = true
	puddle.normal_texture = _tex_normal()
	puddle.normal_scale = 0.06
	puddle.emission_enabled = true
	puddle.emission = Color("22405F")
	puddle.emission_energy_multiplier = 0.12

	# ---- 陆侧地面与滨江步道（台面外扩，接住栏杆与广场）----
	var esp_depth := 1500.0
	var esp_outer := -(plat_r + 1400.0)
	var esp_cz := esp_outer + esp_depth * 0.5
	var river_z := esp_outer
	_no_shadow(_box(Vector3(72000.0, 80.0, 46000.0),
		Vector3(0.0, -48.0, river_z + 23000.0), land_mat))
	_no_shadow(_box(Vector3(23000.0, 76.0, esp_depth), Vector3(0.0, -37.85, esp_cz), granite))
	# 平台外圈石质裙台：填平台与陆侧暗地面之间的高差，避免边缘像悬空栏杆/黑洞
	_no_shadow(_disc(plat_r + 540.0, 4.0, -6.0, skirt_stone, 96))
	_no_shadow(_disc(plat_r + 500.0, 2.0, -3.8, skirt_stone, 96))
	# 近景补光：四向底部都要读得出铺装，不再是黑带
	_light(Vector3(0.0, 480.0, 0.0), Color("8FB0D8"), 1.5, 5200.0)
	# 铺装分缝 + 三条金属导条（湿地上的一条方向线）
	for i in 17:
		var sx := -10800.0 + 1350.0 * float(i)
		_no_shadow(_box(Vector3(9.0, 1.8, esp_depth * 0.96), Vector3(sx, 0.20, esp_cz), seam))
	for k in 3:
		var gz := esp_cz + (float(k) - 1.0) * 420.0
		_no_shadow(_box(Vector3(22000.0, 3.0, 18.0), Vector3(0.0, 0.32, gz), granite_light))
		_no_shadow(_box(Vector3(22000.0, 1.0, 4.0), Vector3(0.0, 0.50, gz), led_cool))
	# 积水镜面：外圈先铺一层压暗湿边，积水有明确边界，不是整片均匀的水膜
	var puddle_edge := _mat(Color("05090F"), 0.55, 0.0)
	for i in 16:
		var px := rng.randf_range(-10200.0, 10200.0)
		var pz := rng.randf_range(esp_outer + 140.0, esp_cz + 520.0)
		var pr := rng.randf_range(80.0, 240.0)
		var ez := rng.randf_range(0.5, 0.85)
		var edge := _disc(pr * 1.16, 1.0, 0.50, puddle_edge, 20)
		edge.position = Vector3(px, 0.50, pz)
		edge.scale = Vector3(1.0, 1.0, ez)
		_no_shadow(edge)
		var pd := _disc(pr, 1.2, 0.55, puddle, 20)
		pd.position = Vector3(px, 0.55, pz)
		pd.scale = Vector3(1.0, 1.0, ez)
		_no_shadow(pd)
	# 岸线灯串的近排短倒影：紧贴栏杆一条被波纹打碎的亮边
	for i in 44:
		var lx2 := -17600.0 + 820.0 * float(i)
		if absf(lx2) > 10800.0:
			continue
		_refl_wet(Vector3(lx2, 0.64, river_z + 58.0), Vector3(0.0, 0.0, 1.0),
			340.0, 30.0, Color(1.0, 0.80, 0.52, 0.5), float(i) * 0.37)

	# ---- 临江栏杆：立柱 + 玻璃栏板 + 铜扶手 + 底部导光，全部落在台面 ----
	var rail_z := river_z + 105.0
	var rail_y := 0.15
	var post_step := 300.0
	var npost := int(21600.0 / post_step)
	for i in npost + 1:
		var x := -10800.0 + post_step * float(i)
		_no_shadow(_box(Vector3(12.0, 128.0, 12.0), Vector3(x, rail_y + 64.0, rail_z), rail_post))
		if i < npost:
			_no_shadow(_box(Vector3(post_step - 22.0, 78.0, 4.0),
				Vector3(x + post_step * 0.5, rail_y + 58.0, rail_z), glass))
	_no_shadow(_box(Vector3(21620.0, 12.0, 18.0), Vector3(0.0, rail_y + 132.0, rail_z), brass))
	_no_shadow(_box(Vector3(21620.0, 6.0, 8.0), Vector3(0.0, rail_y + 24.0, rail_z), dark_metal))
	_no_shadow(_box(Vector3(21620.0, 2.0, 3.0), Vector3(0.0, rail_y + 14.0, rail_z), led_cool))

	# ---- 灯柱：灯杆 + 悬臂 + 有厚度的灯具，灯下湿地留反光 ----
	var lamp_z := esp_cz - 220.0
	for i in 13:
		var lx := -9600.0 + 1600.0 * float(i)
		_no_shadow(_cyl(40.0, 48.0, 26.0, Vector3(lx, rail_y + 13.0, lamp_z), dark_metal, 12))
		_no_shadow(_cyl(9.0, 13.0, 430.0, Vector3(lx, rail_y + 215.0, lamp_z), metal, 10))
		_no_shadow(_box(Vector3(10.0, 8.0, 96.0), Vector3(lx, rail_y + 424.0, lamp_z - 44.0), metal))
		_no_shadow(_box(Vector3(48.0, 16.0, 84.0), Vector3(lx, rail_y + 414.0, lamp_z - 92.0), dark_metal))
		_no_shadow(_box(Vector3(40.0, 5.0, 74.0), Vector3(lx, rail_y + 405.0, lamp_z - 92.0), lamp_glow))
		if i % 2 == 0:
			_light(Vector3(lx, rail_y + 380.0, lamp_z - 92.0), Color("FFC98A"), 1.3, 900.0)
		_refl_streak(Vector3(lx, 0.62, lamp_z - 40.0), Vector3(0, 0, 1), 680.0, 120.0,
			Color(1.0, 0.72, 0.36, 0.30))
	# 地埋灯：小圆柱 + 顶面发光
	for i in 22:
		var bx := -10500.0 + 1000.0 * float(i)
		_no_shadow(_cyl(13.0, 16.0, 42.0, Vector3(bx, rail_y + 21.0, rail_z + 170.0), dark_metal, 8))
		_no_shadow(_cyl(11.0, 11.0, 3.0, Vector3(bx, rail_y + 44.0, rail_z + 170.0), led_cool, 8))

	# ---- 长椅：木座 + 靠背 + 金属腿，面朝江 ----
	for i in 6:
		var bx2 := -8400.0 + 3360.0 * float(i)
		var bz := esp_cz + 320.0
		_no_shadow(_box(Vector3(300.0, 12.0, 74.0), Vector3(bx2, 0.15 + 58.0, bz), wood))
		_no_shadow(_box(Vector3(300.0, 62.0, 10.0), Vector3(bx2, 0.15 + 88.0, bz + 34.0), wood))
		for s2: float in [-1.0, 1.0]:
			_no_shadow(_box(Vector3(14.0, 56.0, 60.0), Vector3(bx2 + s2 * 118.0, 0.15 + 28.0, bz), dark_metal))

	# ---- 树池：石圈 + 土 + 夜树，压在步道靠陆一侧 ----
	for i in 7:
		var tx := -9600.0 + 3200.0 * float(i)
		var tz := esp_cz + 560.0
		_no_shadow(_cyl(134.0, 134.0, 74.0, Vector3(tx, 0.15 + 37.0, tz), granite_dark, 18))
		_no_shadow(_cyl(112.0, 112.0, 6.0, Vector3(tx, 0.15 + 76.0, tz), _mat(Color("16120E"), 0.95), 18))
		_night_tree(Vector3(tx, 74.0, tz), rng.randf_range(430.0, 600.0), rng, leaf_night)

	# ---- 导览牌：双柱 + 框 + 发光面板 + 文字 ----
	for si in 2:
		var sx2 := -6800.0 + 13600.0 * float(si)
		var sz2 := esp_cz + 250.0
		for s3: float in [-1.0, 1.0]:
			_no_shadow(_box(Vector3(12.0, 250.0, 12.0), Vector3(sx2 + s3 * 132.0, 0.15 + 125.0, sz2), dark_metal))
		_no_shadow(_box(Vector3(304.0, 140.0, 14.0), Vector3(sx2, 0.15 + 196.0, sz2), dark_metal))
		_no_shadow(_box(Vector3(280.0, 116.0, 4.0), Vector3(sx2, 0.15 + 196.0, sz2 - 9.0),
			_glow(Color("0D2334"), 0.22)))
		var lbl := Label3D.new()
		lbl.text = "滨江大道\nRIVERSIDE"
		lbl.font = load("res://assets/fonts/NotoSansSC-Regular.otf") as Font
		lbl.font_size = 64
		lbl.pixel_size = 0.62
		lbl.modulate = Color("CFE8FF")
		lbl.shaded = false
		lbl.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		lbl.double_sided = true
		lbl.position = Vector3(sx2, 0.15 + 196.0, sz2 - 13.0)
		add_child(lbl)

	# ---- 南侧台阶：台面只比广场高 8，两级台阶接地的同时保留仪式感 ----
	for s in 2:
		var top_y := -3.0 - 3.0 * float(s)
		var zz := plat_r + 60.0 + 70.0 * float(s)
		var bh2 := top_y + 8.0
		_no_shadow(_box(Vector3(1500.0, bh2, 72.0), Vector3(0.0, (top_y - 8.0) * 0.5, zz), granite))
		_no_shadow(_box(Vector3(1480.0, 2.0, 4.0), Vector3(0.0, top_y + 1.0, zz - 36.0), led_cool))
	for s4: float in [-1.0, 1.0]:
		_no_shadow(_box(Vector3(40.0, 18.0, 440.0), Vector3(s4 * 770.0, 1.0, plat_r + 190.0), granite_dark))

	# ---- 陆侧道路与路灯：塔楼脚下不是一块黑地 ----
	for rz2 in [4300.0, 8200.0]:
		_no_shadow(_box(Vector3(44000.0, 4.0, 280.0), Vector3(0.0, -6.0, rz2),
			_mat(Color("12161C"), 0.9)))
		for li in 26:
			var rlx := -20000.0 + 1600.0 * float(li)
			_no_shadow(_box(Vector3(10.0, 28.0, 10.0), Vector3(rlx, 6.0, rz2 - 170.0), lamp_glow))

	# 陆侧广场铺装分格：大块湿石，网格缝把近景从一整块灰面里救出来
	for i in 15:
		var gx := -19600.0 + 2800.0 * float(i)
		_no_shadow(_box(Vector3(8.0, 1.6, 16000.0), Vector3(gx, -7.9, 10800.0), seam))
	for j in 6:
		var gz := 3200.0 + 2600.0 * float(j)
		_no_shadow(_box(Vector3(40000.0, 1.6, 8.0), Vector3(0.0, -7.9, gz), seam))
	# 陆侧林荫道家具：给背面与侧面的近景补尺度
	for i in 6:
		var fx := -7500.0 + 3000.0 * float(i)
		var fz := plat_r + 1500.0 + rng.randf_range(0.0, 800.0)
		_no_shadow(_box(Vector3(300.0, 14.0, 80.0), Vector3(fx, -8.0 + 62.0, fz), wood))
		_no_shadow(_box(Vector3(300.0, 60.0, 10.0), Vector3(fx, -8.0 + 92.0, fz + 36.0), wood))
		for s6: float in [-1.0, 1.0]:
			_no_shadow(_box(Vector3(14.0, 60.0, 64.0),
				Vector3(fx + s6 * 118.0, -8.0 + 30.0, fz), dark_metal))

	# 陆侧林荫道：两排暖色地埋点灯从台阶引向城市
	for i in 7:
		var pz5 := 3400.0 + 1200.0 * float(i)
		for s7: float in [-1.0, 1.0]:
			var pd2 := _disc(20.0, 1.2, 0.5, _glow(Color("FFC98A"), 0.30), 12)
			pd2.position = Vector3(900.0 * s7, -7.6, pz5)
			_no_shadow(pd2)
	for i in 5:
		var bz4 := 3400.0 + 1700.0 * float(i)
		for s8: float in [-1.0, 1.0]:
			var bxp := 1100.0 * s8
			_no_shadow(_cyl(10.0, 13.0, 380.0, Vector3(bxp, -8.0 + 190.0, bz4), metal, 8))
			_no_shadow(_box(Vector3(10.0, 8.0, 90.0), Vector3(bxp, -8.0 + 380.0, bz4), metal))
			_no_shadow(_box(Vector3(40.0, 14.0, 60.0), Vector3(bxp, -8.0 + 374.0, bz4 - 40.0), dark_metal))
			_no_shadow(_box(Vector3(34.0, 5.0, 52.0), Vector3(bxp, -8.0 + 366.0, bz4 - 40.0), lamp_glow))
			if i % 2 == 0:
				_light(Vector3(bxp, -8.0 + 350.0, bz4 - 40.0), Color("FFC98A"), 1.4, 1400.0)

	# 陆侧中景街区：两侧各一排中层楼，有退台与顶部造型，填补侧向视野。
	# 往两侧与纵深挪开，避免挡在相机前方成为一块贴脸的发光楼
	for s9: float in [-1.0, 1.0]:
		for i in 5:
			var ex2 := s9 * (7200.0 + 1400.0 * float(i))
			var ez2 := 5200.0 + 1100.0 * float(i) + rng.randf_range(-200.0, 200.0)
			var ew := rng.randf_range(700.0, 1100.0)
			var eh := rng.randf_range(500.0, 1200.0)
			_tower(Vector3(ex2, -8.0, ez2), ew, ew * 0.8, eh, window_near, rng, rng.randf() < 0.7)
			# 底层灯带：把楼从黑地里压到街面上
			_no_shadow(_box(Vector3(ew * 1.02, 22.0, 5.0),
				Vector3(ex2, 2.0, ez2 - ew * 0.4 - 3.0), _glow(Color("FFC078"), 0.55)))
	# 陆侧街道灯网：暖点阵 + 三条横向灯带，填满广场与街区之间的黑地
	for i in 15:
		var gx2 := -14000.0 + 2000.0 * float(i)
		for j in 5:
			var gz2 := 3400.0 + 2400.0 * float(j)
			_no_shadow(_box(Vector3(8.0, 20.0, 8.0), Vector3(gx2, -8.0 + 10.0, gz2), lamp_glow))
	for i in 3:
		var lz6 := 5800.0 + 2200.0 * float(i)
		_no_shadow(_box(Vector3(38000.0, 2.0, 6.0), Vector3(0.0, -6.4, lz6), _glow(Color("FFC078"), 0.32)))

	# ---- 江面 ----
	_no_shadow(_box(Vector3(120000.0, 6.0, 82000.0), Vector3(0.0, -33.0, river_z - 41000.0), water))
	# 江面近岸的一层冷色反光：从水上看台子时不至于全黑
	_refl_streak(Vector3(0.0, -29.4, river_z), Vector3(0, 0, -1), 2200.0, 2600.0,
		Color(0.42, 0.76, 1.0, 0.10))

	# ---- 对岸外滩：堤岸 + 万国建筑灯带 + 背后现代楼群 ----
	var bund_z := river_z - 8600.0
	var bund_y := 55.0
	# 对岸陆域向江对岸纵深展开，楼群踩在堤岸上，不再压到江面
	_no_shadow(_box(Vector3(40000.0, 200.0, 1400.0),
		Vector3(0.0, bund_y - 100.0, bund_z - 700.0), granite_dark))
	# 滨水压顶灯带：给对岸一条清楚的岸线
	_no_shadow(_box(Vector3(36000.0, 5.0, 8.0),
		Vector3(0.0, bund_y + 3.0, bund_z - 10.0), _glow(Color("FFC078"), 0.9)))
	var bund_refs: Array = []
	var bx := -17800.0
	while bx < 17800.0:
		var w := rng.randf_range(800.0, 1300.0)
		var d := rng.randf_range(480.0, 760.0)
		var h := rng.randf_range(380.0, 950.0)
		var bz := bund_z - rng.randf_range(80.0, 220.0)
		var warm_b := rng.randf() < 0.8
		var bmat: Material = window_warm if warm_b else window_cool
		_no_shadow(_box(Vector3(w, h, d), Vector3(bx + w * 0.5, bund_y + h * 0.5, bz - d * 0.5), bmat))
		_no_shadow(_box(Vector3(w * 1.05, 20.0, d * 1.05),
			Vector3(bx + w * 0.5, bund_y + h + 10.0, bz - d * 0.5), _mat(Color("3A2A18"), 0.8)))
		_no_shadow(_box(Vector3(w * 1.01, 26.0, 5.0),
			Vector3(bx + w * 0.5, bund_y + 22.0, bz - 2.0), _glow(Color("FFC078"), 0.85)))
		if rng.randf() < 0.34:
			var dome := _sphere(w * rng.randf_range(0.09, 0.14),
				Vector3(bx + w * 0.5, bund_y + h + 26.0, bz - d * 0.5), _mat(Color("2A2418"), 0.7), 12)
			dome.scale = Vector3(1.0, 0.8, 1.0)
			_no_shadow(dome)
		# 水面倒影：按楼分成三列窗格竖影，颜色随楼的暖窗/冷幕墙
		var wc := Color(1.0, 0.72, 0.40, 0.30) if warm_b else Color(0.55, 0.78, 1.0, 0.24)
		for sub in 3:
			var ox := (float(sub) - 1.0) * w * 0.26
			_refl_wet(Vector3(bx + w * 0.5 + ox, -29.4, bund_z - 20.0), Vector3(0, 0, 1),
				rng.randf_range(2600.0, 4600.0), w * rng.randf_range(0.12, 0.18),
				wc, float(bx) * 0.01 + float(sub) * 0.7)
		bund_refs.append({"x": bx + w * 0.5, "w": w, "warm": warm_b, "seed": float(bx) * 0.013})
		bx += w + rng.randf_range(220.0, 520.0)
	# 对岸滨水灯串：把外滩灯带拉成一条连续的光线
	for li in 44:
		var flx := -17600.0 + 820.0 * float(li)
		_no_shadow(_box(Vector3(18.0, 22.0, 18.0),
			Vector3(flx, bund_y + 12.0, bund_z - 50.0), lamp_glow))
	_light(Vector3(0.0, 400.0, bund_z - 1400.0), Color("FFB070"), 2.2, 16000.0)
	# 海关大楼钟塔：外滩的竖向标点
	var ct := Vector3(-3000.0, bund_y, bund_z - 500.0)
	_no_shadow(_box(Vector3(560.0, 1900.0, 560.0), ct + Vector3(0, 950.0, 0), window_warm))
	_no_shadow(_box(Vector3(660.0, 80.0, 660.0), ct + Vector3(0, 1940.0, 0), _mat(Color("2A2216"), 0.75)))
	_cone(360.0, 420.0, ct + Vector3(0, 2190.0, 0), _mat(Color("243020"), 0.6), 4)
	var clock := _cyl(160.0, 160.0, 18.0, ct + Vector3(0, 1740.0, 300.0), _glow(Color("FFE8B0"), 1.4), 24)
	clock.rotation.x = PI * 0.5
	_no_shadow(clock)
	for i in 12:
		var mx := -17000.0 + 2850.0 * float(i) + rng.randf_range(-500.0, 500.0)
		var mz := bund_z - rng.randf_range(3200.0, 7800.0)
		var mw := rng.randf_range(760.0, 1400.0)
		var mh := rng.randf_range(1600.0, 2900.0)
		_tower(Vector3(mx, bund_y, mz), mw, mw * 0.8, mh, window_cool, rng, rng.randf() < 0.8)
		_refl_wet(Vector3(mx, -29.4, bund_z - 20.0), Vector3(0, 0, 1),
			rng.randf_range(3200.0, 5200.0), mw * rng.randf_range(0.14, 0.20),
			Color(0.55, 0.78, 1.0, 0.22), float(i) * 2.3)

	# 与对岸楼一一对应的湿步道倒影：x 对齐、宽窄跟楼、暖窗/冷幕墙各用各的颜色
	for ref in bund_refs:
		var rx2: float = ref["x"]
		if absf(rx2) > 11000.0:
			continue
		var rw0: float = float(ref["w"])
		var warm2: bool = bool(ref["warm"])
		var near2 := 1.0 - clampf(absf(rx2) / 12000.0, 0.0, 1.0)
		var dc: Color = Color(1.0, 0.72, 0.40) if warm2 else Color(0.55, 0.78, 1.0)
		var rseed: float = float(ref["seed"])
		# 楼影主体：一条宽而淡的竖影
		_refl_wet(Vector3(rx2, 0.60, river_z + 72.0), Vector3(0, 0, 1),
			rng.randf_range(900.0, 1600.0) * (0.6 + near2 * 0.5), rw0 * 0.5,
			Color(dc.r, dc.g, dc.b, 0.10), rseed)
		# 窗格竖列：三列窄倒影，与楼立面窗列对应
		for sub2 in 3:
			var ox2 := (float(sub2) - 1.0) * rw0 * 0.24
			_refl_wet(Vector3(rx2 + ox2, 0.64, river_z + 66.0), Vector3(0, 0, 1),
				rng.randf_range(1000.0, 2000.0) * (0.6 + near2 * 0.5),
				rw0 * rng.randf_range(0.10, 0.15),
				Color(dc.r, dc.g, dc.b, 0.30), rseed + float(sub2) * 0.7)

	# ---- 陆家嘴三件套（高度按 632 / 492 / 420 的比例，上海中心最高）----
	# 上海中心：螺旋扭转收分的锥体（整块网格），总高约 4030
	var sh_pos := Vector3(-3800.0, GY, 9800.0)
	var sh_h := 3820.0
	var sh := _twisted_tower(sh_pos, sh_h, 500.0, 235.0, 120.0, 44, 30, window_luj)
	sh.name = "ShanghaiTower"
	# 塔冠：收分顶盘 + 短桅杆，顶部总高约 4030
	_no_shadow(_cyl(200.0, 240.0, 60.0, sh_pos + Vector3(0, sh_h + 30.0, 0), window_luj, 16))
	_no_shadow(_cyl(6.0, 16.0, 90.0, sh_pos + Vector3(0, sh_h + 105.0, 0), metal, 8))
	_no_shadow(_sphere(18.0, sh_pos + Vector3(0, sh_h + 150.0, 0), _glow(Color("DFF2FF"), 2.6), 10))
	# 环球金融中心：收分板楼 + 顶部开洞，总高约 3120
	var sw_pos := Vector3(1800.0, GY, 9300.0)
	for s in 5:
		var t1 := float(s) / 5.0
		var w2 := lerpf(1600.0, 1250.0, t1)
		_no_shadow(_box(Vector3(w2, 500.0, 520.0), sw_pos + Vector3(0, 250.0 + 500.0 * float(s), 0), window_luj))
	for sgn: float in [-1.0, 1.0]:
		_no_shadow(_box(Vector3(360.0, 500.0, 500.0), sw_pos + Vector3(sgn * 470.0, 2750.0, 0), window_luj))
	_no_shadow(_box(Vector3(1300.0, 120.0, 520.0), sw_pos + Vector3(0, 3060.0, 0), window_luj))
	_no_shadow(_box(Vector3(1320.0, 10.0, 540.0), sw_pos + Vector3(0, 3125.0, 0), led_cool))
	# 金茂大厦：层层收分 + 挑檐 + 塔尖，总高约 2640
	var jm_pos := Vector3(4700.0, GY, 8500.0)
	var tw := 1050.0
	for s in 9:
		_no_shadow(_box(Vector3(tw, 220.0, tw), jm_pos + Vector3(0, 120.0 + 255.0 * float(s), 0), window_warm))
		_no_shadow(_box(Vector3(tw * 1.14, 18.0, tw * 1.14),
			jm_pos + Vector3(0, 232.0 + 255.0 * float(s), 0), _mat(Color("2A2418"), 0.8)))
		tw *= 0.90
	_no_shadow(_box(Vector3(tw * 1.10, 40.0, tw * 1.10), jm_pos + Vector3(0, 2312.0, 0),
		_mat(Color("2A2418"), 0.8)))
	_no_shadow(_cyl(0.0, 40.0, 300.0, jm_pos + Vector3(0, 2482.0, 0), _mat(Color("3A3220"), 0.6), 8))
	_no_shadow(_sphere(30.0, jm_pos + Vector3(0, 2650.0, 0), _glow(Color("FFE0A0"), 2.0), 8))

	# ---- CBD 楼群：把背面与两侧兜满，避开三件套 ----
	for i in 20:
		var cx := -16000.0 + 1600.0 * float(i) + rng.randf_range(-420.0, 420.0)
		var cz := 6400.0 + rng.randf_range(0.0, 14000.0)
		var cw := rng.randf_range(900.0, 1700.0)
		var chh := rng.randf_range(900.0, 2400.0)
		if Vector2(cx, cz).distance_to(Vector2(-3800.0, 9800.0)) < 2700.0:
			continue
		if Vector2(cx, cz).distance_to(Vector2(1800.0, 9300.0)) < 2500.0:
			continue
		if Vector2(cx, cz).distance_to(Vector2(4700.0, 8500.0)) < 2100.0:
			continue
		var cmat: Material = window_cool if rng.randf() < 0.6 else window_warm
		var cdepth := cw * rng.randf_range(0.7, 1.0)
		# 有退台 / 设备层 / 天线的塔楼，天际线不再一排齐头
		_tower(Vector3(cx, GY, cz), cw, cdepth, chh, cmat, rng, rng.randf() < 0.7)
		_no_shadow(_box(Vector3(cw * 1.02, 20.0, 6.0),
			Vector3(cx, 2.0, cz - cdepth * 0.5 - 3.0), _glow(Color("FFC078"), 0.5)))

	# ---- 塔楼脚下的低层裙楼与街道灯网：把三件套从黑地里托起来 ----
	for i in 30:
		var px3 := -14000.0 + 980.0 * float(i) + rng.randf_range(-220.0, 220.0)
		var pz3 := 5400.0 + rng.randf_range(0.0, 9000.0)
		if Vector2(px3, pz3).distance_to(Vector2(-3800.0, 9800.0)) < 2200.0:
			continue
		if Vector2(px3, pz3).distance_to(Vector2(1800.0, 9300.0)) < 2100.0:
			continue
		if Vector2(px3, pz3).distance_to(Vector2(4700.0, 8500.0)) < 1900.0:
			continue
		var pw := rng.randf_range(500.0, 1100.0)
		var ph := rng.randf_range(180.0, 620.0)
		_no_shadow(_box(Vector3(pw, ph, pw * 0.8), Vector3(px3, GY + ph * 0.5, pz3),
			window_warm if rng.randf() < 0.5 else window_cool))
		_no_shadow(_box(Vector3(pw * 1.02, 16.0, 5.0),
			Vector3(px3, 0.0, pz3 - pw * 0.4 - 3.0), _glow(Color("FFC078"), 0.5)))
	for i in 4:
		var lz3 := 5200.0 + 2100.0 * float(i)
		for j in 18:
			var lx3 := -14400.0 + 1700.0 * float(j)
			_no_shadow(_box(Vector3(9.0, 22.0, 9.0), Vector3(lx3, 3.0, lz3), lamp_glow))

	# ---- 广场近景低层建筑：给背面和两侧补中景，不挡三件套的上半段 ----
	for i in 8:
		var nx2 := -9800.0 + 2800.0 * float(i) + rng.randf_range(-240.0, 240.0)
		var nz2 := 5000.0 + rng.randf_range(0.0, 1700.0)
		var nw := rng.randf_range(500.0, 900.0)
		var nh := rng.randf_range(180.0, 420.0)
		_tower(Vector3(nx2, -8.0, nz2), nw, nw * 0.8, nh, window_near, rng, rng.randf() < 0.5)
		_no_shadow(_box(Vector3(nw * 1.02, 18.0, 5.0),
			Vector3(nx2, 1.0, nz2 - nw * 0.4 - 3.0), _glow(Color("FFC078"), 0.5)))

	# ---- 广场树阵与地埋灯：把台子与城市接起来 ----
	for i in 16:
		var ta := TAU * float(i) / 16.0
		# 四个机位轴线上不放树，避免 90/270° 时树冠怼到镜头/穿平台边缘
		var da := absf(wrapf(ta, -PI, PI))
		if da < 0.26 or absf(da - PI * 0.5) < 0.26 or absf(da - PI) < 0.26:
			continue
		var trr := plat_r + rng.randf_range(420.0, 760.0)
		var tx := cos(ta) * trr
		var tz := sin(ta) * trr
		if tz < -200.0:
			continue
		_night_tree(Vector3(tx, -8.0, tz), rng.randf_range(380.0, 620.0), rng, leaf_night)

	# ---- 江上游船：暖窗 + 顶灯，缓慢横移 ----
	for i in 3:
		var boat := Node3D.new()
		boat.position = Vector3(-6000.0 + 5200.0 * float(i), -30.0,
			river_z - rng.randf_range(2400.0, 5200.0))
		add_child(boat)
		_no_shadow(arena._add_box(boat, Vector3(540.0, 54.0, 150.0), Vector3(0, 24.0, 0),
			_mat(Color("1A2028"), 0.4, 0.7)))
		_no_shadow(arena._add_box(boat, Vector3(420.0, 30.0, 118.0), Vector3(0, 40.0, 0),
			_mat(Color("2A3038"), 0.5, 0.4)))
		_no_shadow(arena._add_box(boat, Vector3(380.0, 60.0, 112.0), Vector3(0, 78.0, 0),
			_mat(Color("3A424C"), 0.5, 0.3)))
		_no_shadow(arena._add_box(boat, Vector3(350.0, 16.0, 116.0), Vector3(0, 84.0, 0),
			_glow(Color("FFD090"), 1.6)))
		_no_shadow(arena._add_box(boat, Vector3(430.0, 8.0, 124.0), Vector3(0, 112.0, 0),
			_mat(Color("20262E"), 0.5, 0.5)))
		_no_shadow(arena._add_box(boat, Vector3(16.0, 16.0, 16.0), Vector3(0, 128.0, 0),
			_glow(Color("FFF0C8"), 2.0)))
		_drift.append({"n": boat, "v": Vector3(rng.randf_range(38.0, 64.0), 0.0, 0.0),
			"lim": Vector3(12000.0, 0.0, 0.0)})

	# ---- 两侧跨江大桥：桥面 + 桥墩 + A 形桥塔 + 拉索 ----
	for side: float in [-1.0, 1.0]:
		var bbx := side * 15500.0
		var bz0 := river_z - 1400.0
		var bz1 := bund_z - 2600.0
		var deck_y := 500.0
		_no_shadow(_box(Vector3(420.0, 60.0, absf(bz1 - bz0)),
			Vector3(bbx, deck_y, (bz0 + bz1) * 0.5), granite_dark))
		for li in 20:
			var lz := lerpf(bz0, bz1, float(li) / 19.0)
			for lxs: float in [-1.0, 1.0]:
				_no_shadow(_box(Vector3(10.0, 8.0, 10.0),
					Vector3(bbx + lxs * 198.0, deck_y + 40.0, lz), lamp_glow))
		var pz := bz0 - 900.0
		while pz > bz1 + 400.0:
			_no_shadow(_box(Vector3(300.0, deck_y + 30.0, 300.0),
				Vector3(bbx, (deck_y - 30.0) * 0.5, pz), granite_dark))
			pz -= 2600.0
		var py := deck_y + 1650.0
		var pzz := (bz0 + bz1) * 0.5
		for lgs: float in [-1.0, 1.0]:
			_beam(Vector3(bbx + lgs * 260.0, deck_y, pzz - 300.0), Vector3(bbx, py, pzz), 26.0, metal, 8)
			_beam(Vector3(bbx + lgs * 260.0, deck_y, pzz + 300.0), Vector3(bbx, py, pzz), 26.0, metal, 8)
		for ci in 8:
			var cz := pzz + 900.0 + 900.0 * float(ci)
			for lgs2: float in [-1.0, 1.0]:
				_beam(Vector3(bbx, py, pzz), Vector3(bbx + lgs2 * 190.0, deck_y + 40.0, cz), 7.0, metal, 5)
				_beam(Vector3(bbx, py, pzz), Vector3(bbx + lgs2 * 190.0, deck_y + 40.0,
					pzz - (cz - pzz)), 7.0, metal, 5)
		_no_shadow(_box(Vector3(560.0, 70.0, 140.0), Vector3(bbx, py, pzz), _glow(Color("BFE2FF"), 1.2)))

	# 近岸广场补光：湿地上留一层冷蓝底光，夜景不至于黑成一片
	_light(Vector3(0.0, 260.0, -plat_r * 0.55), Color("8FC8FF"), 0.9, 4200.0 * g)
	_light(Vector3(0.0, 220.0, plat_r * 0.75), Color("FFB070"), 0.8, 3600.0 * g)
	# 平台四周的投光灯：在湿石面上做出一圈可读的光池，避免大黑盘
	for i in 8:
		var la := TAU * float(i) / 8.0
		_light(Vector3(cos(la) * plat_r * 0.82, 300.0, sin(la) * plat_r * 0.82),
			Color("9CC8F0"), 1.6, 2600.0 * g)
	# 广场四角的暖灯：把台子与城市地面接起来
	for i in 4:
		var la2 := TAU * float(i) / 4.0 + 0.6
		_light(Vector3(cos(la2) * (plat_r + 1200.0), 220.0, sin(la2) * (plat_r + 1200.0)),
			Color("FFC98A"), 1.4, 2400.0 * g)
	for i in 7:
		_light(Vector3(-10500.0 + 3500.0 * float(i), 300.0, 4700.0), Color("FFC98A"), 2.6, 5200.0)
	# 三件套顶部的冷光补一层，让塔身轮廓从夜空里浮出来
	_light(Vector3(0.0, 900.0, 9500.0), Color("6FA8D8"), 1.4, 12000.0)


# ---------------------------------------------------------------- 雷域

## 雷域岩石：世界空间程序化层理/裂缝 + 顶点位移 + 顶部积霜 + 湿脚 + 冷青边缘光。
## 顶点位移对「同一局部坐标取同一噪声」，盒面重复顶点同步移动，不会出现裂缝。
const LEIYU_ROCK_CODE := """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 rock_col : source_color = vec4(0.34, 0.44, 0.52, 1.0);
uniform vec4 seam_col : source_color = vec4(0.045, 0.075, 0.095, 1.0);
uniform vec4 snow_col : source_color = vec4(0.54, 0.66, 0.75, 1.0);
uniform vec4 rim_col : source_color = vec4(0.26, 0.62, 0.82, 1.0);
uniform float seed = 0.0;
uniform float rough_base = 0.86;
uniform float snow_amt = 0.45;
uniform float rim_amt = 0.20;
uniform float disp_amp = 0.0;
uniform float disp_freq = 0.022;
varying vec3 wpos;

float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += nn(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void vertex() {
	// 碎石化：顶点沿三轴噪声偏一点，切线方向无所谓，只要同一位置同步
	if (disp_amp > 0.0001) {
		vec3 lp = VERTEX;
		float dx = fbm(lp.yz * disp_freq + seed) - 0.5;
		float dy = fbm(lp.xz * disp_freq + seed + 3.7) - 0.5;
		float dz = fbm(lp.xy * disp_freq + seed + 7.3) - 0.5;
		VERTEX += vec3(dx, dy, dz) * disp_amp * 2.0;
	}
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	// 屏幕导数重建几何法线：位移后的碎面各自受光，不再是一整块平板
	vec3 gn = normalize(cross(dFdx(wpos), dFdy(wpos)));
	vec3 vdir = normalize(CAMERA_POSITION_WORLD - wpos);
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	if (dot(gn, vdir) < 0.0) { gn = -gn; }
	// 远处把最高频的颗粒淡化，避免岩石变成闪烁噪点
	float lodf = 1.0 / (1.0 + dist * 0.0016);
	float g1 = fbm(vec2(wpos.x + wpos.z, wpos.y * 0.80) * 0.012 + seed);
	float g2 = fbm(wpos.xz * 0.050 + vec2(wpos.y * 0.045) + seed * 3.0);
	float g3 = mix(0.5, fbm(wpos.xz * 0.230 + seed * 7.0), lodf);
	float grain = g1 * 0.55 + g2 * 0.30 + g3 * 0.15;
	// 微法线：用高频颗粒的屏幕导数做出石肤凹凸，远处按距离衰减防止闪烁
	vec3 Nw = gn;
	vec3 tx = normalize(dFdx(wpos));
	vec3 ty = normalize(cross(Nw, tx));
	float att = 1.0 / (1.0 + dist * 0.0025);
	Nw = normalize(Nw - tx * dFdx(grain * 70.0) * 0.10 * att
		- ty * dFdy(grain * 70.0) * 0.10 * att);
	vec3 col = rock_col.rgb * (0.45 + 1.05 * grain);
	// 水平岩层：疏密不均，压出层理暗带
	float strata = fbm(vec2((wpos.x + wpos.z) * 0.0035, wpos.y * 0.010) + seed * 2.0);
	float band = smoothstep(0.42, 0.58, fract(strata * 7.0));
	col = mix(col, seam_col.rgb * (0.8 + 0.6 * grain), (1.0 - band) * 0.26);
	// 竖向裂缝
	float crack = smoothstep(0.70, 0.86, fbm(vec2((wpos.x + wpos.z) * 0.018, wpos.y * 0.0035) + seed * 5.0));
	col = mix(col, seam_col.rgb, crack * 0.42);
	// 顶部积霜：朝上的碎面挂一层冷白，边缘由噪声咬碎
	float up = clamp(gn.y, 0.0, 1.0);
	float sn = fbm(wpos.xz * 0.016 + seed * 4.0);
	float snow = smoothstep(0.54, 0.84, up * 0.90 + sn * 0.52) * snow_amt;
	col = mix(col, snow_col.rgb * (0.86 + 0.20 * g3), snow);
	// 湿脚：贴地一段被雨打湿，更暗更亮
	float hgt = max(wpos.y + 70.0, 0.0);
	float wet = 1.0 - smoothstep(0.0, 320.0, hgt);
	col *= 1.0 - wet * 0.26;
	// 冷青边缘光：把石体轮廓从暗背景里拉出来
	float fres = pow(1.0 - clamp(dot(Nw, vdir), 0.0, 1.0), 3.0);
	ALBEDO = col;
	// 干面石：岩石不再在“湿脚”高度带里被压成镜面。
	// 之前 wet 把粗糙度压到 0.24、高光 0.5，低平的台基地面因此整块发亮并泛白噪点。
	ROUGHNESS = clamp(mix(mix(rough_base, 0.52, snow), 0.62, wet * 0.40), 0.56, 0.97);
	METALLIC = 0.0;
	SPECULAR = 0.12;
	EMISSION = rim_col.rgb * fres * rim_amt;
	NORMAL = normalize((VIEW_MATRIX * vec4(Nw, 0.0)).xyz);
}
"""

## 雷域广场：同心刻槽 + 径向石缝 + 湿区镜面。世界坐标着色，不依赖网格 UV。
const LEIYU_PAVING_CODE := """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 stone_col : source_color = vec4(0.26, 0.36, 0.42, 1.0);
uniform vec4 joint_col : source_color = vec4(0.040, 0.058, 0.072, 1.0);
uniform float ring_step = 220.0;
uniform float radial_seg = 64.0;
uniform float seed = 0.0;
uniform float outer_dark = 0.30;
uniform float emis = 0.0;
varying vec3 wpos;

float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 4; i++) {
		v += nn(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	float r = length(wpos.xz);
	float ang = atan(wpos.z, wpos.x);
	// 石面斑驳：低频大斑 + 高频颗粒
	float dist = length(CAMERA_POSITION_WORLD - wpos);
	float lodf = 1.0 / (1.0 + dist * 0.0012);
	float mott = fbm(wpos.xz * 0.006 + seed * 2.0);
	float fine = mix(0.5, fbm(wpos.xz * 0.060 + seed * 3.0), lodf);
	float grain = fbm(wpos.xz * 0.055 + seed * 6.0);
	float micro = fbm(wpos.xz * 0.14 + seed * 8.0);
	// ---- 水洼场：低频噪声 + 域扭曲，跨砖连续漫流，不跟放射缝/扇形分块对齐 ----
	vec2 wq = wpos.xz * 0.0032 + seed * 3.0;
	vec2 warp = vec2(fbm(wq * 0.80 + 11.3), fbm(wq * 0.80 + 47.1)) - 0.5;
	float pn = fbm(wq + warp * 1.15);
	float pn2 = fbm(wpos.xz * 0.009 + warp * 1.4 + seed * 9.0);
	float wsrc = pn * 0.88 + pn2 * 0.26;
	// 边界拉得很宽：几十个单位内慢慢干湿过渡，没有“另一种材质”的硬边
	float water = smoothstep(0.55, 0.72, wsrc);
	// 浅水浸润带：只比常态略暗一点
	float edge_band = smoothstep(0.49, 0.57, wsrc) * (1.0 - water);
	// 深度只用于轻微压暗与光泽，不做镜面
	float depth = smoothstep(0.58, 0.88, wsrc) * (0.60 + 0.40 * smoothstep(0.30, 0.62, pn2));
	depth = clamp(depth, 0.0, 1.0);
	float damp = smoothstep(0.46, 0.80, fbm(wpos.xz * 0.0085 + seed * 4.0));
	// 极轻波纹：只让光泽有细碎变化，幅度小到不产生白噪点
	float rp1 = sin(wpos.x * 0.18 + TIME * 1.3) * sin(wpos.z * 0.15 - TIME * 1.0);
	float rp2 = sin((wpos.x + wpos.z) * 0.33 - TIME * 1.8);
	vec3 water_ripple = vec3(rp1 * 0.003 + rp2 * 0.002, 0.0, rp2 * 0.003 + rp1 * 0.002)
		* water * (0.35 + 0.65 * depth);
	// 矩形石板网格：世界坐标切分，细灰缝，逐块色差
	vec2 slab = vec2(max(ring_step * 0.66, 70.0), max(ring_step * 0.42, 46.0));
	vec2 g = wpos.xz / slab;
	vec2 gf = fract(g);
	vec2 gi = floor(g);
	vec2 aa = max(fwidth(g), vec2(0.0015));
	float jx = smoothstep(0.0, aa.x * 1.4, gf.x) * smoothstep(1.0, 1.0 - aa.x * 1.4, gf.x);
	float jy = smoothstep(0.0, aa.y * 1.4, gf.y) * smoothstep(1.0, 1.0 - aa.y * 1.4, gf.y);
	float slab_cell = jx * jy;
	float bh = h21(gi + vec2(seed * 7.0, seed * 3.0));
	float bh2 = h21(gi + vec2(seed * 13.0, 4.0));
	// 逐块冷暖色差 + 逐块明度档：石板不再同色同纹
	vec3 tint = mix(vec3(0.975, 0.99, 1.01), vec3(1.02, 1.005, 0.985), bh2);
	float slabm = fbm(gi * 3.1 + vec2(seed * 9.0, 2.0));
	vec3 col = stone_col.rgb * (0.80 + 0.24 * mott) * (0.93 + 0.10 * fine)
		* (0.90 + 0.16 * bh) * (0.96 + 0.08 * slabm) * (0.94 + 0.10 * grain) * tint;
	// 板内斜向风化：每块板都有方向一致的轻渐变，打破整板平涂
	col *= 0.96 + 0.07 * (gf.x * 0.65 + gf.y * 0.35);
	// 逐块缺角
	vec2 cellc = min(gf, 1.0 - gf);
	float chip = (1.0 - smoothstep(0.02, 0.10, min(cellc.x, cellc.y)))
		* step(0.78, h21(gi + vec2(9.0, 2.0)));
	col = mix(col, joint_col.rgb * 0.85, chip * 0.75);
	// 逐块裂纹：每块走向不同，只裂在板心一段，不连到四角
	float crack_mask = step(0.80, h21(gi + vec2(5.0, 11.0)));
	vec2 cd = gf - 0.5;
	float cang = bh * 2.6 + 0.35;
	float cdist = abs(cd.x * sin(cang) - cd.y * cos(cang) + (bh2 - 0.5) * 0.20);
	float clen = 1.0 - smoothstep(0.26, 0.48, max(abs(cd.x), abs(cd.y)));
	float crack = (1.0 - smoothstep(0.0, 0.020, cdist)) * crack_mask * clen;
	col = mix(col, joint_col.rgb * 0.55, crack * 0.68);
	// 第二道发丝细裂：更细更短，增加板面碎感
	float cang2 = bh2 * 3.1 + 1.15;
	float cdist2 = abs(cd.x * sin(cang2) - cd.y * cos(cang2) + (bh - 0.5) * 0.26);
	float crack2 = (1.0 - smoothstep(0.0, 0.009, cdist2))
		* step(0.66, h21(gi + vec2(23.0, 3.0)))
		* (1.0 - smoothstep(0.30, 0.46, max(abs(cd.x), abs(cd.y))));
	col = mix(col, joint_col.rgb * 0.62, crack2 * 0.50);
	// 细灰缝：浅灰而非宽黑缝
	col = mix(joint_col.rgb * 1.55, col, slab_cell);
	// 同心刻纹：刻入石面的凹槽（槽内阴影 + 两侧受光唇边）
	float rn = fbm(wpos.xz * 0.0016 + seed);
	float rf = fract(r / ring_step + (rn - 0.5) * 0.030);
	float gd = min(rf, 1.0 - rf);
	float gw = 0.055;
	float groove = 1.0 - smoothstep(gw * 0.40, gw, gd);
	float lip = smoothstep(gw, gw + 0.010, gd) * (1.0 - smoothstep(gw + 0.010, gw + 0.026, gd));
	col = mix(col, joint_col.rgb * 0.55, groove * 0.82);
	col = mix(col, stone_col.rgb * 1.12, lip * 0.20);
	// 放射缝降为次级细线：24 条，只轻微压暗
	float af = fract(ang * radial_seg / 6.2831853);
	float seam = smoothstep(0.0, 0.007, af) * smoothstep(1.0, 0.993, af);
	col = mix(col, joint_col.rgb * 1.35, (1.0 - seam) * 0.14);
	// 石板边缘磨损
	col *= 1.0 - (1.0 - slab_cell) * 0.08;
	// ---- 水：只做石材本身的轻微压暗 + 极淡透明，不引入第二套颜色 ----
	// 低频底石色：去掉逐板色差、石缝和高频颗粒，水下不会浮出白噪点
	vec3 wet_bed = stone_col.rgb * (0.70 + 0.20 * mott) * (0.98 + 0.03 * fine);
	// 只带一丝冷调，不做成蓝水
	wet_bed *= vec3(0.985, 0.995, 1.0);
	col = mix(col, wet_bed, water * mix(0.35, 0.72, depth));
	// 整体轻微压暗：水比干石低一档，但仍是同一块石头
	col *= 1.0 - water * 0.11;
	// 水渍浸润带：外沿只压暗一点，干湿柔和过渡
	col *= 1.0 - edge_band * 0.10;
	// 非水洼处的潮气：非常轻
	col *= 1.0 - damp * 0.05;
	// 广场外圈压暗：棋盘仍可读，前景与远侧台面退回暗部，远景成为画面最亮
	float outer = smoothstep(1150.0, 1850.0, r);
	col *= mix(1.0, outer_dark, outer);
	// 台基自发光：被平台阴影盖住时仍能读出层级（广场本身为 0）
	EMISSION = stone_col.rgb * emis;
	// 法线：板缝/缺角/裂纹 + 环槽 V 形坡度，让槽真正吃光
	float gmask = (1.0 - slab_cell) + chip * 0.7 + crack * 0.6 + crack2 * 0.5;
	vec3 gn = normalize(cross(dFdx(wpos), dFdy(wpos)));
	vec3 tX = normalize(dFdx(wpos));
	vec3 tY = normalize(cross(gn, tX));
	vec2 rad2 = normalize(wpos.xz + vec2(0.0001));
	vec3 rad = vec3(rad2.x, 0.0, rad2.y);
	float slope = (rf < 0.5 ? -1.0 : 1.0) * smoothstep(gw * 1.9, 0.0, gd);
	// 石面高频凹凸与刻槽在水的覆盖下淡出，避免水面泛出白噪点/碎高光
	// 高频法线随距离衰减：远处不再出现白色碎高光（白噪点）
	float micro_fade = clamp(lodf * 1.15, 0.0, 1.0);
	vec3 micro_n = tX * (dFdx(gmask) * 12.0 + dFdx(grain) * 3.2 + dFdx(micro) * 1.6 + dFdx(fine * 90.0) * 0.02)
		+ tY * (dFdy(gmask) * 12.0 + dFdy(grain) * 3.2 + dFdy(micro) * 1.6 + dFdy(fine * 90.0) * 0.02);
	micro_n *= micro_fade;
	gn = normalize(gn
		+ rad * slope * 0.60 * (1.0 - water * 0.85)
		+ micro_n * (1.0 - water)
		+ water_ripple);
	ALBEDO = col;
	// 干面石：高粗糙、低高光。整块板不再因低粗糙反射天空而发亮
	float stone_rough = 0.84 + (bh2 - 0.5) * 0.05 + (slabm - 0.5) * 0.06;
	// 水不能比干石更亮：粗糙度与干石一致甚至更高，高光强度压低到几乎不反射
	float water_rough = 0.76;
	float rough = mix(stone_rough, water_rough, water);
	rough = mix(rough, 0.80, edge_band * 0.50);
	ROUGHNESS = clamp(mix(rough, 0.88, outer), 0.62, 0.97);
	METALLIC = 0.0;
	SPECULAR = mix(mix(0.10, 0.08, water), 0.09, outer);
	NORMAL = normalize((VIEW_MATRIX * vec4(gn, 0.0)).xyz);
}
"""

## 台沿砌石：2~3 层错缝石 course + 缺角 + 风化湿痕。用世界角度/高度切分，不依赖网格 UV。
const LEIYU_RIM_CODE := """
shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec4 stone_col : source_color = vec4(0.20, 0.29, 0.34, 1.0);
uniform vec4 joint_col : source_color = vec4(0.045, 0.065, 0.078, 1.0);
uniform float course_h = 18.0;
uniform float segs = 46.0;
uniform float seed = 0.0;
uniform float emis = 0.0;
varying vec3 wpos;
varying vec3 wnrm;
float h21(vec2 p) {
	p = mod(p, 289.0);
	return fract(sin(dot(p, vec2(269.5, 183.3))) * 43758.5453);
}
float nn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h21(i), h21(i + vec2(1.0, 0.0)), f.x),
		mix(h21(i + vec2(0.0, 1.0)), h21(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.55;
	for (int i = 0; i < 3; i++) {
		v += nn(p) * a;
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	float ang = atan(wpos.z, wpos.x) / 6.2831853;
	float row = floor(wpos.y / course_h);
	float fy = fract(wpos.y / course_h);
	// 错缝：每层错开半块，并给每块一点宽度扰动，避免整圈像齿轮
	float sx = ang * segs + row * 0.5;
	sx += (h21(vec2(floor(sx), row) + seed) - 0.5) * 0.18;
	float fx = fract(sx);
	float id = floor(sx);
	// 横向砌缝 + 竖向砌缝：窄而硬的黑缝，缝边一圈更暗的投影
	float jy = smoothstep(0.0, 0.10, fy) * smoothstep(1.0, 0.90, fy);
	float jx = smoothstep(0.0, 0.030, fx) * smoothstep(1.0, 0.970, fx);
	float joint = jx * jy;
	float seam = max(1.0 - smoothstep(0.0, 0.014, min(fx, 1.0 - fx)),
		1.0 - smoothstep(0.0, 0.038, min(fy, 1.0 - fy)));
	// 每块石料明度差 + 风化
	float bh = h21(vec2(id, row) + seed);
	float weather = fbm(vec2(ang * 22.0 + seed, wpos.y * 0.035));
	// 层间冷暖/明度差：让 2~3 道 course 各自成层，而不是一片色斑
	float ctone = h21(vec2(row, 7.0) + seed);
	float band = mod(row, 2.0);
	vec3 tint = mix(vec3(0.90, 0.98, 1.08), vec3(1.10, 1.02, 0.92), ctone);
	vec3 col = stone_col.rgb * (0.70 + 0.52 * bh) * (0.80 + 0.36 * weather) * tint
		* mix(1.08, 0.96, band);
	// 石面圆润：每层中部受光、上下边压暗，形成一道立体砌层
	float bulge = sin(fy * 3.14159265);
	col *= mix(0.68, 1.14, bulge);
	// 层间投影：每层顶沿压在上一层下，压暗；底沿受光提亮
	float top_shadow = smoothstep(0.80, 1.0, fy);
	float bottom_lip = 1.0 - smoothstep(0.0, 0.08, fy);
	col *= mix(1.0, 0.46, top_shadow);
	col += stone_col.rgb * 0.12 * bottom_lip;
	// 硬砌缝：缝心压到近黑，缝边留一圈受光倒角
	float seam_lip = max(
		(1.0 - smoothstep(0.014, 0.030, min(fx, 1.0 - fx)))
			* smoothstep(0.0, 0.014, min(fx, 1.0 - fx)),
		(1.0 - smoothstep(0.038, 0.060, min(fy, 1.0 - fy)))
			* smoothstep(0.0, 0.038, min(fy, 1.0 - fy)));
	col *= 1.0 - 0.80 * seam;
	col += stone_col.rgb * 0.08 * seam_lip;
	col = mix(joint_col.rgb * 0.16, col, joint);
	// 缺角：四角随机崩掉一块，断口更深，崩口上沿留一条受光边
	vec2 corner = min(vec2(fx, fy), vec2(1.0 - fx, 1.0 - fy));
	float chip_pick = step(0.58, h21(vec2(id * 3.1, row * 1.7) + seed));
	float chip = (1.0 - smoothstep(0.03, 0.14, min(corner.x, corner.y))) * chip_pick;
	float chip_edge = (1.0 - smoothstep(0.14, 0.19, min(corner.x, corner.y)))
		* smoothstep(0.10, 0.14, min(corner.x, corner.y)) * chip_pick;
	col = mix(col, joint_col.rgb * 0.12, chip * 0.95);
	col += stone_col.rgb * 0.16 * chip_edge;
	// 湿痕：竖向水渍压暗，底沿更深
	float wet = smoothstep(0.38, 0.92, fbm(vec2(ang * 11.0, wpos.y * 0.020) + seed));
	// 石面细颗粒：风化碎点，避免纯色平涂
	float rspec = fbm(vec2(ang * 300.0 + seed, wpos.y * 0.12));
	col *= 0.90 + 0.20 * rspec;
	col *= 1.0 - wet * 0.22;
	col *= mix(1.0, 0.78, smoothstep(-24.0, -82.0, wpos.y));
	ALBEDO = col;
	ROUGHNESS = clamp(mix(0.90, 0.74, wet) + (rspec - 0.5) * 0.08, 0.62, 0.96);
	METALLIC = 0.0;
	SPECULAR = 0.09;
	// 暗部补一点石面自发光：背光侧也能读出砌缝（不改变整体色调）
	EMISSION = stone_col.rgb * emis;
	// 砌缝、缺角、层间阴影与砌层圆弧的凹凸：让层与缝真正吃到光
	vec3 gn = normalize(wnrm);
	vec3 tX = normalize(dFdx(wpos));
	vec3 tY = normalize(cross(gn, tX));
	float edge = 1.0 - joint;
	float chip_n = chip + chip_edge * 0.6;
	gn = normalize(gn
		+ tX * (dFdx(edge) * 6.5 + dFdx(chip_n) * 3.0 + dFdx(seam_lip) * 3.5)
		+ tY * (dFdy(edge) * 6.5 + dFdy(chip_n) * 3.0 + dFdy(seam_lip) * 3.5
			+ dFdy(bulge) * 1.6 + dFdy(top_shadow) * 1.2));
	NORMAL = normalize((VIEW_MATRIX * vec4(gn, 0.0)).xyz);
}
"""

## 雷域岩石材质：disp 为顶点位移幅度（0 = 只做表面细节）
func _leiyu_rock(col: Color, rough: float, seed_v: float, disp: float, snow := 0.50) -> ShaderMaterial:
	return _shader_mat(LEIYU_ROCK_CODE, {
		"rock_col": col, "rough_base": rough, "seed": seed_v,
		"disp_amp": disp, "snow_amt": snow,
	})


## 雷域广场材质：刻槽环距按台面半径自适应
func _leiyu_paving_mat(deck: float, stone := Color("8DABB9"),
		outer_dark := 0.30, emis := 0.04) -> ShaderMaterial:
	return _shader_mat(LEIYU_PAVING_CODE, {
		"stone_col": stone,
		"joint_col": Color("24343C"),
		"ring_step": deck * 0.115,
		"radial_seg": 24.0,
		"seed": 0.7,
		"outer_dark": outer_dark,
		"emis": emis,
	})


## 台沿砌石材质
func _leiyu_rim_mat() -> ShaderMaterial:
	return _shader_mat(LEIYU_RIM_CODE, {
		"stone_col": Color("5E7C8C"),
		"joint_col": Color("0A171D"),
		"course_h": 18.0,
		"segs": 220.0,
		"seed": 2.3,
		"emis": 0.03,
	})


## 岩石体：不再用直角方盒。高瘦石柱用六棱柱（断柱/拱柱），
## 其余用低多边形八面球（散石/碎石/断块），轮廓天然带斜切与多面断口。
func _rock_box(parent: Node, size: Vector3, pos: Vector3, mat: Material,
		yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tall := size.y > maxf(size.x, size.z) * 1.30 and size.y > 150.0
	if tall:
		var cm := CylinderMesh.new()
		cm.top_radius = size.x * 0.5
		cm.bottom_radius = size.x * 0.5 * 1.06
		cm.height = size.y
		cm.radial_segments = 6
		cm.rings = clampi(int(round(size.y / 80.0)), 3, 16)
		mi.mesh = cm
		mi.scale.z = size.z / maxf(size.x, 0.001)
	else:
		var sm := SphereMesh.new()
		sm.radius = size.x * 0.5
		sm.height = maxf(size.y, size.x * 0.25)
		sm.radial_segments = 8
		sm.rings = 5
		mi.mesh = sm
		mi.scale.z = size.z / maxf(size.x, 0.001)
	mi.material_override = mat
	mi.position = pos
	mi.rotation.y = yaw
	parent.add_child(mi)
	return mi


## 雷域：冷青雷暴高原。空间结构由「断裂石柱环 + 下沉裂隙 + 悬浮雷岩 + 引雷塔」组成，
## 不是给别的场景换色：近景有竖向石柱，中景有拱门残骸，远景是雷暴山脊与悬浮岩层。
func _leiyu() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261214
	var g := grow
	var deck := 940.0 * g + 760.0
	var ash := _leiyu_rock(Color("1E303B"), 0.92, 5.0, 0.0, 0.02)
	var basalt := _leiyu_rock(Color("324854"), 0.86, 3.0, 13.0, 0.04)
	# 近景断柱用低位移材质：柱体较细，沿用碎石的强位移会把柱身折成薄片
	var col_rock := _leiyu_rock(Color("324854"), 0.86, 3.4, 3.0, 0.04)
	var col_dark := _leiyu_rock(Color("1B2C34"), 0.90, 2.4, 2.6, 0.03)
	var paving := _leiyu_paving_mat(deck, Color("97B4C2"))
	# 台基铺装必须与棋盘同一条干面石规则：直接复用同一材质实例，
	# 不再用另一套石色/粗糙度/outer_dark，否则外圈会像“另一套材质”整片发亮。
	var terrace := paving
	# 真正可见的广场台面是这块 paving 圆盘（y=1、厚 2，顶面 y=2），
	# 湿石与反射必须改这里；改 Arena 的 _stone_b/_deck_top 都会被这层盖住
	# 台面刻槽 / 水渍 / 湿区镜面都在 LEIYU_PAVING_CODE 内生成
	# 岩石材质：世界空间层理 + 碎面 + 积霜 + 湿脚
	var rock := _leiyu_rock(Color("3E5562"), 0.86, 1.0, 11.0, 0.05)
	# 深色岩与主地标共用同一套程序化质感，只差基色与种子
	var rock_dark := _leiyu_rock(Color("1B2C34"), 0.90, 2.0, 10.0, 0.03)
	# 台基碎石：无雪帽的深色岩，避免近景出现大片惨白碎块
	var rubble := _leiyu_rock(Color("2B3F49"), 0.92, 9.3, 5.0, 0.02)
	var arch_rock := _leiyu_rock(Color("3A5260"), 0.88, 6.2, 10.0, 0.03)
	# 引雷塔用深冷铁，不用暖铜，也不能发白
	var iron := _mat(Color("5A7888"), 0.42, 0.50)
	var ember := _glow(Color("9FD8E8"), 1.0)
	var arc := _glow(Color("EAFBFF"), 3.4)
	var gate_a := 3.73
	_plane(24000.0, GY - 150.0, _mat(Color("101A22"), 1.0))
	# 高原台地：比环道再抬升一层，远处形成断崖剪影
	_cyl(3500.0 * g, 5400.0 * g, 900.0, Vector3(0, GY - 450.0, 0), ash, 64)
	# 台沿：三级退台 + 顶部倒角 + 轮廓光。平台像从山体里凿出的祭坛，
	# 有厚度、有台阶、有边线，而不是一块薄圆盘贴在山顶。
	var rim_top := 2.0
	var apron1 := rim_top - 36.0
	var apron2 := rim_top - 64.0
	# 台沿：三级叠涩石砌 course，上大下小逐层内收 12，层间有真实挑檐台阶。
	# 每级顶盖压到 y=1（低于铺装顶面 y=2），避免与台面共面 z-fighting；
	# 上下级顶面错开 0.5 互相咬进，避免共面闪烁。
	var rim_mat := _leiyu_rim_mat()
	for si in 2:
		var sr := deck + 52.0 - float(si) * 14.0
		var sy := rim_top - 1.0 - float(si) * 18.0
		var step: MeshInstance3D = _cyl(sr, sr, 18.5,
			Vector3(0, sy - 9.25, 0), rim_mat, 96)
		step.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 注意：这里不再铺“台沿压边石”整块圆盘。它与棋盘铺装盘（y=1，顶面 y=2）
	# 仅差 0.5 高度、且覆盖同一片 r<2034 区域，会产生严重的 z-fighting——
	# 表现为外圈一块块忽明忽暗的“亮板 + 白色噪点”。台沿收边由上面的台沿砌石顶盖承担。
	# 一级宽石铺裙边（宽 760）：断柱、拱门全部坐在这层铺装上
	_no_shadow(_disc(deck + 760.0, 2.0, apron1, terrace, 96))
	_cyl(deck + 760.0, deck + 800.0, 30.0, Vector3(0, apron1 - 15.0, 0), rock_dark, 96)
	# 二级裙边（宽 560）：外沿与高原台地相接
	_no_shadow(_disc(deck + 1320.0, 2.0, apron2, terrace, 96))
	_cyl(deck + 1320.0, deck + 1360.0, 12.0, Vector3(0, apron2 - 6.0, 0), ash, 96)
	# 低矮路缘：两级裙边外沿各一圈
	_no_shadow(_torus(deck + 742.0, deck + 762.0, Vector3(0, apron1 + 7.0, 0), basalt))
	_no_shadow(_torus(deck + 1302.0, deck + 1322.0, Vector3(0, apron2 + 7.0, 0), rock_dark))
	# 台沿磨损高光：断续短条，亮段与暗段交错，去掉连续白线
	for i in 32:
		var wa := TAU * float(i) / 32.0 + rng.randf_range(-0.02, 0.02)
		if rng.randf() < 0.28:
			continue
		var wl := rng.randf_range(18.0, 52.0)
		# 台沿磨损与台面同材质，只靠高低起伏读出来，不再嵌发光条
		var wm: Material = rim_mat
		_no_shadow(_box(Vector3(wl, 3.2, 8.0),
			Vector3(cos(wa) * (deck + 24.0), rim_top + 1.4, sin(wa) * (deck + 24.0)), wm, -wa))
	# 台沿缺角：顶沿错落的崩石，打断规则圆边
	for i in 18:
		var ca := TAU * float(i) / 18.0 + rng.randf_range(-0.06, 0.06)
		var cr := deck + rng.randf_range(26.0, 46.0)
		var chip: MeshInstance3D = _rock_box(self,
			Vector3(rng.randf_range(24.0, 62.0), rng.randf_range(6.0, 16.0), rng.randf_range(18.0, 44.0)),
			Vector3(cos(ca) * cr, rim_top + rng.randf_range(-4.0, 6.0), sin(ca) * cr),
			basalt if i % 3 else rock_dark, rng.randf_range(0.0, TAU))
		chip.rotation.z = rng.randf_range(-0.30, 0.30)
		chip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 棋盘台面
	_no_shadow(_disc(deck - 8.0, 2.0, 1.0, paving, 96))
	_no_shadow(_torus(deck - 12.0, deck + 12.0, Vector3(0, 3.0, 0), basalt))
	# 360° 地标均布：每 30° 一组断柱巨石，每 90° 一组主地标，每 180° 一座引雷塔
	var cam_a := deg_to_rad(CAM_YAW)
	for i in 12:
		var a3 := TAU * float(i) / 12.0 + deg_to_rad(15.0) + rng.randf_range(-0.02, 0.02)
		if i % 3 == 0:
			continue
		# 断柱环落在宽裙边上：方形础石两级嵌入铺装，柱脚压在础石顶面
		var mr := deck + rng.randf_range(230.0, 400.0)
		var cx := cos(a3) * mr
		var cz := sin(a3) * mr
		# 柱脚只留一块与铺装齐平的薄基座（不再抬高成亮板），柱身直接坐在台面上
		_no_shadow(_box(Vector3(232.0, 1.2, 232.0),
			Vector3(cx, apron1 + 1.4, cz), terrace, -a3))
		var dcam := absf(wrapf(a3 - cam_a, -PI, PI))
		# 近镜头两侧只留矮残基，避免前景大柱压住画面
		var hm := 620.0
		if dcam < deg_to_rad(40.0):
			hm = 130.0
		elif dcam < deg_to_rad(80.0):
			hm = 220.0
		# 最近的一组矮柱：记录基座中心，供柱础特写镜头对准
		if dcam < deg_to_rad(15.0):
			leiyu_plinth_pos = Vector3(cx, apron1 + 2.0, cz)
		_leiyu_column_group(Vector3(cx, apron1 + 2.0, cz), -a3 - PI * 0.5,
			rng, col_rock, col_dark, ember, hm)
	# 基座外的碎石裙与土坡：包住二级裙边，消掉光滑的圆形底盘
	for k in 42:
		var ba := TAU * float(k) / 42.0 + rng.randf_range(-0.10, 0.10)
		var br := deck + rng.randf_range(1360.0, 2450.0)
		var bs := rng.randf_range(45.0, 170.0)
		var bo: MeshInstance3D = _rock_box(self,
			Vector3(bs * rng.randf_range(0.8, 1.8), bs * rng.randf_range(0.40, 0.95), bs * rng.randf_range(0.8, 1.8)),
			Vector3(cos(ba) * br, GY + bs * 0.16, sin(ba) * br),
			rubble if k % 3 else rock_dark, rng.randf_range(0.0, TAU))
		bo.rotation.z = rng.randf_range(-0.24, 0.24)
		bo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 低矮土坡：把裙边外沿与高原台地揉在一起
	for k in 10:
		var sa := TAU * float(k) / 10.0 + rng.randf_range(-0.18, 0.18)
		var sr := deck + rng.randf_range(1420.0, 1900.0)
		var slope := _cone(rng.randf_range(220.0, 460.0), rng.randf_range(40.0, 95.0),
			Vector3(cos(sa) * sr, apron2 - 16.0, sin(sa) * sr), ash if k % 2 else rock_dark, 6)
		slope.rotation.z = rng.randf_range(-0.10, 0.10)
		_no_shadow(slope)
	# 主地标：0°/180° 断拱，90°/270° 引雷塔，全部坐在铺装裙边上
	for a4 in [0.0, PI]:
		var ar := deck + 410.0
		_leiyu_arch(Vector3(cos(a4) * ar, apron1, sin(a4) * ar), -a4 - PI * 0.5, arch_rock, rock_dark, ember)
	for a5 in [PI * 0.5, PI * 1.5]:
		var tr := deck + 980.0
		var tx := cos(a5) * tr
		var tz := sin(a5) * tr
		_no_shadow(_box(Vector3(320.0, 40.0, 320.0),
			Vector3(tx, apron2 + 20.0, tz), rock_dark, -a5))
		_leiyu_rod(Vector3(tx, apron2 + 40.0, tz), iron, rock_dark, arc)
	# 近相机扇区：碎成小崩石，不再用整块大三角面挡住柱础
	for k in 12:
		var a6 := cam_a + rng.randf_range(-0.42, 0.42)
		var rr6 := deck + rng.randf_range(1650.0, 2650.0)
		var bs6 := rng.randf_range(60.0, 150.0)
		var frag: MeshInstance3D = _rock_box(self,
			Vector3(bs6 * rng.randf_range(1.1, 1.9), bs6 * rng.randf_range(0.35, 0.70),
				bs6 * rng.randf_range(0.9, 1.6)),
			Vector3(cos(a6) * rr6, GY + bs6 * 0.16, sin(a6) * rr6),
			rubble if k % 3 else rock_dark, rng.randf_range(0.0, TAU))
		frag.rotation.z = rng.randf_range(-0.28, 0.28)
		frag.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 近景低空雾：只在相机侧薄薄一层，遮住空侧，不遮棋盘
	for k in 2:
		var mrr := deck + 1650.0 + float(k) * 420.0
		var mc := Vector3(cos(cam_a) * mrr, GY + 70.0 + float(k) * 30.0, sin(cam_a) * mrr)
		_leiyu_mist(mc.y, 2600.0 - float(k) * 300.0, 0.14, float(k) * 7.0, mc)
	# 山谷雾带：绕远山一圈的环状雾片，而不是盖在棋盘上方的巨型水平面。
	# 每层 8 片，近边缘都在台地之外，只抬山脚、不洗台面。
	for k in 3:
		var my := GY + 55.0 + float(k) * 105.0
		var band_r := 7200.0 + float(k) * 1400.0
		for j in 8:
			var ma := TAU * float(j) / 8.0 + float(k) * 0.37
			var mc := Vector3(cos(ma) * band_r, my, sin(ma) * band_r)
			_leiyu_mist(my, 4400.0, 0.42 - float(k) * 0.06,
				13.0 + float(k) * 3.0 + float(j) * 0.7, mc)
	# 山谷雾团：只在台地之外（半径 4200 起）补断续水汽
	for k in 10:
		var ma2 := TAU * float(k) / 10.0 + rng.randf_range(-0.12, 0.12)
		var mr2 := rng.randf_range(4400.0, 7200.0) * g
		var mc2 := Vector3(cos(ma2) * mr2, GY + rng.randf_range(90.0, 210.0), sin(ma2) * mr2)
		_leiyu_mist(mc2.y, rng.randf_range(2400.0, 3200.0), 0.20, float(k) * 2.3, mc2)
	# 石阵冷光：每 90° 一盏，给断柱与主地标打出轮廓
	for k in 4:
		var la := TAU * float(k) / 4.0 + 0.35
		_light(Vector3(cos(la) * (deck + 400.0), 520.0, sin(la) * (deck + 400.0)),
			Color("7FC8E0"), 2.2, 1700.0 * g)
	# 四角高空冷光：从风暴云底斜切下来，给石柱与棋子边缘打出轮廓
	for k in 4:
		var ha := TAU * float(k) / 4.0 + 0.9
		_light(Vector3(cos(ha) * (deck + 900.0), 1500.0, sin(ha) * (deck + 900.0)),
			Color("4F9FD8"), 1.8, 2400.0 * g)
	# 台面符文：不用透明叠加（会被湿石天空反射洗掉），改成不透明自发光，远看仍是清晰符文
	var rune := StandardMaterial3D.new()
	rune.albedo_color = Color("061A24")
	rune.roughness = 0.55
	rune.emission_enabled = true
	rune.emission = Color("0A9AD0")
	rune.emission_energy_multiplier = 0.55
	rune.cull_mode = BaseMaterial3D.CULL_DISABLED
	var glyph := rune.duplicate() as StandardMaterial3D
	glyph.emission = Color("00C8FF")
	glyph.emission_energy_multiplier = 0.75
	var glyph_dark := StandardMaterial3D.new()
	glyph_dark.albedo_color = Color("04121C")
	glyph_dark.roughness = 0.75
	glyph_dark.cull_mode = BaseMaterial3D.CULL_DISABLED
	_leiyu_runes(deck, rng, rune, glyph, glyph_dark)
	# 远景：四层剪影山环，明度自近向远递升；峰脊更高、更密，形成深远的山系
	_ridge_ring(deck + 2500.0 * g, 2600.0 * g, Color("1A252A"), 20261214, 16.0, 0.26, 0.10, 0.0, 0.022)
	_ridge_ring(deck + 3700.0 * g, 3200.0 * g, Color("2C4650"), 20261215, 13.0, 0.30, 0.22, 0.08, 0.050)
	_ridge_ring(deck + 5100.0 * g, 3900.0 * g, Color("5A8492"), 20261216, 10.0, 0.32, 0.32, 0.24, 0.100)
	_ridge_ring(deck + 6900.0 * g, 4800.0 * g, Color("8FB4BE"), 20261217, 8.0, 0.34, 0.40, 0.34, 0.160)
	_leiyu_horizon_glow()
	# 雷光照明：台沿与引雷塔各一盏，强调空间纵深
	_light(Vector3(0.0, 260.0, 0.0), Color("8FD8F0"), 2.2, 2600.0 * g)
	_light(Vector3(cos(gate_a) * (deck + 700.0), 900.0, sin(gate_a) * (deck + 700.0)),
		Color("BFF0FF"), 2.0, 2200.0 * g)
	_light(Vector3(cos(gate_a) * (deck + 5200.0 * g), 1400.0, sin(gate_a) * (deck + 5200.0 * g)),
		Color("4FA8D8"), 2.4, 7000.0 * g)


## 风蚀断柱：环状截面沿高度收缩、逐顶点半径抖动，顶部环高随机形成不规则断口。
## 整根柱只生成一个 ArrayMesh（一个节点 / 一次 draw call），轮廓不再是方盒 + 斜切。
func _shard_column(parent: Node, w: float, d: float, h: float, mat: Material,
		yaw: float, rng: RandomNumberGenerator, seg := 7, rings := 6, lean := 0.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# 同一组角度扰动贯穿整根柱，柱身有连续的凹凸棱而不是每环乱跳
	var ang_j: Array = []
	var top_h: Array = []
	for si in seg:
		ang_j.append(rng.randf_range(0.88, 1.12))
		top_h.append(h * rng.randf_range(0.88, 1.0))
	var ring_pts: Array = []
	for ri in rings:
		var t := float(ri) / float(maxi(rings - 1, 1))
		var taper := lerpf(1.0, 0.82, t)
		var cx := lean * t * t
		var pts: Array = []
		for si in seg:
			var ang := TAU * float(si) / float(seg)
			var rj: float = float(ang_j[si]) * lerpf(1.0, 0.94, t)
			var px := cos(ang) * w * 0.5 * taper * rj
			var pz := sin(ang) * d * 0.5 * taper * rj
			var py := h * t
			if ri == rings - 1:
				py = float(top_h[si])
			pts.append(Vector3(px + cx, py, pz))
		ring_pts.append(pts)
	for ri in rings - 1:
		for si in seg:
			var s2 := (si + 1) % seg
			var a0: Vector3 = ring_pts[ri][si]
			var a1: Vector3 = ring_pts[ri][s2]
			var b0: Vector3 = ring_pts[ri + 1][si]
			var b1: Vector3 = ring_pts[ri + 1][s2]
			# 双面写入：断柱体积小、面数低，双面可彻底避免绕序错误导致的“薄片/空壳”
			st.add_vertex(a0)
			st.add_vertex(b0)
			st.add_vertex(a1)
			st.add_vertex(a0)
			st.add_vertex(a1)
			st.add_vertex(b0)
			st.add_vertex(a1)
			st.add_vertex(b0)
			st.add_vertex(b1)
			st.add_vertex(a1)
			st.add_vertex(b1)
			st.add_vertex(b0)
	# 顶面按实际断口高度封口，断面是斜的、带起伏，不是一块平顶
	var c := Vector3.ZERO
	for si in seg:
		c += ring_pts[rings - 1][si]
	c /= float(seg)
	for si in seg:
		var s2 := (si + 1) % seg
		st.add_vertex(c)
		st.add_vertex(ring_pts[rings - 1][s2])
		st.add_vertex(ring_pts[rings - 1][si])
		st.add_vertex(c)
		st.add_vertex(ring_pts[rings - 1][si])
		st.add_vertex(ring_pts[rings - 1][s2])
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	mi.rotation.y = yaw
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _leiyu_column_group(pos: Vector3, yaw: float, rng: RandomNumberGenerator,
		mat: Material, dark: Material, _glow: Material, hmax: float) -> void:
	# 断柱巨石组：不规则轮廓的风蚀断柱，断口参差；只有石体本身，不贴任何离面亮条
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	add_child(n)
	# 柱脚接地暗部：避免整组石柱像悬空摆件
	arena._add_contact_shadow(n, 220.0, 1.5)
	var low := hmax < 300.0
	var lowf := 0.55 if low else 1.0
	var cnt := 2 if hmax < 160.0 else (3 if low else rng.randi_range(3, 5))
	for k in cnt:
		var w := rng.randf_range(80.0, 130.0) * lowf
		var d := rng.randf_range(70.0, 114.0) * lowf
		# 第一根保留整根高度，其余是被雷劈断的矮桩，高低错落
		var h := hmax * rng.randf_range(0.55, 1.0)
		if k == 0:
			h = hmax * rng.randf_range(0.88, 1.0)
		var x := (float(k) - float(cnt - 1) * 0.5) * rng.randf_range(98.0, 140.0) * lowf
		var z := rng.randf_range(-42.0, 42.0)
		var mi := _shard_column(n, w, d, h, mat if k % 3 != 2 else dark,
			rng.randf_range(-0.6, 0.6), rng, 8, 7, rng.randf_range(-0.12, 0.12) * h)
		mi.position = Vector3(x, 0.0, z)
	# 一根六棱玄武岩短柱：与不规则断柱混排，进一步打散轮廓
	if not low:
		_shard_column(n, rng.randf_range(56.0, 88.0), rng.randf_range(56.0, 88.0),
			maxf(120.0, hmax * rng.randf_range(0.40, 0.72)), dark,
			rng.randf_range(0.0, TAU), rng, 6, 4,
			rng.randf_range(-0.06, 0.06) * hmax).position = Vector3(
			rng.randf_range(-40.0, 40.0), 0.0, rng.randf_range(-40.0, 40.0))
	# 柱脚碎石堆：把断柱和地面连起来，消掉“摆件浮在地上”的积木感
	for rb in rng.randi_range(4, 7):
		var ra := rng.randf_range(0.0, TAU)
		var rr := rng.randf_range(38.0, 82.0)
		var rs := rng.randf_range(14.0, 34.0)
		var rub: MeshInstance3D = _rock_box(n,
			Vector3(rs * rng.randf_range(0.9, 1.7), rs * rng.randf_range(0.5, 1.2), rs * rng.randf_range(0.9, 1.7)),
			Vector3(cos(ra) * rr, rs * 0.26, sin(ra) * rr),
			dark if rb % 2 == 0 else mat, rng.randf_range(0.0, TAU))
		rub.rotation.z = rng.randf_range(-0.28, 0.28)
		rub.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 台沿石柱不投射长影：低角度太阳会把棋盘切成放射状黑扇，俯视像切开的派
	for c in n.get_children():
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _leiyu_arch(pos: Vector3, yaw: float, mat: Material, dark: Material, glow: Material) -> void:
	# 主地标：粗壮的断拱石门，两柱一梁，断口留在门楣中缝
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	add_child(n)
	var h := 860.0
	for side in [-1, 1]:
		_rock_box(n, Vector3(140.0, h, 170.0), Vector3(250.0 * float(side), h * 0.5, 0), mat if side < 0 else dark)
		_rock_box(n, Vector3(190.0, 46.0, 220.0), Vector3(250.0 * float(side), 23.0, 0), dark)
		var beam: MeshInstance3D = _rock_box(n, Vector3(230.0, 90.0, 190.0), Vector3(190.0 * float(side), h + 30.0, 0), mat)
		beam.rotation.z = 0.08 * float(side)
	# 门楣中缝电弧（只保留悬在断口里的电弧，柱身不再贴离面亮条）
	arena._add_box(n, Vector3(18.0, 260.0, 16.0), Vector3(0.0, h + 40.0, 0), glow)
	for c in n.get_children():
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## 贴地雾片：水平薄雾，用于相机侧浓雾和远山层间雾带
func _leiyu_mist(y: float, size: float, alpha: float, seed: float, center: Vector3) -> void:
	var mat := _shader_mat(LEIYU_MIST_CODE, {
		"tint": Color(0.55, 0.85, 0.93, alpha),
		"seed": seed,
	})
	var q := QuadMesh.new()
	q.size = Vector2(size, size * 0.62)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.position = Vector3(center.x, y, center.z)
	mi.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 地平线辉光墙：远山背后一圈低空亮雾，抬远景明度，压出大气透视
func _leiyu_horizon_glow() -> void:
	var radius := 14500.0
	var height := 7200.0
	var segs := 192
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs:
		var a0 := TAU * float(i) / float(segs)
		var a1 := TAU * float(i + 1) / float(segs)
		var u0 := float(i) / float(segs)
		var u1 := float(i + 1) / float(segs)
		var b0 := Vector3(cos(a0) * radius, GY, sin(a0) * radius)
		var b1 := Vector3(cos(a1) * radius, GY, sin(a1) * radius)
		var t0 := b0 + Vector3(0.0, height, 0.0)
		var t1 := b1 + Vector3(0.0, height, 0.0)
		st.set_uv(Vector2(u0, 0.0)); st.add_vertex(t0)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(u0, 1.0)); st.add_vertex(b0)
		st.set_uv(Vector2(u1, 0.0)); st.add_vertex(t1)
		st.set_uv(Vector2(u1, 1.0)); st.add_vertex(b1)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _shader_mat(LEIYU_HORIZON_CODE, {
		"glow_col": Color(0.34, 0.56, 0.64),
		"strength": 1.0,
		"seed": 4.7,
	})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## 平台发光符文：两圈同心符文环 + 切向刻度 + 径向刻线 + 八方菱形，贴着湿石台面
func _leiyu_runes(deck: float, rng: RandomNumberGenerator, rm: Material, gm: Material,
		gdark: Material) -> void:
	var n := Node3D.new()
	n.name = "LeiyuRunes"
	add_child(n)
	# 刻度 / 刻线 / 符文笔画本来每个都是一次 draw call，这里合并成按材质分组的 MultiMesh，
	# 数量从 ~200 个节点降到 3 个，画面完全一致。
	var rm_boxes: Array = []
	var gm_boxes: Array = []
	var gdark_boxes: Array = []
	var rings := [0.72, 0.865]
	for ri in rings.size():
		var rr := deck * float(rings[ri])
		_torus(rr - 8.0, rr + 8.0, Vector3(0, 6.0, 0), rm)
		var seg := 18 if ri == 0 else 22
		for i in seg:
			var a := TAU * float(i) / float(seg) + (0.0 if ri == 0 else TAU / 80.0)
			var long := 46.0 if i % 5 == 0 else 26.0
			rm_boxes.append({"size": Vector3(long, 2.6, 7.0),
				"pos": Vector3(cos(a) * rr, 6.4, sin(a) * rr), "yaw": -(a + PI * 0.5)})
	# 径向刻线：把两环连成法阵
	for i in 8:
		var a := TAU * float(i) / 8.0
		var mid := deck * 0.7925
		rm_boxes.append({"size": Vector3(deck * 0.145 * 0.86, 2.6, 6.0),
			"pos": Vector3(cos(a) * mid, 6.4, sin(a) * mid), "yaw": -a})
	# 八方菱形节点
	for i in 6:
		var a := TAU * float(i) / 6.0 + PI * 0.125
		var rr2 := deck * 0.7925
		rm_boxes.append({"size": Vector3(28.0, 2.4, 28.0),
			"pos": Vector3(cos(a) * rr2, 6.4, sin(a) * rr2), "yaw": -a + PI * 0.25})
	# 十六枚符文：外圈细环 + 5~6 道笔画组成的印记，尺度收在环内，湿石上能看清是符文而不是方向箭头
	var templates := [
		[[0.0, -0.82, 0.0, 0.82], [-0.52, -0.52, 0.52, -0.52], [-0.52, 0.02, 0.02, 0.02], [0.02, 0.02, 0.02, -0.40]],
		[[-0.52, -0.80, -0.52, 0.80], [0.52, -0.80, 0.52, 0.80], [-0.52, 0.48, 0.52, 0.48], [0.0, -0.80, 0.0, 0.05]],
		[[0.0, -0.82, 0.0, 0.10], [-0.55, 0.10, 0.0, 0.82], [0.55, 0.10, 0.0, 0.82], [-0.36, -0.36, 0.36, -0.36]],
		[[-0.50, -0.78, -0.50, 0.78], [-0.50, 0.78, 0.45, 0.40], [0.45, 0.40, 0.45, -0.78], [-0.30, 0.0, 0.22, 0.0]],
		[[0.0, -0.82, 0.0, 0.82], [-0.48, 0.66, 0.48, 0.66], [-0.34, -0.66, 0.34, -0.24]],
		[[-0.46, -0.80, 0.46, -0.40], [0.46, -0.40, 0.46, 0.80], [-0.46, 0.10, 0.46, 0.10], [-0.20, 0.10, -0.20, 0.80]],
	]
	for i in 16:
		var a := TAU * float(i) / 16.0 + PI / 16.0
		var rr3 := deck * 0.7925
		var gn := Node3D.new()
		gn.position = Vector3(cos(a) * rr3, 6.8, sin(a) * rr3)
		gn.rotation.y = -(a + PI * 0.5)
		n.add_child(gn)
		arena._add_torus(gn, 86.0, 92.0, Vector3(0, -0.5, 0), rm)
		var tpl: Array = templates[(i * 5 + 2) % templates.size()]
		for seg in tpl:
			var x0 := float(seg[0]) * 46.0
			var z0 := float(seg[1]) * 74.0
			var x1 := float(seg[2]) * 46.0
			var z1 := float(seg[3]) * 74.0
			var mx := (x0 + x1) * 0.5
			var mz := (z0 + z1) * 0.5
			var ln := Vector2(x1 - x0, z1 - z0).length()
			var yaw := atan2(-(z1 - z0), x1 - x0)
			var ga := gn.rotation.y
			var yw := ga + yaw
			var p_dark := gn.position + Vector3(mx, -0.8, mz).rotated(Vector3.UP, ga)
			var p_core := gn.position + Vector3(mx, 0.0, mz).rotated(Vector3.UP, ga)
			# 深色描边垫在笔画下方，湿石反光再亮也能看清符文轮廓
			gdark_boxes.append({"size": Vector3(ln + 4.0, 1.8, 15.0), "pos": p_dark, "yaw": yw})
			gm_boxes.append({"size": Vector3(ln, 3.0, 12.0), "pos": p_core, "yaw": yw})
	_multimesh_boxes(n, rm_boxes, rm)
	_multimesh_boxes(n, gm_boxes, gm)
	_multimesh_boxes(n, gdark_boxes, gdark)


## 把一批盒体按同一材质合成一个 MultiMeshInstance3D：静态装饰件只留一次 draw call。
func _multimesh_boxes(parent: Node, items: Array, mat: Material) -> void:
	if items.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = items.size()
	for i in items.size():
		var it: Dictionary = items[i]
		var b := Basis(Vector3.UP, float(it.get("yaw", 0.0)))
		b = b.scaled(Vector3(it["size"]))
		mm.set_instance_transform(i, Transform3D(b, it["pos"]))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)



func _leiyu_rod(pos: Vector3, iron: Material, dark: Material, arc: Material) -> void:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	# 加大体量：深冷铁基座 + 三重箍环 + 高杆 + 顶部雷球
	arena._add_cyl(n, 260.0, 330.0, 66.0, Vector3(0, 33.0, 0), dark, 14)
	for k in 3:
		arena._add_torus(n, 168.0 - float(k) * 34.0, 212.0 - float(k) * 34.0,
			Vector3(0, 78.0 + float(k) * 62.0, 0), iron)
	var rod: MeshInstance3D = arena._add_cyl(n, 17.0, 27.0, 1260.0, Vector3(0, 700.0, 0), iron, 12)
	rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for k in 5:
		arena._add_torus(n, 44.0, 60.0, Vector3(0, 900.0 + float(k) * 92.0, 0), arc)
	var orb := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 78.0
	sm.height = 156.0
	sm.radial_segments = 12
	sm.rings = 6
	orb.mesh = sm
	orb.material_override = arc
	orb.position = Vector3(0, 1380.0, 0)
	orb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(orb)
	_pulse.append({"n": orb, "base": 1.0, "amp": 0.12, "f": 5.6, "p": 0.0})
	# 顶端分叉避雷针
	for side in [-1, 1]:
		var branch: MeshInstance3D = arena._add_cyl(n, 6.0, 11.0, 260.0,
			Vector3(62.0 * float(side), 1540.0, 0), iron, 6)
		branch.rotation.z = -0.38 * float(side)
	for c in n.get_children():
		if c is GeometryInstance3D:
			c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _add_vein(parent: Node3D, length: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(5.0, length, 5.0)
	mi.mesh = bm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# ---------------------------------------------------------------- 星辉营地

func _camp() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261212
	var g := grow
	var deck := 940.0 * g + 660.0
	var grass := _tex_mat("res://assets/textures/ground.png", 0.0016, Color("2A3A24"), 0.98, 0.0, 0.35, true)
	var grass_dark := _tex_mat("res://assets/textures/ground.png", 0.0011, Color("1E2A1E"), 1.0, 0.0, 0.35, true)
	var dirt := _tex_mat("res://assets/pbr/plaster/Plaster001_2K-JPG_Color.jpg", 0.008, Color("5A4A36"),
		1.0, 0.0, 0.5, true, "res://assets/pbr/plaster/Plaster001_2K-JPG_NormalGL.jpg",
		"res://assets/pbr/plaster/Plaster001_2K-JPG_Roughness.jpg")
	var wood := _tex_mat("res://assets/pbr/wood/Wood066_2K-JPG_Color.jpg", 0.014, Color("6A4A2E"),
		0.92, 0.0, 0.5, true, "res://assets/pbr/wood/Wood066_2K-JPG_NormalGL.jpg",
		"res://assets/pbr/wood/Wood066_2K-JPG_Roughness.jpg")
	var canvas := _mat(Color("7A8A72"), 0.92)
	var canvas_dark := _mat(Color("55604E"), 0.95)
	var pine := _mat(Color("1E3A2A"), 0.95)
	var stone := _mat(Color("6E706A"), 0.95)
	var ember := _glow(Color("FF8A3C"), 1.8)
	var firefly := _glow(Color("BFF0A0"), 1.6)
	_plane(20000.0, GY - 120.0, grass_dark)
	_cyl(3600.0 * g, 6600.0 * g, 150.0, Vector3(0, GY - 75.0, 0), grass, 56)
	_no_shadow(_disc(deck - 8.0, 2.0, 1.0, dirt, 96))
	_no_shadow(_torus(deck - 12.0, deck + 12.0, Vector3(0, 3.0, 0), stone))
	var gate_a := 3.73
	# 帐篷：四角营地
	for i in 4:
		var a := gate_a + PI * 0.5 + TAU * float(i) / 4.0 + rng.randf_range(-0.12, 0.12)
		if _blocked(a):
			continue
		var r := deck + rng.randf_range(210.0, 320.0)
		_camp_tent(Vector3(cos(a) * r, GY, sin(a) * r), -a - PI * 0.5, rng, canvas, canvas_dark, wood)
	# 篝火：广场上、默认机位能看见的一侧
	var fire_p := Vector3(cos(gate_a) * (deck - 190.0), 0.0, sin(gate_a) * (deck - 190.0))
	_camp_fire(fire_p, rng, stone, wood, ember)
	# 近端再点一堆篝火，保证镜头里能读到暖光与营地氛围
	var fire_near := Vector3(cos(0.55) * (deck - 320.0), 0.0, sin(0.55) * (deck - 320.0))
	_camp_fire(fire_near, rng, stone, wood, ember)
	# 松林：外圈两排
	for i in 26:
		var a := TAU * float(i) / 26.0 + rng.randf_range(-0.05, 0.05)
		if _blocked(a):
			continue
		var r := deck + rng.randf_range(360.0, 700.0)
		_camp_pine(Vector3(cos(a) * r, GY + 6.0, sin(a) * r), rng.randf_range(420.0, 700.0), pine)
	for i in 18:
		var a := TAU * float(i) / 18.0 + 0.13
		var r := rng.randf_range(2400.0, 3100.0) * g
		_camp_pine(Vector3(cos(a) * r, GY + 6.0, sin(a) * r), rng.randf_range(620.0, 980.0), pine)
	# 萤火：低空慢飘
	for i in 70:
		var p := Vector3(rng.randf_range(-deck, deck), GY + rng.randf_range(120.0, 520.0),
			rng.randf_range(-deck, deck))
		var s := _sphere(rng.randf_range(2.5, 5.0), p, firefly, 4)
		_no_shadow(s)
		_drift.append({"n": s,
			"v": Vector3(rng.randf_range(-10.0, 10.0), 0.0, rng.randf_range(-10.0, 10.0)),
			"lim": Vector3(deck, 0.0, deck)})
	# 远山剪影
	var hill_mat := _mat(Color("141E24"), 1.0)
	for k in 6:
		var a := TAU * float(k) / 6.0 + 0.41
		var dist := rng.randf_range(4400.0, 5800.0) * g
		var hr := rng.randf_range(900.0, 1400.0) * g
		var hill := _sphere(hr, Vector3(cos(a) * dist, GY - hr * 0.42, sin(a) * dist), hill_mat, 14)
		hill.scale.y = 0.72
		_no_shadow(hill)


func _camp_tent(pos: Vector3, yaw: float, rng: RandomNumberGenerator,
		canvas: Material, dark: Material, wood: Material) -> void:
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	add_child(n)
	var s := rng.randf_range(0.90, 1.25)
	arena._add_cyl(n, 4.0, 150.0 * s, 200.0 * s, Vector3(0, 100.0 * s, 0), canvas, 6)
	arena._add_cyl(n, 1.5, 1.5, 60.0 * s, Vector3(0, 232.0 * s, 0), wood, 5)
	arena._add_box(n, Vector3(64.0, 78.0, 4.0), Vector3(0, 39.0, 132.0 * s), dark)
	var door_glow: MeshInstance3D = arena._add_box(n, Vector3(46.0, 60.0, 3.0),
		Vector3(0, 36.0, 134.0 * s), _glow(Color("FFB060"), 1.1))
	door_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	arena._add_box(n, Vector3(150.0, 5.0, 5.0), Vector3(0, 140.0 * s, 120.0 * s), wood, 0.0)
	_light(pos + Vector3(0, 110.0, 0), Color("FFB46B"), 1.0, 380.0)


func _camp_fire(pos: Vector3, rng: RandomNumberGenerator,
		stone: Material, wood: Material, ember: Material) -> void:
	_no_shadow(_torus(56.0, 74.0, pos + Vector3(0, 8.0, 0), stone))
	for k in 5:
		var a := TAU * float(k) / 5.0
		var log := _cyl(9.0, 11.0, 64.0, pos + Vector3(cos(a) * 18.0, 24.0, sin(a) * 18.0), wood, 6)
		log.rotation.z = cos(a) * 0.55
		log.rotation.x = sin(a) * 0.55
		_no_shadow(log)
	for k in 3:
		var flame := _sphere(rng.randf_range(20.0, 34.0), pos + Vector3(rng.randf_range(-10.0, 10.0),
			42.0 + float(k) * 26.0, rng.randf_range(-10.0, 10.0)), ember, 7)
		flame.scale = Vector3(1.0, 1.5, 1.0)
		_no_shadow(flame)
		_pulse.append({"n": flame, "base": 1.0, "amp": 0.24, "f": 5.0 + float(k), "p": float(k) * 1.7})
	_light(pos + Vector3(0, 120.0, 0), Color("FFB46B"), 3.2, 720.0)


func _camp_pine(pos: Vector3, h: float, mat: Material) -> void:
	var trunk_h := h * 0.34
	_cyl(8.0, 18.0, trunk_h, pos + Vector3(0, trunk_h * 0.5, 0), _mat(Color("2A2118"), 0.95), 6)
	for k in 3:
		var r := h * 0.32 * (1.0 - 0.22 * float(k))
		var ch := h * 0.34
		_no_shadow(_cone(r, ch, pos + Vector3(0, h * (0.30 + 0.19 * float(k)), 0), mat, 7))


## 把材质底色朝远景灰蓝混合，用于远景褪色（瓦片 shader 材质直接交给雾气处理）
func _mix_toward(m, c: Color, t: float):
	if m is StandardMaterial3D:
		var out := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
		out.albedo_color = (m as StandardMaterial3D).albedo_color.lerp(c, t)
		return out
	return m


func _moss_patch(x: float, y: float, z: float, mat: Material, rng: RandomNumberGenerator) -> void:
	for i in 4:
		var m := _sphere(rng.randf_range(14.0, 26.0),
			Vector3(x + rng.randf_range(-40.0, 40.0), y + rng.randf_range(0.0, 40.0), z + rng.randf_range(-40.0, 40.0)), mat, 5)
		m.scale = Vector3(1.3, 0.7, 1.1)
		_no_shadow(m)


# ---------------------------------------------------------------- 6 虚空星海

func _void() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9917
	# 没有地面：广场是一块被切下来的漂浮石板，底缘只剩一圈断裂的岩齿
	var rock := _mat(Color("2a2438"), 0.9)
	var shard_mat := _mat(Color("342c4a"), 0.85)
	for i in 18:
		var a := TAU * float(i) / 18.0 + 0.1
		var r := rng.randf_range(1300.0, 1490.0) * grow
		var s := rng.randf_range(60.0, 150.0)
		var shard := _cone(s * 0.60, rng.randf_range(120.0, 330.0),
			Vector3(cos(a) * r, -140.0, sin(a) * r), shard_mat, 5)
		shard.rotation.z = PI
		_no_shadow(shard)
	_arc_wall(0.0, TAU, 1492.0 * grow, -58.0, 56.0, 64.0, rock, 44, 0.50)

	# 巨环：一道断裂的星环从远侧斜穿画面，是全场的构图主轴
	var ring_holder := Node3D.new()
	ring_holder.position = Vector3(0, 360.0, 0)
	ring_holder.rotation = Vector3(deg_to_rad(-62.0), deg_to_rad(26.0), deg_to_rad(-14.0))
	add_child(ring_holder)
	var ring_r := 2300.0 * grow
	var ring_mat := _glow(Color("9a7cff"), 1.15)
	var seg_count := 26
	var seg_len := ring_r * TAU / float(seg_count) * 0.94
	for i in seg_count:
		if i >= 8 and i <= 12:
			continue
		var a := TAU * float(i) / float(seg_count)
		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(64.0, 64.0, seg_len)
		seg.mesh = bm
		seg.material_override = ring_mat
		seg.position = Vector3(cos(a) * ring_r, 0.0, sin(a) * ring_r)
		seg.rotation.y = -a
		seg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ring_holder.add_child(seg)
		if i % 3 == 0:
			var stud := _sphere(46.0, Vector3.ZERO, _glow(Color("d8c8ff"), 1.8), 6)
			stud.reparent(seg)
			stud.position = Vector3.ZERO
			_pulse.append({"n": stud, "base": 1.0, "amp": 0.28, "f": 1.4, "p": float(i)})

	# 远方黑洞：吸积盘是画面里唯一的暖色亮点
	var bh_a := 3.73
	var bh_p := Vector3(cos(bh_a) * 4600.0, 620.0, sin(bh_a) * 4600.0)
	_no_shadow(_sphere(360.0, bh_p, _mat(Color("05030a"), 1.0), 24))
	_no_shadow(_torus(400.0, 620.0, bh_p, _glow(Color("ffb27a"), 1.6), Vector3(PI * 0.5, -bh_a, 0)))
	_no_shadow(_torus(690.0, 748.0, bh_p, _glow(Color("8a6cff"), 1.3), Vector3(PI * 0.5, -bh_a, 0)))

	# 星云层
	var neb_a := _alpha(Color("6a4cff"), 0.10)
	var neb_b := _alpha(Color("2a6aff"), 0.09)
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		var r := rng.randf_range(2600.0, 4200.0) * grow
		var m := _sphere(rng.randf_range(900.0, 1600.0), Vector3(cos(a) * r, rng.randf_range(-1100.0, -600.0), sin(a) * r), neb_a if i % 2 == 0 else neb_b, 8)
		m.scale = Vector3(1.8, 0.16, 1.8)
		_no_shadow(m)

	# 环绕浮岩
	for i in 16:
		var a := TAU * float(i) / 16.0 + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(1760.0, 2700.0) * grow
		var s := rng.randf_range(46.0, 120.0)
		var m := _sphere(s, Vector3(0, 0, 0), shard_mat, 6)
		m.scale = Vector3(1.2, 0.9, 1.05)
		_no_shadow(m)
		_orbit.append({"n": m, "r": r, "a": a, "s": 0.03 + rng.randf() * 0.04, "y": rng.randf_range(-140.0, 520.0), "b": rng.randf_range(0.4, 0.9), "bp": rng.randf() * TAU})

	# 虚空裂隙
	for k in 3:
		var a := TAU * float(k) / 3.0 + 0.9
		var dist := 3400.0 * grow
		var p := Vector3(cos(a) * dist, 620.0 + float(k) * 140.0, sin(a) * dist)
		var rift := _torus(230.0, 260.0, p, _glow(Color("b48cff"), 1.8), Vector3(PI * 0.5, -a, 0))
		_no_shadow(rift)
		_spin.append({"n": rift, "axis": "z", "s": 0.20 + float(k) * 0.05})
		var core := _cyl(225.0, 225.0, 3.0, p, _mat(Color("120c1e"), 1.0), 32)
		core.rotation = Vector3(PI * 0.5, -a, 0)
		_no_shadow(core)

	# 棋子台面：符文线路
	var rune := _glow(Color("a58cff"), 1.4)
	for k in 3:
		var rr := (720.0 + float(k) * 300.0) * grow
		_no_shadow(_torus(rr - 3.0, rr + 3.0, Vector3(0, 2.0, 0), rune, Vector3.ZERO))
	for i in 6:
		var a := TAU * float(i) / 6.0
		var r := 1400.0 * grow
		var stone := _box(Vector3(36.0, 90.0, 36.0), Vector3(cos(a) * r, 56.0, sin(a) * r), _mat(Color("3a3050"), 0.7), -a)
		_no_shadow(stone)
		_bob.append({"n": stone, "y": 56.0, "f": 0.7, "a": 12.0, "p": float(i)})
		_no_shadow(_sphere(14.0, Vector3(cos(a) * r, 112.0, sin(a) * r), rune, 6))

	_light(Vector3(0, 260.0, 0), Color("9a7cff"), 1.2, 2200.0)
	_light(Vector3(0, -220.0, 0), Color("5a3cff"), 1.4, 1800.0)


# ---------------------------------------------------------------- 7 沙海神庙

func _dune() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4423
	var sand := _mat(Color(th.get("ground", "d8b878")), 1.0)
	var sand_dark := _mat(Color("8e6a38"), 1.0)
	_plane(13000.0, GY, sand)

	# 中轴阶梯金字塔：全场唯一的对称体量，神道从塔脚直指广场
	var pyramid := _mat(Color("b59a6e"), 0.92)
	var pyr_a := 3.73
	var pyr_dir := Vector3(cos(pyr_a), 0, sin(pyr_a))
	var pyr_c := pyr_dir * (2920.0 * grow)
	for tier in 5:
		var half := (940.0 - float(tier) * 142.0) * grow
		var y := GY + 62.0 + float(tier) * 94.0
		var step := _box(Vector3(half * 2.0, 94.0, half * 2.0), pyr_c + Vector3(0, y, 0), pyramid, -pyr_a)
		step.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	# 塔顶祭台与长明光点
	var top_y := GY + 62.0 + 5.0 * 94.0
	_no_shadow(_box(Vector3(320.0, 58.0, 320.0), pyr_c + Vector3(0, top_y + 29.0, 0), pyramid, -pyr_a))
	_no_shadow(_sphere(22.0, pyr_c + Vector3(0, top_y + 72.0, 0), _glow(Color("ffd88a"), 1.9), 7))
	# 神道：广场到塔脚的石板路，两侧跪立方尖碑
	_causeway(pyr_a, 1500.0 * grow, 2000.0 * grow, 300.0, GY + 8.0, _mat(Color("c8b084"), 0.95), 8)
	for side in 2:
		for k in 3:
			var off := Vector3(-sin(pyr_a), 0, cos(pyr_a)) * (300.0 * (1.0 if side == 0 else -1.0))
			var p := pyr_dir * ((1600.0 + float(k) * 160.0) * grow) + off
			var hh := 186.0 - float(k) * 24.0
			_no_shadow(_box(Vector3(54.0, hh, 54.0), Vector3(p.x, GY + hh * 0.5, p.z), _mat(Color("9a7c50"), 0.9), -pyr_a))

	# 沙丘：近景用锥形沙脊（有明确的向光/背光面），中远景用扁球
	for ring_i in 3:
		var count := 9 + ring_i * 4
		var base_r := (1700.0 + float(ring_i) * 560.0) * grow
		for i in count:
			var a := TAU * float(i) / float(count) + rng.randf_range(-0.09, 0.09)
			if _blocked(a) and ring_i == 0:
				continue
			var r := base_r + rng.randf_range(-140.0, 140.0)
			var s := rng.randf_range(280.0, 520.0) * (1.0 + float(ring_i) * 0.3)
			var mat_i: Material = sand if i % 2 == 0 else sand_dark
			if ring_i < 2:
				var h := s * rng.randf_range(0.42, 0.62)
				var dune := _cone(s, h, Vector3(cos(a) * r, GY - 40.0 + h * 0.5, sin(a) * r), mat_i, 7)
				dune.scale = Vector3(1.9, 1.0, 1.35)
				dune.rotation.y = rng.randf() * TAU
				dune.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			else:
				var m := _sphere(s, Vector3(cos(a) * r, GY - s * 0.72, sin(a) * r), mat_i, 8)
				m.scale = Vector3(1.75, 0.30, 1.5)
				_no_shadow(m)

	# 散落黑砂岩：给大片浅沙压出重色点
	var basalt := _mat(Color("5a4630"), 0.92)
	for i in 16:
		var a := TAU * float(i) / 16.0 + rng.randf_range(-0.12, 0.12)
		if _blocked(a):
			continue
		var r := rng.randf_range(1560.0, 2100.0) * grow
		var rock := _sphere(rng.randf_range(38.0, 86.0), Vector3(cos(a) * r, GY + 16.0, sin(a) * r), basalt, 6)
		rock.scale = Vector3(1.3, 0.75, 1.05)
		rock.rotation.y = rng.randf() * TAU
		rock.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# 半埋方尖碑：两根主碑贴着广场边缘，逆光立成剪影
	var stone := _mat(Color("9a7c50"), 0.9)
	var hero_obs := [{"a": 2.30, "r": 1600.0, "h": 470.0}, {"a": 5.10, "r": 1640.0, "h": 410.0}]
	for h in hero_obs:
		var a: float = h["a"]
		var r: float = float(h["r"]) * grow
		var hh: float = h["h"]
		var p := Vector3(cos(a) * r, GY + hh * 0.5 - 60.0, sin(a) * r)
		var ob := _cone(96.0, hh, p, stone, 4)
		ob.rotation.y = rng.randf() * TAU
		ob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_no_shadow(_box(Vector3(190.0, 40.0, 190.0), p + Vector3(0, -hh * 0.5 + 22.0, 0), stone, 0.0))
		_no_shadow(_sphere(26.0, p + Vector3(0, hh * 0.5 - 12.0, 0), _glow(Color("ffcf7a"), 1.4), 6))
	for i in 6:
		var a := TAU * float(i) / 6.0 + 0.35
		if _blocked(a):
			continue
		var r := rng.randf_range(1780.0, 2150.0) * grow
		var hh := rng.randf_range(360.0, 620.0)
		var p := Vector3(cos(a) * r, GY + hh * 0.5 - 80.0, sin(a) * r)
		var ob := _cyl(26.0, 62.0, hh, p, stone, 4)
		ob.rotation.y = rng.randf() * TAU
		ob.rotation.z = rng.randf_range(-0.07, 0.07)
		ob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_no_shadow(_box(Vector3(96.0, 26.0, 96.0), p + Vector3(0, -hh * 0.5 + 18.0, 0), stone, 0.0))

	# 断柱
	for i in 9:
		var a := TAU * float(i) / 9.0 + 0.1
		if _blocked(a):
			continue
		var r := rng.randf_range(1800.0, 2100.0) * grow
		var h := rng.randf_range(90.0, 320.0)
		_cyl(34.0, 42.0, h, Vector3(cos(a) * r, GY + h * 0.5, sin(a) * r), stone, 10).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	# 残墙
	for k in 4:
		var a := TAU * float(k) / 4.0 + 1.2
		if _blocked(a):
			continue
		var r := 2600.0 * grow
		var p := Vector3(cos(a) * r, GY, sin(a) * r)
		var w := rng.randf_range(420.0, 720.0)
		var hh := rng.randf_range(120.0, 240.0)
		_no_shadow(_box(Vector3(w, hh, 60.0), p + Vector3(0, hh * 0.5, 0), stone, -a))
		for t in 5:
			_no_shadow(_box(Vector3(60.0, 46.0, 60.0), p + Vector3(-w * 0.4 + float(t) * w * 0.2, hh + 23.0, 0), stone, -a))

	# 棋盘融合：沙堆漫上边缘
	for i in 18:
		var a := TAU * float(i) / 18.0 + 0.17
		var r := 1470.0 * grow
		var m := _sphere(rng.randf_range(70.0, 130.0), Vector3(cos(a) * r, -2.0, sin(a) * r), sand, 8)
		m.scale = Vector3(1.5, 0.30, 1.4)
		_no_shadow(m)
		# 沙脊
		var ridge := _box(Vector3(40.0, 3.0, 220.0), Vector3(cos(a) * (1360.0 * grow), 5.0, sin(a) * (1360.0 * grow)), sand_dark, -a)
		_no_shadow(ridge)


# ---------------------------------------------------------------- 8 齿轮高塔

func _clock() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 8803
	# 近景剔除半径：低机位（16°）时近侧内壁外表面无光发黑，会整块糊住棋盘；按此距离隐藏近侧墙段/齿轮
	var cull_r := 3200.0 * grow
	var brass := _mat(Color("b07a3c"), 0.42, 0.75)
	var brass_dark := _mat(Color("6e4a24"), 0.55, 0.65)
	var iron := _mat(Color("3a3028"), 0.7, 0.4)

	# 黄铜地板
	_no_shadow(_disc(4200.0 * grow, 12.0, GY, brass_dark, 52))
	_no_shadow(_disc(3600.0 * grow, 8.0, GY + 5.0, _mat(Color("8a5c2c"), 0.6, 0.5), 52))
	for k in 3:
		var rr := (1500.0 + float(k) * 700.0) * grow
		var ring := _torus(rr - 14.0, rr + 14.0, Vector3(0, GY + 12.0, 0), brass, Vector3.ZERO)
		_no_shadow(ring)

	# 钟楼内壁：远侧一圈黄铜板墙，把天空彻底关在外面，空间变成真正的室内
	var wall_mat := _mat(Color("5a4426"), 0.62, 0.55)
	_arc_wall(1.62, 5.10, 1880.0 * grow, GY, 780.0, 110.0, wall_mat, 20, 0.05, cull_r)
	# 三段拱窗：唯一的外部光，等距错开
	var win_glow := _glow(Color("ffcf8a"), 1.5)
	for k in 3:
		var wa := 2.28 + float(k) * 0.98
		var wp := Vector3(cos(wa) * 1818.0 * grow, GY + 470.0, sin(wa) * 1818.0 * grow)
		_cull_near(_no_shadow(_box(Vector3(14.0, 400.0, 190.0), wp, win_glow, -wa)), cull_r)
		_cull_near(_no_shadow(_box(Vector3(22.0, 40.0, 250.0), wp + Vector3(0, 220.0, 0), brass, -wa)), cull_r)
	# 天顶齿轮环：远半圈压下来的齿轮，封住画面上沿
	var ceil_holder := Node3D.new()
	ceil_holder.position = Vector3(0, GY + 1010.0, 0)
	add_child(ceil_holder)
	for i in 16:
		var a := 1.62 + 3.48 * float(i) / 15.0
		var tooth := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(150.0, 96.0, 320.0)
		tooth.mesh = bm
		tooth.material_override = brass_dark
		tooth.position = Vector3(cos(a) * 1520.0 * grow, 0.0, sin(a) * 1520.0 * grow)
		tooth.rotation.y = -a
		tooth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ceil_holder.add_child(tooth)
	_spin.append({"n": ceil_holder, "axis": "y", "s": 0.05})

	# 巨摆：从远侧天顶垂到广场边缘，缓慢摆动，是全场唯一的大幅动态
	var pen := Node3D.new()
	pen.position = Vector3(cos(2.62) * 1700.0 * grow, GY + 980.0, sin(2.62) * 1700.0 * grow)
	add_child(pen)
	var rod := MeshInstance3D.new()
	var rcm := CylinderMesh.new()
	rcm.top_radius = 16.0
	rcm.bottom_radius = 16.0
	rcm.height = 620.0
	rcm.radial_segments = 8
	rod.mesh = rcm
	rod.material_override = iron
	rod.position = Vector3(0, -310.0, 0)
	pen.add_child(rod)
	var bob := MeshInstance3D.new()
	var bsm := SphereMesh.new()
	bsm.radius = 96.0
	bsm.height = 192.0
	bsm.radial_segments = 14
	bsm.rings = 7
	bob.mesh = bsm
	bob.material_override = brass
	bob.position = Vector3(0, -620.0, 0)
	pen.add_child(bob)
	_sway.append({"n": pen, "f": 1.10, "a": 0.30, "p": 0.0, "axis": "z"})
	_cull_near(pen, cull_r)

	# 地面齿轮（转动）：齿露在地板上，转动可见
	_gear_floor(1750.0 * grow, GY + 14.0, 28, brass, 0.10)
	_gear_floor(2500.0 * grow, GY + 14.0, 36, brass_dark, -0.07)
	_gear_floor(3200.0 * grow, GY + 14.0, 44, brass, 0.05)

	# 立式巨齿轮：面向中心，绕自身轴旋转
	for k in 3:
		var a := TAU * float(k) / 3.0 + 0.7
		var r := rng.randf_range(2050.0, 2400.0) * grow
		var y := rng.randf_range(520.0, 1000.0)
		_cull_near(_gear_wall(a, r, y, rng.randf_range(300.0, 520.0), brass if k % 2 == 0 else brass_dark, 18 + k * 4, 0.18 if k % 2 == 0 else -0.13), cull_r)

	# 钟面背板
	var back_a := deg_to_rad(212.0)
	var back_p := Vector3(cos(back_a) * 4300.0, 1450.0, sin(back_a) * 4300.0)
	var face := _cyl(1250.0, 1250.0, 40.0, back_p, _mat(Color("4a3418"), 0.6, 0.4), 48)
	face.rotation = Vector3(PI * 0.5, -back_a, 0)
	_no_shadow(face)
	var rim := _torus(1226.0, 1268.0, back_p, brass, Vector3(PI * 0.5, -back_a, 0))
	_no_shadow(rim)
	for i in 12:
		var ang := TAU * float(i) / 12.0
		var dir := Vector3(cos(ang), sin(ang), 0.0)
		var mark := _box(Vector3(46.0, 120.0, 18.0), back_p + Vector3(dir.x * 1080.0, dir.y * 1080.0, 0), brass, 0.0)
		mark.rotation.z = ang - PI * 0.5
		_no_shadow(mark)
	var hands := Node3D.new()
	hands.position = back_p
	hands.rotation.y = -back_a
	add_child(hands)
	var h1 := _box(Vector3(26.0, 620.0, 10.0), Vector3(0, 270.0, 30.0), iron)
	h1.reparent(hands)
	h1.position = Vector3(0, 270.0, 30.0)
	_spin.append({"n": hands, "axis": "z", "s": 0.06})

	# 蒸汽管与气孔
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.4
		if _blocked(a):
			continue
		var r := 1660.0 * grow
		var p := Vector3(cos(a) * r, GY, sin(a) * r)
		_no_shadow(_cyl(46.0, 60.0, 150.0, p + Vector3(0, 75.0, 0), iron, 10))
		_no_shadow(_cyl(64.0, 64.0, 16.0, p + Vector3(0, 158.0, 0), brass, 10))
		for s in 3:
			var puff := _sphere(rng.randf_range(40.0, 70.0), p + Vector3(rng.randf_range(-30, 30), 190.0 + float(s) * 80.0, rng.randf_range(-30, 30)), _alpha(Color("d8d0c0"), 0.10, false), 7)
			_no_shadow(puff)
			_rise.append({"n": puff, "s": rng.randf_range(26.0, 46.0), "top": 620.0, "bot": 180.0})

	# 壁灯
	for i in 4:
		var a := TAU * float(i) / 4.0 + 0.15
		if _blocked(a):
			continue
		var r := 1800.0 * grow
		var p := Vector3(cos(a) * r, GY, sin(a) * r)
		_no_shadow(_cyl(16.0, 22.0, 260.0, p + Vector3(0, 130.0, 0), iron, 8))
		_no_shadow(_sphere(34.0, p + Vector3(0, 286.0, 0), _glow(Color("ffc46a"), 2.0), 8))
		if i % 2 == 0:
			_light(p + Vector3(0, 300.0, 0), Color("ffbe62"), 1.8, 1100.0)

	# 棋盘融合：黄铜镶边 + 齿轮齿沿边走
	_no_shadow(_torus(1470.0 * grow, 1520.0 * grow, Vector3(0, 4.0, 0), brass, Vector3.ZERO))
	var teeth := Node3D.new()
	add_child(teeth)
	for i in 26:
		var a := TAU * float(i) / 26.0
		var t := _box(Vector3(44.0, 18.0, 30.0), Vector3(cos(a) * 1500.0 * grow, 8.0, sin(a) * 1500.0 * grow), brass, -a)
		t.reparent(teeth)
		t.position = Vector3(cos(a) * 1500.0 * grow, 8.0, sin(a) * 1500.0 * grow)
	_spin.append({"n": teeth, "axis": "y", "s": 0.12})
	# 刻度光弧
	for i in 3:
		var a0 := TAU * float(i) / 3.0 + 0.5
		var arc := _torus(760.0, 778.0, Vector3(0, 2.0, 0), _glow(Color("ffd28a"), 1.3), Vector3.ZERO)
		arc.rotation.y = a0
		_no_shadow(arc)

	_light(Vector3(0, 700.0, 0), Color("ffca80"), 1.6, 2800.0)


func _gear_floor(r: float, y: float, teeth: int, mat: Material, speed: float) -> void:
	var node := Node3D.new()
	add_child(node)
	_no_shadow(_torus(r - 80.0, r + 80.0, Vector3(0, y, 0), mat))
	for i in teeth:
		var a := TAU * float(i) / float(teeth)
		var t := _box(Vector3(96.0, 20.0, 120.0), Vector3(cos(a) * r, y, sin(a) * r), mat, -a)
		t.reparent(node)
		t.position = Vector3(cos(a) * r, y, sin(a) * r)
	_spin.append({"n": node, "axis": "y", "s": speed})


func _gear_wall(angle: float, dist: float, y: float, r: float, mat: Material, teeth: int, speed: float) -> Node3D:
	var holder := Node3D.new()
	holder.position = Vector3(cos(angle) * dist, y, sin(angle) * dist)
	holder.rotation.y = -angle
	add_child(holder)
	var ring := _torus(r - 40.0, r + 40.0, Vector3.ZERO, mat, Vector3(PI * 0.5, 0, 0))
	ring.reparent(holder)
	ring.position = Vector3.ZERO
	for i in teeth:
		var a := TAU * float(i) / float(teeth)
		var t := _box(Vector3(70.0, 90.0, 60.0), Vector3(cos(a) * r, sin(a) * r, 0), mat, 0.0)
		t.reparent(holder)
		t.position = Vector3(cos(a) * r, sin(a) * r, 0)
		t.rotation.z = a
	var hub := _cyl(90.0, 90.0, 70.0, Vector3.ZERO, mat, 12)
	hub.reparent(holder)
	hub.rotation.x = PI * 0.5
	hub.position = Vector3.ZERO
	_spin.append({"n": holder, "axis": "z", "s": speed})
	return holder
