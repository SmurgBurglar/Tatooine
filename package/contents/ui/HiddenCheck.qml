import QtQuick
import org.kde.plasma.workspace.dbus as DBus
import org.kde.taskmanager as TaskManager

// Tells whether this monitor's desktop is out of sight: behind a maximized or
// full-screen window, or behind the lock screen.
Item {
    id: check

    readonly property bool hidden: locked || covering > 0
    property int covering: 0
    property bool locked: false

    TaskManager.VirtualDesktopInfo { id: desktopInfo }
    TaskManager.ActivityInfo { id: activityInfo }

    // The windows on this monitor, on the desktop and activity in view.
    TaskManager.TasksModel {
        id: windows
        groupMode: TaskManager.TasksModel.GroupDisabled
        filterByVirtualDesktop: true
        virtualDesktop: desktopInfo.currentDesktop
        filterByActivity: true
        activity: activityInfo.currentActivity
        filterByScreen: true
        screenGeometry: Qt.rect(check.Screen.virtualX, check.Screen.virtualY, check.Screen.width, check.Screen.height)
        filterMinimized: true
        filterHidden: true
    }

    Repeater {
        model: windows
        delegate: Item {
            required property var model
            readonly property bool covers: model.IsWindow === true && model.IsMinimized !== true
                                           && (model.IsMaximized === true || model.IsFullScreen === true)
            property bool counted: false
            function count(now: bool): void {
                if (now !== counted) {
                    counted = now;
                    check.covering += now ? 1 : -1;
                }
            }
            onCoversChanged: count(covers)
            Component.onCompleted: count(covers)
            Component.onDestruction: count(false)
        }
    }

    DBus.SignalWatcher {
        busType: DBus.BusType.Session
        service: "org.freedesktop.ScreenSaver"
        path: "/org/freedesktop/ScreenSaver"
        iface: "org.freedesktop.ScreenSaver"

        function dbusActiveChanged(active: var): void {
            check.locked = active.valueOf() === true || active.value === true;
        }
    }
}
