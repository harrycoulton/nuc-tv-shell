#version 440

// mercury.frag — the selection highlight, as liquid GLASS.
//
// ---- The shape ----
// The mockup gets its "gooey" look from an SVG filter: blur the three bodies
// with sigma 26-34, then slam the alpha through a steep colour matrix so the
// soft overlap snaps back to a hard edge. That is two full-screen passes and a
// lot of texture bandwidth for something the Iris 640 would rather not pay for.
//
// The handoff doc calls out the cheaper, better equivalent, and this is it: a
// signed-distance smooth-union (smin) of the three bodies, evaluated once per
// pixel with no intermediate buffers. k ~= 0.35 * bodyRadius reproduces the
// same pinch as the blur+threshold pair.
//
// Bodies arrive already integrated by Mercury.qml — this shader does no
// physics, it only draws the union of wherever the springs currently are.
//
// ---- The material (2026-08-15) ----
// This used to fill that union with a flat tint. It read as a coloured smudge
// sliding around under the icons: the right MOTION with none of the substance,
// which is why the handoff between the bar and the tiles never looked like the
// reference. It is now the same thick-glass material as liquid_glass.frag —
// same order, same pixel-space refraction, same additive milky lift — with the
// metaball SDF standing in for that shader's rounded box.
//
// Two things follow from using an SDF rather than a rectangle, and they are the
// whole reason this looks like water:
//
//   - The refraction direction comes from the FIELD's outward normal, not from
//     "toward the centre of a box". So while two bodies are merging, the
//     bridge between them refracts along the bridge's own curvature. That is
//     the moment that reads as two droplets pulling into one.
//   - The bezel is measured from the union's edge, so the rim travels around
//     the merged silhouette instead of around either body.
//
// It has no time input, exactly like liquid_glass.frag. Everything moving here
// is geometry: the springs move the bodies, the material is static.
//
// ---- Cost ----
// This item is usually much larger than the blob inside it (the grid's mercury
// spans the whole screen), so the expensive part is gated behind an early-out
// on the SDF. Only pixels within ~1.5px of the union pay for the glass.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // xy = centre in item-local pixels, zw = radii (x, y) in pixels.
    vec4 body0;
    vec4 body1;
    vec4 body2;

    vec4 tint;

    // Where this item sits in the shared blurred-backdrop texture, normalised:
    // xy = origin, zw = size. Same convention as liquid_glass.frag.
    vec4 srcRect;

    vec2 resolution;
    float smoothK;
    float bodyAlpha;

    // Material. Named to match liquid_glass.frag so the two can be retuned
    // against each other.
    float edgeThickness;        // bezel width as a fraction of the body radius
    float refractionStrength;
    float chromaticAberration;
    float fresnelStrength;
    float specularStrength;
    float adaptiveBoost;        // additive lift; our backdrop is near-black
    float hasSource;            // 0 = nothing bound, fall back to a flat body
};

layout(binding = 1) uniform sampler2D source;

vec3 sampleBlurred(vec2 wuv) {
    vec2 tuv = srcRect.xy + wuv * srcRect.zw;
    return texture(source, clamp(tuv, 0.001, 0.999)).rgb;
}

// Polynomial smooth minimum. The -k*h*(1-h) term is what creates the bridge:
// where two fields are within k of each other the union bulges outward instead
// of creasing, so the group reads as one body stretching rather than as two
// circles overlapping.
float smin(float a, float b, float k) {
    float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
    return mix(b, a, h) - k * h * (1.0 - h);
}

// An ellipse, wobbled by a low-frequency angular term.
//
// The mockup gives each body a DIFFERENT css border-radius blob (index offset
// 4 between bodies), and says outright that this is what stops the bridge
// reading as two circles. Reproducing the exact 8-value blob per body in a
// shader is not worth it; two sine harmonics with a per-body phase give the
// same "each body is its own irregular shape" result for a handful of ALU ops.
float blobField(vec2 p, vec4 body, float phase) {
    vec2 d = p - body.xy;
    vec2 r = max(body.zw, vec2(0.0001));

    float ang = atan(d.y, d.x);
    float wobble = 1.0
        + 0.060 * sin(2.0 * ang + phase)
        + 0.038 * sin(3.0 * ang - phase * 1.7);

    vec2 rr = r * wobble;

    // Normalised radial distance, rescaled back into pixels so smin's k is in
    // pixel units and stays consistent as the bodies change size.
    return (length(d / rr) - 1.0) * min(rr.x, rr.y);
}

// Outward normal of the union, without a single extra field evaluation.
//
// A central-difference gradient would need four more evaluations of all three
// blobs — twelve atan() calls per pixel — and this is a per-pixel shader that
// can cover the whole screen. Instead the three radial directions are blended
// by how strongly each body contributes to the union at this point, which is
// exactly what smin is already weighting. Away from a merge it reduces to
// "straight out from the nearest body"; inside a bridge it leans between the
// two, which is the case that matters.
vec2 outwardNormal(vec2 p, float d0, float d1, float d2) {
    float w0 = exp(-d0 / max(smoothK, 0.001));
    float w1 = exp(-d1 / max(smoothK, 0.001));
    float w2 = exp(-d2 / max(smoothK, 0.001));
    float wsum = w0 + w1 + w2;
    if (wsum < 1e-6) return vec2(0.0);

    vec2 v = (w0 * (p - body0.xy) + w1 * (p - body1.xy) + w2 * (p - body2.xy)) / wsum;
    float len = length(v);
    return len > 0.001 ? v / len : vec2(0.0);
}

