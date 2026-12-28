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
    pillActive: AudioDeckService.master !== null && !AudioDeckService.masterMuted

    Component.onCompleted: AudioDeckService.syncSettings(pluginData)
    onPluginDataChanged: AudioDeckService.syncSettings(pluginData)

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
                    width: root.iconSize
                    height: root.iconSize
                    anchors.verticalCenter: parent.verticalCenter

                    AudioDeckRing {
                        anchors.fill: parent
                        value: AudioDeckService.masterPercent
                        maxValue: AudioDeckService.maxVolume
                        strokeWidth: Theme.outlineWidth * 2
                        animated: AudioDeckService.animations
                        ringColor: root.pillIconColor
                    }

                    DIcon {
                        anchors.centerIn: parent
                        name: root.masterIcon
                        size: Math.round(root.iconSize * 0.7)
                        color: root.pillIconColor
                    }
                }

                Item {
                    width: Math.max(Theme.spacingS, root.iconSize - Theme.spacingXXS)
                    height: Math.max(Theme.spacingS, Math.round(root.iconSize * 0.8))
                    anchors.verticalCenter: parent.verticalCenter
                    visible: AudioDeckService.widgetVisualizer && !AudioDeckService.masterMuted && AudioDeckService.master !== null

                    AudioDeckSpectrum {
                        anchors.centerIn: parent
                        width: parent.width
                        height: parent.height - Theme.spacingXXS
                        barCount: 6
                        barWidth: Theme.spacingXXS / 2
                        gap: Theme.spacingXXS / 2
                        stretch: true
                        maxBarHeight: height
                        minBarHeight: Theme.spacingXXS
                        barColor: root.pillIconColor
                        active: root.surfaceLive && !AudioDeckService.masterMuted && AudioDeckService.master !== null
                        enabled: AudioDeckService.widgetVisualizer
                        fps: AudioDeckService.widgetFps
                        spectrumRole: "widget"
                    }
                }

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: AudioDeckService.showPercent
                    text: AudioDeckService.masterPercent + "%"
                    font.pixelSize: root.textSize
                    font.weight: Font.Medium
                    color: root.pillTextColor
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton | Qt.MiddleButton
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: AudioDeckService.toggleMute(AudioDeckService.master)
                onWheel: wheel => {
                    if (wheel.angleDelta.y === 0)
                        return;
                    AudioDeckService.adjustVolume(AudioDeckService.master, wheel.angleDelta.y > 0 ? AudioDeckService.wheelStep : -AudioDeckService.wheelStep);
                }
            }
        }
    }

    verticalBarPill: Component {
        Item {
            implicitWidth: Math.max(root.iconSize, verticalColumn.implicitWidth) + Theme.spacingXXS * 2
            implicitHeight: verticalColumn.implicitHeight + Theme.spacingXXS

            Column {
                id: verticalColumn
                anchors.centerIn: parent
                spacing: Theme.spacingXXS / 2

                Item {
                    width: root.iconSize
                    height: root.iconSize
                    anchors.horizontalCenter: parent.horizontalCenter

                    AudioDeckRing {
                        anchors.fill: parent
                        value: AudioDeckService.masterPercent
                        maxValue: AudioDeckService.maxVolume
                        strokeWidth: Theme.outlineWidth * 2
                        animated: AudioDeckService.animations
                        ringColor: root.pillIconColor
                    }

                    DIcon {
                        anchors.centerIn: parent
                        name: root.masterIcon
                        size: Math.round(root.iconSize * 0.7)
                        color: root.pillIconColor
                    }
                }

                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: AudioDeckService.showPercent
                    text: AudioDeckService.masterPercent
                    font.pixelSize: root.textSize
                    font.weight: Font.Medium
                    color: root.pillTextColor
                }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton | Qt.MiddleButton
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: AudioDeckService.toggleMute(AudioDeckService.master)
                onWheel: wheel => {
                    if (wheel.angleDelta.y === 0)
                        return;
                    AudioDeckService.adjustVolume(AudioDeckService.master, wheel.angleDelta.y > 0 ? AudioDeckService.wheelStep : -AudioDeckService.wheelStep);
                }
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
