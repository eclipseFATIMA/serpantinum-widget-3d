#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 widgetSize;
    vec2 canvasSize;
    vec4 rotRow0;   // r00, r01, r02, focalDist
    vec4 rotRow1;   // r10, r11, r12, depth
    vec4 rotRow2;   // r20, r21, r22, bevel
    vec4 params;    // sheen, shadow, sdfScalePx, sdfPadPx
    vec4 matParams; // glassAmt (0=matte, 1=crystal glass), unused, unused, unused
};

layout(binding = 1) uniform sampler2D faceTex;
layout(binding = 2) uniform sampler2D sdfTex;

// Exact float32 analytic rounded-box 2D SDF (zero 8-bit quantization noise)
float sdRoundedBox(vec2 p, vec2 b, float r) {
    vec2 q = abs(p) - b + vec2(r);
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

// Detect solid rounded-rect / circle card and measure exact corner radius from faceTex's top-left 45° diagonal.
// Returns >= 0.0 for analytic rounded-box/circle radius, or -1.0 for freeform shapes (e.g. floating clock text).
float detectCardRadius() {
    float aTop = textureLod(faceTex, vec2(0.5, 0.025), 0.0).a;
    float aBot = textureLod(faceTex, vec2(0.5, 0.975), 0.0).a;
    float aLft = textureLod(faceTex, vec2(0.025, 0.5), 0.0).a;
    float aRgt = textureLod(faceTex, vec2(0.975, 0.5), 0.0).a;
    if (min(min(aTop, aBot), min(aLft, aRgt)) < 0.08) {
        return -1.0;
    }

    float maxR = min(widgetSize.x, widgetSize.y) * 0.5;
    float maxDiag = maxR * 0.2928932;

    vec2 tinyUv = vec2(1.0) / max(widgetSize, vec2(2.0));
    if (textureLod(faceTex, tinyUv, 0.0).a > 0.45) {
        return 0.0;
    }

    float lo = 0.0;
    float hi = maxDiag;
    for (int i = 0; i < 7; i++) {
        float mid = 0.5 * (lo + hi);
        vec2 uv = vec2(mid) / max(widgetSize, vec2(1.0));
        if (textureLod(faceTex, uv, 0.0).a < 0.35) lo = mid;
        else hi = mid;
    }
    float diag = 0.5 * (lo + hi);
    return clamp(diag / 0.2928932, 0.0, maxR);
}

// Smooth 2D SDF fallback from blurred silhouette texture (for freeform transparent widgets like floating clock text)
float sampleSdfTex2D(vec2 p) {
    vec2 halfW = widgetSize * 0.5;
    vec2 sdfSize = widgetSize + vec2(params.w * 2.0);
    vec2 uv = (p + sdfSize * 0.5) / sdfSize;
    vec2 q = abs(p) - halfW;
    float boxOut = length(max(q, 0.0));
    if (uv.x <= 0.015 || uv.x >= 0.985 || uv.y <= 0.015 || uv.y >= 0.985) {
        return boxOut + 4.0;
    }
    float a = clamp(textureLod(sdfTex, uv, 0.0).a, 0.0, 1.0);
    float x = clamp((0.5 - a) * 2.0, -0.992, 0.992);
    float invErf = x + 0.26 * x * x * x;
    float d = invErf * (params.z * 0.5);
    if (a < 0.012) d = max(d, boxOut + 2.0);
    return d;
}

float evalSdf2D(vec2 p, float cardR) {
    if (cardR >= 0.0) {
        return sdRoundedBox(p, widgetSize * 0.5, cardR);
    }
    return sampleSdfTex2D(p);
}

// Exact 3D rounded-edge slab SDF (local z in [-depth, 0], fillet radius R)
float sdfSlab(vec3 p, float depth, float R, float cardR) {
    float hz = max(depth * 0.5, 0.5);
    float r = clamp(R, 0.0, hz * 0.98);
    float d2 = evalSdf2D(p.xy, cardR);
    float dxy = d2 + r;
    float dz = abs(p.z + hz) - (hz - r);
    return min(max(dxy, dz), 0.0) + length(max(vec2(dxy, dz), 0.0)) - r;
}

vec3 calcNormal(vec3 p, float depth, float R, float cardR) {
    float e = (cardR >= 0.0) ? 0.14 : max(0.55, R * 0.09);
    float dx = sdfSlab(p + vec3(e, 0.0, 0.0), depth, R, cardR) - sdfSlab(p - vec3(e, 0.0, 0.0), depth, R, cardR);
    float dy = sdfSlab(p + vec3(0.0, e, 0.0), depth, R, cardR) - sdfSlab(p - vec3(0.0, e, 0.0), depth, R, cardR);
    float dz = sdfSlab(p + vec3(0.0, 0.0, e), depth, R, cardR) - sdfSlab(p - vec3(0.0, 0.0, e), depth, R, cardR);
    vec3 n = vec3(dx, dy, dz);
    float len = length(n);
    return len > 1e-5 ? (n / len) : vec3(0.0, 0.0, 1.0);
}

vec4 sampleFace(vec2 p) {
    vec2 uv = p / widgetSize + 0.5;
    if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) return vec4(0.0);
    return textureLod(faceTex, uv, 0.0);
}

