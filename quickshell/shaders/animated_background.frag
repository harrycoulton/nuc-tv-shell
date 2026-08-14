#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;

    vec2 uRes;
    vec2 uItemSize;
    vec2 uOffset;
    float uTime;
    float uMode;
    float uInk;
    float uPitch;
    float uGrain;
    float uDim;
    float uWarp;
};

float h21(vec2 p){ p = fract(p * vec2(127.1, 311.7)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float n2(vec2 p){ vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
  return mix(mix(h21(i), h21(i + vec2(1.0,0.0)), f.x), mix(h21(i + vec2(0.0,1.0)), h21(i + vec2(1.0,1.0)), f.x), f.y); }
float fbm3(vec2 p){ float s = 0.0, a = 0.5; for(int i = 0; i < 3; i++){ s += a * n2(p); p = p * 2.03 + vec2(1.7, 9.2); a *= 0.5; } return s; }
mat2 rot(float a){ float c = cos(a), s = sin(a); return mat2(c, -s, s, c); }
float crush(float v, float k){ return clamp((v - 0.5) * k + 0.5, 0.0, 1.0); }

float seam(vec2 p){
  float t = uTime * 0.02;
  float y1 = fract(t * 0.31) * 2.4 - 1.2, y2 = fract(t * 0.17 + 0.4) * 2.4 - 1.2;
  float s = smoothstep(0.004, 0.0, abs(p.y - y1)) + smoothstep(0.003, 0.0, abs(p.y - y2));
  float xs = smoothstep(0.0035, 0.0, abs(p.x - (fract(t * 0.23 + 0.7) * 3.0 - 1.5)));
  return clamp(s + xs * 0.7, 0.0, 1.0);
}

// ---------- tone plates (flat, 0..1) ----------
float tDrape(vec2 p){
  float t = uTime * 0.055;
  float w = fbm3(vec2(p.x * 1.15 + t, p.y * 0.34 - t * 0.28));
  float f1 = sin(p.x * 10.5 + w * 12.0 + t * 1.1);
  float f2 = sin(p.x * 24.0 - w * 5.5 - t * 0.6) * 0.5;
  float v = 0.5 + 0.5 * (f1 * 0.74 + f2);
  v = mix(v, fbm3(p * 1.9 + vec2(0.0, t * 0.7)), 0.34);
  return crush(v, 6.0);
}

float tMoire(vec2 p){
  float t = uTime * 0.30;
  p = rot(t * 0.22) * p;
  vec2 c1 = vec2(sin(t * 0.87) * 0.23, cos(t * 0.71) * 0.17);
  vec2 c2 = c1 + vec2(sin(t * 0.51) * 0.44, cos(t * 0.39) * 0.34);
  float f = 34.0 + 7.0 * sin(t * 0.55);
  float a = sin(length(p - c1) * f);
  float b = sin(length(p - c2) * f * 1.05 + t * 1.5);
  float v = 0.5 + 0.5 * (a * b * 0.88 + a * 0.18);
  return crush(v, 3.4);
}

float tPhoto(vec2 p){
  float t = uTime * 0.042;
  float a = fbm3(p * 0.95 + vec2(t * 0.6, -t * 0.4));
  float b = fbm3(p * 2.4 + vec2(-t * 0.3, t * 0.5) + a * 2.2);
  float v = a * 0.8 + b * 0.48;
  v = smoothstep(0.40, 0.60, v);
  v = crush(v, 3.6);
  return clamp(v + seam(p) * 0.9, 0.0, 1.0);
}

float tHex(vec2 p){
  float t = uTime * 0.038;
  float a = fbm3(p * 1.15 + vec2(t, t * 0.45));
  float b = fbm3(p * 2.9 - vec2(t * 0.65, 0.0) + a * 2.3);
  float v = smoothstep(0.34, 0.80, a * 0.75 + b * 0.5);
  return crush(v, 2.6) * 0.94;
}

float tWarp(vec2 p){
  float t = uTime * 0.10;
  vec2 q = p * 1.6;
  float w = fbm3(q * 0.95 + vec2(t * 0.5, -t * 0.32));
  float v = 0.5 + 0.5 * (sin(q.x * 5.4 + w * 10.0 + t * 0.9) * 0.6 + sin(q.y * 3.4 - w * 7.0 - t * 0.55) * 0.42);
  v = mix(v, fbm3(q * 2.6 + w * 2.2), 0.34);
  return crush(v, 2.5);
}

float tVortex(vec2 p){
  float t = uTime * 0.16;
  float r = length(p), a = atan(p.y, p.x);
  float n = fbm3(p * 1.5 + vec2(t * 0.35, -t * 0.2));
  float s1 = sin(r * 27.0 - a * 3.0 + t * 2.4 + n * 2.0);
  float s2 = sin(r * 23.5 + a * 5.0 - t * 1.7);
  float v = 0.5 + 0.5 * (s1 * s2 * 0.92 + n * 0.45 - 0.22);
  return crush(v, 3.0);
}

float tWeave(vec2 p){
  float t = uTime * 0.12;
  float n = fbm3(p * 1.35 + vec2(t * 0.42, t * 0.26));
  float a = sin(p.x * 11.0 + n * 8.0 + t * 1.4);
  float b = sin(p.y * 8.5 - n * 6.5 - t * 0.95);
  float v = 0.5 + 0.5 * (a * 0.52 + b * 0.52 + a * b * 0.44);
  return crush(v, 2.9);
}

float tone(vec2 p){
  if(uMode < 0.5) return tDrape(p);
  if(uMode < 1.5) return tMoire(p);
  if(uMode < 2.5) return tPhoto(p);
  if(uMode < 3.5) return tHex(p);
  if(uMode < 4.5) return tWarp(p);
  if(uMode < 5.5) return tVortex(p);
  return tWeave(p);
}

// ---------- print screens ----------
float scDot(vec2 q, float v){ vec2 c = fract(q) - 0.5; float r = sqrt(v) * 0.70; return smoothstep(r + 0.07, r - 0.07, length(c)); }
float scLine(vec2 q, float v){ float s = 0.5 + 0.5 * sin(q.y * 6.28318); return smoothstep(s - 0.16, s + 0.16, v); }
float scDither(vec2 q, float v){ float n = h21(floor(q)) * 0.86 + 0.07; return smoothstep(n - 0.13, n + 0.13, v); }
float scHex(vec2 q, float v){ q.y *= 0.86603; vec2 i = floor(q); q.x += 0.5 * mod(i.y, 2.0); vec2 c = fract(q) - 0.5; float r = sqrt(v) * 0.60; return smoothstep(r + 0.06, r - 0.06, length(c)); }
float scWeave(vec2 q, float v){
  float a = 0.5 + 0.5 * sin((q.x + q.y) * 4.44), b = 0.5 + 0.5 * sin((q.x - q.y) * 4.44);
  float s = max(a, b);
  return smoothstep(s - 0.18, s + 0.18, v);
}

float screen(vec2 fp, float v, float ang, float freq){
  vec2 q = rot(ang) * fp * freq;
  if(uMode < 0.5) return scDot(q, v);
  if(uMode < 1.5) return scLine(q, v);
  if(uMode < 2.5) return scDither(q, v);
  if(uMode < 3.5) return scHex(q, v);
  if(uMode < 4.5) return scDot(q, v);
  if(uMode < 5.5) return scLine(q, v);
  return scWeave(q, v);
}

// ---------- heatmap ink ramp ----------
vec3 ramp(float x){
  x = clamp(x, 0.0, 1.0);
  vec3 c0 = vec3(0.042, 0.050, 0.048), c1 = vec3(0.15, 0.25, 0.35);
  vec3 c2 = vec3(0.29, 0.47, 0.33), c3 = vec3(0.74, 0.53, 0.24), c4 = vec3(0.91, 0.85, 0.70);
  if(x < 0.26) return mix(c0, c1, x / 0.26);
  if(x < 0.52) return mix(c1, c2, (x - 0.26) / 0.26);
  if(x < 0.80) return mix(c2, c3, (x - 0.52) / 0.28);
  return mix(c3, c4, (x - 0.80) / 0.20);
}

void main(){
  vec2 pos = vec2(qt_TexCoord0.x * uItemSize.x + uOffset.x, (1.0 - qt_TexCoord0.y) * uItemSize.y + (uRes.y - uItemSize.y - uOffset.y));
  vec2 uv = (pos - 0.5 * uRes) / uRes.y;
  vec2 fp = pos / uRes.y;
  float breathe = 1.0 + 0.045 * sin(uTime * 0.11);
  float base = 104.0;
  if(uMode > 0.5 && uMode < 1.5) base = 150.0;
  else if(uMode < 2.5) base = 250.0;
  else if(uMode < 3.5) base = 86.0;
  else if(uMode < 4.5) base = 175.0;
  else if(uMode < 5.5) base = 160.0;
  else base = 120.0;
  float freq = base * uPitch * breathe;
  float ang = 0.28 + 0.07 * sin(uTime * 0.043);

  if(uMode > 3.5){
    float wt = uTime * 0.07;
    vec2 w = vec2(fbm3(uv * 1.25 + vec2(wt, -wt * 0.6)), fbm3(uv * 1.25 + vec2(5.2, 1.3) - vec2(wt * 0.7, wt * 0.5))) - 0.5;
    fp += w * uWarp;
  }

  vec3 col;
  if(uInk < 0.5){
    vec3 paper = vec3(0.014, 0.014, 0.017), ink = vec3(0.90, 0.90, 0.94);
    float s = screen(fp, tone(uv), ang, freq);
    float s2 = screen(fp, tone(uv + vec2(0.0022, -0.0016)), ang + 1.02, freq * 0.94);
    col = mix(paper, ink, s) + s2 * 0.055;
  } else if(uInk < 1.5){
    vec3 paper = vec3(0.028, 0.024, 0.028);
    float s1 = screen(fp, tone(uv + vec2(0.0026, 0.0)), ang, freq);
    float s2 = screen(fp, tone(uv - vec2(0.0026, 0.0018)), ang + 1.04, freq * 0.97);
    col = paper + s1 * vec3(1.00, 0.44, 0.13) * 0.86 + s2 * vec3(0.30, 0.07, 0.22) * 0.75;
  } else if(uInk < 2.5){
    vec3 paper = vec3(0.038, 0.033, 0.028), ink = vec3(0.94, 0.80, 0.56);
    float s = screen(fp, tone(uv), ang, freq);
    float s2 = screen(fp, tone(uv + vec2(0.0018, 0.0022)), ang - 0.95, freq * 0.92);
    col = mix(paper, ink, s * 0.88) + s2 * vec3(0.10, 0.07, 0.04);
  } else if(uInk < 3.5){
    vec3 paper = vec3(0.035, 0.030, 0.055);
    float c = screen(fp, tone(uv + vec2(0.0075, 0.0030)), ang + 0.26, freq);
    float m = screen(fp, tone(uv - vec2(0.0068, 0.0042)), ang + 1.31, freq * 0.98);
    float y = screen(fp, tone(uv + vec2(0.0012, -0.0076)), ang - 0.52, freq * 1.02);
    col = paper + c * vec3(0.10, 0.62, 0.86) * 0.80 + m * vec3(0.95, 0.20, 0.34) * 0.78 + y * vec3(1.00, 0.80, 0.16) * 0.62;
  } else {
    vec3 paper = vec3(0.028, 0.033, 0.031);
    float tv = tone(uv);
    float s = screen(fp, tv, ang, freq);
    float rip = 0.5 + 0.5 * sin(length(uv * vec2(0.85, 1.0)) * 3.4 - uTime * 0.42 + fbm3(uv * 1.1 + vec2(uTime * 0.05, 0.0)) * 4.5);
    vec3 c = ramp(tv * 0.5 + rip * 0.5);
    col = mix(paper, c, s * 0.94) + s * c * 0.07;
  }

  float r = length(uv * vec2(0.60, 1.0));
  col *= 1.0 - smoothstep(0.52, 1.42, r) * 0.42;
  col += (h21(pos + fract(uTime) * 71.3) - 0.5) * uGrain * 0.085;
  col *= uDim;
  col = max(col, 0.0);
  fragColor = vec4(pow(col, vec3(0.94)), 1.0) * qt_Opacity;
}
