import QtQuick
import QtQuick.Window
import qs.Common
import "."

// Live spectrum bars. AudioDeckCava owns a native-PipeWire Cava process that
// reads the explicit monitor of the current default sink. When there is no
// real signal, or Cava is unavailable, the bars are a static shape with no
// animation clock: nothing here invents movement.
Item {
    id: root

    property int barCount: 12
    property real maxBarHeight: Theme.iconSize - Theme.spacingXXS
    property real minBarHeight: Theme.spacingXXS
    property real barWidth: Theme.spacingXS - Theme.spacingXXS / 2
    property real gap: Theme.spacingXXS
    property bool stretch: false
    property bool active: true
    property bool enabled: true
    property string spectrumRole: "mixer"
    property int fps: 12
    property var displayValues: []
    property color barColor: Theme.primary

    implicitWidth: barCount * barWidth + Math.max(0, barCount - 1) * gap
    implicitHeight: maxBarHeight

    readonly property bool hasSignal: {
        const values = root.displayValues;
        if (!values)
            return false;
        for (let i = 0; i < values.length; ++i) {
            if ((values[i] ?? 0) > 0)
                return true;
        }
        return false;
    }
    // Read the window state from this Item, not from inside Loader;
    // attached Window lookups are only valid on Item-derived objects.
    readonly property bool windowVisible: Window.window ? Window.window.visible : true
    readonly property bool live: active && enabled && AudioDeckCava.cavaAvailable && AudioDeckCava.streaming && hasSignal && root.visible && root.windowVisible
    readonly property real cellWidth: stretch && width > 0 ? Math.max(Theme.outlineWidth, (width - (barCount - 1) * gap) / barCount) : barWidth

    onFpsChanged: AudioDeckCava.setFps(spectrumRole, fps)

    // Both surfaces share one capture at the highest mounted role's rate;
    // each surface samples it at its own rate. A genuine rate change may
    // restart capture.
    Timer {
        id: frameTimer
        interval: Math.max(1, Math.round(1000 / Math.max(1, root.fps)))
        repeat: true
        running: root.active && root.enabled && root.visible && root.windowVisible && AudioDeckCava.streaming && AudioDeckCava.signalActive
        Component.onCompleted: {
            if (AudioDeckCava.streaming && AudioDeckCava.signalActive)
                root.displayValues = AudioDeckCava.values;
        }
        onRunningChanged: {
            if (running)
                root.displayValues = AudioDeckCava.values;
            else
                root.displayValues = [];
        }
        onTriggered: root.sampleValues()
    }

    function sampleValues() {
        const values = AudioDeckCava.values;
        if (root.displayValues.length !== values.length) {
            root.displayValues = values.slice();
            return;
        }
        for (let i = 0; i < values.length; ++i) {
            if (root.displayValues[i] !== values[i]) {
                root.displayValues = values.slice();
                return;
            }
        }
    }

    // Hold the Cava reference only while these bars are mounted and visible.
    // The tiny lifecycle item is the ref token; destroying it releases Cava.
    Loader {
        active: root.active && root.enabled && root.visible && root.windowVisible
        sourceComponent: Component {
            Item {
                Component.onCompleted: AudioDeckCava.acquire(root.spectrumRole, root.fps)
                Component.onDestruction: AudioDeckCava.release(root.spectrumRole)
            }
        }
    }

    Item {
        anchors.centerIn: parent
        width: root.barCount * root.cellWidth + Math.max(0, root.barCount - 1) * root.gap
        height: root.maxBarHeight

        Repeater {
            model: root.barCount

            // One item per bar: the bar itself is the delegate, positioned from
            // the bottom. No wrapper item and no extra scene-graph node.
            delegate: Rectangle {
                id: cell
                required property int index

                x: cell.index * (root.cellWidth + root.gap)
                width: root.cellWidth
                height: Math.max(root.minBarHeight, root.maxBarHeight * level)
                y: root.maxBarHeight - height
                radius: Math.min(width / 2, Theme.spacingXXS)
                color: root.barColor
                opacity: root.active ? (root.live ? 0.9 : 0.45) : 0.3

                readonly property real level: {
                    if (!root.active)
                        return 0;
                    if (root.live) {
                        const values = root.displayValues;
                        const pos = values && values.length > 1 && root.barCount > 1 ? cell.index * (values.length - 1) / (root.barCount - 1) : 0;
                        const low = Math.floor(pos);
                        const high = values && values.length > 0 ? Math.min(values.length - 1, low + 1) : 0;
                        const blend = pos - low;
                        const raw = values && values.length > 0 ? (values[low] ?? 0) * (1 - blend) + (values[high] ?? 0) * blend : 0;
                        return Math.sqrt(Math.max(0, Math.min(1, raw / 100)));
                    }
                    // Static, deterministic idle shape. No timer, no phase, no
                    // synthetic motion; the bars simply sit at these heights.
                    return 0.16 + ((cell.index * 7) % 5) * 0.035;
                }
            }
        }
    }
}
