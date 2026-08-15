#version 440

// glass_dissolve.frag — Deep Frosted Liquid Glass Dissolve In / Dissolve Out workspace transition.
//
// ---- Visual Design ----
// 1. Dissolve Out (Phase 0.0 -> 0.5):
//    Outgoing workspace smoothly dissolves out with rich frosted glass blur,
//    warm milky light scattering, optical dispersion, and deep opacity fade.
// 2. Content Swap (Phase = 0.5):
//    Model swaps at the peak of frosted glass diffusion.
// 3. Dissolve In (Phase 0.5 -> 1.0):
//    Incoming workspace smoothly dissolves in, resolving from deep frosted
//    liquid glass back into crystal-clear sharpness.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // 0.0 = sharp (start), 0.5 = peak frosted dissolve (swap), 1.0 = sharp (end)
    float phase;

    // Navigation direction
    float direction;

    // width / height aspect ratio
    float aspect;
};

layout(binding = 1) uniform sampler2D source;

// 12-tap Poisson disc for rich frosted glass blur
const vec2 TAPS[12] = vec2[12](
    vec2( 0.000,  1.000), vec2( 0.866,  0.500), vec2( 0.866, -0.500),
    vec2( 0.000, -1.000), vec2(-0.866, -0.500), vec2(-0.866,  0.500),
    vec2( 0.000,  0.500), vec2( 0.433,  0.250), vec2( 0.433, -0.250),
    vec2( 0.000, -0.500), vec2(-0.433, -0.250), vec2(-0.433,  0.250)
);

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(phase, 0.0, 1.0);

    // Symmetrical dissolve curve: 0 at ends, 1.0 at peak (p = 0.5)
    float dissolveAmount;
    float rawAlpha;

    if (p < 0.5) {
        // Outgoing: dissolves from 0.0 -> 1.0 (opacity 1.0 -> 0.0)
        float t = p / 0.5;
        dissolveAmount = smoothstep(0.0, 1.0, t);
        rawAlpha = 1.0 - t;
    } else {
        // Incoming: resolves from 1.0 -> 0.0 (opacity 0.0 -> 1.0)
        float t = (p - 0.5) / 0.5;
        dissolveAmount = 1.0 - smoothstep(0.0, 1.0, t);
        rawAlpha = t;
    }

    // Rich non-linear alpha curve to keep the frosted glass visible throughout
    float alpha = pow(clamp(rawAlpha, 0.0, 1.0), 0.7);

    // Subtle optical lens dome refraction during dissolve
    vec2 center = vec2(0.5, 0.5);
    vec2 pCenter = (uv - center) * vec2(aspect, 1.0);
    float dist = length(pCenter);
    vec2 inward = dist > 0.001 ? pCenter / dist : vec2(0.0);

    float dome = (1.0 - smoothstep(0.0, 0.9, dist)) * 0.025 * dissolveAmount;
    vec2 warp = inward * dome;
    warp.x /= max(aspect, 0.001);

    // Chromatic dispersion (spectral split along glass edges)
    float chroma = dissolveAmount * 0.022;
    vec2 offR = warp * (1.0 - chroma);
    vec2 offG = warp;
    vec2 offB = warp * (1.0 + chroma);

    // Wide Poisson frosted blur sampling
    float blurRadius = dissolveAmount * 0.040;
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

    // Frosted glass milky light scattering (warm bone tone)
    float milk = dissolveAmount * 0.35;
    col.rgb = mix(col.rgb, vec3(0.92, 0.89, 0.83), milk);

    // Soft specular highlight sheen
    col.rgb += vec3(1.0, 0.98, 0.94) * (dissolveAmount * 0.12);

    // Output with premultiplied dissolve alpha
    fragColor = col * alpha * qt_Opacity;
}