vec4 sampleEdgeColor(vec2 p, vec2 n2, float d2) {
    vec2 pIn = p - n2 * (d2 + 2.2);
    vec2 uv = clamp(pIn / widgetSize + 0.5, vec2(0.008), vec2(0.992));
    return textureLod(faceTex, uv, 0.0);
}

vec4 traceGlassRay(vec2 screenP, float D, float depth, float R, float bevel, float sheen, float glassAmt, float cardR,
                   vec3 r0, vec3 r1, vec3 r2, out bool needsAA) {
    vec3 ro = r2 * D;
    vec3 rd = normalize(r0 * screenP.x + r1 * screenP.y - r2 * D);
    needsAA = false;

    if (depth < 0.4) {
        if (abs(rd.z) > 0.001) {
            float tf = -ro.z / rd.z;
            if (tf > 0.0) {
                vec2 hp = (ro + rd * tf).xy;
                float d2f = evalSdf2D(hp, cardR);
                needsAA = abs(d2f) < 2.2;
                vec4 fc = sampleFace(hp);
                if (fc.a > 0.005) {
                    vec3 rgbF = fc.rgb / fc.a;
                    vec2 nPosF = hp / max(widgetSize, vec2(1.0));
                    float diagF = dot(nPosF, vec2(0.60, 0.80)) - (r2.x * 0.30 - r2.y * 0.30);
                    float effSh = max(sheen, glassAmt * 0.75);
                    if (effSh > 0.01) {
                        float sheenF = smoothstep(0.45, -0.58, diagF) * mix(0.14, 0.28, glassAmt) * effSh;
                        rgbF += vec3(0.96, 0.99, 1.0) * sheenF;
                    }
                    // Subtle crystal rim when flat glass mode is enabled
                    if (glassAmt > 0.01) {
                        float rimF = smoothstep(-5.5, -0.5, d2f) * smoothstep(0.5, -0.6, d2f);
                        rgbF += vec3(0.95, 0.99, 1.0) * (rimF * 0.32 * glassAmt);
                    }
                    float aF = mix(fc.a, fc.a * 0.82 + 0.08 * smoothstep(-4.0, 0.0, d2f), glassAmt);
                    fc = vec4(clamp(rgbF, 0.0, 1.0) * aF, aF);
                }
                return fc;
            }
        }
        return vec4(0.0);
    }

    float tFront = (1.5 - ro.z) / rd.z;
    float tBack = (-(depth + 1.5) - ro.z) / rd.z;
    float tStart = max(0.0, min(tFront, tBack));
    float tEnd = max(tFront, tBack);
    if (tEnd <= tStart) return vec4(0.0);

    float t = tStart;
    bool hit = false;
    float prevT = tStart;
    float prevD = sdfSlab(ro + rd * tStart, depth, R, cardR);
    float closestD = abs(prevD);

    if (prevD <= 0.0) {
        hit = true;
    } else {
        for (int i = 0; i < 48; i++) {
            float stepLen = max(prevD * 0.90, 0.08);
            t += stepLen;
            if (t > tEnd) break;
            float d = sdfSlab(ro + rd * t, depth, R, cardR);
            closestD = min(closestD, abs(d));
            if (d <= 0.0) {
                float aT = prevT;
                float bT = t;
                for (int b = 0; b < 6; b++) {
                    float mT = 0.5 * (aT + bT);
                    if (sdfSlab(ro + rd * mT, depth, R, cardR) <= 0.0) bT = mT;
                    else aT = mT;
                }
                t = 0.5 * (aT + bT);
                hit = true;
                break;
            }
            prevT = t;
            prevD = d;
        }
    }

    if (!hit) {
        needsAA = closestD < 2.2;
        return vec4(0.0);
    }

    vec3 hitPos = ro + rd * t;
    vec3 N = calcNormal(hitPos, depth, R, cardR);
    vec3 V = -rd;
    float NoV = clamp(dot(N, V), 0.0, 1.0);
    float d2 = evalSdf2D(hitPos.xy, cardR);

    needsAA = (NoV < 0.72) || (abs(d2) < max(3.0, R + 1.5));

    float curviness = clamp(1.0 - N.z, 0.0, 1.0);
    float bevelMask = smoothstep(0.01, 0.42, curviness);
    float sideMask = smoothstep(0.48, 0.92, curviness);

    // Original crisp widget sample
    vec4 flatSample = sampleFace(hitPos.xy);
    vec3 flatRgb = flatSample.a > 0.005 ? (flatSample.rgb / flatSample.a) : vec3(0.0);

    vec2 n2 = length(N.xy) > 1e-4 ? normalize(N.xy) : vec2(0.0, 1.0);

    // Refraction: minimal on matte (pure solid material), lush optical glass lens refraction on glass!
    vec3 refrDir = refract(rd, N, 1.0 / mix(1.18, 1.52, glassAmt));
    float maxRefr = mix(min(R * 0.28, 2.2), min(R * 0.85, 6.8), glassAmt);
    float refrDepth = mix(0.0, maxRefr, bevelMask * (1.0 - sideMask * 0.75));
    vec2 refrXY = hitPos.xy + (refrDir.xy / max(0.42, abs(refrDir.z))) * refrDepth;
    float refrD2 = evalSdf2D(refrXY, cardR);
    if (refrD2 > -1.5) {
        refrXY -= n2 * (refrD2 + 1.8);
    }
    vec4 refrSample = sampleFace(refrXY);
    vec3 refrRgb = refrSample.a > 0.005 ? (refrSample.rgb / refrSample.a) : flatRgb;

    // Clean perimeter color for side wall
    vec4 edgeSample = sampleEdgeColor(hitPos.xy, n2, d2);
    vec3 edgeRgb = edgeSample.a > 0.005 ? (edgeSample.rgb / edgeSample.a) : refrRgb;

    vec3 baseColor = mix(flatRgb, refrRgb, bevelMask);
    baseColor = mix(baseColor, edgeRgb, sideMask * 0.86);

    // Anti-aliased studio lighting (broad velvety softbox lobes + grazing damper => ZERO pixel dashes!)
    vec3 L1 = normalize(vec3(-0.42, -0.58, 0.70));
    vec3 L2 = normalize(vec3(0.50, 0.54, 0.52));
    vec3 H1 = normalize(L1 + V);
    vec3 H2 = normalize(L2 + V);

    float diff1 = max(dot(N, L1), 0.0);
    float diff2 = max(dot(N, L2), 0.0);
    float grazingDamp = smoothstep(0.10, 0.50, NoV);

    float spec1 = pow(max(dot(N, H1), 0.0), mix(7.0, 14.0, glassAmt)) * grazingDamp;
    float spec2 = pow(max(dot(N, H2), 0.0), mix(5.5, 10.0, glassAmt)) * grazingDamp;
    float fresnel = pow(1.0 - NoV, mix(2.6, 2.4, glassAmt)) * grazingDamp;

    float zFrac = clamp(-hitPos.z / max(depth, 0.001), 0.0, 1.0);

    // --- MATTE FINISH (glassAmt == 0) ---
    // Clean, solid, soft-touch satin 3D material with rich natural depth shading
    float matteShade = mix(1.0, 0.72 + 0.28 * diff1 + 0.08 * diff2 - 0.28 * zFrac, bevelMask);
    vec3 matteRgb = baseColor * matteShade;
    float matteSpecAmt = (0.10 + 0.90 * bevel) * sheen;
    float matteHi = (spec1 * 0.14 + fresnel * 0.08) * bevelMask * matteSpecAmt;
    matteRgb = mix(matteRgb, vec3(0.96, 0.98, 1.0), clamp(matteHi, 0.0, 0.25));

    // --- CRYSTAL / LIQUID GLASS FINISH (glassAmt == 1) ---
    // Energy-conserving optical glass: rich translucent smoked-crystal depth + refined highlights (ZERO white blowout!)
    float glassShade = mix(1.0, 0.66 + 0.24 * diff1 + 0.10 * diff2 - 0.20 * zFrac, bevelMask);
    vec3 glassRgb = baseColor * glassShade;

    // Subtle cool optical glass clarity on thick side walls (never milky white!)
    vec3 crystalEdge = mix(baseColor, vec3(0.84, 0.92, 0.96), 0.14);
    glassRgb = mix(glassRgb, crystalEdge * (0.68 + 0.26 * diff1 + 0.10 * diff2), sideMask * 0.42);

    // Delicate internal glass rim light (respects the user's Sheen slider cleanly!)
    float innerRimBand = smoothstep(-max(R + 3.0, 6.5), -1.0, d2) * grazingDamp;
    float litEdgeDir = clamp(dot(n2, normalize(vec2(-0.6, -0.8))) * 0.5 + 0.5, 0.0, 1.0);
    float causticDir = clamp(dot(n2, normalize(vec2(0.6, 0.8))) * 0.5 + 0.5, 0.0, 1.0);

    float glassSpecBoost = 0.25 + 0.75 * sheen;
    float hi = 0.0;
    hi += spec1 * 0.30 * bevelMask * glassSpecBoost;
    hi += spec2 * 0.14 * bevelMask * glassSpecBoost;
    hi += fresnel * (0.22 * bevelMask + 0.10 * sideMask) * glassSpecBoost;
    hi += innerRimBand * (0.09 * litEdgeDir + 0.05 * causticDir) * (0.35 + 0.65 * bevel) * glassSpecBoost;

    // Soft screen-like highlight compression (never clips light or dark cards to flat #FFFFFF!)
    float hiSoft = 1.0 - exp(-hi * 1.15);
    glassRgb = mix(glassRgb, vec3(0.95, 0.98, 1.0), clamp(hiSoft, 0.0, 0.46));

    // Blend seamlessly between Matte (0) and Crystal Glass (1)
    vec3 litRgb = mix(matteRgb, glassRgb, glassAmt);

    // Diagonal front skylight reflection band (delicate, controlled directly by Sheen slider)
    float effSheen = mix(sheen, 0.15 + 0.85 * sheen, glassAmt);
    if (effSheen > 0.01) {
        vec2 nPos = hitPos.xy / max(widgetSize, vec2(1.0));
        float diag = dot(nPos, vec2(0.60, 0.80)) - (r2.x * 0.32 - r2.y * 0.32);
        float matteSweep = smoothstep(0.45, -0.58, diag) * 0.10 * sheen;
        float glassSweep = (smoothstep(0.32, -0.48, diag) * 0.11
                          + smoothstep(0.16, 0.0, abs(diag + 0.16)) * 0.07) * effSheen;
        float sweepAmt = mix(matteSweep, glassSweep, glassAmt) * (1.0 - sideMask * 0.55);
        litRgb = mix(litRgb, vec3(0.96, 0.99, 1.0), clamp(sweepAmt, 0.0, 0.22));
    }

    // Alpha:
    // - Matte: exact widget alpha on front, solid matte side walls
    // - Glass: slightly clearer translucent crystal body + rich semi-translucent optical glass edges
    float baseAlpha = flatSample.a;
    float matteEdgeAlpha = clamp(max(baseAlpha, 0.72), 0.0, 0.98);
    float glassFrontAlpha = baseAlpha * 0.86;
    float glassEdgeAlpha = clamp(max(baseAlpha * 0.58, 0.42) + fresnel * 0.28 + spec1 * 0.16 + innerRimBand * 0.08, 0.0, 0.92);

    float frontAlpha = mix(baseAlpha, glassFrontAlpha, glassAmt);
    float edgeAlpha = mix(matteEdgeAlpha, glassEdgeAlpha, glassAmt);
    float finalAlpha = mix(frontAlpha, edgeAlpha, bevelMask);

    return vec4(clamp(litRgb, 0.0, 1.0) * finalAlpha, finalAlpha);
}

