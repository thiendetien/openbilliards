// Copyright (c) 2026 Bida Sim fork authors.
//
// table_ultra.gdshader — table_lit.gdshader on the Ultra level: wood with pores, brushed metal,
// leather round the pockets, sewn on.
shader_type spatial;
render_mode unshaded, cull_disabled;

#define LIT
#define ULTRA
#include "table.gdshaderinc"
