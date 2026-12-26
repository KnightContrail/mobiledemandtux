import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtQuick.Window
import org.kde.layershell 1.0 as LayerShell

// Two windows: a strip at the top edge that waits for a swipe, and the menu itself.
Window {
    id: strip
    visible: true
    color: "transparent"
    width: 420
    height: 28
    LayerShell.Window.scope: "t1550-swipe"
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone

    Rectangle {
        anchors { top: parent.top; topMargin: 3; horizontalCenter: parent.horizontalCenter }
        width: 96
        height: 4
        radius: 2
        color: "#9aa0a6"
        opacity: 0.6
    }
    MouseArea {
        anchors.fill: parent
        property real from: 0
        onPressed: mouse => from = mouse.y
        onPositionChanged: mouse => { if (mouse.y - from > 24) menu.open() }
    }

    Window {
        id: menu
        visible: false
        color: "transparent"
        transientParent: null
        width: Screen.width
        height: Screen.height
        LayerShell.Window.scope: "t1550-menu"
        LayerShell.Window.layer: LayerShell.Window.LayerOverlay
        LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorBottom | LayerShell.Window.AnchorLeft | LayerShell.Window.AnchorRight
        LayerShell.Window.exclusionZone: -1
        LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityOnDemand

        function open() {
            if (visible) return
            visible = true
            backend.refresh()
        }
        function go(name) { visible = false; backend.open(name) }

        component Tile: AbstractButton {
            id: tile
            property string iconName
            property bool on: false
            property string note: ""
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            implicitHeight: 76
            Accessible.role: checkable ? Accessible.CheckBox : Accessible.Button
            Accessible.name: text
            background: Rectangle {
                radius: 6
                color: tile.down ? "#3a3f47" : tile.on ? "#e8eaed" : "#22252a"
                border.width: tile.visualFocus ? 2 : 0
                border.color: "#8ab4f8"
            }
            contentItem: RowLayout {
                spacing: 12
                Button {
                    // Button only for its themed icon, so no extra KDE module is needed.
                    Layout.leftMargin: 6
                    enabled: false
                    padding: 0
                    icon.name: tile.iconName
                    icon.width: 26
                    icon.height: 26
                    icon.color: tile.on ? "#0b0c0e" : "#e8eaed"
                    display: AbstractButton.IconOnly
                    background: null
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Text {
                        Layout.fillWidth: true
                        text: tile.text
                        color: tile.on ? "#0b0c0e" : "#e8eaed"
                        font.pixelSize: 17
                        elide: Text.ElideRight
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: tile.note
                        color: tile.on ? "#3c4043" : "#9aa0a6"
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                }
            }
        }

        component Level: Slider {
            id: level
            Layout.fillWidth: true
            implicitHeight: 48
            background: Rectangle {
                y: (level.height - height) / 2
                width: level.width
                height: 10
                radius: 5
                color: "#22252a"
                Rectangle { width: level.visualPosition * parent.width; height: 10; radius: 5; color: "#e8eaed" }
            }
            handle: Rectangle {
                x: level.visualPosition * (level.width - width)
                y: (level.height - height) / 2
                width: 32; height: 32; radius: 16
                color: level.pressed ? "#bdc1c6" : "white"
            }
        }

        MouseArea { anchors.fill: parent; onClicked: menu.visible = false }
        Shortcut { sequence: "Escape"; onActivated: menu.visible = false }

        Rectangle {
            id: sheet
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width - 32, 760)
            height: content.implicitHeight + 40
            y: menu.visible ? 8 : -height
            Behavior on y { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            radius: 8
            color: "#0e1013"
            border.color: "#2a2e34"

            MouseArea {
                anchors.fill: parent
                property real from: 0
                onPressed: mouse => from = mouse.y
                onPositionChanged: mouse => { if (from - mouse.y > 60) menu.visible = false }
            }

            ColumnLayout {
                id: content
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 20 }
                spacing: 14

                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        id: clock
                        property date now: new Date()
                        text: Qt.formatTime(now, Qt.locale().timeFormat(Locale.ShortFormat))
                        color: "#e8eaed"
                        font.pixelSize: 30
                    }
                    Text {
                        Layout.fillWidth: true
                        Layout.leftMargin: 12
                        text: Qt.formatDate(clock.now, "dddd, MMMM d")
                        color: "#9aa0a6"
                        font.pixelSize: 17
                    }
                    Text {
                        visible: (backend.state.battery ?? "") !== ""
                        text: (backend.state.battery ?? "") + "%" + (backend.state.charging ? ", charging" : "")
                        color: "#e8eaed"
                        font.pixelSize: 17
                    }
                    Timer { interval: 1000; running: menu.visible; repeat: true; triggeredOnStart: true; onTriggered: clock.now = new Date() }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: sheet.width > 620 ? 3 : 2
                    rowSpacing: 10
                    columnSpacing: 10
                    Tile {
                        text: "Wi-Fi"; iconName: "network-wireless-symbolic"; on: backend.state.wifi ?? false
                        note: on ? (backend.state.network || "Not connected") : "Off"
                        onClicked: backend.toggle("wifi", !on)
                    }
                    Tile {
                        text: "Bluetooth"; iconName: "bluetooth-active-symbolic"; on: backend.state.bluetooth ?? false
                        note: on ? "On" : "Off"
                        onClicked: backend.toggle("bluetooth", !on)
                    }
                    Tile {
                        text: "Auto-rotate"; iconName: "object-rotate-right-symbolic"; on: backend.state.rotate ?? false
                        note: on ? "On" : "Off"
                        onClicked: backend.toggle("rotate", !on)
                    }
                    Tile {
                        text: "Touch keyboard"; iconName: "input-keyboard-virtual"; on: backend.state.keyboard ?? false
                        note: on ? "On" : "Off"
                        onClicked: backend.toggle("keyboard", !on)
                    }
                    Tile {
                        visible: backend.state.hasCamera ?? false
                        text: on ? "Camera on" : "Camera off"; iconName: "camera-video-symbolic"; on: backend.state.camera ?? false
                        onClicked: backend.toggle("camera", !on)
                    }
                    Tile {
                        visible: backend.state.hasScanner ?? false
                        text: "Scan barcode"; iconName: "view-barcode-qr"
                        onClicked: menu.go("scan")
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: (backend.state.brightness ?? -1) >= 0
                    spacing: 14
                    Text { text: "Brightness"; color: "#9aa0a6"; font.pixelSize: 15; Layout.preferredWidth: 88 }
                    Level {
                        Accessible.name: "Brightness"
                        value: Math.max(backend.state.brightness ?? 0, 0)
                        onMoved: backend.set_brightness(value)
                    }
                }
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 14
                    AbstractButton {
                        Layout.preferredWidth: 88
                        implicitHeight: 48
                        Accessible.name: backend.state.muted ? "Unmute" : "Mute"
                        onClicked: backend.toggle("muted", !(backend.state.muted ?? false))
                        contentItem: Text {
                            text: backend.state.muted ? "Muted" : "Volume"
                            color: backend.state.muted ? "#f28b82" : "#9aa0a6"
                            font.pixelSize: 15
                            verticalAlignment: Text.AlignVCenter
                        }
                    }
                    Level {
                        Accessible.name: "Volume"
                        value: Math.min(backend.state.volume ?? 0, 1)
                        onMoved: backend.set_volume(value)
                    }
                }

                GridLayout {
                    Layout.fillWidth: true
                    columns: sheet.width > 620 ? 4 : 2
                    rowSpacing: 10
                    columnSpacing: 10
                    Tile { text: "Screenshot"; iconName: "camera-photo-symbolic"; onClicked: menu.go("screenshot") }
                    Tile { text: "Settings"; iconName: "configure"; onClicked: menu.go("settings") }
                    Tile { text: "Lock"; iconName: "system-lock-screen-symbolic"; onClicked: menu.go("lock") }
                    Tile { text: "Power"; iconName: "system-shutdown-symbolic"; onClicked: menu.go("power") }
                }
            }
        }
    }
}