void main() {
    float D = max(400.0, rotRow0.w);
    float depth = max(0.0, rotRow1.w);
    float bevel = clamp(rotRow2.w, 0.0, 1.0);
    float sheen = clamp(params.x, 0.0, 1.0);
    float shadowAmt = clamp(params.y, 0.0, 1.0);
    float glassAmt = clamp(matParams.x, 0.0, 1.0);

    vec3 r0 = rotRow0.xyz;
    vec3 r1 = rotRow1.xyz;
    vec3 r2 = rotRow2.xyz;

    vec2 screenP = (qt_TexCoord0 - 0.5) * canvasSize;
    float cardR = detectCardRadius();

    // 1) Silky analytic/Gaussian floating 3D drop shadow (softer translucent glass shadow with subtle caustic center in Glass mode!)
    vec4 outPremul = vec4(0.0);
    if (shadowAmt > 0.01) {
        vec3 ro = r2 * D;
        float shadowZ = -(depth + 14.0);
        float yawHint = -r2.x;
        float pitchHint = r2.y;
        vec2 shP = screenP - vec2(6.0 + yawHint * 16.0, 12.0 - pitchHint * 16.0);
        vec3 rdSh = normalize(r0 * shP.x + r1 * shP.y - r2 * D);
        if (abs(rdSh.z) > 0.001) {
            float tSh = (shadowZ - ro.z) / rdSh.z;
            if (tSh > 0.0) {
                vec2 hitSh = (ro + rdSh * tSh).xy / 0.96;
                float shAlpha = 0.0;
                float causticCore = 0.0;
                if (cardR >= 0.0) {
                    float dSh = sdRoundedBox(hitSh, widgetSize * 0.5, cardR);
                    float dClamp = max(dSh + 6.0, 0.0);
                    shAlpha = exp(-(dClamp * dClamp) / 260.0) * smoothstep(28.0, -6.0, dSh) * shadowAmt * mix(0.42, 0.34, glassAmt);
                    causticCore = smoothstep(-2.0, -22.0, dSh) * glassAmt * shadowAmt * 0.09;
                } else {
                    vec2 sdfSize = widgetSize + vec2(params.w * 2.0);
                    vec2 shUv = (hitSh + sdfSize * 0.5) / sdfSize;
                    if (shUv.x > 0.01 && shUv.x < 0.99 && shUv.y > 0.01 && shUv.y < 0.99) {
                        shAlpha = smoothstep(0.02, 0.85, textureLod(sdfTex, shUv, 0.0).a) * shadowAmt * mix(0.42, 0.34, glassAmt);
                    }
                }
                vec3 shCol = vec3(causticCore * 0.95, causticCore * 0.99, causticCore);
                outPremul = vec4(shCol, shAlpha);
            }
        }
    }

    // 2) Exact 3D fillet radius R
    float minD = min(widgetSize.x, widgetSize.y);
    float R = bevel * min(depth * 0.49, min(minD * 0.22, 13.5));

    // 3) Center ray + adaptive 9x (3x3 subpixel) supersampling across curved bevel & outer silhouette
    bool needsAA = false;
    vec4 centerCol = traceGlassRay(screenP, D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, needsAA);
    vec4 glassPremul = centerCol;

    if (needsAA) {
        bool dummy = false;
        vec4 acc = centerCol;
        acc += traceGlassRay(screenP + vec2(-0.33, -0.33), D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, dummy);
        acc += traceGlassRay(screenP + vec2( 0.00, -0.36), D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, dummy);
        acc += traceGlassRay(screenP + vec2( 0.33, -0.33), D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, dummy);
        acc += traceGlassRay(screenP + vec2(-0.36,  0.00), D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, dummy);
        acc += traceGlassRay(screenP + vec2( 0.36,  0.00), D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, dummy);
        acc += traceGlassRay(screenP + vec2(-0.33,  0.33), D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, dummy);
        acc += traceGlassRay(screenP + vec2( 0.00,  0.36), D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, dummy);
        acc += traceGlassRay(screenP + vec2( 0.33,  0.33), D, depth, R, bevel, sheen, glassAmt, cardR, r0, r1, r2, dummy);
        glassPremul = acc * (1.0 / 9.0);
    }

    outPremul = glassPremul + outPremul * (1.0 - glassPremul.a);
    fragColor = outPremul * qt_Opacity;
}
