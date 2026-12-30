import QtQuick
import qs
import qs.sdk
import "Math3D.js" as M3D

Item {
    id: root

    property var main: null
    property var redactor: null
    property var widgetData: null

    readonly property bool usable: !!(redactor && redactor.workspaceArea && redactor.setWidgetProperty)
    readonly property bool is3D: {
        if (!widgetData) return false;
        var c = M3D.readConfig(widgetData, false);
        return M3D.isActive(c);
    }

    implicitWidth: usable ? btn.width : 0
    implicitHeight: usable ? btn.height : 0
    visible: usable

    Component.onCompleted: if (usable && main) main.seeEditor(redactor)
    onUsableChanged: if (usable && main) main.seeEditor(redactor)

    PluginIconButton {
        id: btn
        size: Math.round(Scaler.s(34))
        icon: "󰆧"
        iconFontSize: Math.round(Scaler.s(16))
        cornerRadius: ThemeBackend.borderRadius
        accentColor: root.is3D ? ThemeBackend.blue : ThemeBackend.surface0
        textColor: root.is3D ? ThemeBackend.base : ThemeBackend.text
        onClicked: if (root.main) root.main.openEditorPanel(root, root.redactor)
    }
}
