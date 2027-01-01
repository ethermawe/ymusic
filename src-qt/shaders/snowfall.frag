/*
 * ymusic
 * Copyright (C) 2026  finrixx
 *
 * This program is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * This program is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with this program.  If not, see <https://www.gnu.org/licenses/>.
 */

#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 itemSize;
    float time;
    vec4 snowColor;
};

vec4 hash42(vec2 p)
{
    vec4 p4 = fract(vec4(p.xyxy) * vec4(0.1031, 0.1030, 0.0973, 0.1099));
    p4 += dot(p4, p4.wzxy + 33.33);
    return fract((p4.xxyz + p4.yzzw) * p4.zywx);
}

// Analytical 6-fold crystalline snowflake SDF in logical pixels.
// Returns vec2(coreAlpha, haloAlpha).
vec2 snowflakeSdf(vec2 pPx, float R, float spin, bool doubleTwig)
{
    float r = length(pPx);
    const float sector = 1.04719755; // pi / 3
    float a = atan(pPx.y, pPx.x) + spin;
    a = abs(mod(a + sector * 0.5, sector) - sector * 0.5);
    vec2 q = vec2(cos(a), sin(a)) * r;

    // Main arm (0,0) -> (R,0)
    float d = length(vec2(max(q.x - R, 0.0), q.y));

    // Primary 60-degree branch
    const vec2 branchDir = vec2(0.5, 0.8660254);
    vec2 t1 = q - vec2(0.50 * R, 0.0);
    float proj1 = clamp(dot(t1, branchDir), 0.0, 0.36 * R);
    d = min(d, length(t1 - branchDir * proj1));

    // Secondary 60-degree branch on larger foreground flakes
    if (doubleTwig) {
        vec2 t2 = q - vec2(0.76 * R, 0.0);
        float proj2 = clamp(dot(t2, branchDir), 0.0, 0.20 * R);
        d = min(d, length(t2 - branchDir * proj2));
    }

    // Small center crystal hub
    d = min(d, max(r - 0.13 * R, 0.0));

    float stroke = clamp(R * 0.09, 0.65, 1.15);
    float core = 1.0 - smoothstep(stroke * 0.45, stroke * 1.35, d);
    float haloSigma = stroke * 2.2;
    float halo = exp(-(d * d) / (2.0 * haloSigma * haloSigma)) * 0.22;
    return vec2(core, halo);
}

// Soft round background snow pellets (clean out-of-focus flakes, not tiny dust).
vec2 pelletLayer(vec2 uv, float viewH, float gridScale, float fallSpeed, float windSpeed,
                 float swayAmp, float swayFreq, float minR, float maxR,
                 float density, float seedOffset)
{
    vec2 p = uv * gridScale + vec2(-time * windSpeed, -time * fallSpeed) + vec2(seedOffset, seedOffset * 1.37);
    vec2 cell = floor(p);
    vec2 local = fract(p);

    float cellPx = viewH / gridScale;
    float coreSum = 0.0;
    float haloSum = 0.0;

    for (int oy = -1; oy <= 1; ++oy) {
        for (int ox = -1; ox <= 1; ++ox) {
            vec2 nCell = cell + vec2(float(ox), float(oy));
            vec4 h = hash42(nCell + seedOffset);
            if (h.w > density) {
                continue;
            }

            float sizeT = fract(h.z * 7.13 + h.x * 3.7);
            float radiusPx = mix(minR, maxR, sizeT);
            float cutoffPx = radiusPx * 2.4;

            float phase = h.z * 6.2831853;
            float swayX = sin(time * swayFreq + phase) * swayAmp
                        + sin(time * (swayFreq * 2.07) + phase * 1.5) * (swayAmp * 0.30);
            float driftY = sin(time * (swayFreq * 0.65) + h.x * 6.2831853) * 0.12;

            vec2 center = vec2(float(ox), float(oy)) + h.xy + vec2(swayX, driftY);
            vec2 d = local - center;
            float distSqPx = dot(d, d) * cellPx * cellPx;
            if (distSqPx > cutoffPx * cutoffPx) {
                continue;
            }

            float distPx = sqrt(distSqPx);
            float core = 1.0 - smoothstep(radiusPx * 0.45, radiusPx * 1.15, distPx);
            float haloSigma = radiusPx * 0.95;
            float halo = exp(-distSqPx / (2.0 * haloSigma * haloSigma)) * 0.28;
            float brightness = mix(0.65, 1.0, fract(h.x * 17.3 + h.y * 31.7));

            coreSum += core * brightness;
            haloSum += halo * brightness;
        }
    }

    return vec2(coreSum, haloSum);
}

