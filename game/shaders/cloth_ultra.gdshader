// Copyright (c) 2026 Bida Sim fork authors.
//
// cloth_ultra.gdshader — cloth_lit.gdshader on the Ultra level: with the hairs on it.
shader_type spatial;
render_mode cull_disabled, unshaded;

#define LIT
#define ULTRA
#include "cloth.gdshaderinc"
