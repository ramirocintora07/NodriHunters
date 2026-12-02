shader_type canvas_item;

void fragment() {
    // Obtenemos la textura y color original de las estrellas
    vec4 tex_color = texture(TEXTURE, UV);
    
    // SCREEN_UV.y va de 0.0 (arriba de la pantalla) a 1.0 (abajo).
    // smoothstep(0.5, 0.9, SCREEN_UV.y) hace que empiece a borrarse a la mitad de la pantalla (0.5) y sea totalmente invisible cerca del final (0.9).
    tex_color.a *= 1.0 - smoothstep(0.04, 1.0, SCREEN_UV.y);
    
    COLOR = tex_color;
}