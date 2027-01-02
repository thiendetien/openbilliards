// Copyright (c) 2026 Bida Sim fork authors.
//
// ball_shadow_high.gdshader — ball_shadow_ultra.gdshader on the High level: the same with fewer samples (QUICK).
shader_type spatial;
render_mode unshaded, depth_draw_never;

#define ULTRA
#define QUICK
#include "ball_shadow.gdshaderinc"
