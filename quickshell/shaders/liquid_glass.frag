#version 440

// liquid_glass.frag — hyprglass's thick-glass model, inside our own surface.
//
// ============================================================================
// WHY THIS EXISTS
// ============================================================================
// hyprglass works per Wayland SURFACE. The selector icons, the content tiles
// and the util-menu rows are all drawn inside ONE surface, so the compositor
// sees a single rectangle and can never glass them individually. No amount of
// hyprglass config reaches them. This does inside Quickshell what hyprglass
// does outside it, using hyprglass's own model so that a tile and a terminal
// window refract identically instead of being two different effects that both
// happen to be shiny.
//
// Ported from the GLSL embedded in hyprglass.so. hyprpm builds in an ephemeral
// /run/user/1000/hyprpm/ and deletes the source, so the binary is the only copy
// on this machine:
//
//   strings /var/cache/hyprpm/camelandpigeon/HyprGlass/hyprglass.so \
//     | sed -n '/Thick-glass refraction model/,/^}/p'
//
// ============================================================================
// THE THING TO UNDERSTAND: THIS SHADER HAS NO TIME INPUT
// ============================================================================
// It is a static MATERIAL, not an animation. The "dissolve in / dissolve out"
// in the reference clip is not a shader phase — it is this static material
// rendered over a rectangle whose GEOMETRY is animating. As the rect grows or
// shrinks, the rim (with its exponential refraction and chromatic fringing)
// sweeps across the content behind it. That sweep IS the effect.
//
// An earlier implementation drove a `dissolvePhase` uniform through a
// time-based wipe. That is the wrong mechanism and it never looked right.
// Animate the element's size, position and `glassOpacity`. Never add a phase.
//
// ============================================================================
// THE MODEL, IN ORDER
// ============================================================================
//   1. Superellipse (lpNorm) rounded-box SDF — where the squircle corner comes
//      from, rather than a circular one.
//   2. edgeProximity = exp(sdf / bezelWidthPx) — refraction concentrated at the
//      rim with exponential falloff inward. Not a linear ramp.
//   3. Edge refraction: sample offset toward the centre, magnitude in PIXELS
//      then divided by size. Getting this wrong is what broke the effect on the
//      selector icons before — a raw scalar over-refracts a small element until
//      it is all fringe and no body. In pixel space a 90px bubble and a 1300px
//      page refract proportionally, for free.
//   4. Chromatic aberration as a per-channel SCALE OF ONE OFFSET (blue refracts
//      furthest) — NOT three independently warped samples. This is why its
//      fringes hug the geometry instead of smearing.
//   5. Centre dome lens, faded out near the rim so it does not fight the edge
//      refraction. This is what reads as THICKNESS rather than as a filter.
//   6. Adaptive tone mapping. `adaptiveBoost` is an ADDITIVE lift, because a
//      multiplicative one cannot brighten near-black content — and our desktop
//      is #0A0A0A. This is the "milky lift" in the reference clip and it is the
//      layer that makes glass legible over a dark background at all.
//   7. Tint overlay.
//   8. Fresnel rim glow + top specular.
//   9. Inner shadow along the bottom rim.
//
// Layers 8 and 9 add their own light and do NOT depend on what is behind the
// element. On a nearly uniform backdrop they are the only layers that survive,
// so they carry the effect on small elements. Refraction of a flat field is
// invisible no matter how strong you make it.

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    // Where this element sits in the shared blurred-backdrop texture,
    // normalised: xy = origin, zw = size. Passed in rather than derived,
    // because the owner knows its own layout analytically and mapToItem()
    // would not track a focus lift/scale transform.
    vec4 srcRect;

    // rgb = tint colour, a = tint strength.
    vec4 tintColor;

    // Element size in PIXELS. Everything scale-dependent keys off this.
    vec2 fullSize;

    float radius;               // corner radius, pixels
    float roundingPower;        // lpNorm exponent; 4.0 = squircle, 2.0 = circular
    float edgeThickness;        // bezel width as a fraction of the smaller side
    float refractionStrength;   // edge refraction
    float chromaticAberration;  // spectral fringe spread
    float lensDistortion;       // centre dome magnification
    float fresnelStrength;      // lit rim
    float specularStrength;     // top highlight
    float glassOpacity;         // material presence — animate THIS, not a phase

    float brightness;
    float contrast;
    float saturation;
    float vibrancy;
    float vibrancyDarkness;
    float adaptiveDim;          // multiplicative — darkens bright regions
    float adaptiveBoost;        // additive — lifts near-black regions
};

// The shared, already-blurred backdrop. Sampling anything sharp here gives a
// warped mirror instead of frost — see blur.frag.
layout(binding = 1) uniform sampler2D source;

// ----------------------------------------------------------------------------
// Element UV -> shared backdrop texture UV
// ----------------------------------------------------------------------------
vec3 sampleBlurred(vec2 wuv) {
    vec2 tuv = srcRect.xy + wuv * srcRect.zw;
    return texture(source, clamp(tuv, 0.001, 0.999)).rgb;
}

// ----------------------------------------------------------------------------
// SDF — superellipse rounded box, in pixel space
// ----------------------------------------------------------------------------
float lpNorm(vec2 v, float p) {
    return pow(pow(abs(v.x), p) + pow(abs(v.y), p), 1.0 / p);
}

