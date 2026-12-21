import QtQuick

// Picks the wallpaper that looks most like the current one, showing each
// wallpaper once per round. Every image is measured once, from a tiny
// thumbnail, in the background.
Item {
    id: order

    required property WallpaperSources sources
    property bool active: true
    readonly property alias indexing: thumbnail.busy

    property var looks: ({}) // key -> measurements, or null if unreadable
    property var seen: ({})  // keys already shown this round

    readonly property int cols: 32
    readonly property int rows: 20

    width: cols
    height: rows

    function markSeen(file: var): void {
        seen[sources.key(file)] = true;
    }

    function pick(current: var): string {
        const now = sources.key(current);
        const others = sources.urls.filter(url => sources.key(url) !== now);
        let left = others.filter(url => !seen[sources.key(url)]);
        if (left.length === 0) {
            seen = {};
            seen[now] = true;
            left = others;
        }
        const from = looks[now];
        let best = left.length > 0 ? left[0] : "";
        let bestDistance = Infinity;
        for (const url of left) {
            const look = looks[sources.key(url)];
            const distance = from && look ? difference(from, look) : Infinity;
            if (distance < bestDistance) {
                best = url;
                bestDistance = distance;
            }
        }
        return best;
    }

    // 0 = identical. Mostly the overall mix of colours, partly where they are.
    function difference(a: var, b: var): real {
        let mix = 0;
        let layout = 0;
        for (let i = 0; i < a.mix.length; ++i) {
            mix += Math.abs(a.mix[i] - b.mix[i]);
            layout += Math.abs(a.layout[i] - b.layout[i]);
        }
        return (0.7 * mix + 0.3 * layout) / a.mix.length;
    }

    // Converts to OKLab, where distances match how different colours look.
    function measure(pixels: var): var {
        const linear = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        const L = [], A = [], B = [];
        for (let i = 0; i < pixels.length; i += 4) {
            const r = linear(pixels[i] / 255), g = linear(pixels[i + 1] / 255), b = linear(pixels[i + 2] / 255);
            const l = Math.cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b);
            const m = Math.cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b);
            const s = Math.cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b);
            L.push(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s);
            // Hue differences are numerically small but very visible.
            A.push(2.5 * (1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s));
            B.push(2.5 * (0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s));
        }
        const sorted = list => list.slice().sort((x, y) => x - y);
        return {
            layout: L.concat(A, B),
            mix: sorted(L).concat(sorted(A), sorted(B))
        };
    }

    function indexNext(): void {
        if (!active || thumbnail.busy) {
            return;
        }
        const next = sources.urls.find(url => looks[sources.key(url)] === undefined);
        if (next !== undefined) {
            thumbnail.busy = true;
            thumbnail.file = next;
            thumbnail.source = next;
        }
    }

    function store(result: var): void {
        looks[sources.key(thumbnail.file)] = result;
        thumbnail.file = "";
        thumbnail.source = "";
        thumbnail.busy = false;
        Qt.callLater(indexNext);
    }

    onActiveChanged: indexNext()
    Component.onCompleted: indexNext()

    Connections {
        target: order.sources
        function onUrlsChanged() { order.indexNext(); }
    }

    Image {
        id: thumbnail
        property bool busy: false
        property string file
        visible: false
        asynchronous: true
        cache: false
        autoTransform: true
        sourceSize: Qt.size(order.cols * 2, order.rows * 2)
        onStatusChanged: {
            if (status === Image.Ready) {
                if (!reader.read(thumbnail, pixels => order.store(order.measure(pixels)))) {
                    order.store(null);
                }
            } else if (status === Image.Error) {
                order.store(null);
            }
        }
    }

    PixelReader {
        id: reader
        cols: order.cols
        rows: order.rows
    }
}
