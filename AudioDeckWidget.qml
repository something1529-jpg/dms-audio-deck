import QtQuick
import qs.Common
import qs.Services
import qs.Widgets
import qs.DCommon.Widgets
import qs.Modules.Plugins
import "."

PluginComponent {
    id: root
    layerNamespacePlugin: "audio-deck"

    readonly property string masterIcon: AudioDeckService.masterMuted ? "volume_off" : (AudioDeckService.masterPercent <= 0 ? "volume_mute" : (AudioDeckService.masterPercent <= 40 ? "volume_down" : "volume_up"))

    Component.onCompleted: AudioDeckService.syncSettings(pluginData)
    onPluginDataChanged: AudioDeckService.syncSettings(pluginData)

    // Control Center compatibility -----------------------------------------
    // TEMPORARY: delete this whole item once `requires_dms` points at a shell
    // with dux-shell#4317 (58fbcd0); see the README section "Temporary Control
    // Center workaround". No audio code depends on it.
    //
    // On DMS 2.1.2 the host finishes the old detail page after it has already
    // picked the next section. The plugin page reports itself empty while it
    // is torn down, so the detail band queues a collapse that closes the
    // section the user just chose. Until the shell carries that fix, watch for
    // the empty report and put the chosen section back. Inline because a
    // plugin reload cannot see a newly added QML type.
    Item {
        id: controlCenterGuard

        readonly property string ccPluginSection: "plugin_" + root.pluginId
        property var ccHost: null
        property var ccBand: null
        property string ccLastSection: ""
        // Section picked when leaving this page, kept just long enough for the
        // teardown of that page to report itself empty.
        property string ccLeaveTarget: ""
        property bool ccStaleEmpty: false
        property real ccLeaveAt: 0

        Component.onCompleted: {
            attachControlCenterHost();
            if (controlCenterGuard.ccHost === null)
                Qt.callLater(() => controlCenterGuard.attachControlCenterHost());
        }

        function findBand(node, depth) {
            if (!node || depth > 8)
                return null;
            if (typeof node.shownSection === "string" && typeof node.pageEmpty === "boolean")
                return node;
            const kids = node.children || [];
            for (let i = 0; i < kids.length; i++) {
                const found = controlCenterGuard.findBand(kids[i], depth + 1);
                if (found)
                    return found;
            }
            return null;
        }

        function attachControlCenterHost() {
            let node = root.parent;
            while (node) {
                const candidate = node.host;
                if (candidate && typeof candidate.expandedSection === "string" && typeof candidate.shouldBeVisible === "boolean" && typeof candidate.collapseAll === "function") {
                    controlCenterGuard.ccHost = candidate;
                    controlCenterGuard.ccLastSection = candidate.expandedSection;
                    controlCenterGuard.ccBand = controlCenterGuard.ccBand ?? controlCenterGuard.findBand(node, 0);
                    return;
                }
                node = node.parent;
            }
        }

        // The band reports an empty page while the previous detail page is
        // destroyed. Right after leaving this page for another section that
        // report is stale, and the collapse queued from it must not be honoured.
        function armStaleCollapse() {
            if (controlCenterGuard.ccHost === null || controlCenterGuard.ccStaleEmpty)
                return;
            const section = controlCenterGuard.ccHost.expandedSection;
            if (section === "" || section === controlCenterGuard.ccPluginSection)
                return;
            // The host handler may not have seen the switch yet.
            if (controlCenterGuard.ccLeaveTarget !== section && controlCenterGuard.ccLastSection !== controlCenterGuard.ccPluginSection)
                return;
            controlCenterGuard.ccLeaveTarget = section;
            controlCenterGuard.ccStaleEmpty = true;
            controlCenterGuard.ccLeaveAt = Date.now();
            ccArmTimeout.restart();
        }

        function controlCenterSectionChanged() {
            const section = controlCenterGuard.ccHost.expandedSection;
            if (section === "") {
                const target = controlCenterGuard.ccLeaveTarget;
                // The empty report is the primary signal; the time window only
                // covers hosts where the band could not be found.
                const stale = controlCenterGuard.ccStaleEmpty || (controlCenterGuard.ccBand === null && Date.now() - controlCenterGuard.ccLeaveAt < 200);
                controlCenterGuard.ccLeaveTarget = "";
                controlCenterGuard.ccStaleEmpty = false;
                ccArmTimeout.stop();
                if (target === "" || !stale || !controlCenterGuard.ccHost.shouldBeVisible)
                    return;
                controlCenterGuard.ccLastSection = target;
                controlCenterGuard.ccHost.expandedSection = target;
                return;
            }
            if (section === controlCenterGuard.ccLastSection)
                return;
            const previous = controlCenterGuard.ccLastSection;
            controlCenterGuard.ccLastSection = section;
            if (previous === controlCenterGuard.ccPluginSection) {
                // The band may already have reported the empty page during the
                // switch, before this handler ran.
                const armed = controlCenterGuard.ccStaleEmpty && controlCenterGuard.ccLeaveTarget === section;
                controlCenterGuard.ccLeaveTarget = section;
                controlCenterGuard.ccStaleEmpty = armed;
                controlCenterGuard.ccLeaveAt = Date.now();
                ccArmTimeout.restart();
                return;
            }
            if (section !== controlCenterGuard.ccLeaveTarget) {
                controlCenterGuard.ccLeaveTarget = "";
                controlCenterGuard.ccStaleEmpty = false;
                ccArmTimeout.stop();
            }
        }

        Timer {
            id: ccArmTimeout

            interval: 600
            onTriggered: {
                controlCenterGuard.ccLeaveTarget = "";
                controlCenterGuard.ccStaleEmpty = false;
            }
        }

        Connections {
            target: controlCenterGuard.ccHost
            enabled: controlCenterGuard.ccHost !== null

            function onExpandedSectionChanged() {
                controlCenterGuard.controlCenterSectionChanged();
            }
        }

        Connections {
            target: controlCenterGuard.ccBand
            enabled: controlCenterGuard.ccBand !== null

            function onPageEmptyChanged() {
                if (controlCenterGuard.ccBand.pageEmpty)
                    controlCenterGuard.armStaleCollapse();
            }
        }
    }

    // Control Center tile --------------------------------------------------
    ccWidgetIcon: AudioDeckService.master ? root.masterIcon : "speaker"
    ccWidgetPrimaryText: "Audio Deck"
    ccWidgetSecondaryText: {
        if (!AudioDeckService.ready)
            return "Waiting for PipeWire";
        if (!AudioDeckService.master)
            return "No output device";
        const apps = AudioDeckService.playbackCount;
        return AudioDeckService.masterPercent + "%" + (apps > 0 ? " · " + apps + (apps === 1 ? " app" : " apps") : "");
    }
    ccWidgetIsActive: AudioDeckService.master !== null && !AudioDeckService.masterMuted
    ccWidgetIsToggle: false
    ccExpandedMinimumHeight: Theme.listItemTwoLineHeight + Theme.spacingXXS * 3
    ccDetailHeight: Theme.iconSize * 19 + Theme.spacingL

    onCcWidgetToggled: AudioDeckService.toggleMute(AudioDeckService.master)

    ccExpandedContent: Component {
        Column {
            width: parent ? parent.width : Theme.iconSize * 10
            spacing: Theme.spacingXS

            Item {
                width: parent.width
                height: Theme.iconSizeSmall + Theme.spacingXXS

                StyledText {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Volume"
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.surfaceVariantText
                }

                StyledText {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: AudioDeckService.masterPercent + "%"
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Font.Medium
                    color: AudioDeckService.masterMuted ? Theme.surfaceVariantText : Theme.primary
                }
            }

            AudioDeckVolumeBar {
                width: parent.width
                value: AudioDeckService.masterPercent
                maxValue: AudioDeckService.maxVolume
                muted: AudioDeckService.masterMuted
                wheelStep: AudioDeckService.wheelStep
                enabled: AudioDeckService.master !== null
                onMoved: newValue => AudioDeckService.setVolume(AudioDeckService.master, newValue)
            }
        }
    }

    ccDetailContent: Component {
        Rectangle {
            color: Theme.cardSurface
            radius: Theme.cornerRadius
            border.width: Theme.outlineWidth
            border.color: Theme.withAlpha(Theme.outline, 0.14)

            AudioDeckMixer {
                anchors.fill: parent
                anchors.margins: Theme.spacingM
                compact: true
                listHeight: Theme.listItemTwoLineHeight * 3.5
            }
        }
    }

    // Bar pills ------------------------------------------------------------
    horizontalBarPill: Component {
        Item {
            implicitWidth: pillRow.implicitWidth + Theme.spacingXS * 2
            implicitHeight: pillRow.implicitHeight + Theme.spacingXXS * 2

            Row {
                id: pillRow
                anchors.centerIn: parent
                spacing: Theme.spacingXS - Theme.spacingXXS / 2

                Item {
                    width: Theme.iconSizeMedium
                    height: Theme.iconSizeMedium
                    anchors.verticalCenter: parent.verticalCenter

                    AudioDeckRing {
                        anchors.fill: parent
                        value: AudioDeckService.masterPercent
                        maxValue: AudioDeckService.maxVolume
                        strokeWidth: Theme.outlineWidth * 2
                        animated: AudioDeckService.animations
                        ringColor: AudioDeckService.masterMuted ? Theme.surfaceVariantText : Theme.primary
                    }

                    DIcon {
                        anchors.centerIn: parent
                        name: root.masterIcon
                        size: Theme.iconSizeSmall - Theme.spacingXXS
                        color: AudioDeckService.masterMuted ? Theme.surfaceVariantText : (AudioDeckService.master ? Theme.primary : Theme.surfaceVariantText)
                    }
                }

                Item {
                    width: Theme.iconSizeMedium - Theme.spacingXXS
                    height: Theme.iconSizeSmall
                    anchors.verticalCenter: parent.verticalCenter
                    visible: AudioDeckService.widgetVisualizer && !AudioDeckService.masterMuted && AudioDeckService.master !== null

                    AudioDeckSpectrum {
                        anchors.centerIn: parent
                        width: Theme.iconSizeMedium - Theme.spacingXXS
                        height: Theme.iconSizeSmall - Theme.spacingXXS
                        barCount: 6
                        barWidth: Theme.spacingXXS / 2
                        gap: Theme.spacingXXS / 2
                        stretch: true
                        maxBarHeight: Theme.iconSizeSmall - Theme.spacingXXS
                        minBarHeight: Theme.spacingXXS
                        active: !AudioDeckService.masterMuted && AudioDeckService.master !== null
                        enabled: AudioDeckService.widgetVisualizer
                        fps: AudioDeckService.widgetFps
                        spectrumRole: "widget"
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: AudioDeckService.showPercent
                    text: AudioDeckService.masterPercent + "%"
                    font.pixelSize: Theme.fontSizeXSmall
                    font.weight: Font.Medium
                    color: AudioDeckService.masterMuted ? Theme.surfaceVariantText : Theme.surfaceText
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton | Qt.MiddleButton
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: AudioDeckService.toggleMute(AudioDeckService.master)
                onWheel: wheel => AudioDeckService.adjustVolume(AudioDeckService.master, wheel.angleDelta.y > 0 ? AudioDeckService.wheelStep : -AudioDeckService.wheelStep)
            }
        }
    }

    verticalBarPill: Component {
        Item {
            implicitWidth: Theme.iconSizeMedium + Theme.spacingXXS * 2
            implicitHeight: verticalColumn.implicitHeight + Theme.spacingXXS

            Column {
                id: verticalColumn
                anchors.centerIn: parent
                spacing: Theme.spacingXXS / 2

                Item {
                    width: Theme.iconSizeMedium
                    height: Theme.iconSizeMedium
                    anchors.horizontalCenter: parent.horizontalCenter

                    AudioDeckRing {
                        anchors.fill: parent
                        value: AudioDeckService.masterPercent
                        maxValue: AudioDeckService.maxVolume
                        strokeWidth: Theme.outlineWidth * 2
                        animated: AudioDeckService.animations
                        ringColor: AudioDeckService.masterMuted ? Theme.surfaceVariantText : Theme.primary
                    }

                    DIcon {
                        anchors.centerIn: parent
                        name: root.masterIcon
                        size: Theme.iconSizeSmall - Theme.spacingXXS
                        color: AudioDeckService.masterMuted ? Theme.surfaceVariantText : Theme.primary
                    }
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: AudioDeckService.showPercent
                    text: AudioDeckService.masterPercent
                    font.pixelSize: Theme.fontSizeXSmall
                    font.weight: Font.Medium
                    color: AudioDeckService.masterMuted ? Theme.surfaceVariantText : Theme.primary
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton | Qt.MiddleButton
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: AudioDeckService.toggleMute(AudioDeckService.master)
                onWheel: wheel => AudioDeckService.adjustVolume(AudioDeckService.master, wheel.angleDelta.y > 0 ? AudioDeckService.wheelStep : -AudioDeckService.wheelStep)
            }
        }
    }

    popoutContent: Component {
        PopoutComponent {
            id: popout

            headerText: "Audio Deck"
            detailsText: AudioDeckService.ready ? (AudioDeckService.master ? AudioDeckService.displayName(AudioDeckService.master) : "No output device") : "Waiting for PipeWire"
            showCloseButton: true

            AudioDeckMixer {
                width: parent.width
                compact: false
                listHeight: Theme.listItemTwoLineHeight * 4
            }
        }
    }

    popoutWidth: Theme.iconSize * 16 + Theme.spacingL
    popoutHeight: Theme.iconSize * 24 + Theme.spacingXL
}
