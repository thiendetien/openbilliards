// Copyright (c) 2026 Bida Sim fork authors.
//
// cloth_lit.gdshader — the cloth where its light is worked out beforehand: no lamp to
// reckon with, so it is also the cheaper one.
shader_type spatial;
render_mode cull_disabled, unshaded;

#define LIT
#include "cloth.gdshaderinc"
