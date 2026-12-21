import QtQuick
import org.kde.plasma.wallpapers.potd

// One of Plasma's "Picture of the Day" providers. Plasma downloads, caches and
// refreshes the picture. Kept in its own file so that the slideshow still works when
// that part of Plasma (kdeplasma-addons) is not installed.
Item {
    id: source

    required property string provider
    required property size imageSize

    // The file keeps its name from day to day, so tag it to tell pictures apart.
    readonly property string url: backend.localUrl === "" ? ""
        : backend.localUrl + "#" + Qt.md5(backend.remoteUrl.toString())
    readonly property string title: backend.title
    readonly property url infoUrl: backend.infoUrl

    PotdBackend {
        id: backend
        identifier: source.provider
        arguments: {
            if (source.provider !== "bing") {
                return [];
            }
            // The sizes Bing offers.
            const w = source.imageSize.width, h = source.imageSize.height;
            return h > w ? [1080, 1920] : w > 1920 || h > 1080 ? [3840, 2160] : [1920, 1080];
        }
    }
}
