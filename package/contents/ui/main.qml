import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

WallpaperItem {
    id: root

    property int failures: 0

    // Out of sight there is no point in swiping. The sleep starts afresh once
    // the desktop can be seen again.
    readonly property bool hidden: hiddenCheck.item?.hidden ?? false
    onHiddenChanged: hidden ? slideTimer.stop() : startSleep()

    function startSleep(): void {
        slideTimer.restart();
        if (sleep >= headStart) {
            prepareTimer.restart();
        }
    }

    // Loaded separately, so that the slideshow still works if Plasma lacks a part of it.
    Loader {
        id: hiddenCheck
        anchors.fill: parent
        active: root.configuration.PauseHidden
        source: "HiddenCheck.qml"
    }

    property url upcoming // chosen and loaded ahead of time

    function next(): void {
        const ready = upcoming.toString() !== "" && allSources.indexOf(upcoming) >= 0
                      && upcoming.toString() !== view.current.toString();
        const source = ready ? upcoming : choose(view.current);
        upcoming = "";
        if (source.toString() !== "") {
            view.show(source);
        }
    }

    // The picture to show after the given one, or "" if there is no other.
    function choose(current: url): string {
        const urls = allSources.urls;
        if (urls.length === 0) {
            return "";
        }
        if (root.configuration.Order === 2) {
            return similarOrder.pick(current);
        }
        const now = allSources.indexOf(current);
        let index = (now + 1) % urls.length;
        if (root.configuration.Order === 1 && urls.length > 1) {
            do {
                index = Math.floor(Math.random() * urls.length);
            } while (index === now);
        }
        return urls[index].toString();
    }

    function prepareNext(current: url): void {
        upcoming = choose(current);
        if (upcoming.toString() !== "") {
            view.prepare(upcoming);
        }
    }

    // Load the next picture during the swipe if the sleep is short, or else
    // shortly before it is needed.
    readonly property int headStart: 3000
    readonly property int sleep: root.configuration.Interval * 1000

    Timer {
        id: prepareTimer
        interval: Math.max(0, root.sleep - root.headStart)
        onTriggered: if (view.idle && !root.hidden) root.prepareNext(view.current)
    }

    // Makes sure the picture on screen is one of the enabled ones: at startup,
    // after changing the sources, and when a source has a new daily picture.
    function reconcile(patient: bool): void {
        const urls = allSources.urls;
        const current = view.current.toString();
        if (urls.length === 0 || (current !== "" && allSources.indexOf(current) >= 0)) {
            return;
        }
        const wanted = current !== "" ? current : root.configuration.LastImage;
        const index = wanted ? allSources.indexOf(wanted) : -1;
        const newer = wanted ? allSources.successor(wanted) : "";
        if (index >= 0) {
            view.show(urls[index]);
        } else if (newer !== "") {
            view.show(newer);
        } else if (wanted && patient) {
            settle.restart(); // its source may still be loading
        } else {
            view.show(urls[0]);
        }
    }

    Timer {
        id: settle
        interval: 1500
        onTriggered: root.reconcile(false)
    }

    contextualActions: [
        PlasmaCore.Action {
            text: "Next Wallpaper"
            icon.name: "media-skip-forward"
            onTriggered: root.next()
        },
        PlasmaCore.Action {
            readonly property var details: allSources.urls.length > 0 ? allSources.about(view.current) : null
            text: details?.title ? "About “" + details.title + "”" : "About This Picture"
            icon.name: "help-about-symbolic"
            visible: details !== null && details.page.toString() !== ""
            onTriggered: Qt.openUrlExternally(details.page)
        }
    ]

    Component.onCompleted: root.loading = true

    WallpaperSources {
        id: allSources
        folders: root.configuration.Folders
        foldersOff: root.configuration.FoldersOff
        providers: root.configuration.Providers
        imageSize: Qt.size(root.width * Screen.devicePixelRatio, root.height * Screen.devicePixelRatio)
        onUrlsChanged: root.reconcile(true)
    }

    // Sits hidden behind the wallpaper; it must be in the scene to read pixels.
    SimilarOrder {
        id: similarOrder
        sources: allSources
        active: root.configuration.Order === 2
    }

    Rectangle {
        anchors.fill: parent
        color: root.configuration.Color
    }

    WallpaperSwipe {
        id: view
        anchors.fill: parent
        duration: root.configuration.Duration
        pulses: root.configuration.Pulses
        fillMode: root.configuration.FillMode
        backgroundColor: root.configuration.Color
        glimpse: root.configuration.Glimpse
        coverColor: root.configuration.GlimpseColor
        glimpseWidth: root.configuration.GlimpseWidth / 100
        wipes: root.configuration.Wipes
        directions: root.configuration.Directions
        busiestLast: root.configuration.BusiestLast
        aimIris: root.configuration.AimIris
        pause: root.configuration.Pause
        snap: 1 + root.configuration.Snap / 20
        softness: root.configuration.Softness / 400
        wave: root.configuration.Wave / 1000
        animate: Kirigami.Units.longDuration > 1 // follow the global animation setting

        onShown: source => {
            root.loading = false;
            root.failures = 0;
            similarOrder.markSeen(source);
            root.configuration.LastImage = source.toString();
            if (!saveTimer.running) {
                saveTimer.start();
            }
            if (!root.hidden) {
                root.startSleep();
            }
        }
        onBusyChanged: {
            if (busy && root.sleep < root.headStart) {
                root.prepareNext(view.back.source);
            }
        }
        onFailed: source => {
            console.warn("Tatooine: cannot load", source);
            similarOrder.markSeen(source);
            if (++root.failures < allSources.urls.length) {
                const index = allSources.indexOf(source);
                view.show(allSources.urls[(index + 1) % allSources.urls.length]);
            }
        }
    }

    Timer {
        id: slideTimer
        // Pictures that fail to load are not retried in a tight loop.
        interval: Math.max(root.failures > 0 ? 5000 : allSources.urls.length < 2 ? 1000 : 16, root.sleep)
        running: true
        repeat: true
        // A swipe may take longer than the sleep. Never queue the next one
        // behind it: the sleep starts afresh once the swipe has finished.
        onTriggered: if (view.idle && !root.hidden) root.next()
    }

    // Remembers the current picture for the next login, without rewriting
    // Plasma's settings file after every swipe.
    Timer {
        id: saveTimer
        interval: 10000
        onTriggered: root.configuration.writeConfig()
    }

    // Never hold up login if the folder is empty or missing.
    Timer {
        interval: 3000
        running: true
        onTriggered: root.loading = false
    }
}
