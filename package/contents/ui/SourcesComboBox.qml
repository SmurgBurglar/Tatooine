import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Dialogs
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

// Drop-down for ticking, adding and removing the places pictures come from.
// At least one source always stays ticked.
QQC2.ComboBox {
    id: box

    property list<string> folders: []
    property list<string> foldersOff: []
    property list<string> providers: []

    signal edited(folders: list<string>, foldersOff: list<string>, providers: list<string>)

    readonly property var installed: online.item?.providers ?? []
    readonly property int folderCount: folders.filter(folder => !foldersOff.includes(folder)).length

    function path(folder: string): string {
        try {
            return decodeURIComponent(folder.replace(/^file:\/\//, ""));
        } catch (error) {
            return folder;
        }
    }

    function isOn(entry: var): bool {
        return entry.kind === "folder" ? !foldersOff.includes(entry.key) : providers.includes(entry.key);
    }

    function change(newFolders: var, newOff: var, newProviders: var): void {
        const on = newFolders.filter(folder => !newOff.includes(folder)).length + newProviders.length;
        if (on > 0) {
            edited(newFolders, newOff, newProviders);
        }
    }

    function activate(entry: var): void {
        const all = Array.from(folders), off = Array.from(foldersOff), web = Array.from(providers);
        const flip = (list, key) => list.includes(key) ? list.filter(item => item !== key) : list.concat(key);
        if (entry.kind === "folder") {
            change(all, flip(off, entry.key), web);
        } else if (entry.kind === "online") {
            change(all, off, flip(web, entry.key));
        } else {
            popup.close();
            dialog.open();
        }
    }

    function remove(entry: var): void {
        change(folders.filter(folder => folder !== entry.key),
               foldersOff.filter(folder => folder !== entry.key), Array.from(providers));
    }

    function add(folder: string): void {
        const all = Array.from(folders);
        change(all.includes(folder) ? all : all.concat(folder),
               foldersOff.filter(item => item !== folder), Array.from(providers));
    }

    // Only the structure: ticks are looked up separately, so that ticking does
    // not rebuild the list under the pointer.
    model: Array.from(folders).map(folder => ({ kind: "folder", key: folder, text: path(folder) }))
        .concat([{ kind: "add", key: "", text: "Add Folder…" }])
        .concat(installed.map(source => ({ kind: "online", key: source.key, text: source.name, sensitive: source.sensitive })))
    textRole: "text"
    wheelEnabled: false
    displayText: {
        const parts = [];
        if (folderCount > 0) {
            parts.push(folderCount === 1 ? "1 folder" : folderCount + " folders");
        }
        if (providers.length > 0) {
            parts.push(providers.length + " online");
        }
        return parts.join(", ");
    }

    // Breeze's list takes the keyboard for itself, which would bypass the keys below.
    Component.onCompleted: popup.focus = false

    // Space ticks the highlighted entry while the list is open.
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space && popup.visible) {
            if (highlightedIndex >= 0) {
                activate(model[highlightedIndex]);
            }
            event.accepted = true;
        }
    }
    Keys.onReleased: event => event.accepted = event.key === Qt.Key_Space && popup.visible

    // The wrapper stops ComboBox from closing the list on every click.
    delegate: Item {
        id: row
        required property var modelData
        required property int index
        readonly property bool highlighted: box.highlightedIndex === index
        width: ListView.view ? ListView.view.width : implicitWidth
        implicitWidth: line.implicitWidth
        implicitHeight: line.implicitHeight

        RowLayout {
            id: line
            anchors.fill: parent
            spacing: 0

            QQC2.CheckDelegate {
                id: tick
                objectName: "tick"
                Layout.fillWidth: true
                visible: row.modelData.kind !== "add"
                focusPolicy: Qt.NoFocus // keep the keyboard on the drop-down
                text: row.modelData.text
                icon.name: row.modelData.kind === "folder" ? "folder-pictures" : "internet-services"
                highlighted: row.highlighted
                checkState: visible && box.isOn(row.modelData) ? Qt.Checked : Qt.Unchecked
                nextCheckState: () => checkState // the lists decide
                onClicked: box.activate(row.modelData)

                QQC2.ToolTip.visible: hovered && row.modelData.kind === "folder"
                QQC2.ToolTip.text: row.modelData.text
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
            QQC2.ItemDelegate {
                objectName: "add"
                Layout.fillWidth: true
                visible: row.modelData.kind === "add"
                focusPolicy: Qt.NoFocus
                text: row.modelData.text
                icon.name: "folder-add"
                highlighted: row.highlighted
                onClicked: box.activate(row.modelData)
            }
            QQC2.ToolButton {
                objectName: "remove"
                visible: row.modelData.kind === "folder"
                focusPolicy: Qt.NoFocus
                icon.name: "edit-delete-remove"
                display: QQC2.AbstractButton.IconOnly
                text: "Remove folder from the list"
                onClicked: box.remove(row.modelData)

                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.text: text
                QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
            }
            Kirigami.ContextualHelpButton {
                visible: row.modelData.sensitive === true
                toolTipText: "This source does not filter out pictures that may be sensitive or objectionable."
            }
        }
    }

    // Stays empty if Plasma's picture-of-the-day support is not installed.
    Loader {
        id: online
        source: "OnlineProviders.qml"
    }

    FolderDialog {
        id: dialog
        currentFolder: box.folders.length > 0 ? box.folders[box.folders.length - 1] : ""
        onAccepted: box.add(selectedFolder.toString())
    }
}
