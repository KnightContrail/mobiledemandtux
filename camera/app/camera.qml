import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts
import QtMultimedia

ApplicationWindow {
    id: window
    visible: true
    visibility: Window.Maximized
    width: 1280
    height: 752
    title: "Camera"
    color: "#0b0c0e"

    readonly property bool tall: height > width
    property int timer: 0
    property int counting: 0

    component Round: AbstractButton {
        id: button
        property bool lit: false
        implicitWidth: Math.max(72, label.implicitWidth + 32)
        implicitHeight: 56
        Accessible.name: text
        background: Rectangle {
            radius: 28
            color: button.down ? "#3a3f47" : button.lit ? "#e8eaed" : "#22252a"
            border.width: button.visualFocus ? 2 : 0
            border.color: "#e8eaed"
        }
        contentItem: Text {
            id: label
            text: button.text
            color: button.lit ? "#0b0c0e" : "#e8eaed"
            font.pixelSize: 18
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    function press() {
        if (countdown.running) {
            countdown.stop()
            counting = 0
        } else if (timer > 0) {
            counting = timer
            countdown.start()
        } else {
            backend.shoot()
        }
    }

    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: if (--window.counting <= 0) { stop(); backend.shoot() }
    }

    Connections {
        target: backend
        function onSaved(text) { toast.text = text; toastTimer.restart() }
    }

    GridLayout {
        anchors.fill: parent
        columns: window.tall ? 1 : 2
        rowSpacing: 0
        columnSpacing: 0

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            VideoOutput {
                id: video
                objectName: "video"
                anchors.fill: parent
                orientation: backend.angle
                opacity: backend.live ? 1 : 0.3
            }
            Text {
                anchors.centerIn: parent
                visible: window.counting > 0
                text: window.counting
                color: "white"
                font.pixelSize: 160
            }
            ColumnLayout {
                anchors.centerIn: parent
                width: Math.min(parent.width - 48, 520)
                spacing: 24
                visible: !backend.live && window.counting === 0
                Text {
                    Layout.fillWidth: true
                    text: backend.message
                    color: "#e8eaed"
                    font.pixelSize: 24
                    wrapMode: Text.Wrap
                    horizontalAlignment: Text.AlignHCenter
                }
                Round {
                    Layout.alignment: Qt.AlignHCenter
                    visible: !backend.message.startsWith("Starting") && !backend.message.includes("not installed")
                    text: "Turn on camera"
                    lit: true
                    onClicked: backend.switch_to(backend.side)
                }
            }
            Rectangle {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
                visible: toastTimer.running
                radius: 20
                color: "#22252a"
                width: toast.implicitWidth + 40
                height: 44
                Text { id: toast; anchors.centerIn: parent; color: "#e8eaed"; font.pixelSize: 18 }
                Timer { id: toastTimer; interval: 2500 }
            }
        }

        Rectangle {
            Layout.fillWidth: window.tall
            Layout.fillHeight: !window.tall
            Layout.preferredWidth: 148
            Layout.preferredHeight: 148
            color: "#0b0c0e"

            GridLayout {
                anchors.fill: parent
                anchors.margins: 16
                flow: window.tall ? GridLayout.LeftToRight : GridLayout.TopToBottom
                columns: window.tall ? 4 : 1
                rows: window.tall ? 1 : 4

                Round {
                    Layout.alignment: Qt.AlignCenter
                    text: window.timer === 0 ? "Timer off" : "Timer " + window.timer + " s"
                    lit: window.timer > 0
                    onClicked: window.timer = window.timer === 0 ? 3 : window.timer === 3 ? 10 : 0
                }
                AbstractButton {
                    id: shutter
                    Layout.alignment: Qt.AlignCenter
                    implicitWidth: 96
                    implicitHeight: 96
                    enabled: backend.live
                    opacity: enabled ? 1 : 0.35
                    Accessible.name: window.counting > 0 ? "Cancel timer" : "Take picture"
                    onClicked: window.press()
                    background: Rectangle {
                        radius: 48
                        color: "transparent"
                        border { width: 5; color: "white" }
                        Rectangle {
                            anchors { fill: parent; margins: 10 }
                            radius: window.counting > 0 ? 8 : 38
                            color: shutter.down ? "#9aa0a6" : "white"
                        }
                    }
                }
                Round {
                    Layout.alignment: Qt.AlignCenter
                    text: backend.side === "back" ? "Front" : "Back"
                    Accessible.name: "Switch to " + text.toLowerCase() + " camera"
                    enabled: backend.live
                    opacity: enabled ? 1 : 0.35
                    onClicked: backend.switch_to(backend.side === "back" ? "front" : "back")
                }
                AbstractButton {
                    Layout.alignment: Qt.AlignCenter
                    implicitWidth: 96
                    implicitHeight: 72
                    opacity: backend.last !== "" ? 1 : 0
                    enabled: backend.last !== ""
                    Accessible.name: "Open last picture"
                    onClicked: backend.open_last()
                    Image {
                        anchors.fill: parent
                        source: backend.last
                        sourceSize.width: 192
                        autoTransform: true
                        fillMode: Image.PreserveAspectCrop
                    }
                }
            }
        }
    }
}
