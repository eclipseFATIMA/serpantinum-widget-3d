import QtQuick
import QtQuick.Window
import QtQuick.Effects
import qs
import "Math3D.js" as M3D

Item {
    id: fx

    required property var main
    required property Item owner
    required property Item face
    property bool isEditorPreview: false
    property var liveConfig: null

    readonly property var props: (owner ? (owner.wProps !== undefined ? owner.wProps : owner.customProps) : null) || ({})
    readonly property var cfg: liveConfig || M3D.readConfig(props, main ? main.globalHover3D : false)
    readonly property bool active: M3D.isActive(cfg)

    property bool off: false
    readonly property bool applied: active && !off && !!face

    // Capture the UNTRANSFORMED child inside the Loader (face.item) so face.transform is NEVER double-applied or clipped
    readonly property Item sourceNode: (face && face.item !== undefined) ? face.item : null
    readonly property bool sourceReady: applied && !!sourceNode && width > 2 && height > 2
    readonly property real dpr: Math.max(1.0, Math.min(3.0, Screen.devicePixelRatio || 1.0))

    // Pause live offscreen captures when a fullscreen app covers this widget's screen
    readonly property bool screenFullscreen: (!isEditorPreview && main && main.plugin && main.plugin.shell && owner && owner.screen)
        ? !!main.plugin.shell.isFullscreen(owner.screen)
        : false

    // Known solid rounded-card / circular built-in widgets use the exact analytic SDF in glass3d.frag
    // and never sample sdfTex — skip all silhouette/blur FBOs completely for them!
    readonly property string widgetType: (owner && owner.wType !== undefined) ? String(owner.wType) : ""
    readonly property string widgetVariant: (owner && owner.wVariant !== undefined) ? String(owner.wVariant) : ""
    readonly property bool needsSdf: {
        if (!shaderActive) return false;
        var t = widgetType;
        var v = widgetVariant;
        if (t === "ram" || t === "cpu" || t === "temp" || t === "disk"
            || t === "battery" || t === "weather" || t === "calendar"
            || t === "notes" || t === "github" || t === "wellbeing"
            || t === "uptime" || t === "timer" || t === "image"
            || t === "video" || t === "snake" || t === "user") {
            return false;
        }
        if (t === "music" && v !== "simpleLyrics") return false;
        return true;
    }

    // Interactive cursor hover parallax (desktop only, 0 idle CPU when not hovered)
    property real hoverPitch: 0.0
    property real hoverYaw: 0.0

    Behavior on hoverPitch {
        enabled: fx.visible && !fx.isEditorPreview
        NumberAnimation { duration: hoverHandler.hovered ? 140 : 380; easing.type: Easing.OutCubic }
    }
    Behavior on hoverYaw {
        enabled: fx.visible && !fx.isEditorPreview
        NumberAnimation { duration: hoverHandler.hovered ? 140 : 380; easing.type: Easing.OutCubic }
    }

    readonly property real effPitch: applied ? (cfg.pitch + hoverPitch) : 0.0
    readonly property real effYaw: applied ? (cfg.yaw + hoverYaw) : 0.0
    readonly property real effRoll: applied ? cfg.roll : 0.0
    readonly property real effDepth: applied ? cfg.depth : 0.0
    readonly property real effBevel: applied ? (cfg.bevel !== undefined ? cfg.bevel : 0.55) : 0.0
    readonly property real effPersp: applied ? cfg.perspective : 1050.0
    readonly property real effSheen: applied ? cfg.sheen : 0.0
    readonly property real effShadow: applied ? cfg.shadow : 0.0
    property real effGlass: (applied && cfg.glass) ? 1.0 : 0.0
    Behavior on effGlass {
        enabled: fx.visible
        NumberAnimation { duration: 260; easing.type: Easing.OutCubic }
    }

    readonly property bool hasTransform: applied && (Math.abs(effPitch) > 0.03 || Math.abs(effYaw) > 0.03 || Math.abs(effRoll) > 0.03)
    readonly property bool shaderActive: sourceReady && (hasTransform || effDepth > 0.5 || effShadow > 0.01 || effSheen > 0.01 || effGlass > 0.01 || isEditorPreview)

    readonly property var rotM: M3D.rotMatrix(effPitch, effYaw, effRoll)

    // Generous dynamic canvas padding so tilted, extruded, or rolled widgets + soft shadow never clip
    readonly property real rollMargin: Math.abs(effRoll) > 0.1
        ? Math.ceil((Math.hypot(width, height) - Math.min(width, height)) * 0.54 * Math.min(1.0, Math.abs(effRoll) / 24.0))
        : 0
    readonly property real perspMargin: Math.ceil(Math.max(width, height) * 0.16)
    readonly property real pad: Math.ceil(effDepth + 52 + perspMargin + rollMargin)
    readonly property real sdfPad: 40

    // Sibling of fx.face (inside face.parent), sitting right above face while faceTex hides the raw flat sourceNode.
    // Hit-testing still goes cleanly through fx.face (which keeps its exact perspective frontMatrix!).
    anchors.fill: face
    rotation: face ? face.rotation : 0
    opacity: face ? face.opacity : 1.0
    z: face ? (face.z + 1) : 1
    visible: applied

    function makeQtMatrix(zOff, sx, sy) {
        if (!fx.face || fx.face.width < 1 || fx.face.height < 1) return Qt.matrix4x4();
        var m = M3D.buildMatrixComponents(
            fx.face.width, fx.face.height,
            fx.effPitch, fx.effYaw, fx.effRoll,
            fx.effPersp, zOff || 0, sx || 0, sy || 0, 1.0, 1.0
        );
        return Qt.matrix4x4(
            m[0], m[1], m[2], m[3],
            m[4], m[5], m[6], m[7],
            m[8], m[9], m[10], m[11],
            m[12], m[13], m[14], m[15]
        );
    }

    function syncFace() {
        if (!face) return;
        face.transform = (applied && fx.hasTransform) ? [frontMatrix] : [];
    }

    function scheduleSdfRefresh() {
        if (fx.needsSdf && fx.visible && !fx.screenFullscreen) {
            sdfSettleTimer.restart();
        }
    }

    onAppliedChanged: syncFace()
    onHasTransformChanged: syncFace()
    onNeedsSdfChanged: scheduleSdfRefresh()
    onSourceNodeChanged: scheduleSdfRefresh()
    onWidthChanged: scheduleSdfRefresh()
    onHeightChanged: scheduleSdfRefresh()
    onWidgetVariantChanged: scheduleSdfRefresh()
    onScreenFullscreenChanged: {
        if (!screenFullscreen && fx.shaderActive) {
            faceTex.scheduleUpdate();
            scheduleSdfRefresh();
        }
    }

    Component.onCompleted: {
        syncFace();
        scheduleSdfRefresh();
    }
    Component.onDestruction: {
        if (face) face.transform = [];
        if (main) main.dropEffect(fx);
    }

    Matrix4x4 {
        id: frontMatrix
        matrix: fx.hasTransform ? fx.makeQtMatrix(0, 0, 0) : Qt.matrix4x4()
    }

    // One-shot settle timer for freeform silhouette snapshot (never runs per-frame!)
    Timer {
        id: sdfSettleTimer
        interval: 120
        repeat: false
        onTriggered: {
            if (fx.needsSdf && silSnap.sourceItem) silSnap.scheduleUpdate();
        }
    }

    // Low-frequency silhouette refresh strictly for dynamic freeform text widgets (e.g. transparent clock/lyrics)
    Timer {
        id: freeformTickTimer
        interval: 15000
        repeat: true
        running: fx.needsSdf && fx.visible && !fx.screenFullscreen && (fx.widgetType === "time" || fx.widgetType === "text" || fx.widgetVariant === "simpleLyrics")
        onTriggered: {
            if (silSnap.sourceItem) silSnap.scheduleUpdate();
        }
    }

    // 1. Live HiDPI capture of the UNTRANSFORMED widget content (face.item).
    // Pauses completely while a fullscreen app covers the screen.
    ShaderEffectSource {
        id: faceTex
        width: fx.width
        height: fx.height
        sourceItem: fx.shaderActive ? fx.sourceNode : null
        textureSize: Qt.size(Math.max(1, Math.round(fx.width * fx.dpr)), Math.max(1, Math.round(fx.height * fx.dpr)))
        hideSource: fx.shaderActive
        live: fx.shaderActive && fx.visible && !fx.screenFullscreen
        smooth: true
        mipmap: false
        visible: false
    }

    // 2. Non-live (one-shot cached!) silhouette snapshot for freeform transparent widgets only.
    // Decoupled from live faceTex so animating cards/widgets NEVER re-run MultiEffect blur passes!
    ShaderEffectSource {
        id: silSnap
        width: fx.width
        height: fx.height
        sourceItem: fx.needsSdf ? fx.sourceNode : null
        textureSize: Qt.size(Math.max(1, Math.round(fx.width * 0.5)), Math.max(1, Math.round(fx.height * 0.5)))
        hideSource: false
        live: false
        smooth: true
        mipmap: false
        visible: false
    }

    Item {
        id: binarySil
        x: -fx.sdfPad
        y: -fx.sdfPad
        width: fx.width + fx.sdfPad * 2
        height: fx.height + fx.sdfPad * 2
        visible: false
        layer.enabled: fx.needsSdf
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(2, Math.round(width * 0.5)), Math.max(2, Math.round(height * 0.5)))

        Rectangle {
            id: whiteBox
            x: fx.sdfPad
            y: fx.sdfPad
            width: fx.width
            height: fx.height
            color: "#ffffff"
            visible: false
            layer.enabled: fx.needsSdf
        }

        MultiEffect {
            x: fx.sdfPad
            y: fx.sdfPad
            width: fx.width
            height: fx.height
            source: fx.needsSdf ? whiteBox : null
            maskEnabled: fx.needsSdf
            maskSource: fx.needsSdf ? silSnap : null
            maskThresholdMin: 0.04
            maskSpreadAtMin: 0.04
        }
    }

    Item {
        id: sdfBlurred
        x: -fx.sdfPad
        y: -fx.sdfPad
        width: fx.width + fx.sdfPad * 2
        height: fx.height + fx.sdfPad * 2
        visible: false
        layer.enabled: fx.needsSdf
        layer.smooth: true
        layer.textureSize: Qt.size(Math.max(2, Math.round(width * 0.5)), Math.max(2, Math.round(height * 0.5)))

        MultiEffect {
            anchors.fill: parent
            source: fx.needsSdf ? binarySil : null
            blurEnabled: fx.needsSdf
            blurMax: 32
            blur: 0.85
        }
    }

    // 3. Single-pass raymarched 3D rounded matte/crystal-glass shader
    ShaderEffect {
        id: glassShader
        x: -fx.pad
        y: -fx.pad
        width: fx.width + fx.pad * 2
        height: fx.height + fx.pad * 2
        visible: fx.shaderActive
        enabled: false

        property variant faceTex: faceTex
        property variant sdfTex: fx.needsSdf ? sdfBlurred : faceTex
        property vector2d widgetSize: Qt.vector2d(fx.width, fx.height)
        property vector2d canvasSize: Qt.vector2d(width, height)
        property vector4d rotRow0: Qt.vector4d(fx.rotM[0], fx.rotM[1], fx.rotM[2], fx.effPersp)
        property vector4d rotRow1: Qt.vector4d(fx.rotM[3], fx.rotM[4], fx.rotM[5], fx.effDepth)
        property vector4d rotRow2: Qt.vector4d(fx.rotM[6], fx.rotM[7], fx.rotM[8], fx.effBevel)
        property vector4d params: Qt.vector4d(fx.effSheen, fx.effShadow, 30.0, fx.sdfPad)
        property vector4d matParams: Qt.vector4d(fx.effGlass, 0.0, 0.0, 0.0)

        fragmentShader: Qt.resolvedUrl("shaders/glass3d.frag.qsb")
    }

    // Non-intrusive hover handler for interactive 3D tilt (never intercepts clicks or scroll)
    HoverHandler {
        id: hoverHandler
        enabled: fx.applied && fx.cfg.hover && !fx.isEditorPreview && !fx.screenFullscreen
        onHoveredChanged: {
            if (!hovered) {
                fx.hoverPitch = 0.0;
                fx.hoverYaw = 0.0;
            }
        }
        onPointChanged: {
            if (!hovered || fx.width < 10 || fx.height < 10) return;
            var nx = Math.max(-0.5, Math.min(0.5, (point.position.x / fx.width) - 0.5)) * 2.0;
            var ny = Math.max(-0.5, Math.min(0.5, (point.position.y / fx.height) - 0.5)) * 2.0;
            var str = fx.main ? fx.main.hoverStrength : 12.0;
            fx.hoverPitch = -ny * str;
            fx.hoverYaw = nx * str;
        }
    }
}
