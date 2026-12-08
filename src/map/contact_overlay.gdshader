shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// Contact shadows on the Mobile renderer (Low / Switch): a flat film just above a surface that multiplies
// the picture by its occlusion map (ContactShadows). Decals would make Mobile compile a decal variant of every
// object they touch (+33 pipelines, ~+100 MB measured); this is one small shader.

uniform sampler2D occ : filter_linear, repeat_disable;

void fragment() {
	ALBEDO = vec3(1.0 - texture(occ, UV).a * 0.8);
}
