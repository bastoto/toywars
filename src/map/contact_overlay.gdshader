shader_type spatial;
render_mode unshaded, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// Contact shadows on the Mobile renderer (Low / Switch): a flat film just above a surface, black with the
// occlusion map as alpha (ContactShadows). Decals would make Mobile compile a decal variant of every object
// they touch (+33 pipelines, ~+100 MB measured); this is one small shader. Alpha-blended black (not a
// multiply blend): Mobile stores 3D colour at half scale, which a multiply would turn into a 50 % darkening.

uniform sampler2D occ : filter_linear, repeat_disable;

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = texture(occ, UV).a * 0.8;
}