// Rotating 6-branch crystalline snowflakes layer.
vec2 crystalLayer(vec2 uv, float viewH, float gridScale, float fallSpeed, float windSpeed,
                  float swayAmp, float swayFreq, float minR, float maxR, float maxSpinSpeed,
                  bool doubleTwig, float density, float seedOffset)
{
    vec2 p = uv * gridScale + vec2(-time * windSpeed, -time * fallSpeed) + vec2(seedOffset, seedOffset * 1.37);
    vec2 cell = floor(p);
    vec2 local = fract(p);

    float cellPx = viewH / gridScale;
    float coreSum = 0.0;
    float haloSum = 0.0;

    for (int oy = -1; oy <= 1; ++oy) {
        for (int ox = -1; ox <= 1; ++ox) {
            vec2 nCell = cell + vec2(float(ox), float(oy));
            vec4 h = hash42(nCell + seedOffset);
            if (h.w > density) {
                continue;
            }

            float sizeT = fract(h.z * 7.13 + h.x * 3.7);
            float radiusPx = mix(minR, maxR, sizeT);
            float stroke = clamp(radiusPx * 0.09, 0.65, 1.15);
            float cutoffPx = radiusPx + stroke * 5.0;

            float phase = h.z * 6.2831853;
            float swayX = sin(time * swayFreq + phase) * swayAmp
                        + sin(time * (swayFreq * 2.03) + phase * 1.6) * (swayAmp * 0.30);
            float driftY = sin(time * (swayFreq * 0.62) + h.x * 6.2831853) * 0.12;

            vec2 center = vec2(float(ox), float(oy)) + h.xy + vec2(swayX, driftY);
            vec2 dPx = (local - center) * cellPx;
            if (dot(dPx, dPx) > cutoffPx * cutoffPx) {
                continue;
            }

            float spin = time * mix(-maxSpinSpeed, maxSpinSpeed, h.y) + phase;
            vec2 flake = snowflakeSdf(dPx, radiusPx, spin, doubleTwig);
            float brightness = mix(0.72, 1.0, fract(h.x * 19.7 + h.y * 29.3));

            coreSum += flake.x * brightness;
            haloSum += flake.y * brightness;
        }
    }

    return vec2(coreSum, haloSum);
}

void main()
{
    float viewH = max(itemSize.y, 1.0);
    vec2 uv = (qt_TexCoord0 * itemSize) / viewH;

    vec2 acc = vec2(0.0);
    // 1. Background soft round snow pellets (~32 flakes on 1280x800)
    acc += pelletLayer(uv, viewH, 9.5, 0.24, 0.06, 0.18, 0.90, 2.0, 3.2, 0.22, 17.0) * 0.48;
    // 2. Mid-distance 6-branch snowflakes (~23 snowflakes on 1280x800)
    acc += crystalLayer(uv, viewH, 7.2, 0.36, 0.10, 0.17, 1.10, 5.0, 7.5, 0.70, false, 0.28, 61.0) * 0.72;
    // 3. Foreground detailed 6-branch snowflakes (~12 snowflakes on 1280x800)
    acc += crystalLayer(uv, viewH, 4.6, 0.50, 0.14, 0.16, 1.25, 8.5, 13.0, 0.55, true, 0.34, 139.0) * 0.86;

    float coreVal = clamp(acc.x, 0.0, 1.0);
    float haloVal = clamp(acc.y, 0.0, 1.0);
    float combined = clamp(coreVal + haloVal * (1.0 - coreVal * 0.65), 0.0, 1.0);

    float topFade = smoothstep(0.0, 0.05, qt_TexCoord0.y);
    float bottomFade = smoothstep(1.0, 0.92, qt_TexCoord0.y);

    float alpha = combined * snowColor.a * topFade * bottomFade;
    vec3 haloColor = clamp(snowColor.rgb * vec3(0.90, 0.95, 1.06), 0.0, 1.0);
    vec3 col = mix(haloColor, snowColor.rgb, clamp(coreVal / max(combined, 0.001), 0.0, 1.0));

    fragColor = vec4(col * alpha, alpha) * qt_Opacity;
}
