shader_type spatial;
render_mode cull_disabled;
// Trees and bushes: two-sided leaves lit by their fanned-out normals.
#define NORMAL_SRC view_n
#include "res://assets/shaders/model.gdshaderinc"