float roundedBoxSDF(vec2 uv, float r) {
    vec2 p = (uv - 0.5) * fullSize;
    vec2 halfSize = fullSize * 0.5;
    float clampedR = min(r, min(halfSize.x, halfSize.y));
    vec2 q = abs(p) - halfSize + clampedR;
    return min(max(q.x, q.y), 0.0)
         + lpNorm(max(q, vec2(0.0)), max(roundingPower, 2.0))
         - clampedR;
}

// Direction toward the element centre, in pixel space. Smooth everywhere, no
// SDF gradient needed: on straight edges the perpendicular distance dominates
// so this is ~edge-normal, and at corners it follows the diagonal naturally.
vec2 refractionDir(vec2 uv) {
    vec2 toCenterPx = (vec2(0.5) - uv) * fullSize;
    float len = length(toCenterPx);
    return len > 0.1 ? toCenterPx / len : vec2(0.0);
}

void main() {
    vec2 uv = qt_TexCoord0;

    float cornerSdf = roundedBoxSDF(uv, radius);
    if (cornerSdf > 0.0) discard;

    // Pixel-space AA band, so corners stay clean at any element size.
    float cornerAlpha = 1.0 - smoothstep(-1.5, 0.5, cornerSdf);
    if (cornerAlpha < 0.001) discard;

    float minDim = min(fullSize.x, fullSize.y);
    float bezelWidthPx = max(edgeThickness * minDim, 0.5);

    // ---- 2. Edge proximity: 1.0 at the boundary, exponential decay inward ----
    float edgeProximity = exp(cornerSdf / bezelWidthPx);
    vec2 inwardDir = refractionDir(uv);

    // ---- 3. Edge refraction, magnitude in pixels ----
    float refractionPx = refractionStrength * 50.0;
    float refractionMag = edgeProximity * refractionPx;
    vec2 baseOffset = inwardDir * refractionMag / fullSize;

    // ---- 4. Chromatic aberration: one offset, scaled per channel ----
    float chromaSpread = chromaticAberration * 0.35;
    vec2 offsetR = baseOffset * (1.0 - chromaSpread);
    vec2 offsetG = baseOffset;
    vec2 offsetB = baseOffset * (1.0 + chromaSpread);

    // ---- 5. Centre dome lens, faded out near the rim ----
    vec2 domeUV = vec2(0.0);
    if (lensDistortion > 0.001) {
        vec2 c = (uv - 0.5) * 2.0;
        vec2 dGrad = vec2(
            -4.0 * c.x * (1.0 - c.y * c.y),
            -4.0 * c.y * (1.0 - c.x * c.x)
        );
        float lensMaxPx = lensDistortion * minDim * 0.006;
        float lensFade = 1.0 - edgeProximity;
        domeUV = dGrad * lensMaxPx * lensFade / fullSize;
    }

    // ---- Sample ----
    vec3 color;
    if (chromaticAberration > 0.001 && edgeProximity > 0.01) {
        color.r = sampleBlurred(uv + offsetR + domeUV).r;
        color.g = sampleBlurred(uv + offsetG + domeUV).g;
        color.b = sampleBlurred(uv + offsetB + domeUV).b;
    } else {
        color = sampleBlurred(uv + offsetG + domeUV);
    }

    // ---- 6. Adaptive tone mapping ----
    float blurredLum = dot(color, vec3(0.2126, 0.7152, 0.0722));

    color = mix(vec3(blurredLum), color, saturation);

    // Tight range: the blur compresses luminance into roughly 0.25..0.55, and
    // remapping that to the full [0,1] is what gives visible per-region
    // differentiation instead of one flat sheet of grey.
    float lumCurve = smoothstep(0.25, 0.55, blurredLum);

    color *= brightness * (1.0 - adaptiveDim * lumCurve);
    color += vec3(adaptiveBoost * (1.0 - lumCurve) * 0.5);
    color = mix(vec3(0.5), color, contrast);

    float currentLum = dot(color, vec3(0.2126, 0.7152, 0.0722));
    float sat = max(color.r, max(color.g, color.b))
              - min(color.r, min(color.g, color.b));
    float darkFactor = 1.0 - vibrancyDarkness * (1.0 - blurredLum);
    color = mix(vec3(currentLum), color, 1.0 + vibrancy * sat * darkFactor);

    // ---- 7. Tint ----
    color = mix(color, tintColor.rgb, tintColor.a);

    // ---- 8. Fresnel rim + top specular (backdrop-independent) ----
    if (fresnelStrength > 0.001) {
        float fresnel = edgeProximity * edgeProximity * fresnelStrength * 0.15;
        color += vec3(1.0) * fresnel;
    }

    if (specularStrength > 0.001) {
        float topBias = pow(max(1.0 - uv.y, 0.0), 2.0);
        float spec = topBias * edgeProximity * edgeProximity * specularStrength * 0.08;
        color += vec3(1.0, 0.99, 0.97) * spec;
    }

    // ---- 9. Inner shadow along the bottom rim ----
    {
        float bottomBias = pow(uv.y, 2.0);
        float shadow = bottomBias * edgeProximity * edgeProximity * 0.06;
        color *= 1.0 - shadow;
    }

    // Qt Quick composites premultiplied. Without premultiplying, a fading
    // element keeps its full RGB contribution and washes out as it goes.
    float glassA = glassOpacity * cornerAlpha * qt_Opacity;
    fragColor = vec4(color * glassA, glassA);
}
