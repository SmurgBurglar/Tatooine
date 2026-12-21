import QtQuick

// Reads the pixels of any item, scaled down to cols x rows. Must be in a
// visible scene (it can be covered). Handles one read at a time.
Canvas {
    id: reader

    property int cols: 32
    property int rows: 20
    property var snapshot: null // keeps the pixels alive until they are read
    property var done: null

    width: cols
    height: rows
    canvasSize: Qt.size(cols, rows)
    renderStrategy: Canvas.Immediate

    // Calls callback(pixels) with RGBA bytes. Returns false if it cannot start.
    function read(item: Item, callback: var): bool {
        done = callback;
        // Canvas cannot draw an item directly, only a snapshot of it.
        return item.grabToImage(result => {
            snapshot = result;
            loadImage(result.url);
            requestPaint();
        }, Qt.size(cols, rows));
    }

    onImageLoaded: requestPaint()
    onPaint: {
        if (!snapshot || !isImageLoaded(snapshot.url)) {
            return;
        }
        const context = getContext("2d");
        context.fillStyle = "black";
        context.fillRect(0, 0, cols, rows);
        context.drawImage(snapshot.url, 0, 0, cols, rows);
        const pixels = context.getImageData(0, 0, cols, rows).data;
        unloadImage(snapshot.url);
        snapshot = null;
        const callback = done;
        done = null;
        callback(pixels);
    }
}
