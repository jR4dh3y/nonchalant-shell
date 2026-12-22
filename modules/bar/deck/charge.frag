#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float phase;
    float aspect;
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
    float x = uv.x - u.phase;
    float wave = sin(12.56637 * x + sin(6.283185 * x) + uv.y * 1.6);
    float pulse = exp(-42.0 * pow(abs(x + 0.055 * uv.y), 2.0));
    float a = (0.10 + 0.09 * wave + 0.54 * pulse) * mask * u.qt_Opacity;
    fragColor = vec4(u.gleam.rgb * a, a);
}
