#version 440

// blur.frag — separable Gaussian, run twice (horizontal then vertical).
//
// ---- Why this exists ----
// This is the pass our glass was missing. hyprglass's fragment shader never
// samples the raw desktop: every read goes through `sampleBlurred()`, which
// reads an ALREADY-BLURRED texture produced by a separate two-pass Gaussian.
// That ordering is the whole difference between frosted glass and a warped
// mirror. Refracting a sharp image just bends it — you see a distorted picture.
// Refracting a blurred image is what the eye reads as thickness and frost.
//
// Ported from the second shader embedded in hyprglass.so, which computes its
// sigma the same way: sigma = radius / 3, i.e. the kernel covers ~3 sigma.
//
// ---- One blur for the whole shell ----
// hyprglass blurs each window's own backdrop and needs `uvPadding` so the
// kernel can reach past the window edge and pick up colour from outside it.
// We don't need that hack: we blur the FULL-SCREEN backdrop once, and every
// glass element then samples its own region out of that shared texture. The
// colour bleed across an element's boundary happens for free, and N glass
// elements cost one blur rather than N.
//
// Run this at reduced resolution (see LiquidGlass.qml). At quarter-res a
// 12-tap radius reaches ~48px of the real screen, which is plenty of frost for
// a fraction of the fill rate — and fill rate is the scarce thing on an
// Iris Plus 640 driving 4K.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // Step between taps, in texture UV units.
    // Horizontal pass: (1/width, 0). Vertical pass: (0, 1/height).
    vec2 direction;

    // Kernel radius in texels of THIS pass's texture (not screen pixels).
    float blurRadius;
};

layout(binding = 1) uniform sampler2D source;

// Fixed upper bound so the loop can be unrolled. The `break` below cuts it
// short for smaller radii, so a low blurRadius genuinely costs less.
const int MAX_TAPS = 12;

void main() {
    float sigma = max(blurRadius / 3.0, 0.001);
    float invSigma2 = -0.5 / (sigma * sigma);

    // Centre tap, weight 1.0 (exp(0)).
    vec4 sum = texture(source, qt_TexCoord0);
    float wsum = 1.0;

    for (int i = 1; i <= MAX_TAPS; ++i) {
        float fi = float(i);
        if (fi > blurRadius) break;

        float w = exp(fi * fi * invSigma2);
        vec2 o = direction * fi;

        sum += texture(source, qt_TexCoord0 + o) * w;
        sum += texture(source, qt_TexCoord0 - o) * w;
        wsum += 2.0 * w;
    }

    fragColor = sum / wsum;
}
