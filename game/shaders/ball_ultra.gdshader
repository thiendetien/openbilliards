// Copyright (c) 2026 Bida Sim fork authors.
//
// ball_ultra.gdshader — a ball on the Ultra level, for graphics cards: lit by the lamp as large as
// it is, in the shadow of its neighbours; it mirrors them as they are lit, their shadows and the cue.
shader_type spatial;
render_mode unshaded;

#define ULTRA
#include "ball.gdshaderinc"
