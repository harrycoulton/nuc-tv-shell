#version 440

// glass_dissolve.frag — Hyprglass-style liquid glass ripple & fade-in/out workspace transition.
//
// ---- Visual Design ----
// 1. Liquid Glass Ripple: Expanding radial wavefront with organic lens dome distortion.
// 2. Chromatic Dispersion: Per-channel offset scaling (R/G/B split along the ripple wavefront).
// 3. Frosted Milky Blur: Soft Gaussian/Poisson tap dispersion that peaks at mid-transition.
// 4. Smooth Fade: Symmetrical ease-in / ease-out curve that cleanly transitions between pages.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // 0.0 = clear (start), 0.5 = peak frosted ripple (content swap), 1.0 = clear (end)
    float phase;

    // -1.0 or +1.0 (direction of navigation along the selector bar)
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

    // Transition bell curve: 0 at ends, 1.0 at peak (p = 0.5)
    float bell = sin(p * 3.14159265);
    float bellCurve = pow(bell, 1.4);

    // Dynamic wave origin offset based on travel direction
    vec2 origin = vec2(0.5 + direction * 0.15, 0.5);
    vec2 delta = (uv - origin) * vec2(aspect, 1.0);
    float dist = length(delta);
    vec2 normDelta = dist > 0.001 ? delta / dist : vec2(0.0);

    // ---- Liquid Glass Ripple Wave ----
    // Wave travels outward as phase advances
    float wavePhase = dist * 14.0 - p * 16.0 * (direction >= 0.0 ? 1.0 : 1.0);
    float wave = sin(wavePhase) * exp(-dist * 1.2);

    // Center dome lens distortion
    float dome = (1.0 - smoothstep(0.0, 0.9, dist)) * 0.04;

    // Combined refraction offset vector
    vec2 refraction = (normDelta * (wave * 0.035 + dome)) * bellCurve;
    refraction.x /= max(aspect, 0.001);

    // ---- Chromatic Aberration ----
    // Blue disperses furthest along the wavefront, red least
    float chroma = bellCurve * 0.028;
    vec2 offR = refraction * (1.0 - chroma);
    vec2 offG = refraction;
    vec2 offB = refraction * (1.0 + chroma);

    // ---- Multi-tap Frosted Blur Sampling ----
    float blurRadius = bellCurve * 0.016;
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

    // ---- Frosted Glass Milky Lift & Specular Sheen ----
    // Soft bone-white milky glow across the wavefront
    float milk = bellCurve * 0.26 + abs(wave) * bellCurve * 0.15;
    col.rgb = mix(col.rgb, vec3(0.91, 0.88, 0.82), milk * 0.50);

    // Highlight sheen along wave crests
    float sheen = max(0.0, wave) * bellCurve * 0.20;
    col.rgb += vec3(1.0, 0.98, 0.94) * sheen;

    // ---- Smooth Alpha Fade ----
    // Smooth opacity envelope to prevent any swap popping
    float fadeOut = 1.0 - smoothstep(0.35, 0.50, p);
    float fadeIn = smoothstep(0.50, 0.65, p);
    float alphaFade = (p < 0.5) ? fadeOut : fadeIn;
    float finalAlpha = mix(1.0, alphaFade, bellCurve * 0.85);

    fragColor = col * finalAlpha * qt_Opacity;
}
