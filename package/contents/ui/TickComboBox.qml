import QtQuick
import QtQuick.Controls as QQC2

// Drop-down where several entries can be ticked. `mask` has one bit per
// entry: `bits` says which, by default in order. At least one entry always stays ticked.
QQC2.ComboBox {
    id: box

    required property list<string> names
    property int mask: 0
    property var bits: names.map((name, i) => i)
    readonly property int everything: bits.reduce((sum, bit) => sum | (1 << bit), 0)

    signal toggled(int mask)

    function toggle(row: int): void {
        if (row === 0) { // "All" ticks everything, or goes back to just the first
            toggled(mask === everything ? 1 << bits[0] : everything);
            return;
        }
        const next = mask ^ (1 << bits[row - 1]);
        if (next !== 0) {
            toggled(next);
        }
    }

    model: ["All"].concat(names)
    wheelEnabled: false
    displayText: {
        const ticked = names.filter((name, i) => mask & (1 << bits[i]));
        return mask === everything ? "All" : ticked.length === 1 ? ticked[0] : ticked.length + " selected";
    }

    // Breeze's list takes the keyboard for itself, which would bypass the keys below.
    Component.onCompleted: popup.focus = false

    // Space ticks the highlighted entry while the list is open.
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space && popup.visible) {
            toggle(highlightedIndex);
            event.accepted = true;
        }
    }
    Keys.onReleased: event => event.accepted = event.key === Qt.Key_Space && popup.visible

    // The wrapper stops ComboBox from closing the list on every click.
    delegate: Item {
        id: row
        required property string modelData
        required property int index
        width: ListView.view ? ListView.view.width : implicitWidth
        implicitWidth: tick.implicitWidth
        implicitHeight: tick.implicitHeight

        QQC2.CheckDelegate {
            id: tick
            anchors.fill: parent
            focusPolicy: Qt.NoFocus // keep the keyboard on the drop-down
            text: row.modelData
            highlighted: box.highlightedIndex === row.index
            checkState: row.index === 0
                ? (box.mask === box.everything ? Qt.Checked : Qt.PartiallyChecked)
                : (box.mask & (1 << box.bits[row.index - 1]) ? Qt.Checked : Qt.Unchecked)
            nextCheckState: () => checkState // the mask decides
            onClicked: box.toggle(row.index)
        }
    }
}
