#version 440

// glass_dissolve.frag — Frosted liquid glass dissolve in / dissolve out workspace transition.
//
// ---- Visual Design ----
// 1. Dissolve Out (Phase 0.0 -> 0.5):
//    Outgoing workspace smoothly dissolves out with frosted glass blur,
//    soft optical dispersion, and opacity fade (1.0 -> 0.0).
// 2. Content Swap (Phase = 0.5):
//    Model swaps at peak blur / zero alpha so the transition is seamless.
// 3. Dissolve In (Phase 0.5 -> 1.0):
//    Incoming workspace smoothly dissolves in (0.0 -> 1.0) resolving from
//    frosted liquid glass back into crystal-clear sharpness.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // 0.0 = sharp (start), 0.5 = fully dissolved (swap), 1.0 = sharp (end)
    float phase;

    // Navigation direction
    float direction;

    // width / height aspect ratio
    float aspect;
};

layout(binding = 1) uniform sampler2D source;

// 12-tap Poisson disc for silky frosted glass blur
const vec2 TAPS[12] = vec2[12](
    vec2( 0.000,  1.000), vec2( 0.866,  0.500), vec2( 0.866, -0.500),
    vec2( 0.000, -1.000), vec2(-0.866, -0.500), vec2(-0.866,  0.500),
    vec2( 0.000,  0.500), vec2( 0.433,  0.250), vec2( 0.433, -0.250),
    vec2( 0.000, -0.500), vec2(-0.433, -0.250), vec2(-0.433,  0.250)
);

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(phase, 0.0, 1.0);

    // Determine dissolve strength and opacity based on half-phase
    float dissolveAmount;
    float alpha;

    if (p < 0.5) {
        // Outgoing: dissolves from 0.0 -> 1.0 (opacity 1.0 -> 0.0)
        float t = p / 0.5;
        dissolveAmount = smoothstep(0.0, 1.0, t);
        alpha = 1.0 - dissolveAmount;
    } else {
        // Incoming: resolves from 1.0 -> 0.0 (opacity 0.0 -> 1.0)
        float t = (p - 0.5) / 0.5;
        dissolveAmount = 1.0 - smoothstep(0.0, 1.0, t);
        alpha = 1.0 - dissolveAmount;
    }

    // Subtle optical dome refraction during dissolve
    vec2 center = vec2(0.5, 0.5);
    vec2 pCenter = (uv - center) * vec2(aspect, 1.0);
    float dist = length(pCenter);
    vec2 inward = dist > 0.001 ? pCenter / dist : vec2(0.0);

    float dome = (1.0 - smoothstep(0.0, 0.8, dist)) * 0.015 * dissolveAmount;
    vec2 warp = inward * dome;
    warp.x /= max(aspect, 0.001);

    // Chromatic dispersion (spectral separation proportional to dissolve)
    float chroma = dissolveAmount * 0.012;
    vec2 offR = warp * (1.0 - chroma);
    vec2 offG = warp;
    vec2 offB = warp * (1.0 + chroma);

    // Multi-tap frosted blur sampling
    float blurRadius = dissolveAmount * 0.018;
    vec2 blurScale = vec2(blurRadius / max(aspect, 0.001), blurRadius);

    vec4 sampleR = vec4(0.0);
    vec4 sampleG = vec4(0.0);
    vec4 sampleB = vec4(0.0);

    for (int i = 0; i < 12; i++) {
        vec2 tapOffset = TAPS[i] * blurScale;
        sampleR += texture(source, clamp(uv + offR + tapOffset, 0.001, 0.999));
        sampleG += texture(source, clamp(uv + offG + tapOffset, 0.001, 0.999));
        sampleB += texture(source, clamp(uv + offB + tapOffset, 0.001, 0.999));
    }

    sampleR /= 12.0;
    sampleG /= 12.0;
    sampleB /= 12.0;

    // Composite spectral channels
    vec4 col = vec4(sampleR.r, sampleG.g, sampleB.b, sampleG.a);

    // Frosted glass milky lift
    float milk = dissolveAmount * 0.20;
    col.rgb = mix(col.rgb, vec3(0.92, 0.89, 0.83), milk);

    // Soft specular highlight lift
    col.rgb += vec3(1.0, 0.98, 0.94) * (dissolveAmount * 0.08);

    // Output with smooth dissolve alpha
    fragColor = col * alpha * qt_Opacity;
}
