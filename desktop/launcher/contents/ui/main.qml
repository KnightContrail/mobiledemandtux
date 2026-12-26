import QtQuick
import QtQuick.Controls.Basic as Basic
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.kcmutils as KCM
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.private.sessions as Sessions

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    hideOnWindowDeactivate: true
    Plasmoid.status: expanded ? PlasmaCore.Types.AcceptingInputStatus : PlasmaCore.Types.PassiveStatus

    readonly property bool searching: runner.query !== ""
    property QtObject apps: null

    function findApps() {
        // The complete list is the longest one the menu offers.
        let best = null
        for (let row = 0; row < rootModel.count; ++row) {
            const model = rootModel.modelForRow(row)
            if (model && (!best || model.count > best.count)) best = model
        }
        apps = best
    }

    Kicker.RootModel {
        id: rootModel
        autoPopulate: true
        appletInterface: root
        appNameFormat: 0
        flat: true
        sorted: true
        showSeparators: false
        showTopLevelItems: false
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        onCountChanged: root.findApps()
        onRefreshed: root.findApps()
        Component.onCompleted: root.findApps()
    }
    Kicker.RunnerModel {
        id: runner
        appletInterface: root
        mergeResults: true
        favoritesModel: rootModel.favoritesModel
        runners: ["krunner_services", "krunner_systemsettings", "calculator"]
    }
    Sessions.SessionManagement { id: session }

    compactRepresentation: MouseArea {
        id: button
        activeFocusOnTab: true
        Accessible.name: "Start"
        Accessible.role: Accessible.Button
        Layout.minimumWidth: height
        property bool wasOpen: false
        onPressed: wasOpen = root.expanded
        onClicked: root.expanded = !wasOpen
        Image {
            anchors.centerIn: parent
            width: Math.min(parent.width, parent.height) * 0.62
            height: width
            sourceSize: Qt.size(width * 2, height * 2)
            source: Qt.resolvedUrl("globe.svg")
        }
    }

    fullRepresentation: Item {
        id: menu
        Layout.preferredWidth: 720
        Layout.preferredHeight: 620
        Layout.minimumWidth: 480
        Layout.minimumHeight: 420

        Connections {
            target: root
            function onExpandedChanged() {
                if (!root.expanded) return
                search.text = ""
                grid.positionViewAtBeginning()
                // The cursor only goes to the search box for a real keyboard. A tap there
                // opens the on-screen one.
                grid.forceActiveFocus()
            }
        }
        Keys.onPressed: event => {
            if (event.text.trim() !== "" && !search.activeFocus) {
                search.forceActiveFocus()
                search.text += event.text
                event.accepted = true
            }
        }
        Keys.onEscapePressed: root.expanded = false

        component FootButton: Basic.AbstractButton {
            id: foot
            property string iconName
            Layout.fillWidth: true
            implicitHeight: 52
            Accessible.name: text
            background: Rectangle { radius: 6; color: foot.down || foot.hovered ? "#22252a" : "transparent" }
            contentItem: RowLayout {
                spacing: 10
                Item { Layout.fillWidth: true }
                Kirigami.Icon { source: foot.iconName; implicitWidth: 22; implicitHeight: 22; color: "#e8eaed"; isMask: true }
                Text { text: foot.text; color: "#e8eaed"; font.pixelSize: 16 }
                Item { Layout.fillWidth: true }
            }
        }

        Rectangle { anchors.fill: parent; radius: 6; color: "#0e1013" }

        ColumnLayout {
            anchors { fill: parent; margins: 16 }
            spacing: 12

            Basic.TextField {
                id: search
                Layout.fillWidth: true
                implicitHeight: 52
                leftPadding: 24
                rightPadding: 24
                placeholderText: "Search apps"
                placeholderTextColor: "#9aa0a6"
                color: "#e8eaed"
                font.pixelSize: 18
                inputMethodHints: Qt.ImhNoPredictiveText
                background: Rectangle { radius: 26; color: "#22252a"; border.color: "#8ab4f8"; border.width: search.activeFocus ? 1 : 0 }
                onTextChanged: runner.query = text
                onAccepted: if (grid.count > 0) grid.launch(0)
            }

            GridView {
                id: grid
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                focus: true
                readonly property int columns: Math.max(3, Math.floor(width / 128))
                cellWidth: Math.floor(width / columns)
                cellHeight: 124
                model: root.searching ? (runner.count > 0 ? runner.modelForRow(0) : null) : root.apps
                function launch(index) {
                    if (model && model.trigger(index, "", null)) root.expanded = false
                }
                Keys.onReturnPressed: launch(currentIndex)

                Basic.ScrollBar.vertical: Basic.ScrollBar { }

                delegate: Basic.AbstractButton {
                    id: app
                    required property int index
                    required property var model
                    width: grid.cellWidth
                    height: grid.cellHeight
                    Accessible.name: model.display
                    onClicked: grid.launch(index)
                    background: Rectangle {
                        anchors { fill: parent; margins: 4 }
                        radius: 8
                        color: app.down ? "#3a3f47" : app.hovered ? "#22252a" : "transparent"
                        border { color: "#8ab4f8"; width: app.GridView.isCurrentItem && grid.activeFocus && !app.hovered ? 1 : 0 }
                    }
                    contentItem: Item {
                        Kirigami.Icon {
                            id: picture
                            anchors { top: parent.top; topMargin: 14; horizontalCenter: parent.horizontalCenter }
                            width: 52
                            height: 52
                            source: app.model.decoration
                        }
                        Text {
                            anchors { top: picture.bottom; topMargin: 8; left: parent.left; right: parent.right; leftMargin: 8; rightMargin: 8 }
                            text: app.model.display
                            color: "#e8eaed"
                            font.pixelSize: 14
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }
                }

                Text {
                    anchors.centerIn: parent
                    visible: grid.count === 0 && root.searching && !runner.querying
                    text: "No apps match “" + runner.query + "”"
                    color: "#9aa0a6"
                    font.pixelSize: 17
                }
            }

            RowLayout {
                Layout.fillWidth: true
                FootButton { text: "Settings"; iconName: "configure"; onClicked: { root.expanded = false; KCM.KCMLauncher.openSystemSettings("") } }
                FootButton { text: "Lock"; iconName: "system-lock-screen"; onClicked: { root.expanded = false; session.lock() } }
                FootButton { text: "Power"; iconName: "system-shutdown"; onClicked: { root.expanded = false; session.requestLogoutPrompt() } }
            }
        }
    }
}
