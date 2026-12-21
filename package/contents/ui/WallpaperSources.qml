import QtQuick
import Qt.labs.folderlistmodel

// Gathers the pictures from every enabled folder and online source.
Item {
    id: sources

    property list<string> folders: []
    property list<string> foldersOff: []
    property list<string> providers: []
    property size imageSize: Qt.size(1920, 1080)

    property list<string> urls: []

    // Strings only signal real changes, so saving an unrelated setting does
    // not make everything reload.
    readonly property string folderKey: JSON.stringify(folders.filter(folder => !foldersOff.includes(folder)))
    readonly property string providerKey: JSON.stringify(providers)

    // The same file can arrive with characters escaped or not. Fully decoding
    // makes them comparable; only use this to compare, never to open a file.
    function key(file: var): string {
        try {
            return decodeURIComponent(file.toString());
        } catch (error) {
            return file.toString();
        }
    }

    function indexOf(file: var): int {
        const wanted = key(file);
        return urls.findIndex(url => key(url) === wanted);
    }

    // Finds today's picture when `file` is an earlier one from the same source.
    function successor(file: var): string {
        const path = file.toString().split("#")[0];
        return urls.find(url => url.includes("#") && key(url.split("#")[0]) === key(path)) ?? "";
    }

    // Title and web page of an online picture, or null.
    function about(file: var): var {
        const wanted = key(file);
        for (let i = 0; i < online.count; ++i) {
            const item = online.objectAt(i)?.item;
            if (item && item.url !== "" && key(item.url) === wanted) {
                return { title: item.title, page: item.infoUrl };
            }
        }
        return null;
    }

    function rebuild(): void {
        const found = [];
        for (let i = 0; i < local.count; ++i) {
            const folder = local.objectAt(i);
            if (!folder || folder.status === FolderListModel.Loading) {
                return; // it calls again when it is done
            }
            // A missing folder must not fall back to listing some other one.
            if (folder.status !== FolderListModel.Ready || key(folder.folder) !== key(folder.modelData)) {
                continue;
            }
            for (let n = 0; n < folder.count; ++n) {
                found.push(folder.get(n, "fileUrl").toString());
            }
        }
        for (let i = 0; i < online.count; ++i) {
            const url = online.objectAt(i)?.item?.url ?? "";
            if (url !== "") {
                found.push(url);
            }
        }
        const unique = Array.from(new Set(found));
        if (JSON.stringify(unique) !== JSON.stringify(Array.from(urls))) {
            urls = unique;
        }
    }

    Instantiator {
        id: local
        model: JSON.parse(sources.folderKey)
        delegate: FolderListModel {
            required property string modelData
            folder: modelData
            nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.avif", "*.jxl", "*.bmp"]
            caseSensitive: false
            showDirs: false
            onStatusChanged: Qt.callLater(sources.rebuild)
            onCountChanged: Qt.callLater(sources.rebuild)
        }
        onObjectAdded: Qt.callLater(sources.rebuild)
        onObjectRemoved: Qt.callLater(sources.rebuild)
    }

    Instantiator {
        id: online
        model: JSON.parse(sources.providerKey)
        delegate: Loader {
            id: loader
            required property string modelData
            readonly property string url: item?.url ?? ""
            onUrlChanged: Qt.callLater(sources.rebuild)
            Component.onCompleted: setSource("OnlineSource.qml", {
                provider: modelData,
                imageSize: Qt.binding(() => sources.imageSize)
            })
        }
        onObjectAdded: Qt.callLater(sources.rebuild)
        onObjectRemoved: Qt.callLater(sources.rebuild)
    }
}
