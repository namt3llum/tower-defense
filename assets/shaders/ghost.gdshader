shader_type spatial;
render_mode depth_prepass_alpha;
// The see-through tower under the pointer while building.
#define NORMAL_SRC NORMAL
#define GHOST
#include "res://assets/shaders/model.gdshaderinc"
