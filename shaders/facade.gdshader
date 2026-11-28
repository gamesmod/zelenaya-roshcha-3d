shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// Фасад без панорам: цвет здания из OSM (вершинный COLOR), цоколь, окна,
// шум ±2 %. Панорамный путь отключён: рабочий endpoint Яндекса не подтверждён.
uniform bool windows_enabled = true;
uniform vec3 window_color : source_color = vec3(0.13, 0.19, 0.23);
uniform vec3 window_light : source_color = vec3(0.42, 0.50, 0.55);
uniform vec3 frame_color : source_color = vec3(0.84, 0.81, 0.74);
uniform float noise_strength = 0.02;
uniform bool brick_enabled = false;
uniform sampler2D panorama_texture : source_color, filter_linear_mipmap, repeat_enable;
uniform bool panorama_enabled = false;
uniform vec4 panorama_uv = vec4(0.0, 0.0, 1.0, 1.0);

varying vec3 v_world;

float hash21(vec2 p) {
    return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

void vertex() {
    v_world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
    vec3 base = COLOR.rgb;
    float n = hash21(floor(v_world.xz * 2.0));
    base *= 1.0 + (n - 0.5) * noise_strength * 2.0;

    // Цоколь: первые 0.6 м при UV.y = высота / 3 м.
    float plinth = 1.0 - step(0.2, UV.y);
    base = mix(base, base * 0.58, plinth);

    if (brick_enabled) {
        vec2 b = vec2(UV.x * 6.0, UV.y * 24.0);
        b.x += step(1.0, mod(floor(b.y), 2.0)) * 0.5;
        vec2 f = fract(b);
        float mortar = max(step(f.x, 0.06), step(f.y, 0.10));
        float shade = 0.80 + 0.32 * hash21(floor(b));
        vec3 brick = vec3(0.58, 0.40, 0.29) * shade;
        base = mix(brick, vec3(0.74, 0.71, 0.64), mortar);
    }

    vec3 col = base;
    if (panorama_enabled) {
        vec2 puv = panorama_uv.xy + UV * panorama_uv.zw;
        col = texture(panorama_texture, vec2(puv.x, 1.0 - puv.y)).rgb;
    } else if (windows_enabled) {
        vec2 cell = fract(UV);
        float wx = step(0.30, cell.x) * step(cell.x, 0.70);
        float wy = step(0.38, cell.y) * step(cell.y, 0.76);
        float win = wx * wy * (1.0 - plinth);
        float fx = step(0.27, cell.x) * step(cell.x, 0.73);
        float fy = step(0.35, cell.y) * step(cell.y, 0.79);
        float frame = fx * fy * (1.0 - plinth);
        float sill = step(0.335, cell.y) * step(cell.y, 0.365)
                   * step(0.27, cell.x) * step(cell.x, 0.73) * (1.0 - plinth);
        col = mix(col, frame_color, frame * 0.72);
        col = mix(col, frame_color * 0.9, sill);
        float tint = hash21(floor(UV * 7.0) + floor(v_world.xz * 3.0));
        float grad = clamp((cell.y - 0.38) / 0.38, 0.0, 1.0);
        vec3 glass = mix(window_color, window_light, grad * 0.7 + tint * 0.2);
        col = mix(col, glass, win);
        // Тонкая горизонтальная линия между этажами.
        float floorline = max(step(0.975, cell.y), step(cell.y, 0.02));
        col *= 1.0 - floorline * 0.07 * (1.0 - plinth);
    }

    ALBEDO = col;
    ROUGHNESS = 0.82;
    METALLIC = 0.0;
    SPECULAR = 0.35;
}
