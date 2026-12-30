import QtQuick
import "Bridge.js" as Bridge

Item {
    property var plugin: null
    Component.onCompleted: if (Bridge.report) Bridge.report(this)
}
