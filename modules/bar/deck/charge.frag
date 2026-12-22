#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float aspect;
    vec4 tint;
    vec4 gleam;
} u;

void main() {
    vec2 uv = qt_TexCoord0;
    // Keep the light inside the rounded end caps of the actual charge.
    float radius = min(0.5, u.aspect * 0.5);
    vec2 p = abs((uv - 0.5) * vec2(u.aspect, 1.0));
    vec2 q = p - vec2(u.aspect, 1.0) * 0.5 + radius;
    float edge = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
    float mask = 1.0 - smoothstep(-max(fwidth(edge), 0.001), 0.0, edge);

    // Two liquid ribbons ride a continuous current. Phase wraps once per pulse.
    float t = 6.2831853 * u.phase;
    float x = uv.x * clamp(u.aspect * 0.34, 1.2, 7.0);
    float swell = sin(x - t) * 0.21 + sin(2.3 * x - 2.0 * t) * 0.08;
    float front = uv.y - 0.53 - swell;
    float back = uv.y - 0.37 - 0.19 * sin(1.7 * x - 2.0 * t + 1.2);
    float crest = exp(-abs(front) * 19.0);
    float ripple = exp(-abs(back) * 15.0);
    // A bright head and a longer trailing wake move toward the charged edge.
    float d = fract(uv.x - u.phase + 0.5 + front * 0.043) - 0.5;
    float pulse = exp(-abs(d) * (d > 0.0 ? 42.0 : 9.0));
    vec3 ink = u.tint.rgb * (0.50 + 0.24 * smoothstep(-0.06, 0.06, back)
        + 0.26 * smoothstep(-0.04, 0.04, front));
    float light = 0.42 * crest + 0.2 * ripple + pulse * (0.85 + 0.15 * crest);
    vec3 color = mix(ink, u.gleam.rgb, min(1.0, light));
    fragColor = vec4(color, 1.0) * mask * u.qt_Opacity;
}
