import QtQuick
import org.kde.plasma.wallpapers.potd

// Lists the "Picture of the Day" providers installed on this system.
Item {
    id: list

    property var providers: [] // { key, name, sensitive }

    function refresh(): void {
        const found = [];
        for (let i = 0; i < rows.count; ++i) {
            const row = rows.objectAt(i);
            if (row) {
                found.push({ key: row.key, name: row.name, sensitive: installed.isNSFW(i) });
            }
        }
        providers = found;
    }

    PotdProviderModel { id: installed }

    Instantiator {
        id: rows
        model: installed
        delegate: QtObject {
            readonly property string key: model.id
            readonly property string name: model.display
        }
        onObjectAdded: Qt.callLater(list.refresh)
        onObjectRemoved: Qt.callLater(list.refresh)
    }
}