void main() {
    vec2 p = qt_TexCoord0 * resolution;

    float d0 = blobField(p, body0, 0.0);
    float d1 = blobField(p, body1, 2.1);
    float d2 = blobField(p, body2, 4.3);

    float d = smin(smin(d0, d1, smoothK), d2, smoothK);

    // Early-out. The item is typically far bigger than the blob, and
    // everything below this line is the expensive half of the shader.
    if (d > 1.5) {
        fragColor = vec4(0.0);
        return;
    }

    // ~1.5px of analytic antialiasing. Without this the blob edge crawls
    // badly while the springs are moving, which is exactly when it is most
    // visible.
    float coverage = smoothstep(1.5, -1.5, d);
    float alpha = coverage * bodyAlpha * qt_Opacity;
    if (alpha < 0.002) {
        fragColor = vec4(0.0);
        return;
    }

    // Nothing bound to refract: keep the old flat body rather than drawing a
    // hole. Refraction of a uniform field is invisible anyway.
    if (hasSource < 0.5) {
        fragColor = vec4(tint.rgb, 1.0) * tint.a * alpha;
        return;
    }

    // Bezel width, measured against the SMALLEST body radius on screen so a
    // droplet keeps its proportions as the selection grows and shrinks. Same
    // reasoning as liquid_glass.frag's minDim: a fraction of the element, never
    // an absolute pixel count.
    float bodyMin = max(min(min(body0.z, body0.w),
                        min(min(body1.z, body1.w),
                            min(body2.z, body2.w))), 1.0);
    float bezelPx = max(edgeThickness * bodyMin, 0.5);

    // 1.0 at the boundary, exponential decay inward — concentrated at the rim,
    // not a linear ramp.
    float edgeProximity = exp(d / bezelPx);

    // Refraction magnitude in PIXELS, then divided by the item size. This is
    // the part that was got wrong on the selector icons once already: a raw
    // scalar over-refracts a small body until it is all fringe and no body,
    // whereas in pixel space a 90px droplet and a 400px one refract
    // proportionally, for free.
    vec2 inward = -outwardNormal(p, d0, d1, d2);
    float refractionPx = refractionStrength * 50.0;
    vec2 baseOffset = inward * edgeProximity * refractionPx / resolution;

    // One offset scaled per channel — blue refracts furthest — rather than
    // three independently warped samples, so the fringe hugs the silhouette.
    vec2 uv = qt_TexCoord0;
    vec3 color;
    if (chromaticAberration > 0.001 && edgeProximity > 0.01) {
        float spread = chromaticAberration * 0.35;
        color.r = sampleBlurred(uv + baseOffset * (1.0 - spread)).r;
        color.g = sampleBlurred(uv + baseOffset).g;
        color.b = sampleBlurred(uv + baseOffset * (1.0 + spread)).b;
    } else {
        color = sampleBlurred(uv + baseOffset);
    }

    // Additive lift, because a multiplicative one cannot brighten near-black
    // and this shell's background is #070807. This is what makes the droplet
    // legible as a body at all rather than as a slightly warped patch of dark.
    float lum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float lumCurve = smoothstep(0.25, 0.55, lum);
    color += vec3(adaptiveBoost * (1.0 - lumCurve));

    // Tint — the water's own colour, kept light so the refraction shows.
    color = mix(color, tint.rgb, tint.a);

    // Self-lit layers. These do not depend on the backdrop, so on a flat
    // region of background they are the only thing that survives, and they are
    // what carries the droplet over near-black.
    //
    // ---- Why these are NOT liquid_glass.frag's edgeProximity^2 ----
    // Squaring it concentrates the light into the last couple of pixels before
    // the boundary. On a still, hard-edged element that is a crisp lit rim and
    // it is right. On this it drew a hard bright circle that read as a FOCUS
    // RING sitting on top of the droplet rather than as light on water — the
    // user called it on sight. A gentler exponent spreads the same light across
    // the whole bezel, which is what a meniscus actually looks like.
    if (fresnelStrength > 0.001) {
        color += vec3(1.0) * (pow(edgeProximity, 1.35) * fresnelStrength * 0.12);
    }
    if (specularStrength > 0.001) {
        float topBias = pow(max(1.0 - uv.y, 0.0), 2.0);
        color += vec3(1.0, 0.99, 0.97)
               * (topBias * pow(edgeProximity, 1.5) * specularStrength * 0.07);
    }

    // Qt Quick composites premultiplied.
    fragColor = vec4(color * alpha, alpha);
}
