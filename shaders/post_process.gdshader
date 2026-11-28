shader_type canvas_item;

// Экранный пост-эффект для Godot 4.7 (Forward+).
// Читает уже отрендеренный кадр и накладывает зерно, виньетку,
// хроматическую аберрацию, сканлайны и лёгкую цветокоррекцию.
// Важно: hint_depth_texture в canvas_item-шейдерах не поддерживается;
// глубина доступна только в spatial-шейдерах или через CompositorEffect.

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_linear;

uniform float grain_amount : hint_range(0.0, 0.15) = 0.035;
uniform float grain_speed : hint_range(0.0, 2.0) = 1.0;
uniform float vignette_strength : hint_range(0.0, 1.5) = 0.45;
uniform float vignette_softness : hint_range(0.01, 1.0) = 0.55;
uniform float aberration : hint_range(0.0, 0.01) = 0.0015;
uniform float scanline_strength : hint_range(0.0, 0.2) = 0.0;
uniform float scanline_count : hint_range(100.0, 1200.0) = 540.0;
uniform float saturation : hint_range(0.0, 2.0) = 1.0;
uniform float contrast : hint_range(0.5, 2.0) = 1.0;
uniform float lift : hint_range(-0.2, 0.2) = 0.0;
uniform vec3 tint : source_color = vec3(1.0);

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
    vec2 uv = SCREEN_UV;
    vec2 center = uv - vec2(0.5);
    float dist = length(center);

    // Хроматическая аберрация: сильнее к краям кадра.
    vec2 offset = center * aberration * dist;
    vec3 col;
    col.r = texture(screen_texture, uv + offset).r;
    col.g = texture(screen_texture, uv).g;
    col.b = texture(screen_texture, uv - offset).b;

    // Финальная цветокоррекция поверх Environment.adjustment_*.
    col *= tint;
    col = (col - 0.5) * contrast + 0.5;
    col += lift;
    float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
    col = mix(vec3(luma), col, saturation);

    // Сканлайны: для CRT/Black Mesa; по умолчанию выключены.
    float scan = 0.5 + 0.5 * sin(uv.y * scanline_count * 6.2831853);
    col *= 1.0 - scanline_strength * scan;

    // Виньетка.
    float vignette = smoothstep(0.8, 0.8 - vignette_softness, dist);
    col *= mix(1.0, vignette, vignette_strength);

    // Зерно: анимированный хеш, а не rand(), чтобы не зависеть от кадров.
    vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
    float grain = hash12(uv * screen_size + vec2(TIME * grain_speed * 60.0, TIME * grain_speed * 37.0));
    col += (grain - 0.5) * grain_amount;

    COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), 1.0);
}
