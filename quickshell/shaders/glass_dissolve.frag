#version 440

// glass_dissolve.frag — the workspace page transition.
//
// CLAUDE.md specifies this exactly: "the current workspace distorts as if being
// seen through increasingly thick, refractive glass — warping, bending, losing
// clarity... the new workspace materialises in reverse... prismatic refraction
// colors (orange, purple) flicker across the glass surface".
//
// ---- Why this is a shader and not an opacity animation ----
// A fade between pages is a dissolve, not glass. What makes something read as
// glass is that the image behind it BENDS and its colour channels SEPARATE —
// neither of which any combination of opacity, scale and blur can fake. This is
// also the one place a QML shader is right rather than hyprglass: hyprglass
// works per Wayland SURFACE, and both pages live inside the same surface, so
// the compositor cannot see a transition here at all.
//
// ---- The phase curve ----
// phase runs 0 -> 1 across the whole transition and `amp` is sin(phase * PI),
// so distortion starts at zero, peaks exactly halfway, and returns to zero.
// The page content is swapped at that peak, under maximum warp and zero alpha,
// which is what hides the swap. Both halves therefore share one shader and one
// uniform — there is no separate "out" and "in" effect to keep in sync.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // 0 = page fully settled, 0.5 = peak distortion (content swaps here), 1 = settled again.
    float phase;

    // Direction of travel, -1 or +1, from which way the user moved along the
    // bar. The warp leans this way so the transition has a direction rather
    // than being a symmetrical pulse — moving right should feel like moving
    // right.
    float direction;

    // Item aspect (width / height). Without it the radial terms below are
    // ellipses on a 16:9 surface instead of circles.
    float aspect;
};

layout(binding = 1) uniform sampler2D source;

const float PI = 3.14159265;

void main() {
    vec2 uv = qt_TexCoord0;

    // Bell curve: zero at both ends, one in the middle. Everything below scales
    // off this, so the effect cannot leave residue behind when it finishes.
    float amp = sin(clamp(phase, 0.0, 1.0) * PI);

    // Aspect-corrected vector from centre, for the radial parts.
    vec2 centred = (uv - 0.5) * vec2(aspect, 1.0);
    float dist = length(centred);

    // ---- 1. Lens ----
    // Thick glass magnifies at its centre and pinches at its edge. Pushing UVs
    // toward the centre by a distance-weighted amount is that barrel term.
    float lens = 1.0 - amp * 0.16 * (1.0 - dist * 0.55);
    vec2 warped = 0.5 + (uv - 0.5) * lens;

    // ---- 2. Ripple ----
    // Heat-shimmer through an uneven surface. Two waves at different
    // frequencies on each axis, so it reads as an irregular pour of glass
    // rather than a regular sine grid. Deliberately low amplitude — the lens
    // does the heavy lifting and too much ripple looks like a water effect.
    float w = amp * 0.022;
    warped.x += w * sin(uv.y * 14.0 + phase * 9.0);
    warped.y += w * cos(uv.x * 11.0 - phase * 7.0);

    // ---- 3. Directional lean ----
    // Slides the whole warped field along the axis of travel, strongest at the
    // peak, so left and right feel different from each other.
    warped.x += direction * amp * 0.045;

    // ---- 4. Chromatic aberration ----
    // The prism. Each channel is sampled at a slightly different radius, which
    // is what actually produces the orange/violet fringing the spec asks for
    // instead of a coloured overlay pretending to be refraction. Splitting
    // ALONG the radius (rather than a fixed offset) keeps the fringes pointing
    // outward from the centre, the way real edge dispersion behaves.
    vec2 radial = dist > 0.0001 ? centred / dist : vec2(0.0);
    vec2 split = radial * amp * 0.030 * (0.35 + dist);

    float r = texture(source, clamp(warped + split, 0.0, 1.0)).r;
    float g = texture(source, clamp(warped, 0.0, 1.0)).g;
    float b = texture(source, clamp(warped - split, 0.0, 1.0)).b;

    // Alpha is taken from the UNSPLIT sample. Averaging the three samples'
    // alpha instead leaves a coloured ghost outside the tile's real silhouette,
    // because the offset samples pick up alpha where the tile is not.
    float a = texture(source, clamp(warped, 0.0, 1.0)).a;

    // ---- 5. Fade through the peak ----
    // Reaches zero exactly at phase 0.5, which is the frame the content swaps
    // on. Squared so the page holds its presence longer and then leaves quickly
    // — a linear fade reads as sluggish at this duration.
    float visibility = 1.0 - amp * amp;

    fragColor = vec4(r, g, b, a) * visibility * qt_Opacity;
}
