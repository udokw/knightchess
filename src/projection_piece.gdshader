shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

// 国风/黏土棋子“概念图正面投影”着色：
// 正面（模型 +Z 半侧）按包围盒投影概念图，背面/侧面用色带兜底。
// 底座区改用纯净石色，不再采样设定图，避免扫描噪点与条纹。
uniform sampler2D front_tex : source_color, filter_linear_mipmap;
uniform vec3 bb_min = vec3(-0.5, 0.0, -0.5);
uniform vec3 bb_max = vec3(0.5, 1.0, 0.5);
uniform vec3 hair_color : source_color = vec3(0.055, 0.055, 0.07);
uniform vec3 skin_color : source_color = vec3(0.94, 0.80, 0.71);
uniform vec3 robe_color : source_color = vec3(0.93, 0.89, 0.80);
uniform vec3 boot_color : source_color = vec3(0.11, 0.11, 0.13);
uniform vec3 base_color : source_color = vec3(0.22, 0.215, 0.20);
uniform vec3 cape_color : source_color = vec3(0.42, 0.10, 0.10);

// 设定图里角色脚底（石座顶面）所在的 v，用于把模型身体区重映射到设定图身体区
uniform float body_v_bottom = 0.80;

// 底座占比（按包围盒高度归一化），各角色可按概念图微调
uniform float base_top = 0.20;
uniform float boot_top = 0.24;
uniform float head_bottom = 0.795;
uniform float hair_top = 0.865;
// 整体亮度增益：深色角色（如鸡冠的青铜面甲）在 60px 下容易糊成黑块，按棋子单独提亮
uniform float albedo_gain = 1.0;

varying vec3 lpos;
varying vec3 lnorm;
varying float v_camz;

void vertex() {
	lpos = VERTEX;
	lnorm = NORMAL;
	// 相机在模型空间的 z 分量：判断是否从角色正面观看
	vec4 cam_world = INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	v_camz = (inverse(MODEL_MATRIX) * cam_world).z;
}

void fragment() {
	vec3 size = max(bb_max - bb_min, vec3(0.0001));
	vec3 center = (bb_min + bb_max) * 0.5;
	vec2 uv = vec2(
		(lpos.x - bb_min.x) / size.x,
		1.0 - (lpos.y - bb_min.y) / size.y
	);
	float h = (lpos.y - bb_min.y) / size.y;
	float z01 = (lpos.z - center.z) / max(0.5 * size.z, 0.0001);
	// 把模型身体区（base_top..1）映射到设定图身体区（0..body_v_bottom）
	float body_h = clamp((h - base_top) / max(1.0 - base_top, 0.0001), 0.0, 1.0);
	float vtex = body_v_bottom * (1.0 - body_h);

	// ---------- 底座：纯石色 + 上下明暗，彻底丢掉扫描纹理 ----------
	if (h < base_top) {
		float bh = clamp(h / max(base_top, 0.0001), 0.0, 1.0);
		vec3 stone = base_color;
		// 上沿提亮、下沿压暗，做出一圈台座厚度感
		stone *= 0.78 + 0.30 * smoothstep(0.0, 0.55, bh);
		stone *= 1.0 - 0.18 * smoothstep(0.82, 1.0, bh);
		// 轻微的石材颗粒，靠局部坐标噪声，不采样贴图
		float grain = fract(sin(dot(floor(lpos.xz * 260.0), vec2(12.9898, 78.233))) * 43758.5453);
		stone *= 0.97 + 0.06 * grain;
		ALBEDO = stone;
	} else {
		vec4 t = texture(front_tex, clamp(vec2(uv.x, vtex), vec2(0.0), vec2(1.0)));
		// 用概念图 alpha 裁出设定图剪影，去掉扫描出来的多余体块
		if (t.a < 0.45) {
			discard;
		}

		// 法线朝向模型 +Z 才吃投影；再用深度做软切，保证背面不会贴上正脸
		vec3 n = normalize(lnorm);
		float front = smoothstep(0.25, 0.65, n.z) * smoothstep(-0.10, 0.20, z01);
		// 相机转到角色侧后方时，整体退成色带，避免正脸被贴到背面
		front *= smoothstep(0.02, 0.30, v_camz);

		vec3 side = robe_color;
		if (h > hair_top) {
			side = hair_color;
		} else if (h > head_bottom) {
			side = z01 < 0.0 ? hair_color : skin_color;
		} else if (h > boot_top) {
			side = (z01 < -0.25) ? cape_color : robe_color;
		} else {
			side = boot_color;
		}
		// 侧面/背面色带混入本处贴图色，保证每套配色都自洽
		side = mix(side, t.rgb, 0.55);
		// 侧面/背面给一点明暗层次，避免纯白模特感
		side *= 0.74 + 0.16 * clamp(z01 * 0.5 + 0.5, 0.0, 1.0) + 0.14 * clamp(h, 0.0, 1.0);

		vec3 col = mix(side, t.rgb, front);
		ALBEDO = col * albedo_gain;
	}
}
