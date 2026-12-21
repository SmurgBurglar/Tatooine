import QtQuick
import "subject.js" as Subject

// Shows one image and swipes to the next. Plain QtQuick, no Plasma dependency.
Item {
    id: view

    property int duration: 2000 // ms spent moving
    property int pulses: 5 // 0 = steady
    property int wipes: 511         // allowed wipes; bit n is style n + 1 in swipe.frag
    property int directions: 255    // allowed directions; bit n is n * 45 degrees
    property bool busiestLast: true // choose wipes that uncover the most detailed part last
    property bool aimIris: true     // centre the iris on a face or emblem
    readonly property bool aiming: aimIris && (wipes & 0b1100) !== 0
    property int look: 0          // tells late answers about an earlier picture apart
    property int pause: 150       // ms the edge holds still between pulses, on top of duration

    // The shader sees equal beats, each ending in a rest. The last rest is
    // skipped, so the wipe stops as soon as the picture is fully uncovered.
    readonly property int gaps: Math.max(0, pulses - 1)
    readonly property int totalTime: duration + gaps * pause
    readonly property real beatTime: pulses > 0 ? duration / pulses + (gaps > 0 ? pause : 0) : duration
    readonly property real rest: gaps > 0 ? pause / beatTime : 0
    property real snap: 2.5       // sharpness of each pulse
    property real softness: 0.01  // edge blend, share of the swipe length
    property real wave: 0.02      // edge curve, share of the swipe length
    property bool animate: true

    // Rest on a plain colour and uncover each wallpaper only while a swipe passes.
    property bool glimpse: false
    property color coverColor: "#101418"
    property real glimpseWidth: 0.4 // share of the swipe length

    property int fillMode: Image.PreserveAspectCrop
    property color backgroundColor: "black" // shown where the image does not reach

    readonly property alias busy: effect.visible
    // Nothing is loading, being studied or swiping.
    readonly property bool idle: !busy && !preparing && back.source.toString() === ""
    readonly property url current: front.source
    property alias progress: effect.progress

    signal shown(url source)
    signal failed(url source)

    property Picture front: imageA
    property Picture back: imageB
    property Picture spare: imageC // loads the picture after this one
    property url queued
    property bool preparing: false

    // For previews: freeze with the edge halfway through the middle pulse.
    property bool holding: false
    property var lastDetail: null
    readonly property real midPulse: {
        if (pulses < 1) {
            return 0.5;
        }
        const x = 1 - Math.pow(0.5, 1 / Math.max(1, snap)); // inverse of the easing in swipe.frag
        return (Math.floor(pulses / 2) + x * (1 - rest)) / pulses;
    }

    function hold(): void {
        holding = true;
        if (busy) {
            run.stop();
            if (!(wipes & (1 << (effect.style - 1)))) {
                pickWipe(lastDetail);
            }
        }
    }

    // Plays the held wipe from the start.
    function release(): void {
        holding = false;
        if (busy) {
            run.restart();
        }
    }

    Binding {
        target: effect
        property: "progress"
        value: view.midPulse
        when: view.holding && view.busy
        restoreMode: Binding.RestoreNone
    }

    readonly property alias style: effect.style
    readonly property alias angle: effect.angle
    readonly property alias subject: effect.subject

    // Loads a picture ahead of time, even during a swipe, so that showing it
    // next does not have to wait.
    function prepare(source: url): void {
        spare.source = source;
    }

    function show(source: url): void {
        if (busy || preparing) {
            queued = source;
            return;
        }
        if (source.toString() === front.source.toString()) {
            return;
        }
        if (spare.source.toString() === source.toString()) {
            const ready = spare;
            spare = back;
            back = ready;
        } else {
            back.source = source;
        }
        check();
    }

    function check(): void {
        if (busy || preparing || back.source.toString() === "") {
            return;
        }
        if (back.status === Image.Error) {
            const bad = back.source;
            back.source = "";
            failed(bad);
        } else if (back.status === Image.Ready) {
            if (animate && front.status === Image.Ready) {
                preparing = true;
                lookTimeout.restart();
                const id = ++look;
                const seen = known[pictureKey()];
                if (seen && (!busiestLast || seen.detail) && (!aiming || seen.found)) {
                    begin(busiestLast ? seen.detail : null, aiming ? seen.found : null);
                } else if (!(busiestLast || aiming) || !reader.read(back, pixels => study(id, pixels))) {
                    begin(null, null);
                }
            } else {
                finish();
            }
        }
    }

    // What was learned about each picture, so that it is studied only once.
    // Daily pictures can change under the same name, hence the date.
    property var known: ({})
    property int knownCount: 0

    function pictureKey(): string {
        return [back.source, width, height, fillMode, new Date().toDateString()].join("|");
    }

    function remember(detail: var, found: var): void {
        if (knownCount >= 500) {
            known = {};
            knownCount = 0;
        }
        const key = pictureKey();
        if (!known[key]) {
            ++knownCount;
        }
        known[key] = { detail: detail, found: found };
    }

    function study(id: int, pixels: var): void {
        if (!preparing || id !== look) {
            return; // the reader answered after the timeout
        }
        lastDetail = busiestLast ? detailMap(pixels) : null;
        if (!aiming) {
            remember(lastDetail, null);
            begin(lastDetail, null);
            return;
        }
        finder.search = Subject.search(pixels, reader.cols, reader.rows);
        finder.start();
    }

    function begin(detail: var, found: var): void {
        if (!preparing) {
            return;
        }
        preparing = false;
        lookTimeout.stop();
        finder.stop();
        finder.search = null;
        effect.subject = found ? Qt.point(found.x, found.y) : Qt.point(0.5, 0.5);
        lastDetail = detail;
        pickWipe(lastDetail);
        effect.visible = true;
        if (!holding) {
            run.restart();
        }
    }

    function anyOf(list: var): var {
        return list[Math.floor(Math.random() * list.length)];
    }

    function pickWipe(detail: var): void {
        const ticked = [1, 2, 3, 4, 5, 6, 7, 8, 9].filter(n => wipes & (1 << (n - 1)));
        const styles = ticked.length > 0 ? ticked : [1];
        const chosen = [0, 1, 2, 3, 4, 5, 6, 7].filter(n => directions & (1 << n));
        const angles = (chosen.length > 0 ? chosen : [0]).map(n => n * Math.PI / 4);

        // The best way to run each wipe on this picture.
        let plans = styles.map(style => {
            const options = optionsFor(style, angles);
            if (!detail || style === 7 || style === 8) { // blinds and fade uncover everywhere at once
                return Object.assign({ score: 0.5 }, anyOf(options));
            }
            for (const option of options) {
                option.score = uncoveredBefore(detail, option);
            }
            const best = Math.max(...options.map(option => option.score));
            return anyOf(options.filter(option => option.score > best - 0.005));
        });

        // Stay random for variety, but only among wipes that suit the picture,
        // favouring the better ones. Avoid the same wipe twice in a row.
        const top = Math.max(...plans.map(plan => plan.score));
        for (const plan of plans) {
            if (plan.style === 8) { // cannot favour any part, but still gets its turn
                plan.score = top - 0.04;
            }
        }
        plans = plans.filter(plan => plan.score > top - 0.12);
        const fresh = plans.filter(plan => plan.style === 1 || plan.style !== effect.style);
        plans = fresh.length > 0 ? fresh : plans;
        const weights = plans.map(plan => Math.exp((plan.score - top) / 0.06) * (plan.style === 1 ? 2 : 1));
        let ticket = Math.random() * weights.reduce((sum, weight) => sum + weight, 0);
        const plan = plans.find((_, i) => (ticket -= weights[i]) < 0) ?? plans[0];

        effect.style = plan.style;
        effect.angle = plan.angle;
    }

    // Every way a wipe may run.
    function optionsFor(style: int, angles: var): var {
        let list = angles;
        if (style === 2 || style === 9) { // clocks: where the hand starts
            list = busiestLast ? [0, 1, 2, 3, 4, 5, 6, 7].map(n => n * Math.PI / 4) : [0];
        } else if (style === 3 || style === 4 || style === 8) {
            list = [0];
        }
        return list.map(angle => ({ style: style, angle: angle }));
    }

    readonly property int mapCols: reader.cols / 3
    readonly property int mapRows: reader.rows / 3

    // How much is going on around each point of a coarse grid, busiest areas
    // strongly emphasised.
    function detailMap(pixels: var): var {
        const w = reader.cols, h = reader.rows;
        const edges = new Array(w * h).fill(0);
        for (let y = 0; y < h - 1; ++y) {
            for (let x = 0; x < w - 1; ++x) {
                const i = (y * w + x) * 4;
                for (let c = 0; c < 3; ++c) {
                    edges[y * w + x] += Math.abs(pixels[i + c] - pixels[i + 4 + c])
                                      + Math.abs(pixels[i + c] - pixels[i + w * 4 + c]);
                }
            }
        }
        const reach = 4;
        const map = [];
        for (let y = 1; y < h; y += 3) {
            for (let x = 1; x < w; x += 3) {
                let sum = 0, count = 0;
                for (let v = Math.max(0, y - reach); v <= Math.min(h - 2, y + reach); ++v) {
                    for (let u = Math.max(0, x - reach); u <= Math.min(w - 2, x + reach); ++u) {
                        sum += edges[v * w + u];
                        ++count;
                    }
                }
                map.push(Math.pow(sum / count, 3));
            }
        }
        return map;
    }

    // How much of the screen is already uncovered when the detail appears, on
    // average: 0 = none, 1 = all. Follows the geometry in swipe.frag.
    function uncoveredBefore(detail: var, option: var): real {
        const style = option.style;
        const dx = Math.cos(option.angle), dy = Math.sin(option.angle);
        const span = Math.abs(dx) * width + Math.abs(dy) * height;
        const ax = (effect.subject.x - 0.5) * width, ay = (effect.subject.y - 0.5) * height;
        const corner = Math.hypot(Math.abs(ax) + width / 2, Math.abs(ay) + height / 2);
        const steps = 100;
        const area = new Array(steps + 1).fill(0);   // points uncovered at each step
        const busy = new Array(steps + 1).fill(0);   // detail uncovered at each step
        for (let y = 0; y < mapRows; ++y) {
            for (let x = 0; x < mapCols; ++x) {
                const px = ((x + 0.5) / mapCols - 0.5) * width;
                const py = ((y + 0.5) / mapRows - 0.5) * height;
                let time = 0;
                if (style === 2 || style === 9) {
                    time = (Math.atan2(px, -py) - option.angle) * (style === 9 ? -1 : 1) / (2 * Math.PI) + 2;
                    time -= Math.floor(time);
                } else if (style === 3 || style === 4) {
                    time = Math.hypot(px - ax, py - ay) / corner;
                } else {
                    time = (px * dx + py * dy) / span + 0.5;
                    if (style === 5 || style === 6) {
                        time = Math.abs(time - 0.5) * 2;
                    }
                }
                if (style === 4 || style === 6) { // the closing versions
                    time = 1 - time;
                }
                const step = Math.max(0, Math.min(steps, Math.round(time * steps)));
                ++area[step];
                busy[step] += detail[y * mapCols + x];
            }
        }
        let uncovered = 0, total = 0, weight = 0;
        for (let i = 0; i <= steps; ++i) {
            total += busy[i] * (uncovered + area[i] / 2);
            weight += busy[i];
            uncovered += area[i];
        }
        return weight > 0 ? total / (weight * mapCols * mapRows) : 0.5;
    }

    function finish(): void {
        const old = front;
        front = back;
        back = old;
        effect.visible = false;
        effect.progress = 0;
        old.source = ""; // free the texture
        shown(front.source);
        if (queued.toString() !== "") {
            const next = queued;
            queued = "";
            show(next);
        }
    }

    // Covered by the wallpaper, but it must be in the scene to work.
    PixelReader {
        id: reader
        cols: 96
        rows: 54
    }

    // Searches in slices of a few milliseconds, so the desktop never stutters.
    Timer {
        id: finder
        property var search: null
        interval: 1
        repeat: true
        onTriggered: {
            const end = Date.now() + 8;
            do {
                const step = search.next();
                if (step.done) {
                    view.remember(view.lastDetail, step.value);
                    view.begin(view.lastDetail, step.value);
                    return;
                }
            } while (Date.now() < end);
        }
    }

    // Never let a slow look at the picture hold up the wipe.
    Timer {
        id: lookTimeout
        interval: 1500
        onTriggered: view.begin(null, null)
    }

    // One wallpaper as it appears on screen, including any space around it.
    component Picture: Rectangle {
        id: picture
        required property WallpaperSwipe host
        property alias source: image.source
        readonly property alias status: image.status
        anchors.fill: parent
        color: host.backgroundColor
        clip: true
        // When idle the image is drawn directly and the shader costs nothing.
        visible: host.front === picture || (host.busy && host.back === picture)

        Image {
            id: image
            readonly property bool centered: fillMode === Image.Pad
            // Centered shows one image pixel per screen pixel, even on scaled displays.
            readonly property real density: centered ? Screen.devicePixelRatio : 1
            anchors.centerIn: parent
            width: parent.width * density
            height: parent.height * density
            scale: 1 / density
            asynchronous: true
            cache: false
            autoTransform: true
            mipmap: true // shrinks cleanly, which the look at the picture relies on
            fillMode: picture.host.fillMode
            sourceSize: centered ? Qt.size(0, 0) // original size
                                 : Qt.size(Math.round(picture.host.width * Screen.devicePixelRatio),
                                           Math.round(picture.host.height * Screen.devicePixelRatio))
            onStatusChanged: if (picture.host.back === picture) picture.host.check()
        }
    }

    Picture { id: imageA; host: view }
    Picture { id: imageB; host: view }
    Picture { id: imageC; host: view }

    Rectangle {
        anchors.fill: parent
        visible: view.glimpse && !view.busy
        color: view.coverColor
    }

    // Textures exist only during a wipe.
    component Capture: ShaderEffectSource {
        anchors.fill: parent
        visible: false
    }
    Capture { id: frontCapture; sourceItem: view.busy ? view.front : null; hideSource: view.busy }
    Capture { id: backCapture; sourceItem: view.busy ? view.back : null; hideSource: view.busy }

    ShaderEffect {
        id: effect
        anchors.fill: parent
        visible: false
        blending: false

        property Item fromTex: frontCapture
        property Item toTex: backCapture
        property real progress: 0
        property real pulses: view.pulses
        property real style: 1
        property real angle: 0 // radians
        property real rest: view.rest
        property real snap: Math.max(1, view.snap)
        property real softness: view.softness
        property real wave: view.wave
        property real band: view.glimpse ? Math.max(0.01, view.glimpseWidth) : 0
        property color cover: view.coverColor
        property point subject: Qt.point(0.5, 0.5)
        property size resolution: Qt.size(width, height)

        fragmentShader: Qt.resolvedUrl("../shaders/swipe.frag.qsb")
    }

    NumberAnimation {
        id: run
        target: effect
        property: "progress"
        from: 0
        to: view.pulses > 0 ? view.totalTime / (view.pulses * view.beatTime) : 1
        duration: view.totalTime
        onFinished: view.finish()
    }
}
