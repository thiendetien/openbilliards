// Copyright (c) 2026 Bida Sim fork authors.
//
// table_lit.gdshader — the shell of the table with its light worked out beforehand, mirroring
// the hall it really stands in.
shader_type spatial;
render_mode unshaded, cull_disabled;

#define LIT
#include "table.gdshaderinc"
