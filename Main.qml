// Gives any Serpantinum desktop widget a 3D extruded slab look: real 3D pitch/yaw/roll perspective,
// shaded rounded/beveled side thickness, floating projected shadow, glass specular sheen, and interactive cursor hover tilt.
// Host-discovery technique inspired by ignatiliya.widget-tilt (MIT).
import QtQuick
import Quickshell
import qs
import qs.sdk
import qs.widgets
import "Bridge.js" as Bridge

PluginMain {
    id: root

    readonly property bool globalHover3D: plugin ? (plugin.setting("globalHover3D", false) === true) : false
    readonly property real hoverStrength: plugin ? Math.max(4, Math.min(24, Number(plugin.setting("hoverStrength", 12)) || 12)) : 12

    property var hosts: ({})
    property var effects: []
    property Item editor: null
    property Item overlay: null
    property bool touching: false
    property int tries: 0
    property bool gone: false

    readonly property string mark: "eclipsefatima.widget-3d"
    readonly property url probeUrl: Qt.resolvedUrl("Probe.qml")

    Component { id: buttonComp; Button3D { main: root } }
    Component { id: effectComp; Widget3DEffect {} }
    Component { id: overlayComp; Editor3DPanel {} }
    Component {
        id: watchComp
        Connections {
            function onChildrenChanged() { Qt.callLater(root.scan); }
        }
    }

    Connections {
        target: root.editor
        ignoreUnknownSignals: true
        function onSelectedProxyChanged() {
            if (root.editor && root.editor.selectedProxy) {
                root.ensureEffectForProxy(root.editor.selectedProxy);
            }
        }
    }

    function setTypes(map) {
        touching = true;
        WidgetRegistry.pluginTypes = map;
        touching = false;
    }

    function addButtons(fresh) {
        if (gone) return;
        var map = Object.assign({}, WidgetRegistry.pluginTypes);
        var types = WidgetRegistry.types;
        var changed = false;
        for (var key in types) {
            var type = (fresh === true && WidgetRegistry.builtinTypes[key]) ? WidgetRegistry.builtinTypes[key] : types[key];
            var list = type.additionalSettings || [];
            if (list.some(function(x) { return x.mark === mark; })) continue;
            map[key] = Object.assign({}, type, {
                additionalSettings: list.concat([{ mark: mark, row: "top", component: buttonComp }])
            });
            changed = true;
        }
        if (changed) setTypes(map);
    }

    function renewButtons() { addButtons(true); }

    function removeButtons() {
        var map = {};
        var all = WidgetRegistry.pluginTypes;
        for (var key in all) {
            var kept = (all[key].additionalSettings || []).filter(function(x) { return x.mark !== mark; });
            if (WidgetRegistry.isPluginType(key) || kept.length > 0) {
                map[key] = Object.assign({}, all[key], { additionalSettings: kept });
            }
        }
        setTypes(map);
    }

    Connections {
        target: WidgetRegistry
        function onPluginTypesChanged() { if (!root.touching) Qt.callLater(root.addButtons); }
        function onBuiltinTypesChanged() { Qt.callLater(root.renewButtons); }
    }

    function missingScreens() {
        return Quickshell.screens.map(function(s) { return s.name; }).filter(function(n) { return !hosts[n]; });
    }

    function look() {
        tries = 0;
        lookTimer.restart();
    }

    Timer {
        id: lookTimer
        interval: 120 + 400 * root.tries
        onTriggered: {
            if (root.missingScreens().length === 0) return;
            root.probe();
            if (root.missingScreens().length > 0 && ++root.tries < 3) restart();
        }
    }

    function probe() {
        var before = WidgetRegistry.pluginTypes;
        var types = WidgetRegistry.types;
        var fake = {};
        var found = {};
        for (var key in types) {
            var variants = {};
            for (var v in types[key].variants) {
                variants[v] = Object.assign({}, types[key].variants[v], { file: String(probeUrl) });
            }
            fake[key] = Object.assign({}, types[key], { variants: variants });
        }
        Bridge.report = function(item) {
            var loader = item.parent;
            var widget = loader ? loader.parent : null;
            if (widget && widget.parent && widget.customProps !== undefined && widget.screen) {
                found[widget.screen.name] = widget.parent;
            }
        };
        try {
            setTypes(fake);
        } finally {
            setTypes(before);
            Bridge.report = null;
        }
        for (var name in found) {
            if (hosts[name] !== found[name]) watchComp.createObject(root, { target: found[name] });
        }
        hosts = Object.assign({}, hosts, found);
        scan();
    }

    function scan() {
        if (gone) return;
        for (var name in hosts) {
            var host = hosts[name];
            var kids = host ? Array.from(host.children) : [];
            for (var i = 0; i < kids.length; i++) {
                var w = kids[i];
                if (w.customProps === undefined || w.wId === undefined) continue;
                var face = Array.from(w.children).find(function(c) { return c.faceUrl !== undefined; });
                attachEffect(w, face, false);
            }
        }
        if (!editor || !editor.workspaceArea) return;
        var previews = Array.from(editor.workspaceArea.children);
        for (var j = 0; j < previews.length; j++) {
            var p = previews[j];
            if (p && p.wProps !== undefined && p.preview) attachEffect(p, p.preview, true);
        }
    }

    function ensureEffectForProxy(p) {
        if (gone || !p || !p.preview) return null;
        return attachEffect(p, p.preview, true);
    }

    function effectOf(owner) {
        for (var i = 0; i < effects.length; i++) {
            if (effects[i] && effects[i].owner === owner) return effects[i];
        }
        return null;
    }

    function attachEffect(owner, face, isEditor) {
        if (!owner || !face || !face.parent) return null;
        var existing = effectOf(owner);
        if (existing) return existing;
        var fx = effectComp.createObject(face.parent, {
            main: root,
            owner: owner,
            face: face,
            isEditorPreview: !!isEditor
        });
        if (fx) effects = effects.concat([fx]);
        return fx;
    }

    function dropEffect(fx) {
        if (gone) return;
        effects = effects.filter(function(x) { return x !== fx; });
    }

    function seeEditor(ed) {
        if (!ed || !ed.workspaceArea) return;
        if (editor !== ed) {
            editor = ed;
            watchComp.createObject(ed.workspaceArea, { target: ed.workspaceArea });
        }
        scan();
        if (ed.selectedProxy) ensureEffectForProxy(ed.selectedProxy);
    }

    Connections {
        target: WidgetSync
        function onWidgetAdded() { if (root.missingScreens().length > 0) root.look(); }
        function onPresetApplied() { if (root.missingScreens().length > 0) root.look(); }
        function onRedactModeChanged(monitor, active) {
            if (!active) {
                root.editor = null;
                return;
            }
            if (root.editor) {
                root.scan();
                return;
            }
            var name = Object.keys(root.hosts).find(function(n) { return WidgetSync.matchesMonitor(n, monitor); });
            var w = (name && root.hosts[name])
                ? Array.from(root.hosts[name].children).find(function(c) { return c.customProps !== undefined && !c.faceMissing; })
                : null;
            if (!w) return;
            WidgetSync.openRedactor(monitor, String(w.wId));
            if (!root.editor) return;
            root.editor.selectedId = "";
            root.editor.host.targetSelectedWidgetId = "";
        }
    }

    function openEditorPanel(button, redactorRef) {
        if (redactorRef) seeEditor(redactorRef);
        if (!editor || !editor.selectedProxy) return;
        ensureEffectForProxy(editor.selectedProxy);
        if (overlay) {
            overlay.close();
            return;
        }
        var controls = button;
        while (controls.parent && controls.parent !== editor) controls = controls.parent;
        overlay = overlayComp.createObject(editor, {
            main: root,
            editor: editor,
            controls: controls
        });
    }

    onLoaded: {
        addButtons();
        look();
    }

    Connections {
        target: Quickshell
        function onScreensChanged() { root.look(); }
    }

    onUnloading: leave()
    Component.onDestruction: leave()

    function leave() {
        if (gone) return;
        gone = true;
        if (overlay) overlay.close();
        var copy = effects.slice();
        effects = [];
        for (var i = 0; i < copy.length; i++) {
            if (copy[i]) {
                copy[i].off = true;
                copy[i].destroy();
            }
        }
        removeButtons();
    }
}
