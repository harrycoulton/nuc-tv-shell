#version 440

// glass_dissolve.frag — the workspace page transition.
//
// CLAUDE.md: "the current workspace distorts as if being seen through
// increasingly thick, refractive glass — warping, bending, losing clarity...
// the new workspace materialises in reverse", and elsewhere "transitions are
// water ripples, not slides".
//
// ---- Why a shader, and why HERE rather than hyprglass ----
// hyprglass works per Wayland SURFACE. Both pages live inside the same surface
// (nuc-tv-shell-grid), so the compositor cannot see a page change at all —
// there is no second surface for it to transition between. Same reason
// Hyprland's `workspaces` animation leaf does nothing here: it moves windows,
// and tiles are not windows.
//
// ---- The refraction model is hyprglass's own ----
// Ported from the GLSL embedded in hyprglass.so (extracted with `strings`,
// since hyprpm builds in an ephemeral dir and deletes the source). Using the
// plugin's model rather than an invented one means the transition refracts the
// same way the static glass around it does, instead of being a different
// effect that happens to also be shiny. The three parts taken from it:
//
//   1. edgeProximity = exp(sdf / bezelWidth) — refraction concentrated at the
//      rim with exponential falloff inward, rather than a linear ramp.
//   2. Chromatic aberration as a PER-CHANNEL SCALE OF ONE OFFSET
//      (blue refracts furthest), not three independent samples. This is what
//      makes fringes hug the geometry instead of smearing radially.
//   3. A centre dome lens that fades out near the rim so it does not fight
//      the edge refraction.
//
// What is added here is the thing hyprglass has no reason to have: a ripple
// that travels outward through the slab over the life of the transition.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // 0 = settled, 0.5 = peak distortion (the page content swaps here), 1 = settled.
    float phase;

    // -1 or +1, which way along the bar the user moved. The slab leans with it.
    float direction;

    // width / height. Without it every radial term is an ellipse on a 16:9 surface.
    float aspect;
};

layout(binding = 1) uniform sampler2D source;

const float PI = 3.14159265;

// Rounded-box SDF, hyprglass's lpNorm form. Negative inside, 0 at the edge.
// Units are aspect-corrected so the corners are actually round.
float roundedBoxSDF(vec2 p, vec2 halfSize, float r) {
    vec2 q = abs(p) - halfSize + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, vec2(0.0))) - r;
}

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(phase, 0.0, 1.0);

    // Bell curve: 0 at both ends, 1 in the middle. Everything scales off this,
    // so the effect physically cannot leave residue once it finishes.
    float amp = sin(p * PI);

    // Aspect-corrected space centred on the surface.
    vec2 centred = (uv - 0.5) * vec2(aspect, 1.0);
    float dist = length(centred);
    vec2 outward = dist > 0.0001 ? centred / dist : vec2(0.0);

    // ---- The slab ----
    // The page is treated as one thick pane of glass that grows a bezel as the
    // transition peaks. Below `bezel` the rim is a hairline; at the peak it is
    // a wide bevel, which is what makes the page read as becoming glass rather
    // than as being filtered.
    vec2 halfSize = vec2(aspect, 1.0) * 0.5;
    float sdf = roundedBoxSDF(centred, halfSize, 0.16);
    float bezel = mix(0.02, 0.30, amp);
    float edgeProximity = exp(sdf / bezel);   // 1 at the rim, decaying inward

    // ---- Ripple ----
    // Concentric rings travelling outward from the centre, driven by phase so
    // they actually MOVE across the transition instead of sitting still and
    // fading. exp(-dist) keeps them strongest near the middle, like a dropped
    // stone rather than a uniform grid, and the second, slower wave stops the
    // rings from reading as a regular sine pattern.
    float ring  = sin(dist * 26.0 - p * 22.0) * exp(-dist * 1.6);
    float swell = sin(dist * 9.0  - p * 8.0)  * 0.45;
    float ripple = (ring + swell) * amp;

    // ---- Caustics ----
    // A pure UV warp is nearly INVISIBLE on this page, and that is not a tuning
    // problem — it is geometric. Distortion is only perceptible where there is
    // detail to distort, and most of this surface is flat near-black with a few
    // small tiles on it, so the wave passes over dead pixels and does nothing.
    //
    // Real water does not just bend light, it CONCENTRATES it — the bright lines
    // on the floor of a pool are the wave crests focusing. Adding that back as a
    // luminous band riding the crest is what makes the ripple legible on a dark
    // ground, and it is physically the right addition rather than a cheat.
    float crest = max(0.0, ring);
    float caustic = pow(crest, 2.5) * amp;

    // ---- One combined refraction offset ----
    // Everything that bends light contributes to a single offset, which is then
    // scaled per channel below. Keeping it as ONE vector is what makes the
    // chromatic fringing look like dispersion through a shape rather than three
    // differently-warped copies of the page.
    vec2 offset = vec2(0.0);

    // Rim refraction, pulling inward — hyprglass's edge term.
    offset -= outward * edgeProximity * amp * 0.075;

    // The ripple, along the radius.
    offset += outward * ripple * 0.055;

    // Centre dome: magnifies the flat interior, faded out near the rim so it
    // does not fight the edge refraction. This is what gives the slab apparent
    // THICKNESS instead of looking like a decal.
    float domeFalloff = 1.0 - smoothstep(0.25, 0.95, dist);
    offset -= centred * amp * 0.13 * domeFalloff;

    // Directional lean, so moving right feels different from moving left.
    offset.x += direction * amp * 0.05;

    // ---- Chromatic aberration ----
    // Per-channel scale of that one offset. Blue refracts furthest, red least —
    // the ordering is what makes the fringes read as a prism rather than as a
    // colour-shifted ghost.
    const float spread = 0.42;
    vec3 col;
    col.r = texture(source, clamp(uv + offset * (1.0 - spread), 0.0, 1.0)).r;
    col.g = texture(source, clamp(uv + offset,                  0.0, 1.0)).g;
    col.b = texture(source, clamp(uv + offset * (1.0 + spread), 0.0, 1.0)).b;

    // Alpha from the UNSPLIT sample. Averaging the three leaves a coloured
    // ghost outside the tiles' real silhouette, because the offset samples pick
    // up alpha from where the tile is not.
    float a = texture(source, clamp(uv + offset, 0.0, 1.0)).a;

    // ---- Specular rim ----
    // A lit edge that only exists while the glass does. Without it the slab has
    // no surface — it is the highlight that tells the eye there is something
    // physical there rather than a warped image.
    float rim = smoothstep(0.55, 1.0, edgeProximity) * amp;

    // Warm bone, matching hyprglass's tint so the shader's glass and the
    // compositor's glass are the same colour of light.
    const vec3 glassLight = vec3(0.83, 0.77, 0.66);

    col += glassLight * rim * 0.30 * a;

    // The crest, drawn ON TOP of the page rather than multiplied into it, so it
    // is visible over the flat black areas as well as over the tiles. This is
    // the part you actually see travelling outward.
    col += glassLight * caustic * 0.55;

    // ---- Fade through the peak ----
    // Reaches exactly zero at phase 0.5, the frame the content swaps on, which
    // is what hides the swap. Squared so the page holds its presence and then
    // leaves quickly; linear reads as sluggish over 190ms.
    float visibility = 1.0 - amp * amp;

    // Alpha carries the caustic too, otherwise the crest is invisible wherever
    // the page is transparent — which is most of it, and exactly where the wave
    // most needs to be seen.
    float outA = clamp(a + caustic * 0.5, 0.0, 1.0);

    fragColor = vec4(col, outA) * visibility * qt_Opacity;
}
