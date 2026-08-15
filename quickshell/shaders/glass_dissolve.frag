#version 440

// glass_dissolve.frag — the page transition: a frosted glass pane wiping across.
//
// ---- This is modelled on the reference video, frame by frame ----
// The user supplied the clip from the hyprglass "per class window opening
// shader" post (reddit itself is not fetchable from here, the mp4 was). Pulled
// apart with ffmpeg at 30fps, the effect is:
//
//   1. A WIPE. A hard-ish boundary sweeps across the window. Above it the image
//      is untouched and sharp; below it the image is frosted. It is a
//      travelling front, NOT a radial ripple from the centre.
//   2. Behind the front, heavy MILKY BLUR — the picture goes translucent-white,
//      like breathing on a window, not like a fade.
//   3. Organic WAVE distortion: hard edges behind the glass go lumpy and
//      irregular, the way they do through reeded bathroom glass.
//   4. NO chromatic aberration. It is essentially monochrome frosting. The
//      earlier version of this shader leaned hard on rainbow fringing and that
//      was simply the wrong effect — the user asked for it to go.
//
// ---- Structure ----
// p runs 0 -> 1. The front sweeps down covering the surface over the first half,
// the content swaps under full cover, then the front sweeps down again
// UNCOVERING it. So the glass comes in and then goes out, rather than pulsing
// in place.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // 0 = clear, 0.5 = fully frosted (content swaps here), 1 = clear again.
    float phase;

    // -1 or +1. Flips which way the front travels, so moving back along the bar
    // wipes the other way.
    float direction;

    // width / height, so the wave frequency does not stretch on a wide surface.
    float aspect;
};

layout(binding = 1) uniform sampler2D source;

// Frost, as a small poisson-ish disc of taps. A true gaussian would be two
// passes and another render target; on an Iris Plus 640 driving 1440p that is
// not worth it for a 520ms effect. Twelve taps on a spiral reads as frost
// because the wave offset below decorrelates them — the irregularity is doing
// as much work as the blur radius.
const vec2 TAPS[12] = vec2[12](
    vec2( 0.000,  1.000), vec2( 0.866,  0.500), vec2( 0.866, -0.500),
    vec2( 0.000, -1.000), vec2(-0.866, -0.500), vec2(-0.866,  0.500),
    vec2( 0.000,  0.500), vec2( 0.433,  0.250), vec2( 0.433, -0.250),
    vec2( 0.000, -0.500), vec2(-0.433, -0.250), vec2(-0.433,  0.250)
);

void main() {
    vec2 uv = qt_TexCoord0;
    float p = clamp(phase, 0.0, 1.0);

    // ---- The travelling front ----
    // First half: front runs 0 -> 1 and everything BEHIND it (above) is frosted.
    // Second half: front runs 0 -> 1 again, and everything behind it is CLEAR.
    // Reusing one sweep for both halves is what makes the in and the out feel
    // like the same pane of glass moving, rather than two separate effects.
    float sweep = fract(p * 2.0);
    bool covering = p < 0.5;

    // Travel axis flips with direction so left and right differ.
    float axis = direction >= 0.0 ? uv.y : 1.0 - uv.y;

    // Softness of the boundary. Not a hard line — in the reference the edge has
    // a visible band a few percent of the height where the glass is thickest.
    const float EDGE = 0.16;
    float front = smoothstep(sweep - EDGE, sweep + EDGE, axis);

    // frost: 1 where the pane covers, 0 where it does not.
    float frost = covering ? (1.0 - front) : front;

    // The leading edge itself — a narrow band riding the boundary, where the
    // glass is at its thickest and most distorting. This is the part that reads
    // as a physical pane passing over rather than a crossfade.
    float lip = (1.0 - abs(axis - sweep) / EDGE);
    lip = clamp(lip, 0.0, 1.0);
    lip *= lip;

    // ---- Reeded wave ----
    // Two frequencies so the distortion is irregular rather than a sine grid.
    // Scaled by aspect on x so the ripples stay square on a 16:9 surface.
    float w1 = sin(uv.y * 42.0 * aspect + p * 6.0);
    float w2 = sin(uv.y * 17.0 - uv.x * 9.0 + p * 3.0);
    float wave = (w1 * 0.6 + w2 * 0.4);

    // Distortion is strongest at the lip and holds a lower level across the
    // frosted area, exactly as in the reference — the ring's outline stays
    // lumpy for as long as the glass is over it.
    float distortAmount = frost * 0.006 + lip * 0.016;
    vec2 warp = vec2(wave * distortAmount, wave * distortAmount * 0.35);

    // ---- Sample ----
    // Blur radius follows the same profile as the distortion. At frost = 0 the
    // loop still runs but every tap collapses onto the same texel, so the
    // untouched part of the surface is genuinely untouched.
    float radius = (frost * 0.010 + lip * 0.012);

    vec4 acc = vec4(0.0);
    for (int i = 0; i < 12; i++) {
        vec2 o = TAPS[i] * radius * vec2(1.0 / aspect, 1.0);
        acc += texture(source, clamp(uv + warp + o, 0.0, 1.0));
    }
    vec4 col = acc / 12.0;

    // ---- Milky ----
    // Frosted glass scatters light forward, so it lifts blacks toward white
    // rather than simply blurring. Without this the effect reads as "out of
    // focus"; with it, it reads as glass. Alpha lifts too, otherwise the frost
    // is invisible over the transparent parts of the page — which is most of it.
    float milk = frost * 0.22 + lip * 0.30;
    col.rgb = mix(col.rgb, vec3(0.86, 0.82, 0.74), milk);
    col.a = clamp(col.a + milk * 0.55, 0.0, 1.0);

    // ---- Blank the swap ----
    // The content model changes at p = 0.5. Full frost hides most of that, but
    // not all, so this drops to zero in a narrow window right at the swap and is
    // 1.0 for essentially the whole rest of the transition. A wide fade here
    // would turn the whole thing back into the crossfade this replaces.
    float mid = 1.0 - abs(p - 0.5) * 2.0;
    float blank = 1.0 - pow(mid, 6.0);

    fragColor = col * blank * qt_Opacity;
}
