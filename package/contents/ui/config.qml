import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls

Kirigami.FormLayout {
    id: root

    property var configDialog
    property var wallpaperConfiguration: typeof wallpaper !== "undefined" ? wallpaper.configuration : undefined
    property var parentLayout

    property list<string> cfg_Folders
    property list<string> cfg_FoldersDefault
    property list<string> cfg_FoldersOff
    property list<string> cfg_FoldersOffDefault
    property list<string> cfg_Providers
    property list<string> cfg_ProvidersDefault
    property alias cfg_Interval: interval.value
    property int cfg_IntervalDefault
    property alias cfg_PauseHidden: pauseHidden.checked
    property bool cfg_PauseHiddenDefault
    property int cfg_Order
    property int cfg_OrderDefault
    property alias cfg_Duration: duration.value
    property int cfg_DurationDefault
    property alias cfg_Pulses: pulses.value
    property int cfg_PulsesDefault
    property int cfg_FillMode
    property int cfg_FillModeDefault
    property alias cfg_Color: background.color
    property color cfg_ColorDefault
    property bool cfg_Glimpse
    property bool cfg_GlimpseDefault
    property alias cfg_GlimpseColor: glimpseColor.color
    property color cfg_GlimpseColorDefault
    property alias cfg_GlimpseWidth: glimpseWidth.value
    property int cfg_GlimpseWidthDefault
    property int cfg_Wipes
    property int cfg_WipesDefault
    property int cfg_Directions
    property int cfg_DirectionsDefault
    property alias cfg_BusiestLast: busiestLast.checked
    property bool cfg_BusiestLastDefault
    property alias cfg_AimIris: aimIris.checked
    property bool cfg_AimIrisDefault
    property alias cfg_Pause: pause.value
    property int cfg_PauseDefault
    property alias cfg_Snap: snap.value
    property int cfg_SnapDefault
    property alias cfg_Softness: softness.value
    property int cfg_SoftnessDefault
    property alias cfg_Wave: wave.value
    property int cfg_WaveDefault
    // Changes while this page is open; follow it so that applying other
    // settings does not write back an old value.
    property string cfg_LastImage
    Binding on cfg_LastImage {
        when: root.wallpaperConfiguration !== undefined
        value: root.wallpaperConfiguration?.LastImage ?? ""
    }
    property string cfg_LastImageDefault

    // While the look is being adjusted, the preview holds still mid-pulse. It
    // plays the result once the settings have been left alone for a moment.
    property bool showingCurve: false

    function showLook(curve: bool): void {
        showingCurve = curve;
        preview.hold();
        if (!preview.busy && !preview.preparing) {
            preview.next();
        }
        lookTimer.restart();
    }

    function playLook(): void {
        lookTimer.stop();
        if (preview.holding) {
            preview.release();
        } else {
            preview.next();
        }
        showingCurve = false;
    }

    Timer {
        id: lookTimer
        interval: 2000
        onTriggered: root.playLook()
    }

    twinFormLayouts: parentLayout ? [parentLayout] : []

    // Plasma's settings window takes Enter as OK and closes. Here it should
    // only confirm the number being typed.
    Keys.onReturnPressed: event => event.accepted = true
    Keys.onEnterPressed: event => event.accepted = true

    SourcesComboBox {
        Kirigami.FormData.label: "Sources:"
        Layout.preferredWidth: Kirigami.Units.gridUnit * 22
        folders: root.cfg_Folders
        foldersOff: root.cfg_FoldersOff
        providers: root.cfg_Providers
        onEdited: (folders, foldersOff, providers) => {
            root.cfg_Folders = folders;
            root.cfg_FoldersOff = foldersOff;
            root.cfg_Providers = providers;
        }
    }
    QQC2.ComboBox {
        Kirigami.FormData.label: "Positioning:"
        textRole: "text"
        valueRole: "value"
        model: [
            { text: "Scaled and cropped", value: Image.PreserveAspectCrop },
            { text: "Scaled", value: Image.Stretch },
            { text: "Scaled, keep proportions", value: Image.PreserveAspectFit },
            { text: "Centered", value: Image.Pad }
        ]
        currentIndex: model.findIndex(entry => entry.value === root.cfg_FillMode)
        onActivated: root.cfg_FillMode = currentValue
    }
    KQuickControls.ColorButton {
        id: background
        Kirigami.FormData.label: "Background color:"
        visible: root.cfg_FillMode === Image.PreserveAspectFit || root.cfg_FillMode === Image.Pad
    }
    QQC2.ComboBox {
        Kirigami.FormData.label: "Show wallpapers:"
        model: ["All the time", "Only during the swipe"]
        currentIndex: root.cfg_Glimpse ? 1 : 0
        onActivated: index => {
            root.cfg_Glimpse = index === 1;
            root.showLook(false);
        }
    }
    KQuickControls.ColorButton {
        id: glimpseColor
        Kirigami.FormData.label: "Desktop color:"
        visible: root.cfg_Glimpse
    }
    QQC2.SpinBox {
        id: glimpseWidth
        onValueModified: root.showLook(false)
        Kirigami.FormData.label: "Revealed width (%):"
        visible: root.cfg_Glimpse
        from: 5
        to: 100
        stepSize: 5
        editable: true
    }
    QQC2.ComboBox {
        Kirigami.FormData.label: "Order:"
        textRole: "text"
        valueRole: "value"
        model: [
            { text: "Most similar next", value: 2 },
            { text: "Random", value: 1 },
            { text: "By name", value: 0 }
        ]
        currentIndex: model.findIndex(entry => entry.value === root.cfg_Order)
        onActivated: root.cfg_Order = currentValue
    }

    Kirigami.Separator { Kirigami.FormData.isSection: true }

    // Runs the real transition with the unsaved settings, laid out at screen
    // size and scaled down so that positioning looks as it will on the desktop.
    Item {
        Kirigami.FormData.label: "Preview:"
        implicitHeight: Kirigami.Units.gridUnit * 9
        implicitWidth: Math.round(implicitHeight * Screen.width / Math.max(1, Screen.height))
        clip: true

        WallpaperSwipe {
            id: preview
            property int index: 0
            function next(): void {
                if (files.urls.length > 0) {
                    show(files.urls[index++ % files.urls.length]);
                }
            }
            width: Screen.width
            height: Screen.height
            scale: parent.height / Math.max(1, height)
            transformOrigin: Item.TopLeft
            fillMode: root.cfg_FillMode
            backgroundColor: root.cfg_Color
            glimpse: root.cfg_Glimpse
            coverColor: root.cfg_GlimpseColor
            glimpseWidth: root.cfg_GlimpseWidth / 100
            duration: root.cfg_Duration
            pulses: root.cfg_Pulses
            wipes: root.showingCurve ? 1 : root.cfg_Wipes // only the straight edge curves
            directions: root.cfg_Directions
            busiestLast: root.cfg_BusiestLast
            aimIris: root.cfg_AimIris
            pause: root.cfg_Pause
            snap: 1 + root.cfg_Snap / 20
            softness: root.cfg_Softness / 400
            wave: root.cfg_Wave / 1000
            onFailed: if (index < files.urls.length) next()
        }
    }
    QQC2.Button {
        text: "Play Preview"
        icon.name: "media-playback-start"
        enabled: (!preview.busy || preview.holding) && files.urls.length > 1
        onClicked: root.playLook()
    }

    TickComboBox {
        Kirigami.FormData.label: "Wipe:"
        Layout.preferredWidth: Kirigami.Units.gridUnit * 14
        names: ["Straight edge", "Clock, clockwise", "Clock, counter-clockwise", "Iris opening", "Iris closing",
                "Barn doors opening", "Barn doors closing", "Blinds", "Fade"]
        bits: [0, 1, 8, 2, 3, 4, 5, 6, 7] // style numbers in swipe.frag, minus one
        mask: root.cfg_Wipes
        onToggled: mask => {
            root.cfg_Wipes = mask;
            root.showLook(false);
        }
    }
    TickComboBox {
        Kirigami.FormData.label: "Direction:"
        Layout.preferredWidth: Kirigami.Units.gridUnit * 14
        // Clock, iris and fade have no direction.
        enabled: (root.cfg_Wipes & 0b1110001) !== 0
        names: ["Left to right", "Diagonal, from top left", "Top to bottom", "Diagonal, from top right",
                "Right to left", "Diagonal, from bottom right", "Bottom to top", "Diagonal, from bottom left"]
        mask: root.cfg_Directions
        onToggled: mask => root.cfg_Directions = mask
    }
    QQC2.CheckBox {
        id: busiestLast
        text: "Reveal the busiest part last"
    }
    QQC2.CheckBox {
        id: aimIris
        text: "Center the iris on faces and emblems"
        enabled: (root.cfg_Wipes & 0b1100) !== 0
    }
    QQC2.SpinBox {
        id: interval
        Kirigami.FormData.label: "Sleep between wipes (seconds):"
        from: 0
        to: 86400
        editable: true
    }
    QQC2.CheckBox {
        id: pauseHidden
        text: "Pause when the desktop is hidden"
        QQC2.ToolTip.visible: hovered
        QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay
        QQC2.ToolTip.text: "Hidden means behind a maximized or full-screen window, or while the screen is locked."
    }
    QQC2.SpinBox {
        id: pulses
        onValueModified: root.showLook(false)
        textFromValue: value => value === 0 ? "Steady" : value.toString()
        valueFromText: text => parseInt(text) || 0
        Kirigami.FormData.label: "Pulses:"
        from: 0
        to: 16
    }
    QQC2.SpinBox {
        id: duration
        onValueModified: root.showLook(false)
        Kirigami.FormData.label: "Swipe length (ms):"
        from: 300
        to: 15000
        stepSize: 100
        editable: true
    }
    QQC2.SpinBox {
        id: pause
        onValueModified: root.showLook(false)
        enabled: root.cfg_Pulses > 1
        Kirigami.FormData.label: "Pause between pulses (ms):"
        from: 0
        to: 5000
        stepSize: 50
        editable: true
    }
    QQC2.SpinBox {
        id: snap
        onValueModified: root.showLook(false)
        enabled: root.cfg_Pulses > 0
        Kirigami.FormData.label: "Pulse pace (%):"
        from: 0
        to: 100
        stepSize: 5
        editable: true
    }
    QQC2.SpinBox {
        id: softness
        onValueModified: root.showLook(false)
        Kirigami.FormData.label: "Edge softness (%):"
        from: 0
        to: 100
        stepSize: 5
        editable: true
    }
    QQC2.SpinBox {
        id: wave
        onValueModified: root.showLook(true)
        enabled: (root.cfg_Wipes & 1) !== 0
        Kirigami.FormData.label: "Edge curve (%):"
        from: 0
        to: 100
        stepSize: 5
        editable: true
    }

    WallpaperSources {
        id: files
        folders: root.cfg_Folders
        foldersOff: root.cfg_FoldersOff
        providers: root.cfg_Providers
        imageSize: Qt.size(Screen.width * Screen.devicePixelRatio, Screen.height * Screen.devicePixelRatio)
        onUrlsChanged: {
            preview.index = 0;
            preview.next();
        }
    }
}
