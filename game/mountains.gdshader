shader_type sky;
#include "res://valley/ridge.gdshaderinc"

void sky(){
    COLOR = alpine_sky(normalize(EYEDIR));
}
