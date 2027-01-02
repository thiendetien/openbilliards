// Copyright (c) 2026 Bida Sim fork authors.
//
// ball_shadow_ultra.gdshader — the same on the Ultra level: the lamp in 32 pieces, and the colour
// of the ball on the cloth beside it.
shader_type spatial;
render_mode unshaded, depth_draw_never;

#define ULTRA
#include "ball_shadow.gdshaderinc"
