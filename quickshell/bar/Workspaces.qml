import Quickshell
import QtQuick
import "../components"
import "../services"

// niri workspaces on one output. Inactive workspaces are grey dots; a
// single primary indicator slides to the active one, its leading edge
// moving first so it stretches like an MD3 tab indicator.
// After the dots: the active workspace's name, which slides up/down with
// the switch (niri's workspaces are a vertical strip). Click it to rename
// (Enter, Mod+R or a click anywhere else saves; an empty name clears it;
// Esc cancels).
Pill {
    id: root

    property string output: ""
    readonly property Item editorItem: editorBox   // the bar hit-tests clicks against it
    readonly property var list: Niri.workspacesOn(output)
    readonly property int activeIndex: list.findIndex(w => w.is_active)

    readonly property int dot: 8
    readonly property int activeWidth: 22
    readonly property int gap: 5

    padding: 9
    visible: list.length > 0
    interactive: true
    onWheel: w => Niri.focusWorkspaceRelative(w.angleDelta.y < 0 ? 1 : -1)

    Item {
        implicitWidth: Math.max(0, root.list.length * (root.dot + root.gap) - root.gap)
                       + (root.activeIndex >= 0 ? root.activeWidth - root.dot : 0)
        implicitHeight: root.dot

        Row {
            spacing: root.gap

            Repeater {
                // An integer model keeps delegates alive across niri updates
                // (the list itself is a fresh array each event), so the
                // width/opacity Behaviors actually animate.
                model: root.list.length

                Rectangle {
                    id: ws
                    required property int index
                    readonly property var info: root.list[index] ?? ({})
                    readonly property bool active: index === root.activeIndex

                    width: active ? root.activeWidth : root.dot
                    height: root.dot
                    radius: root.dot / 2
                    color: Colors.outline
                    opacity: active ? 0 : 1

                    Behavior on width { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
                    Behavior on opacity { NumberAnimation { duration: 200 } }

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -4
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Niri.focusWorkspace(ws.info)
                    }
                }
            }
        }

        // Sliding indicator. Its edges animate separately: the edge leading
        // in the direction of travel is fast, the trailing one lags, so the
        // pill stretches toward the target and then catches up.
        Rectangle {
            id: indicator
            visible: root.activeIndex >= 0

            readonly property real targetLeft: Math.max(0, root.activeIndex) * (root.dot + root.gap)
            property bool movingRight: true
            property real edgeL: targetLeft
            property real edgeR: targetLeft + root.activeWidth

            onTargetLeftChanged: {
                movingRight = targetLeft > edgeL;
                edgeL = targetLeft;
                edgeR = targetLeft + root.activeWidth;
            }

            Behavior on edgeL { NumberAnimation { duration: indicator.movingRight ? 380 : 180; easing.type: Easing.OutCubic } }
            Behavior on edgeR { NumberAnimation { duration: indicator.movingRight ? 180 : 380; easing.type: Easing.OutCubic } }

            x: edgeL
            width: edgeR - edgeL
            height: root.dot
            radius: root.dot / 2
            color: Colors.primary
        }
    }

    // ---------------- active workspace name ----------------
    Item {
        id: nameBox

        readonly property var ws: root.list[root.activeIndex] ?? null
        // Just-saved name, shown until niri reports it (no flash of the old one).
        property var pending: null      // { id, name }
        readonly property string wsName: ws && pending && pending.id === ws.id ? pending.name : (ws?.name ?? "")
        readonly property string label: ws ? (wsName || "Workspace " + ws.idx) : ""
        readonly property bool named: wsName !== ""
        Timer { id: pendingTimeout; interval: 3000; onTriggered: nameBox.pending = null }
        onWsChanged: if (pending && ws && ws.id === pending.id && (ws.name ?? "") === pending.name) pending = null
        readonly property bool editing: Ui.renamingOutput !== "" && Ui.renamingOutput === root.output
        property int lastIdx: -1

        implicitHeight: Theme.pillHeight - 4
        implicitWidth: editing ? Math.max(110, editor.contentWidth + 16) : incoming.implicitWidth
        Behavior on implicitWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        clip: true

        function sync() {
            if (root.activeIndex === lastIdx || lastIdx < 0 || !ws) {
                lastIdx = root.activeIndex;
                if (!slideAnim.running) incoming.text = label;
                return;
            }
            // Moving down the strip: content moves up, so the old name exits
            // upward and the new one comes in from below (and vice versa).
            const dir = root.activeIndex > lastIdx ? 1 : -1;
            lastIdx = root.activeIndex;
            Ui.renamingOutput = "";
            slideAnim.stop();
            outgoing.text = incoming.text;
            incoming.text = label;
            outY.from = 0; outY.to = -dir * height;
            inY.from = dir * height; inY.to = 0;
            slideAnim.start();
        }
        onLabelChanged: Qt.callLater(sync)
        Connections { target: root; function onActiveIndexChanged() { Qt.callLater(nameBox.sync); } }
        Component.onCompleted: sync()

        component NameText: Text {
            anchors.verticalCenter: undefined
            height: nameBox.height
            verticalAlignment: Text.AlignVCenter
            color: nameBox.named ? Colors.surfaceText : Colors.surfaceVariantText
            font.family: Theme.font
            font.pixelSize: Theme.fontSize
            font.weight: Font.Medium
        }
        NameText { id: outgoing; visible: slideAnim.running }
        NameText { id: incoming; visible: !nameBox.editing }

        ParallelAnimation {
            id: slideAnim
            NumberAnimation { id: outY; target: outgoing; property: "y"; duration: 300; easing.type: Easing.OutCubic }
            NumberAnimation { id: inY; target: incoming; property: "y"; duration: 300; easing.type: Easing.OutCubic }
            NumberAnimation { target: outgoing; property: "opacity"; from: 1; to: 0; duration: 220 }
            NumberAnimation { target: incoming; property: "opacity"; from: 0; to: 1; duration: 260 }
        }

        MouseArea {
            anchors.fill: parent
            visible: !nameBox.editing
            cursorShape: Qt.IBeamCursor
            onClicked: {
                if (!nameBox.ws) return;
                if (!nameBox.ws.is_focused) Niri.focusWorkspace(nameBox.ws);   // rename acts on the focused one
                Ui.renamingOutput = root.output;
            }
        }

        // Inline editor (the bar takes keyboard focus while it's open).
        Rectangle {
            id: editorBox
            anchors.fill: parent
            visible: nameBox.editing
            radius: height / 2
            color: Qt.alpha(Colors.primary, 0.14)
            border.width: 1
            border.color: Colors.primary

            TextInput {
                id: editor
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: Text.AlignVCenter
                color: Colors.surfaceText
                selectionColor: Colors.primary
                selectedTextColor: Colors.primaryText
                font.family: Theme.font
                font.pixelSize: Theme.fontSize
                font.weight: Font.Medium
                clip: true

                function begin() {
                    text = nameBox.ws?.name ?? "";
                    selectAll();
                    forceActiveFocus();
                }
                function finish(save) {
                    if (!nameBox.editing) return;
                    const ws = nameBox.ws;
                    const name = text.trim();
                    if (save && ws && name !== (ws.name ?? "")) {
                        nameBox.pending = { id: ws.id, name: name };
                        pendingTimeout.restart();
                        // Name the workspace explicitly: the click that saved this may
                        // also be switching workspaces.
                        const ref = ws.name || String(ws.idx);
                        if (name !== "") Quickshell.execDetached(["niri", "msg", "action", "set-workspace-name", "--workspace", ref, name]);
                        else Quickshell.execDetached(["niri", "msg", "action", "unset-workspace-name", ref]);
                    }
                    Ui.renamingOutput = "";
                }
                Connections {
                    target: Ui
                    function onCommitRename() { editor.finish(true); }
                }
                Keys.onReturnPressed: finish(true)
                Keys.onEnterPressed: finish(true)
                Keys.onEscapePressed: finish(false)
                onActiveFocusChanged: if (!activeFocus && nameBox.editing) finish(true)
            }
        }
        onEditingChanged: if (editing) Qt.callLater(editor.begin)
    }
}
