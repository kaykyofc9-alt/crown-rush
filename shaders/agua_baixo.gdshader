// Água no Baixo: menos leituras de textura, mesmas cores e transparência.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx, cull_disabled, shadows_disabled;
#define BAIXO
#include "res://shaders/agua.gdshaderinc"
