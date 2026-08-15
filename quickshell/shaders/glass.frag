#version 440

// glass.frag — real glass material for elements drawn INSIDE the shell's own surfaces.
//
// ---- Why this exists ----
// hyprglass works per Wayland SURFACE. In-surface elements (content tiles,
// selector icons, util widgets) share a single layer surface with the grid,
// so the compositor sees a single surface and cannot glass them individually.
// This shader implements hyprglass's exact thick-glass refraction model inside Quickshell.
//
// ---- Refraction Model (hyprglass port) ----
// 1. Superellipse (lpNorm) rounded-box SDF for squircle corners.
// 2. Exponential edge proximity: exp(sdf / bezelWidth) concentrated at the rim.
// 3. Chromatic aberration as a single offset scaled per channel (blue refracts furthest).
// 4. Center dome lens fading near the edges so it doesn't fight edge refraction.
// 5. Specular highlight + Fresnel rim glow + dimming + tint overlay.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // Where this element sits in the backdrop texture, normalised: xy = origin, zw = size.
    vec4 srcRect;

    // rgb = tint color, a = tint alpha / strength.
    vec4 tintColor;

    float aspect;          // width / height of the element
    float cornerRadius;    // fraction of the element's smaller dimension
    float refraction;      // edge refraction strength
    float chroma;          // chromatic aberration
    float lens;            // centre dome magnification
    float edgeThickness;   // bezel width, fraction of the smaller dimension
    float fresnel;         // lit rim
    float specular;        // specular highlight
    float dim;             // background darkening
};

layout(binding = 1) uniform sampler2D source;

// hyprglass's superellipse norm. p = 4.0 gives the squircle corner.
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

    // Aspect-corrected coordinate space centered at (0, 0)
    vec2 p = (uv - 0.5) * vec2(aspect, 1.0);
    vec2 halfSize = vec2(aspect, 1.0) * 0.5;

    float minDim = min(aspect, 1.0);
    float sdf = roundedBoxSDF(p, halfSize, cornerRadius * minDim);

    // Discard outside the element boundary
    if (sdf > 0.004) discard;

    // Antialiased edge coverage using screen-space derivatives
    float aa = fwidth(sdf) * 1.2;
    float coverage = 1.0 - smoothstep(-aa, aa, sdf);
    if (coverage <= 0.0) discard;

    // Edge proximity: 1.0 at rim, decaying exponentially inward
    float bezel = max(edgeThickness * minDim, 0.0005);
    float edgeProximity = exp(sdf / bezel);

    // Direction toward center
    float lenP = length(p);
    vec2 inward = lenP > 0.0005 ? -p / lenP : vec2(0.0);

    // Combined refraction offset
    vec2 offset = inward * edgeProximity * refraction;

    // Center dome lens (magnification in flat interior, faded near rim)
    float domeFalloff = 1.0 - smoothstep(0.15, 0.55, lenP);
    offset -= p * lens * domeFalloff;

    // Map offset into source texture (backdrop) space
    vec2 baseUV = srcRect.xy + uv * srcRect.zw;
    vec2 offUV  = offset * srcRect.zw;

    // Sample source texture with per-channel chromatic aberration
    vec3 col;
    col.r = texture(source, clamp(baseUV + offUV * (1.0 - chroma), 0.001, 0.999)).r;
    col.g = texture(source, clamp(baseUV + offUV,                  0.001, 0.999)).g;
    col.b = texture(source, clamp(baseUV + offUV * (1.0 + chroma), 0.001, 0.999)).b;

    // Glass body dimming and tint
    col *= (1.0 - dim);
    col = mix(col, tintColor.rgb, tintColor.a);

    // Fresnel rim glow
    float rim = smoothstep(0.45, 1.0, edgeProximity);
    col += tintColor.rgb * rim * fresnel;

    // Top-left specular highlight
    vec2 lightDir = normalize(vec2(-0.55, -0.8));
    float facing = max(0.0, dot(inward, -lightDir));
    col += vec3(1.0, 0.97, 0.92) * pow(facing, 3.0) * rim * specular;

    fragColor = vec4(col, 1.0) * coverage * qt_Opacity;
}
