// Copyright (c) 2026 Bida Sim fork authors.
//
// table_high.gdshader — table_ultra.gdshader on the High level: the same with fewer samples (QUICK).
shader_type spatial;
render_mode unshaded, cull_disabled;

#define LIT
#define ULTRA
#define QUICK
#include "table.gdshaderinc"
