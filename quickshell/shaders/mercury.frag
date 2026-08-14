#version 440

// mercury.frag — the selection highlight.
//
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
    vec2 resolution;
    float smoothK;
    float bodyAlpha;
};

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

void main() {
    vec2 p = qt_TexCoord0 * resolution;

    float d0 = blobField(p, body0, 0.0);
    float d1 = blobField(p, body1, 2.1);
    float d2 = blobField(p, body2, 4.3);

    float d = smin(smin(d0, d1, smoothK), d2, smoothK);

    // ~1.5px of analytic antialiasing. Without this the blob edge crawls
    // badly while the springs are moving, which is exactly when it is most
    // visible.
    float coverage = smoothstep(1.5, -1.5, d);

    fragColor = vec4(tint.rgb, 1.0) * tint.a * coverage * bodyAlpha * qt_Opacity;
}
