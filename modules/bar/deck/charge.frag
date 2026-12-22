#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float aspect;
    float level;
    float rounding;
    vec4 tint;
    vec4 gleam;
} u;

void main() {
    vec2 uv = u.level >= 0.0 ? vec2(1.0 - qt_TexCoord0.y, qt_TexCoord0.x) : qt_TexCoord0;
    // Keep the light inside the rounded end caps of the filled region.
    float radius = min(u.rounding, min(0.5, u.aspect * 0.5));
    vec2 p = abs((uv - 0.5) * vec2(u.aspect, 1.0));
    vec2 q = p - vec2(u.aspect, 1.0) * 0.5 + radius;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float mask = 1.0 - smoothstep(-max(fwidth(edge), 0.001), 0.0, edge);

    if (u.level >= 0.0) {
        // Work in track widths. The liquid surface follows the actual slider level.
        vec2 v = qt_TexCoord0;
        float t = 6.2831853 * u.phase;
        float x = v.x * 6.2831853;
        float h = u.level * u.aspect;
        float amplitude = min(0.16, 0.48 * min(h, u.aspect - h));
        float wave = sin(x - t) + 0.24 * sin(2.0 * x - 3.0 * t);
        float depth = h - (1.0 - v.y) * u.aspect + amplitude * wave;
        float aa = max(fwidth(depth), 0.001);
        float liquid = smoothstep(-aa, aa, depth);
        float rim = exp(-abs(depth) * 12.0);
        float column = v.y * u.aspect;
        float caustic = sin(x + column * 3.2 + t) * cos(column * 2.6 - x * 0.7 + 2.0 * t);
        float glint = pow(max(0.0, caustic), 3.0) * 0.24;
        float side = pow(abs(2.0 * v.x - 1.0), 4.0);
        vec3 water = u.tint.rgb * (0.96 - 0.17 * side - 0.12 * v.y);
        vec3 color = mix(water, u.gleam.rgb, min(1.0, 0.85 * rim + glint));
        fragColor = vec4(color, 1.0) * liquid * mask * u.qt_Opacity;
        return;
    }

    // One travelling surface. A steeper leading slope catches the light.
    float angle = 6.2831853 * (uv.x - u.phase);
    float surface = 0.48 - 0.21 * cos(angle) - 0.048 * cos(2.0 * angle + 0.6);
    float depth = uv.y - surface;
    float aa = max(fwidth(depth), 0.001);
    float body = smoothstep(-aa, aa, depth);
    float slope = 0.21 * sin(angle) + 0.096 * sin(2.0 * angle + 0.6);
    float specular = exp(-48.0 * (slope - 0.08) * (slope - 0.08));
    float rim = exp(-abs(depth) * 16.0);
    float shine = rim * (0.16 + 0.84 * specular * smoothstep(-0.5, 0.9, cos(angle)));
    vec3 water = u.tint.rgb * (1.06 - 0.30 * max(depth, 0.0));
    vec3 base = mix(u.tint.rgb * 0.36, water, body);
    fragColor = vec4(mix(base, u.gleam.rgb, shine), 1.0) * mask * u.qt_Opacity;
}
