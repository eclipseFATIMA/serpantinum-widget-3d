import QtQuick
import QtQuick.Layouts
import qs
import qs.sdk
import "Math3D.js" as M3D

Item {
    id: overlay

    required property var main
    required property var editor
    property Item controls: null

    anchors.fill: parent
    z: 9999

    readonly property var proxy: editor ? editor.selectedProxy : null
    readonly property var targetEffect: {
        if (!proxy || !main) return null;
        return main.effectOf(proxy) || main.ensureEffectForProxy(proxy);
    }
    readonly property var savedProps: (proxy && proxy.wProps) ? proxy.wProps : ({})

    property var _liveTarget: null

    property real pitchVal: 0
    property real yawVal: 0
    property real rollVal: 0
    property real depthVal: 14
    property real bevelVal: 0.60
    property real sheenVal: 0.45
    property real shadowVal: 0.55
    property bool glassVal: false
    property bool hoverVal: true
    property bool enabledVal: false

    function tr(key, fb) {
        return (main && main.plugin && main.plugin.t) ? main.plugin.t(key, fb) : fb;
    }

    function _clearOldLive() {
        if (_liveTarget && _liveTarget !== targetEffect) {
            _liveTarget.liveConfig = null;
        }
        _liveTarget = targetEffect;
    }

    function _loadFromProxy() {
        _clearOldLive();
        var c = M3D.readConfig(savedProps, false);
        enabledVal = M3D.isActive(c);
        pitchVal = c.pitch;
        yawVal = c.yaw;
        rollVal = c.roll;
        depthVal = c.enabled ? c.depth : 14;
        bevelVal = c.enabled ? c.bevel : 0.60;
        sheenVal = c.enabled ? c.sheen : 0.45;
        shadowVal = c.enabled ? c.shadow : 0.55;
        glassVal = c.glass === true;
        hoverVal = c.hover;
        _pushLive();
    }

    function _pushLive() {
        _clearOldLive();
        if (!targetEffect) return;
        targetEffect.liveConfig = {
            enabled: enabledVal,
            pitch: pitchVal,
            yaw: yawVal,
            roll: rollVal,
            depth: depthVal,
            bevel: bevelVal,
            perspective: 1050,
            sheen: sheenVal,
            shadow: shadowVal,
            glass: glassVal,
            hover: hoverVal
        };
    }

    function _commit() {
        if (!editor || !proxy || !editor.setWidgetProperty) return;
        var active = enabledVal && (Math.abs(pitchVal) > 0.05 || Math.abs(yawVal) > 0.05 || Math.abs(rollVal) > 0.05 || depthVal > 0.5 || glassVal || hoverVal);
        editor.setWidgetProperty("w3dEnabled", active);
        editor.setWidgetProperty("w3dPitch", active ? Math.round(pitchVal) : 0);
        editor.setWidgetProperty("w3dYaw", active ? Math.round(yawVal) : 0);
        editor.setWidgetProperty("w3dRoll", active ? Math.round(rollVal) : 0);
        editor.setWidgetProperty("w3dDepth", active ? Math.round(depthVal) : 0);
        editor.setWidgetProperty("w3dBevel", active ? Math.round(bevelVal * 100) / 100 : 0);
        editor.setWidgetProperty("w3dSheen", active ? Math.round(sheenVal * 100) / 100 : 0);
        editor.setWidgetProperty("w3dShadow", active ? Math.round(shadowVal * 100) / 100 : 0);
        editor.setWidgetProperty("w3dGlass", active ? glassVal : false);
        editor.setWidgetProperty("w3dHover", active ? hoverVal : false);
    }

    function applyPreset(preset) {
        if (!preset) return;
        enabledVal = preset.id !== "flat";
        pitchVal = preset.pitch;
        yawVal = preset.yaw;
        rollVal = preset.roll;
        depthVal = preset.depth;
        bevelVal = preset.bevel;
        sheenVal = preset.sheen;
        shadowVal = preset.shadow;
        if (preset.id === "flat") glassVal = false;
        hoverVal = preset.hover;
        _pushLive();
        _commit();
    }

    function close() {
        if (_liveTarget) _liveTarget.liveConfig = null;
        if (targetEffect) targetEffect.liveConfig = null;
        _liveTarget = null;
        if (main && main.overlay === overlay) main.overlay = null;
        destroy();
    }

    Component.onCompleted: _loadFromProxy()
    onTargetEffectChanged: _pushLive()
    onProxyChanged: {
        if (!proxy) close();
        else _loadFromProxy();
    }

    Shortcut {
        sequence: "Escape"
        onActivated: overlay.close()
    }

    // Click outside panel closes it cleanly
    MouseArea {
        anchors.fill: parent
        onClicked: overlay.close()
    }

    PluginCard {
        id: panel
        width: Math.round(Scaler.s(316))
        height: Math.min(parent.height - Math.round(Scaler.s(40)), panelCol.implicitHeight + Math.round(Scaler.s(24)))
        x: Math.max(Math.round(Scaler.s(16)), parent.width - width - Math.round(Scaler.s(20)))
        y: Math.max(Math.round(Scaler.s(20)), Math.round((parent.height - height) * 0.5))
        baseColor: ThemeBackend.base

        // Block outside click-through on the panel itself
        MouseArea { anchors.fill: parent }

        Flickable {
            anchors.fill: parent
            anchors.margins: Math.round(Scaler.s(12))
            clip: true
            contentWidth: width
            contentHeight: panelCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: panelCol
                width: parent.width
                spacing: Math.round(Scaler.s(10))

                // Header
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Math.round(Scaler.s(8))

                    PluginIcon {
                        text: "󰆧"
                        font.pixelSize: Math.round(Scaler.s(17))
                        color: ThemeBackend.blue
                    }

                    PluginText {
                        Layout.fillWidth: true
                        text: overlay.tr("ed_title", "3D widgets")
                        textFormat: Text.PlainText
                        font.pixelSize: Math.round(Scaler.s(14))
                        font.bold: true
                    }

                    PluginIconButton {
                        icon: "󰦛"
                        size: Math.round(Scaler.s(28))
                        iconFontSize: Math.round(Scaler.s(14))
                        accentColor: ThemeBackend.surface1
                        textColor: ThemeBackend.text
                        onClicked: overlay.applyPreset(M3D.PRESETS[0])
                    }

                    PluginIconButton {
                        icon: "󰅖"
                        size: Math.round(Scaler.s(28))
                        iconFontSize: Math.round(Scaler.s(14))
                        accentColor: ThemeBackend.surface1
                        textColor: ThemeBackend.text
                        onClicked: overlay.close()
                    }
                }

                // Presets card
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: presetCol.implicitHeight + Math.round(Scaler.s(16))
                    radius: ThemeBackend.borderRadius
                    color: ThemeBackend.surface0

                    ColumnLayout {
                        id: presetCol
                        anchors.fill: parent
                        anchors.margins: Math.round(Scaler.s(8))
                        spacing: Math.round(Scaler.s(6))

                        PluginText {
                            text: overlay.tr("ed_presets", "Presets")
                            textFormat: Text.PlainText
                            font.pixelSize: Math.round(Scaler.s(11))
                            font.bold: true
                            color: ThemeBackend.subtext0
                        }

                        GridLayout {
                            Layout.fillWidth: true
                            columns: 3
                            columnSpacing: Math.round(Scaler.s(6))
                            rowSpacing: Math.round(Scaler.s(6))

                            Repeater {
                                model: M3D.PRESETS

                                PluginButton {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: Math.round(Scaler.s(28))
                                    horizontalPadding: Math.round(Scaler.s(6))
                                    textFontSize: Math.round(Scaler.s(11))
                                    text: overlay.tr("p_" + modelData.id, modelData.id)
                                    accentColor: ThemeBackend.surface1
                                    textColor: ThemeBackend.text
                                    onClicked: overlay.applyPreset(modelData)
                                }
                            }
                        }
                    }
                }

                // Angles card (Pitch X, Yaw Y, Roll Z)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: angleCol.implicitHeight + Math.round(Scaler.s(18))
                    radius: ThemeBackend.borderRadius
                    color: ThemeBackend.surface0

                    ColumnLayout {
                        id: angleCol
                        anchors.fill: parent
                        anchors.margins: Math.round(Scaler.s(9))
                        spacing: Math.round(Scaler.s(8))

                        // Pitch X
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(3))
                            RowLayout {
                                Layout.fillWidth: true
                                PluginText {
                                    Layout.fillWidth: true
                                    text: overlay.tr("ed_pitch", "Pitch (X)")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                }
                                PluginText {
                                    text: Math.round(overlay.pitchVal) + "°"
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    color: ThemeBackend.blue
                                }
                            }
                            PluginSlider {
                                Layout.fillWidth: true
                                from: -40; to: 40; stepSize: 1
                                Binding on value { value: overlay.pitchVal }
                                accentColor: ThemeBackend.blue
                                onMoved: function(v) {
                                    overlay.enabledVal = true;
                                    overlay.pitchVal = v;
                                    overlay._pushLive();
                                    if (!isDragging) overlay._commit();
                                }
                                onDragFinished: overlay._commit()
                            }
                        }

                        // Yaw Y
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(3))
                            RowLayout {
                                Layout.fillWidth: true
                                PluginText {
                                    Layout.fillWidth: true
                                    text: overlay.tr("ed_yaw", "Yaw (Y)")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                }
                                PluginText {
                                    text: Math.round(overlay.yawVal) + "°"
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    color: ThemeBackend.blue
                                }
                            }
                            PluginSlider {
                                Layout.fillWidth: true
                                from: -40; to: 40; stepSize: 1
                                Binding on value { value: overlay.yawVal }
                                accentColor: ThemeBackend.blue
                                onMoved: function(v) {
                                    overlay.enabledVal = true;
                                    overlay.yawVal = v;
                                    overlay._pushLive();
                                    if (!isDragging) overlay._commit();
                                }
                                onDragFinished: overlay._commit()
                            }
                        }

                        // Roll Z
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(3))
                            RowLayout {
                                Layout.fillWidth: true
                                PluginText {
                                    Layout.fillWidth: true
                                    text: overlay.tr("ed_roll", "Roll (Z)")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                }
                                PluginText {
                                    text: Math.round(overlay.rollVal) + "°"
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    color: ThemeBackend.blue
                                }
                            }
                            PluginSlider {
                                Layout.fillWidth: true
                                from: -25; to: 25; stepSize: 1
                                Binding on value { value: overlay.rollVal }
                                accentColor: ThemeBackend.blue
                                onMoved: function(v) {
                                    overlay.enabledVal = true;
                                    overlay.rollVal = v;
                                    overlay._pushLive();
                                    if (!isDragging) overlay._commit();
                                }
                                onDragFinished: overlay._commit()
                            }
                        }
                    }
                }

                // Material & Depth card (Thickness, Edge Bevel, Glass Sheen, Shadow, Hover 3D)
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: matCol.implicitHeight + Math.round(Scaler.s(18))
                    radius: ThemeBackend.borderRadius
                    color: ThemeBackend.surface0

                    ColumnLayout {
                        id: matCol
                        anchors.fill: parent
                        anchors.margins: Math.round(Scaler.s(9))
                        spacing: Math.round(Scaler.s(8))

                        // Matte vs Crystal Glass material toggle
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(8))

                            PluginText {
                                Layout.fillWidth: true
                                text: overlay.tr("ed_glass", "Glass material")
                                textFormat: Text.PlainText
                                font.pixelSize: Math.round(Scaler.s(11))
                                font.bold: true
                            }

                            PluginSwitch {
                                checked: overlay.glassVal
                                accentColor: ThemeBackend.blue
                                onToggled: function(val) {
                                    overlay.enabledVal = true;
                                    overlay.glassVal = val;
                                    overlay._pushLive();
                                    overlay._commit();
                                }
                            }
                        }

                        // 3D Thickness
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(3))
                            RowLayout {
                                Layout.fillWidth: true
                                PluginText {
                                    Layout.fillWidth: true
                                    text: overlay.tr("ed_depth", "3D thickness")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                }
                                PluginText {
                                    text: Math.round(overlay.depthVal) + " px"
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    color: ThemeBackend.blue
                                }
                            }
                            PluginSlider {
                                Layout.fillWidth: true
                                from: 0; to: 28; stepSize: 1
                                Binding on value { value: overlay.depthVal }
                                accentColor: ThemeBackend.blue
                                onMoved: function(v) {
                                    overlay.enabledVal = true;
                                    overlay.depthVal = v;
                                    overlay._pushLive();
                                    if (!isDragging) overlay._commit();
                                }
                                onDragFinished: overlay._commit()
                            }
                        }

                        // Edge bevel / rounding
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(3))
                            RowLayout {
                                Layout.fillWidth: true
                                PluginText {
                                    Layout.fillWidth: true
                                    text: overlay.tr("ed_bevel", "Edge bevel")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                }
                                PluginText {
                                    text: Math.round(overlay.bevelVal * 100) + "%"
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    color: ThemeBackend.blue
                                }
                            }
                            PluginSlider {
                                Layout.fillWidth: true
                                from: 0; to: 1; stepSize: 0.05
                                Binding on value { value: overlay.bevelVal }
                                accentColor: ThemeBackend.blue
                                onMoved: function(v) {
                                    overlay.enabledVal = true;
                                    overlay.bevelVal = v;
                                    overlay._pushLive();
                                    if (!isDragging) overlay._commit();
                                }
                                onDragFinished: overlay._commit()
                            }
                        }

                        // Glass sheen
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(3))
                            RowLayout {
                                Layout.fillWidth: true
                                PluginText {
                                    Layout.fillWidth: true
                                    text: overlay.tr("ed_sheen", "Glass sheen")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                }
                                PluginText {
                                    text: Math.round(overlay.sheenVal * 100) + "%"
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    color: ThemeBackend.blue
                                }
                            }
                            PluginSlider {
                                Layout.fillWidth: true
                                from: 0; to: 1; stepSize: 0.05
                                Binding on value { value: overlay.sheenVal }
                                accentColor: ThemeBackend.blue
                                onMoved: function(v) {
                                    overlay.enabledVal = true;
                                    overlay.sheenVal = v;
                                    overlay._pushLive();
                                    if (!isDragging) overlay._commit();
                                }
                                onDragFinished: overlay._commit()
                            }
                        }

                        // 3D Shadow
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(3))
                            RowLayout {
                                Layout.fillWidth: true
                                PluginText {
                                    Layout.fillWidth: true
                                    text: overlay.tr("ed_shadow", "3D shadow")
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                }
                                PluginText {
                                    text: Math.round(overlay.shadowVal * 100) + "%"
                                    textFormat: Text.PlainText
                                    font.pixelSize: Math.round(Scaler.s(11))
                                    font.bold: true
                                    color: ThemeBackend.blue
                                }
                            }
                            PluginSlider {
                                Layout.fillWidth: true
                                from: 0; to: 1; stepSize: 0.05
                                Binding on value { value: overlay.shadowVal }
                                accentColor: ThemeBackend.blue
                                onMoved: function(v) {
                                    overlay.enabledVal = true;
                                    overlay.shadowVal = v;
                                    overlay._pushLive();
                                    if (!isDragging) overlay._commit();
                                }
                                onDragFinished: overlay._commit()
                            }
                        }

                        // Interactive hover 3D toggle
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Math.round(Scaler.s(8))

                            PluginText {
                                Layout.fillWidth: true
                                text: overlay.tr("ed_hover", "Hover 3D tilt")
                                textFormat: Text.PlainText
                                font.pixelSize: Math.round(Scaler.s(11))
                            }

                            PluginSwitch {
                                checked: overlay.hoverVal
                                accentColor: ThemeBackend.blue
                                onToggled: function(val) {
                                    overlay.enabledVal = true;
                                    overlay.hoverVal = val;
                                    overlay._pushLive();
                                    overlay._commit();
                                }
                            }
                        }
                    }
                }

                // Done button
                PluginButton {
                    Layout.fillWidth: true
                    implicitHeight: Math.round(Scaler.s(32))
                    icon: "󰄬"
                    text: overlay.tr("ed_done", "Done")
                    accentColor: ThemeBackend.blue
                    textColor: ThemeBackend.base
                    onClicked: {
                        overlay._commit();
                        overlay.close();
                    }
                }
            }
        }
    }
}
