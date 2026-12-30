.pragma library

var PRESETS = [
    { id: "flat",  pitch: 0,  yaw: 0,   roll: 0,  depth: 0,  bevel: 0.0,  sheen: 0.0,  shadow: 0.0,  hover: false },
    { id: "float", pitch: 10, yaw: -12, roll: 0,  depth: 14, bevel: 0.45, sheen: 0.45, shadow: 0.62, hover: true  },
    { id: "left",  pitch: 4,  yaw: 24,  roll: 0,  depth: 18, bevel: 0.55, sheen: 0.50, shadow: 0.62, hover: true  },
    { id: "right", pitch: 4,  yaw: -24, roll: 0,  depth: 18, bevel: 0.55, sheen: 0.50, shadow: 0.62, hover: true  },
    { id: "iso",   pitch: 22, yaw: -20, roll: -7, depth: 20, bevel: 0.65, sheen: 0.55, shadow: 0.68, hover: true  },
    { id: "desk",  pitch: 25, yaw: 0,   roll: 0,  depth: 18, bevel: 0.60, sheen: 0.45, shadow: 0.65, hover: true  }
];

function clamp(v, lo, hi) {
    var n = Number(v);
    if (isNaN(n)) return lo;
    return Math.max(lo, Math.min(hi, n));
}

function readConfig(props, globalHover) {
    var p = props || {};
    if (p.w3dEnabled === false) {
        return {
            enabled: false,
            pitch: 0, yaw: 0, roll: 0,
            depth: 0, bevel: 0.0, perspective: 1050,
            sheen: 0.0, shadow: 0.0,
            glass: false,
            hover: false
        };
    }
    var hasOwn = p.w3dEnabled === true || p.w3dGlass === true || Number(p.w3dPitch) || Number(p.w3dYaw) || Number(p.w3dRoll) || Number(p.w3dDepth) > 0;
    if (!hasOwn && !globalHover) {
        return {
            enabled: false,
            pitch: 0, yaw: 0, roll: 0,
            depth: 0, bevel: 0.0, perspective: 1050,
            sheen: 0.0, shadow: 0.0,
            glass: false,
            hover: false
        };
    }
    if (!hasOwn && globalHover) {
        return {
            enabled: true,
            pitch: 0, yaw: 0, roll: 0,
            depth: 12, bevel: 0.55, perspective: 1050,
            sheen: 0.35, shadow: 0.40,
            glass: false,
            hover: true
        };
    }
    return {
        enabled: p.w3dEnabled !== false,
        pitch: clamp(p.w3dPitch !== undefined ? p.w3dPitch : 0, -45, 45),
        yaw: clamp(p.w3dYaw !== undefined ? p.w3dYaw : 0, -45, 45),
        roll: clamp(p.w3dRoll !== undefined ? p.w3dRoll : 0, -30, 30),
        depth: clamp(p.w3dDepth !== undefined ? p.w3dDepth : 14, 0, 28),
        bevel: clamp(p.w3dBevel !== undefined ? p.w3dBevel : 0.60, 0, 1),
        perspective: clamp(p.w3dPerspective !== undefined ? p.w3dPerspective : 1050, 550, 2400),
        sheen: clamp(p.w3dSheen !== undefined ? p.w3dSheen : 0.45, 0, 1),
        shadow: clamp(p.w3dShadow !== undefined ? p.w3dShadow : 0.55, 0, 1),
        glass: p.w3dGlass === true,
        hover: p.w3dHover !== false
    };
}

function isActive(cfg) {
    if (!cfg || !cfg.enabled) return false;
    return Math.abs(cfg.pitch) > 0.05 || Math.abs(cfg.yaw) > 0.05 || Math.abs(cfg.roll) > 0.05 || cfg.depth > 0.5 || cfg.glass || cfg.hover;
}

// 3x3 rotation matrix R = Rz(roll) * Ry(yaw) * Rx(pitch)
function rotMatrix(pitchDeg, yawDeg, rollDeg) {
    var rad = Math.PI / 180.0;
    var px = pitchDeg * rad, py = yawDeg * rad, pz = rollDeg * rad;
    var cx = Math.cos(px), sx = Math.sin(px);
    var cy = Math.cos(py), sy = Math.sin(py);
    var cz = Math.cos(pz), sz = Math.sin(pz);

    var a00 = cy,      a01 = sy * sx,  a02 = sy * cx;
    var a10 = 0,       a11 = cx,       a12 = -sx;
    var a20 = -sy,     a21 = cy * sx,  a22 = cy * cx;

    return [
        cz * a00 - sz * a10, cz * a01 - sz * a11, cz * a02 - sz * a12,
        sz * a00 + cz * a10, sz * a01 + cz * a11, sz * a02 + cz * a12,
        a20,                 a21,                 a22
    ];
}

// Closed-form row-major 4x4 perspective matrix for a 2D plane at local z = zOffset,
// with optional screen shift (shiftX, shiftY) and local center scale (scaleX, scaleY).
// Row 3 is strictly [0, 0, 1, 0] so Qt6 RHI never depth-clips tilted 3D corners.
function buildMatrixComponents(w, h, pitchDeg, yawDeg, rollDeg, focalDist, zOffset, shiftX, shiftY, scaleX, scaleY) {
    var cx = w * 0.5;
    var cy = h * 0.5;
    var D = Math.max(400, Number(focalDist) || 1050);
    var z0 = Number(zOffset) || 0.0;
    var ox = cx + (Number(shiftX) || 0.0);
    var oy = cy + (Number(shiftY) || 0.0);
    var sx = (scaleX !== undefined && scaleX !== null) ? Number(scaleX) : 1.0;
    var sy = (scaleY !== undefined && scaleY !== null) ? Number(scaleY) : 1.0;

    var R = rotMatrix(pitchDeg, yawDeg, rollDeg);
    var r00 = R[0] * sx, r01 = R[1] * sy, r02 = R[2];
    var r10 = R[3] * sx, r11 = R[4] * sy, r12 = R[5];
    var r20 = R[6] * sx, r21 = R[7] * sy, r22 = R[8];

    var tx = -r00 * cx - r01 * cy + r02 * z0;
    var ty = -r10 * cx - r11 * cy + r12 * z0;
    var tz = -r20 * cx - r21 * cy + r22 * z0;

    return [
        r00 - (ox * r20) / D,  r01 - (ox * r21) / D,  r02 - (ox * r22) / D,  tx + ox * (1.0 - tz / D),
        r10 - (oy * r20) / D,  r11 - (oy * r21) / D,  r12 - (oy * r22) / D,  ty + oy * (1.0 - tz / D),
        0.0,                   0.0,                   1.0,                   0.0,
        -r20 / D,              -r21 / D,              -r22 / D,              1.0 - tz / D
    ];
}
