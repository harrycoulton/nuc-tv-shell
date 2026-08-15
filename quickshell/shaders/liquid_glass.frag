#version 440

// liquid_glass.frag — real glass for anything drawn INSIDE the shell's own surface.
//
// ---- Why this has to exist ----
// hyprglass works per Wayland SURFACE. The content tiles, the selector icons and
// the util-menu rows are all drawn inside ONE surface (nuc-tv-shell-grid), so the
// compositor sees a single rectangle and can never glass them individually. No
// amount of hyprglass config reaches them. This does inside Quickshell what
// hyprglass does outside it.
//
// It is not a gradient pretending to be glass, which is what the tiles had
// before: it samples the REAL animated backdrop behind the element and bends it.
//
// ---- The model is hyprglass's own ----
// Ported from the GLSL embedded in hyprglass.so (extracted with `strings`;
// hyprpm builds in an ephemeral dir and deletes the source, so the binary is the
// only copy on this machine). Using its model rather than an invented one means
// a tile and a terminal window refract the same way instead of being two
// different effects that both happen to be shiny.
//
//   1. edgeProximity = exp(sdf / bezelWidth) — refraction concentrated at the
//      rim with exponential falloff inward, not a linear ramp.
//   2. Chromatic aberration as a per-channel SCALE OF ONE OFFSET, blue
//      refracting furthest. This is why its fringes hug the geometry.
//   3. A centre dome lens faded out near the rim so it does not fight the edge
//      refraction. This is what reads as THICKNESS rather than as a filter.
//   4. An lpNorm (superellipse) rounded-box SDF, which is where the squircle
//      corner comes from rather than a circular one.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // Where this element sits in the backdrop texture, normalised: xy = origin,
    // zw = size. Passed in rather than derived, because the element's owner
    // knows its own layout analytically and mapToItem() would not track the
    // focus lift/scale transform.
    vec4 srcRect;

    // rgb = tint, a = tint strength.
    vec4 tintColor;

    float aspect;          // width / height of the element
    float cornerRadius;    // fraction of the element's smaller dimension
    float refraction;      // edge refraction strength
    float chroma;          // chromatic aberration
    float lens;            // centre dome magnification
    float edgeThickness;   // bezel width, fraction of the smaller dimension
    float fresnel;         // lit rim
    float specular;        // highlight
    float dim;             // how much the glass darkens what is behind it
};

layout(binding = 1) uniform sampler2D source;

// hyprglass's superellipse norm. p = 2 is a circle; higher values square the
// corner off progressively. 4.0 is the squircle its windows wear.
float lpNorm(vec2 v, float p) {
    return pow(pow(abs(v.x), p) + pow(abs(v.y), p), 1.0 / p);
}

float roundedBoxSDF(vec2 p, vec2 halfSize, float r) {
    float clampedR = min(r, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - halfSize + clampedR;
    return min(max(q.x, q.y), 0.0) + lpNorm(max(q, vec2(0.0)), 4.0) - clampedR;
}

void main() {
    vec2 uv = qt_TexCoord0;

    // Aspect-corrected element space, centred. Without this every radial term
    // is an ellipse on a non-square tile.
    vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
    vec2 halfSize = vec2(aspect, 1.0) * 0.5;

    float minDim = min(aspect, 1.0);
    float sdf = roundedBoxSDF(p, halfSize, cornerRadius * minDim);

    // Outside the shape entirely — nothing to draw.
    if (sdf > 0.004) discard;

    // Antialiased coverage. The SDF is in normalised units, so the smoothstep
    // width has to be small; fwidth keeps it one pixel wide at any tile size,
    // which matters because these tiles scale on focus.
    float aa = fwidth(sdf) * 1.2;
    float coverage = 1.0 - smoothstep(-aa, aa, sdf);
    if (coverage <= 0.0) discard;

    // ---- Edge proximity ----
    // 1 at the rim, decaying exponentially inward. hyprglass's term, and the
    // reason its glass looks like a thick slab rather than a tinted panel.
    float bezel = max(edgeThickness * minDim, 0.0005);
    float edgeProximity = exp(sdf / bezel);

    // Direction toward the centre. Smooth everywhere without needing an SDF
    // gradient: on a straight edge the perpendicular dominates, at a corner it
    // naturally follows the diagonal.
    float lenP = length(p);
    vec2 inward = lenP > 0.0005 ? -p / lenP : vec2(0.0);

    // ---- One combined offset ----
    // Everything that bends light contributes to a single vector, which is then
    // scaled per channel. Keeping it as ONE offset is what makes the fringing
    // read as dispersion through a shape rather than three warped copies.
    vec2 offset = inward * edgeProximity * refraction;

    // Centre dome, faded out near the rim so the two do not fight.
    float domeFalloff = 1.0 - smoothstep(0.15, 0.55, lenP);
    offset -= p * lens * domeFalloff;

    // ---- Sample the backdrop ----
    // The offset is in element space; srcRect.zw converts it into the backdrop's
    // space so a small tile does not refract further than a large one.
    vec3 col;
    vec2 baseUV = srcRect.xy + uv * srcRect.zw;
    vec2 offUV  = offset * srcRect.zw;

    col.r = texture(source, clamp(baseUV + offUV * (1.0 - chroma), 0.001, 0.999)).r;
    col.g = texture(source, clamp(baseUV + offUV,                  0.001, 0.999)).g;
    col.b = texture(source, clamp(baseUV + offUV * (1.0 + chroma), 0.001, 0.999)).b;

    // ---- Glass body ----
    // Slightly darkened and tinted. Real glass is not neutral — it takes a
    // little light out and colours what is left.
    col *= (1.0 - dim);
    col = mix(col, tintColor.rgb, tintColor.a);

    // ---- Fresnel rim ----
    // Glancing angles reflect more, which at a rim means the edge is lit. This
    // is the single most legible part of the effect and the main thing that was
    // missing from the gradient version of the tiles.
    float rim = smoothstep(0.45, 1.0, edgeProximity);
    col += tintColor.rgb * rim * fresnel;

    // ---- Specular ----
    // One soft highlight from the upper left, so every tile is lit by the same
    // imaginary light and they read as a set rather than as individual objects.
    vec2 lightDir = normalize(vec2(-0.55, -0.8));
    float facing = max(0.0, dot(inward, -lightDir));
    col += vec3(1.0, 0.97, 0.92) * pow(facing, 3.0) * rim * specular;

    fragColor = vec4(col, 1.0) * coverage * qt_Opacity;
}
