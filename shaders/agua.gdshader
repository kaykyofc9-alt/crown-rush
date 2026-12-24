// Água: Médio, Alto e Ultra (o código está em agua.gdshaderinc).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx, cull_disabled, shadows_disabled;
#include "res://shaders/agua.gdshaderinc"
