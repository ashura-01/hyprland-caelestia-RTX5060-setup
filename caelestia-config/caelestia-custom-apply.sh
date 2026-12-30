#!/usr/bin/env bash
# custom-caelestia.sh
#
# Re-applies your hand-fixed Caelestia files after a package update wipes
# /etc/xdg/quickshell/caelestia/*. Pick which files to (re)apply from a menu.
#
# Safe by design:
#   - Never guesses a path: every target below is exactly what you gave.
#   - Backs up whatever is currently at each target before overwriting it.
#   - Changes nothing unless you select it and confirm.

set -euo pipefail

TARGET_QML_BASE="/etc/xdg/quickshell/caelestia"
BACKUP_DIR="$HOME/.cache/caelestia-custom-backups/$(date +%Y%m%d-%H%M%S)"

# ---- registry: key -> absolute target path ---------------------------------
declare -A TARGETS=(
  [desktopclock]="$TARGET_QML_BASE/modules/background/DesktopClock.qml"
  [tasks]="$TARGET_QML_BASE/modules/dashboard/Tasks.qml"
  [content]="$TARGET_QML_BASE/modules/dashboard/Content.qml"
  [bluetooth]="$TARGET_QML_BASE/modules/bar/components/status/BluetoothStatus.qml"
  [addtask]="$HOME/.local/bin/add-task.py"
)

declare -A LABELS=(
  [desktopclock]="Desktop Clock widget (DesktopClock.qml)"
  [tasks]="Dashboard Todo tab (Tasks.qml)"
  [content]="Dashboard tab bar wiring (Content.qml)"
  [bluetooth]="Bluetooth status battery ring (BluetoothStatus.qml)"
  [addtask]="Add-task popup helper (~/.local/bin/add-task.py)"
)

# whether writing this target needs sudo (system path) or not (home path)
declare -A NEEDS_SUDO=(
  [desktopclock]="yes"
  [tasks]="yes"
  [content]="yes"
  [bluetooth]="yes"
  [addtask]="no"
)

declare -A MODES=(
  [desktopclock]="644"
  [tasks]="644"
  [content]="644"
  [bluetooth]="644"
  [addtask]="755"
)

ORDER=(desktopclock tasks content bluetooth addtask)

# ---- file contents (verbatim, unmodified) -----------------------------------

write_desktopclock() {
cat <<'CAELESTIA_EOF'
// /etc/xdg/quickshell/caelestia/modules/background/DesktopClock.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Components
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import Caelestia.Services
import Caelestia.State
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property Item wallpaper
    required property real absX
    required property real absY

    property real clockScale: Config.background.desktopClock.scale
    readonly property bool bgEnabled: Config.background.desktopClock.background.enabled
    readonly property bool blurEnabled: bgEnabled && Config.background.desktopClock.background.blur && !RuntimeState.gameMode
    readonly property bool invertColors: Config.background.desktopClock.invertColors
    readonly property bool useLightSet: Colours.mode === ColoursImpl.Light ? !invertColors : invertColors
    readonly property color safePrimary: useLightSet ? Colours.palette.primaryContainer : Colours.palette.primary
    readonly property color safeSecondary: useLightSet ? Colours.palette.secondaryContainer : Colours.palette.secondary
    readonly property color safeTertiary: useLightSet ? Colours.palette.tertiaryContainer : Colours.palette.tertiary

    // 12 distinct colors generated from the current accent, rotated around the hue wheel.
    // Re-evaluates only when safePrimary changes (wallpaper/scheme change) — not per frame, no polling.
    readonly property var coreColors: {
        const baseHue = root.safePrimary.hsvHue;
        const sat = Math.max(0.25, root.safePrimary.hsvSaturation);
        const val = Math.max(0.8, root.safePrimary.hsvValue);
        const colors = [];
        for (let i = 0; i < 12; i++) {
            colors.push(Qt.hsva((baseHue + i / 12) % 1.0, sat, val, 1.0));
        }
        return colors;
    }

    // ---- per-core CPU usage (Cpu singleton only exposes the aggregate, so we read /proc/stat ourselves) ----
    property var coreLoads: []
    property var _prevIdle: []
    property var _prevTotal: []

    readonly property real statsCardWidth: Math.max(layout.implicitWidth, 500 * root.clockScale)
    readonly property color cardBg: Qt.alpha(Colours.palette.surface, 0.3)
    readonly property color cardBorder: Qt.alpha(root.safePrimary, 0.35)

    implicitWidth: outerColumn.implicitWidth + (Tokens.padding.large * 4 * root.clockScale)
    implicitHeight: outerColumn.implicitHeight + (Tokens.padding.extraLargeIncreased * root.clockScale)

    ServiceRef {
        service: Cpu
    }

    ServiceRef {
        service: Memory
    }

    ServiceRef {
        service: Gpu
    }

    ServiceRef {
        service: NetworkUsage
    }

    // ---- /proc/stat reader (FileView, not Process — simpler and more reliably supported) ----
    FileView {
        id: statFile

        path: "/proc/stat"

        onLoaded: {
            const content = text();
            const lines = content.split("\n").filter(l => /^cpu[0-9]/.test(l));
            const idles = [];
            const totals = [];
            const usages = [];

            for (let i = 0; i < lines.length; i++) {
                const f = lines[i].trim().split(/\s+/).slice(1).map(Number);
                const idle = f[3] + (f[4] || 0);
                const total = f.reduce((a, b) => a + b, 0);

                idles.push(idle);
                totals.push(total);

                const prevIdle = root._prevIdle[i];
                const prevTotal = root._prevTotal[i];
                if (prevIdle !== undefined && prevTotal !== undefined) {
                    const dIdle = idle - prevIdle;
                    const dTotal = total - prevTotal;
                    usages.push(dTotal > 0 ? Math.max(0, Math.min(1, 1 - dIdle / dTotal)) : 0);
                } else {
                    usages.push(0);
                }
            }

            root._prevIdle = idles;
            root._prevTotal = totals;
            root.coreLoads = usages;
        }
    }

    Timer {
        interval: 1500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: statFile.reload()
    }

    Item {
        id: clockContainer

        anchors.fill: parent

        layer.enabled: Config.background.desktopClock.shadow.enabled
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "black"
            shadowOpacity: Config.background.desktopClock.shadow.opacity
            shadowBlur: Config.background.desktopClock.shadow.blur
        }

        ColumnLayout {
            id: outerColumn

            anchors.centerIn: parent
            spacing: Tokens.spacing.medium * root.clockScale

            // ---- Single unified stats card (no background plate — intentionally plain) ----
            StyledRect {
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: root.statsCardWidth
                color: root.cardBg
                border.color: root.cardBorder
                border.width: 1
                radius: Tokens.rounding.large * root.clockScale
                implicitWidth: statsColumn.implicitWidth + Tokens.padding.large * 2 * root.clockScale
                implicitHeight: statsColumn.implicitHeight + Tokens.padding.medium * 2 * root.clockScale

                ColumnLayout {
                    id: statsColumn

                    anchors.centerIn: parent
                    width: parent.width - Tokens.padding.large * 2 * root.clockScale
                    spacing: Tokens.spacing.medium * root.clockScale

                    // ---- Network section ----
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall * root.clockScale

                        RowLayout {
                            spacing: Tokens.spacing.small * root.clockScale

                            MaterialIcon {
                                text: "wifi"
                                fill: 1
                                color: root.safePrimary
                                fontStyle: Tokens.font.icon.size(16 * root.clockScale).build()
                            }

                            StyledText {
                                text: "↑ " + Units.formatBytes(NetworkUsage.uploadSpeed ?? 0, true)
                                font: Tokens.font.body.size(11 * root.clockScale).weight(Font.Medium).build()
                                color: root.safeSecondary
                            }

                            StyledRect {
                                implicitWidth: 1 * root.clockScale
                                implicitHeight: 12 * root.clockScale
                                color: root.safePrimary
                                opacity: 0.4
                            }

                            StyledText {
                                text: "↓ " + Units.formatBytes(NetworkUsage.downloadSpeed ?? 0, true)
                                font: Tokens.font.body.size(11 * root.clockScale).weight(Font.Medium).build()
                                color: root.safeTertiary
                            }

                            Item {
                                Layout.fillWidth: true
                            }
                        }

                        SparklineItem {
                            id: netSparkline

                            property real targetMax: 1024
                            property real smoothMax: targetMax

                            Layout.fillWidth: true
                            Layout.preferredHeight: 56 * root.clockScale

                            line1: NetworkUsage.uploadBuffer // qmllint disable missing-type
                            line1Color: root.safeSecondary
                            line1FillAlpha: 0.15
                            line2: NetworkUsage.downloadBuffer // qmllint disable missing-type
                            line2Color: root.safeTertiary
                            line2FillAlpha: 0.2
                            maxValue: smoothMax
                            historyLength: NetworkUsage.historyLength

                            Connections {
                                function onValuesChanged(): void {
                                    netSparkline.targetMax = Math.max(NetworkUsage.downloadBuffer.maximum, NetworkUsage.uploadBuffer.maximum, 1024);
                                    netSlideAnim.restart();
                                }

                                target: NetworkUsage.downloadBuffer
                            }

                            NumberAnimation {
                                id: netSlideAnim

                                target: netSparkline
                                property: "slideProgress"
                                from: 0
                                to: 1
                                easing.type: Easing.Linear
                                duration: GlobalConfig.dashboard.resourceUpdateInterval
                            }

                            Behavior on smoothMax {
                                Anim {}
                            }
                        }
                    }

                    StyledRect {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: root.safePrimary
                        opacity: 0.25
                    }

                    // ---- CPU section ----
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 85 * root.clockScale
                        spacing: Tokens.spacing.medium * root.clockScale

                        RowLayout {
                            Layout.alignment: Qt.AlignBottom
                            Layout.bottomMargin: 6 * root.clockScale
                            spacing: Tokens.spacing.small * root.clockScale

                            MaterialIcon {
                                text: "memory"
                                fill: 1
                                color: root.safePrimary
                                fontStyle: Tokens.font.icon.size(16 * root.clockScale).build()
                            }

                            ColumnLayout {
                                spacing: 0

                                StyledText {
                                    text: "CPU"
                                    font: Tokens.font.title.size(12 * root.clockScale).weight(Font.DemiBold).build()
                                    color: root.safePrimary
                                }

                                StyledText {
                                    text: Strings.percentOne(Cpu.percentage)
                                    font: Tokens.font.title.size(18 * root.clockScale).weight(Font.Bold).build()
                                    color: root.safePrimary
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            Layout.alignment: Qt.AlignBottom
                            spacing: 3 * root.clockScale

                            Repeater {
                                model: root.coreLoads

                                Rectangle {
                                    required property real modelData
                                    required property int index

                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignBottom
                                    Layout.preferredHeight: Math.max(6 * root.clockScale, modelData * 85 * root.clockScale)
                                    radius: 2
                                    color: root.coreColors[index % root.coreColors.length]
                                    opacity: 0.5 + modelData * 0.3

                                    Behavior on Layout.preferredHeight {
                                        Anim {}
                                    }

                                    Behavior on opacity {
                                        Anim {}
                                    }
                                }
                            }
                        }
                    }

                    StyledRect {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: root.safePrimary
                        opacity: 0.25
                    }

                    // ---- GPU + MEM section ----
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.medium * root.clockScale

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small * root.clockScale
                            visible: Gpu.type !== GpuType.None

                            MaterialIcon {
                                text: "developer_board"
                                fill: 1
                                color: root.safeSecondary
                                fontStyle: Tokens.font.icon.size(16 * root.clockScale).build()
                            }

                            ColumnLayout {
                                spacing: 0

                                StyledText {
                                    text: "GPU"
                                    font: Tokens.font.title.size(12 * root.clockScale).weight(Font.DemiBold).build()
                                    color: root.safeSecondary
                                }

                                StyledText {
                                    text: Strings.percentOne(Gpu.percentage)
                                    font: Tokens.font.title.size(18 * root.clockScale).weight(Font.Bold).build()
                                    color: root.safePrimary
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            CircularProgress {
                                implicitSize: 44 * root.clockScale
                                strokeWidth: 4 * root.clockScale
                                spacing: 0
                                value: Gpu.percentage
                                fgColour: root.safeSecondary

                                Behavior on clampedVal {
                                    Anim {}
                                }
                            }
                        }

                        StyledRect {
                            Layout.fillHeight: true
                            Layout.preferredWidth: 1 * root.clockScale
                            implicitHeight: 48 * root.clockScale
                            color: root.safePrimary
                            opacity: 0.35
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small * root.clockScale

                            MaterialIcon {
                                text: "memory_alt"
                                fill: 1
                                color: root.safeTertiary
                                fontStyle: Tokens.font.icon.size(16 * root.clockScale).build()
                            }

                            ColumnLayout {
                                spacing: 0

                                StyledText {
                                    text: "MEM"
                                    font: Tokens.font.title.size(12 * root.clockScale).weight(Font.DemiBold).build()
                                    color: root.safeTertiary
                                }

                                StyledText {
                                    text: Strings.percentOne(Memory.percentage)
                                    font: Tokens.font.title.size(18 * root.clockScale).weight(Font.Bold).build()
                                    color: root.safePrimary
                                }
                            }

                            Item {
                                Layout.fillWidth: true
                            }

                            CircularProgress {
                                implicitSize: 44 * root.clockScale
                                strokeWidth: 4 * root.clockScale
                                spacing: 0
                                value: Memory.percentage
                                fgColour: root.safeTertiary

                                Behavior on clampedVal {
                                    Anim {}
                                }
                            }
                        }
                    }
                }
            }

            // ---- Clock, now in its own wrapper with its own dedicated background plate ----
            Item {
                id: clockWrapper

                Layout.alignment: Qt.AlignHCenter
                implicitWidth: layout.implicitWidth + Tokens.padding.large * 2 * root.clockScale
                implicitHeight: layout.implicitHeight + Tokens.padding.medium * 2 * root.clockScale

                StyledRect {
                    id: clockBgPlate

                    visible: root.bgEnabled
                    anchors.fill: parent
                    radius: Tokens.rounding.extraLarge * root.clockScale
                    opacity: Config.background.desktopClock.background.opacity
                    color: Colours.palette.surface

                    layer.enabled: root.blurEnabled
                }

                Loader {
                    asynchronous: true
                    anchors.fill: parent
                    active: root.blurEnabled

                    sourceComponent: MultiEffect {
                        source: ShaderEffectSource {
                            sourceItem: root.wallpaper
                            sourceRect: Qt.rect(root.absX + outerColumn.x + clockWrapper.x, root.absY + outerColumn.y + clockWrapper.y, clockWrapper.width, clockWrapper.height)
                        }
                        maskSource: clockBgPlate
                        maskEnabled: true
                        blurEnabled: true
                        blur: 1
                        blurMax: 64
                        autoPaddingEnabled: false
                    }
                }

                RowLayout {
                    id: layout

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.large * root.clockScale

                    RowLayout {
                        spacing: Tokens.spacing.small

                        StyledText {
                            text: Time.hourStr
                            font: Tokens.font.clock.size(Tokens.font.headline.medium.pointSize * 3 * root.clockScale).weight(Font.Bold).build()
                            color: root.safePrimary
                        }

                        StyledText {
                            text: ":"
                            font: Tokens.font.clock.size(Tokens.font.headline.medium.pointSize * 3 * root.clockScale).build()
                            color: root.safeTertiary
                            opacity: 0.8
                            Layout.topMargin: -Tokens.padding.large * 1.5 * root.clockScale
                        }

                        StyledText {
                            text: Time.minuteStr
                            font: Tokens.font.clock.size(Tokens.font.headline.medium.pointSize * 3 * root.clockScale).weight(Font.Bold).build()
                            color: root.safeSecondary
                        }

                        Loader {
                            asynchronous: true
                            Layout.alignment: Qt.AlignTop
                            Layout.topMargin: Tokens.padding.large * 1.4 * root.clockScale

                            active: Units.twelveHourClock
                            visible: active

                            sourceComponent: StyledText {
                                text: Time.amPmStr
                                font: Tokens.font.clock.size(Tokens.font.title.medium.pointSize * root.clockScale).build()
                                color: root.safeSecondary
                            }
                        }
                    }

                    StyledRect {
                        Layout.fillHeight: true
                        Layout.preferredWidth: 4 * root.clockScale
                        Layout.topMargin: Tokens.spacing.large * root.clockScale
                        Layout.bottomMargin: Tokens.spacing.large * root.clockScale
                        radius: Tokens.rounding.full
                        color: root.safePrimary
                        opacity: 0.8
                    }

                    ColumnLayout {
                        spacing: 0

                        StyledText {
                            text: Time.format("MMMM").toUpperCase()
                            font: Tokens.font.clock.size(Tokens.font.title.medium.pointSize * root.clockScale).letterSpacing(4).weight(Font.Bold).build()
                            color: root.safeSecondary
                        }

                        StyledText {
                            text: Time.format("dd")
                            font: Tokens.font.clock.size(Tokens.font.headline.medium.pointSize * root.clockScale).letterSpacing(2).weight(Font.Medium).build()
                            color: root.safePrimary
                        }

                        StyledText {
                            text: Time.format("dddd")
                            font: Tokens.font.clock.size(Tokens.font.body.large.pointSize * root.clockScale).letterSpacing(2).build()
                            color: root.safeSecondary
                        }
                    }
                }
            }
        }
    }

    Behavior on clockScale {
        Anim {}
    }

    Behavior on implicitWidth {
        Anim {
            type: Anim.StandardSmall
        }
    }
}
CAELESTIA_EOF
}

write_tasks() {
cat <<'CAELESTIA_EOF'
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import Caelestia.Scheme
import qs.services
import qs.components
import qs.components.containers
import qs.components.controls
import qs.utils

Item {
    id: root

    property var tasks: []

    readonly property int total: tasks.length
    readonly property int completed: tasks.filter(t => t.done).length

    implicitWidth: 840
    implicitHeight: 344

    function save(list) {
        root.tasks = list;
        fileView.setText(JSON.stringify({
            tasks: list
        }, null, 2));
    }

    function toggleTask(id) {
        root.save(root.tasks.map(t => t.id === id ? Object.assign({}, t, {
            done: !t.done
        }) : t));
    }

    function removeTask(id) {
        root.save(root.tasks.filter(t => t.id !== id));
    }

    // yyyy-MM-dd for "today"/"tomorrow" relative to now
    function dateKey(d) {
        return Qt.formatDate(d, "yyyy-MM-dd");
    }

    function dueLabel(due) {
        if (!due)
            return "";
        const today = root.dateKey(new Date());
        const d = new Date();
        d.setDate(d.getDate() + 1);
        const tomorrow = root.dateKey(d);
        if (due === today)
            return Tr.tr("Today");
        if (due === tomorrow)
            return Tr.tr("Tomorrow");
        return Qt.formatDate(new Date(due), "MMM d");
    }

    FileView {
        id: fileView

        path: `${Paths.state}/tasks.json`
        watchChanges: true

        onFileChanged: reload()
        onLoaded: {
            try {
                root.tasks = JSON.parse(text()).tasks ?? [];
            } catch (e) {
                console.warn("tasks.json is not valid JSON:", e);
            }
        }
    }

    component Stat: RowLayout {
        property string icon
        property string label
        property int value

        Layout.fillWidth: true
        spacing: 10

        MaterialIcon {
            text: parent.icon
            color: Colours.palette.primary
        }

        StyledText {
            Layout.fillWidth: true
            text: parent.label
            color: Colours.palette.onSurfaceVariant
        }

        StyledText {
            text: parent.value
            color: Colours.palette.onSurface
        }
    }

    RowLayout {
        anchors.fill: parent
        spacing: 12

        StyledRect {
            Layout.preferredWidth: 200
            Layout.leftMargin: 10
            Layout.fillHeight: true
            radius: 18
            color: Colours.tPalette.surfaceContainer

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 2

                MaterialIcon {
                    Layout.alignment: Qt.AlignHCenter
                    text: "check_circle"
                    color: Colours.palette.primary
                    fontStyle: Tokens.font.icon.builders.extraLarge.scale(1.7).build()
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Tr.tr("Todo")
                    font: Tokens.font.title.large
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Tr.tr("Plan. Focus. Achieve.")
                    font: Tokens.font.body.small
                    color: Colours.palette.onSurfaceVariant
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    Layout.bottomMargin: 8
                    implicitHeight: 1
                    color: Colours.palette.outlineVariant
                }

                Stat {
                    icon: "check_box"
                    label: Tr.tr("Total Tasks")
                    value: root.total
                }

                Stat {
                    icon: "check_circle"
                    label: Tr.tr("Completed")
                    value: root.completed
                }

                Stat {
                    icon: "radio_button_unchecked"
                    label: Tr.tr("Pending")
                    value: root.total - root.completed
                }

                Item {
                    Layout.fillHeight: true
                }

                StyledRect {
                    Layout.fillWidth: true
                    implicitHeight: 34
                    radius: Tokens.rounding.full
                    color: Colours.palette.primary

                    StateLayer {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Colours.palette.onPrimary
                        onClicked: Quickshell.execDetached(["/usr/bin/python3", `${Quickshell.env("HOME")}/.local/bin/add-task.py`])
                    }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: Tokens.spacing.small

                        MaterialIcon {
                            text: "add"
                            color: Colours.palette.onPrimary
                        }

                        StyledText {
                            text: Tr.tr("Add Task")
                            color: Colours.palette.onPrimary
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.tasks.length === 0
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: Tr.tr("No tasks yet")
                font: Tokens.font.title.large
                color: Colours.palette.onSurfaceVariant
            }

            VerticalFadeListView {
                id: list

                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.tasks.length > 0
                spacing: 6
                model: root.tasks

                delegate: Item {
                    id: taskDelegate

                    required property var modelData

                    width: list.width
                    implicitHeight: 40

                    StyledRect {
                        anchors.fill: parent
                        radius: 13
                        color: Colours.tPalette.surfaceContainerHigh

                        StateLayer {
                            id: rowState

                            anchors.fill: parent
                            radius: parent.radius
                            onClicked: root.toggleTask(taskDelegate.modelData.id)
                        }

                        RowLayout {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.margins: 14
                            spacing: Tokens.spacing.medium

                            Item {
                                implicitWidth: 16
                                implicitHeight: 16

                                Rectangle {
                                    anchors.fill: parent
                                    radius: width / 2
                                    color: taskDelegate.modelData.done ? Colours.palette.primary : "transparent"
                                    border.width: taskDelegate.modelData.done ? 0 : 2
                                    border.color: Colours.palette.onSurfaceVariant

                                    Behavior on color {
                                        Anim {}
                                    }
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    visible: taskDelegate.modelData.done
                                    text: "check"
                                    color: Colours.palette.onPrimary
                                    fontStyle: Tokens.font.icon.builders.small.build()
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: taskDelegate.modelData.text
                                font: Tokens.font.body.small
                                color: taskDelegate.modelData.done ? Colours.palette.onSurfaceVariant : Colours.palette.onSurface
                                opacity: taskDelegate.modelData.done ? 0.6 : 1
                                elide: Text.ElideRight
                                textFormat: Text.PlainText

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.contentWidth
                                    height: 1
                                    visible: taskDelegate.modelData.done
                                    color: parent.color
                                }

                                Behavior on opacity {
                                    Anim {}
                                }
                            }

                            StyledRect {
                                visible: taskDelegate.modelData.done || !!taskDelegate.modelData.due
                                implicitWidth: badgeRow.implicitWidth + Tokens.padding.medium * 2
                                implicitHeight: 22
                                radius: Tokens.rounding.full
                                color: taskDelegate.modelData.done ? Colours.tPalette.surfaceContainer : Colours.palette.primaryContainer

                                RowLayout {
                                    id: badgeRow

                                    anchors.centerIn: parent
                                    spacing: Tokens.spacing.extraSmall

                                    MaterialIcon {
                                        text: taskDelegate.modelData.done ? "check" : "calendar_today"
                                        color: taskDelegate.modelData.done ? Colours.palette.onSurfaceVariant : Colours.palette.onPrimaryContainer
                                        fontStyle: Tokens.font.icon.builders.small.build()
                                    }

                                    StyledText {
                                        text: taskDelegate.modelData.done ? Tr.tr("Done") : root.dueLabel(taskDelegate.modelData.due)
                                        font: Tokens.font.label.small
                                        color: taskDelegate.modelData.done ? Colours.palette.onSurfaceVariant : Colours.palette.onPrimaryContainer
                                    }
                                }
                            }

                            Item {
                                implicitWidth: closeIcon.implicitWidth + Tokens.padding.small * 2
                                implicitHeight: closeIcon.implicitHeight + Tokens.padding.small * 2
                                opacity: rowState.containsMouse || deleteHover.hovered ? 0.8 : 0

                                HoverHandler {
                                    id: deleteHover
                                }

                                Behavior on opacity {
                                    Anim {}
                                }

                                MaterialIcon {
                                    id: closeIcon

                                    anchors.centerIn: parent
                                    text: "close"
                                    color: Colours.palette.onSurfaceVariant
                                }

                                StateLayer {
                                    anchors.fill: parent
                                    radius: Tokens.rounding.full
                                    onClicked: root.removeTask(taskDelegate.modelData.id)
                                }
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: Tokens.spacing.medium

                Rectangle {
                    implicitWidth: 60
                    implicitHeight: 1
                    color: Colours.palette.outlineVariant
                }

                MaterialIcon {
                    text: "format_quote"
                    fill: 1
                    color: Colours.palette.primary
                }

                StyledText {
                    text: Tr.tr("Small steps make big progress.")
                    font: Tokens.font.body.small
                    color: Colours.palette.onSurfaceVariant
                }
            }
        }
    }
}
CAELESTIA_EOF
}

write_content() {
cat <<'CAELESTIA_EOF'
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.filedialog

Item {
    id: root

    required property ScreenState screenState
    required property FileDialog facePicker

    readonly property var dashboardTabs: {
        const allTabs = [
            {
                component: dashComponent,
                iconName: "dashboard",
                text: Tr.tr("Dashboard"),
                enabled: Config.dashboard.showDashboard
            },
            {
                component: mediaComponent,
                iconName: "queue_music",
                text: Tr.tr("Media"),
                enabled: Config.dashboard.showMedia
            },
            {
                component: tasksComponent,
                iconName: "check_box",
                text: Tr.tr("Todo"),
                enabled: true
            },
            {
                component: performanceComponent,
                iconName: "speed",
                text: Tr.tr("Performance"),
                enabled: Config.dashboard.showPerformance
            },
            {
                component: weatherComponent,
                iconName: "cloud",
                text: Tr.tr("Weather"),
                enabled: Config.dashboard.showWeather
            }
        ];
        return allTabs.filter(tab => tab.enabled);
    }

    readonly property real nonAnimWidth: dashboardTabs.length > 0 ? view.implicitWidth + viewWrapper.anchors.margins * 2 : 0
    readonly property real nonAnimHeight: dashboardTabs.length > 0 ? tabs.implicitHeight + tabs.anchors.topMargin + view.implicitHeight + viewWrapper.anchors.margins * 2 : 0

    implicitWidth: nonAnimWidth
    implicitHeight: nonAnimHeight

    Tabs {
        id: tabs

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: CUtils.clamp(anchors.margins - Config.border.thickness, 0, anchors.margins)
        anchors.margins: Tokens.padding.large

        nonAnimWidth: root.nonAnimWidth - anchors.margins * 2
        screenState: root.screenState
        tabs: root.dashboardTabs
    }

    ClipRect {
        id: viewWrapper

        anchors.top: tabs.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large

        radius: Tokens.rounding.large
        color: "transparent"

        Flickable {
            id: view

            readonly property int currentIndex: Math.min(root.screenState.dashboardTab, repeater.count - 1)
            readonly property Item currentItem: {
                CUtils.dependency(repeater.count); // Trigger update on count change
                return repeater.itemAt(currentIndex);
            }

            anchors.fill: parent

            flickableDirection: Flickable.HorizontalFlick

            implicitWidth: currentItem?.implicitWidth ?? 0
            implicitHeight: currentItem?.implicitHeight ?? 0

            contentX: currentItem?.x ?? 0
            contentWidth: row.implicitWidth
            contentHeight: row.implicitHeight

            onContentXChanged: {
                if (!moving || !currentItem)
                    return;

                const x = contentX - currentItem.x;
                if (x > currentItem.implicitWidth / 2)
                    root.screenState.dashboardTab = Math.min(root.screenState.dashboardTab + 1, tabs.count - 1);
                else if (x < -currentItem.implicitWidth / 2)
                    root.screenState.dashboardTab = Math.max(root.screenState.dashboardTab - 1, 0);
            }

            onDragEnded: {
                if (!currentItem)
                    return;

                const x = contentX - currentItem.x;
                if (x > currentItem.implicitWidth / 10)
                    root.screenState.dashboardTab = Math.min(root.screenState.dashboardTab + 1, tabs.count - 1);
                else if (x < -currentItem.implicitWidth / 10)
                    root.screenState.dashboardTab = Math.max(root.screenState.dashboardTab - 1, 0);
                else
                    contentX = Qt.binding(() => currentItem?.x ?? 0);
            }

            RowLayout {
                id: row

                Repeater {
                    id: repeater

                    model: ScriptModel {
                        values: root.dashboardTabs
                    }

                    onCountChanged: {
                        if (root.screenState.dashboardTab >= count)
                            root.screenState.dashboardTab = Math.max(0, count - 1);
                    }

                    delegate: Loader {
                        id: paneLoader

                        required property int index
                        required property var modelData

                        Layout.alignment: Qt.AlignTop

                        sourceComponent: modelData.component

                        Component.onCompleted: active = Qt.binding(() => {
                            if (index === view.currentIndex)
                                return true;
                            const vx = Math.floor(view.visibleArea.xPosition * view.contentWidth);
                            const vex = Math.floor(vx + view.visibleArea.widthRatio * view.contentWidth);
                            return (vx >= x && vx <= x + implicitWidth) || (vex >= x && vex <= x + implicitWidth);
                        })
                    }
                }
            }

            Component {
                id: dashComponent

                Dash {
                    screenState: root.screenState
                    facePicker: root.facePicker
                }
            }

            Component {
                id: mediaComponent

                Media {
                    screenState: root.screenState
                }
            }

            Component {
                id: performanceComponent

                Performance {}
            }

            Component {
                id: weatherComponent

                WeatherTab {}
            }

            Component {
                id: tasksComponent

                Tasks {}
            }

            Behavior on contentX {
                Anim {}
            }
        }
    }

    Behavior on implicitWidth {
        Anim {}
    }

    Behavior on implicitHeight {
        Anim {}
    }
}
CAELESTIA_EOF
}

write_bluetooth() {
cat <<'CAELESTIA_EOF'
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.utils

Item {
    id: root

    required property color colour

    implicitWidth: layout.implicitWidth
    implicitHeight: layout.implicitHeight

    Behavior on implicitHeight {
        Anim {
            type: Anim.DefaultEffects
        }
    }

    ColumnLayout {
        id: layout

        spacing: Tokens.spacing.medium / 2

        // Bluetooth icon
        MaterialIcon {
            Layout.alignment: Qt.AlignHCenter
            animate: true
            text: {
                if (!Bluetooth.defaultAdapter?.enabled) // qmllint disable unresolved-type
                    return "bluetooth_disabled";
                if (Bluetooth.devices.values.some(d => d.connected)) // qmllint disable unresolved-type
                    return "bluetooth_connected";
                return "bluetooth";
            }
            color: root.colour
        }

        // Connected bluetooth devices
        Repeater {
            model: ScriptModel {
                values: Bluetooth.devices.values.filter(d => d.state !== BluetoothDeviceState.Disconnected) // qmllint disable unresolved-type
            }

            Item {
                id: device

                required property BluetoothDevice modelData
                readonly property bool showBattery: modelData?.state === BluetoothDeviceState.Connected && (modelData?.batteryAvailable ?? false) // qmllint disable unresolved-type

                Layout.alignment: Qt.AlignHCenter
                implicitWidth: showBattery ? ring.implicitWidth : deviceIcon.implicitWidth
                implicitHeight: showBattery ? ring.implicitHeight : deviceIcon.implicitHeight

                // Battery ring (BlueZ org.bluez.Battery1 via Quickshell.Bluetooth)
                CircularProgress {
                    id: ring

                    anchors.centerIn: parent
                    visible: device.showBattery
                    implicitSize: 22
                    strokeWidth: 2
                    spacing: 0
                    value: device.showBattery ? device.modelData.battery : 0
                    fgColour: device.showBattery && device.modelData.battery < 0.2 ? Colours.palette.m3error : root.colour

                    Behavior on clampedVal {
                        Anim {}
                    }
                }

                MaterialIcon {
                    id: deviceIcon

                    anchors.centerIn: parent
                    animate: true
                    text: Icons.getBluetoothIcon(device.modelData?.icon)
                    color: root.colour
                    fill: 1

                    SequentialAnimation on opacity {
                        running: device.modelData?.state !== BluetoothDeviceState.Connected // qmllint disable unresolved-type
                        alwaysRunToEnd: true
                        loops: Animation.Infinite

                        Anim {
                            from: 1
                            to: 0
                            duration: Tokens.anim.durations.large
                            easing: Tokens.anim.standardAccel
                        }
                        Anim {
                            from: 0
                            to: 1
                            duration: Tokens.anim.durations.large
                            easing: Tokens.anim.standardDecel
                        }
                    }
                }
            }
        }
    }
}
CAELESTIA_EOF
}

write_addtask() {
cat <<'CAELESTIA_EOF'
#!/usr/bin/env python3
import datetime as dt, fcntl, json, os, subprocess, sys, time
from pathlib import Path
from PySide6.QtCore import QProcess, Qt
from PySide6.QtWidgets import (QApplication, QButtonGroup, QCalendarWidget, QDialog,
                               QHBoxLayout, QLabel, QLineEdit, QMessageBox, QPushButton, QVBoxLayout)

STATE = Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state")
FILE = STATE / "caelestia/tasks.json"
BASE = FILE.with_name("tasks.synced.json")  # list as of the last sync
URI = Path.home() / ".config/caelestia/mongo-uri"
DUE = (("No date", None), ("Today", 0), ("Tomorrow", 1), ("Pick date", "pick"))


def add(text, due):
    data = json.loads(FILE.read_text()) if FILE.exists() else {}
    data.setdefault("tasks", []).append(
        {"id": str(time.time_ns()), "text": text, "done": False, "due": due})
    FILE.parent.mkdir(parents=True, exist_ok=True)
    tmp = FILE.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2))
    tmp.replace(FILE)


def read(path):
    return json.loads(path.read_text()).get("tasks", []) if path.exists() else []


def write(path, tasks):
    tmp = path.with_suffix(".new")
    tmp.write_text(json.dumps({"tasks": tasks}, indent=2))
    tmp.replace(path)


def merge(base, local, remote):
    """Three-way merge by task id, so ticks and deletes carry across devices."""
    b, l, r = ({t["id"]: t for t in x} for x in (base, local, remote))
    out = []
    for i in sorted(set(l) | set(r)):
        old, mine, theirs = b.get(i), l.get(i), r.get(i)
        if mine == old:
            task = theirs          # only the cloud changed it
        elif theirs == old:
            task = mine            # only this device changed it
        else:
            task = mine or theirs  # both changed: keep it, this device wins
        if task:
            out.append(task)
    return out


def sync(col):
    from pymongo.errors import DuplicateKeyError

    FILE.parent.mkdir(parents=True, exist_ok=True)
    with open(FILE.with_suffix(".lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        for _ in range(5):
            local = read(FILE)
            doc = col.find_one({"_id": "tasks"})
            base = read(BASE) if doc else []  # empty cloud must not delete anything
            version = doc["version"] if doc else 0
            merged = merge(base, local, doc["tasks"] if doc else [])
            try:
                col.replace_one({"_id": "tasks", "version": version},
                                {"version": version + 1, "tasks": merged}, upsert=True)
            except DuplicateKeyError:
                continue  # another device synced first
            if read(FILE) != local:
                continue  # changed here while syncing
            write(FILE, merged)
            write(BASE, merged)
            return len(merged)
    raise RuntimeError("tasks kept changing, run sync again")


def run_sync():
    try:
        from pymongo import MongoClient

        client = MongoClient(URI.read_text().strip(), serverSelectionTimeoutMS=8000)
        print(f"Synced {sync(client['todo']['lists'])} tasks")
    except Exception as e:  # offline, bad address, missing library
        msg = f"{type(e).__name__}: {e}"[:200]
        subprocess.run(["notify-send", "Todo sync failed", msg], check=False)
        sys.exit("Sync failed: " + msg)


def style():
    c = {"primary": "cfbcff", "onPrimary": "381e72", "surface": "141218",
         "surfaceContainerHigh": "2b2930", "onSurface": "e6e0e9",
         "onSurfaceVariant": "cac4d0", "outlineVariant": "49454f"}
    try:  # follow the current Caelestia scheme if there is one
        c.update(json.loads((STATE / "caelestia/scheme.json").read_text())["colours"])
    except (OSError, ValueError, KeyError):
        pass
    css = """
    QDialog { background: #surface; }
    QLabel { color: #onSurface; font-size: 20px; font-weight: 600; }
    QLineEdit { background: #surfaceContainerHigh; color: #onSurface; font-size: 14px;
        border: 2px solid transparent; border-radius: 16px; padding: 11px 14px; }
    QLineEdit:focus { border-color: #primary; }
    QPushButton { border-radius: 16px; padding: 7px 16px; font-size: 13px;
        background: transparent; color: #primary; border: 1px solid transparent; }
    QPushButton:hover, QPushButton:focus { background: #surfaceContainerHigh; }
    QPushButton#chip { color: #onSurfaceVariant; border-color: #outlineVariant; }
    QPushButton#chip:checked { background: #primary; color: #onPrimary; border-color: #primary; }
    QPushButton#save, QPushButton#save:hover { background: #primary; color: #onPrimary; padding: 7px 24px; }
    QCalendarWidget QWidget { background: #surfaceContainerHigh; color: #onSurface;
        alternate-background-color: #surfaceContainerHigh; }
    QCalendarWidget QAbstractItemView { selection-background-color: #primary;
        selection-color: #onPrimary; outline: 0; }
    QCalendarWidget QAbstractItemView:disabled { color: #outlineVariant ; }
    QCalendarWidget QToolButton { color: #onSurface; padding: 4px 10px; border-radius: 10px; }
    """
    for name in sorted(c, key=len, reverse=True):
        css = css.replace("#" + name + ";", "#" + c[name] + ";").replace("#" + name + " ", "#" + c[name] + " ")
    return css


def main():
    if {"-sync", "--sync"} & set(sys.argv[1:]):
        return run_sync()
    app = QApplication(sys.argv)
    app.setDesktopFileName("add-task")  # window class for Hyprland rules
    app.setStyleSheet(style())
    win = QDialog()
    win.setWindowTitle("Add task")
    win.setMinimumWidth(380)
    box = QVBoxLayout(win)
    box.setContentsMargins(22, 20, 22, 18)
    box.setSpacing(14)
    text = QLineEdit(placeholderText="What needs doing?")
    box.addWidget(QLabel("New task"))
    box.addWidget(text)

    chips = QHBoxLayout()
    due = QButtonGroup(win)  # button id = index in DUE
    for i, (label, _) in enumerate(DUE):
        chip = QPushButton(label, objectName="chip", checkable=True, autoDefault=False)
        due.addButton(chip, i)
        chips.addWidget(chip)
    due.button(len(DUE) - 1).setMinimumWidth(100)
    due.button(0).setChecked(True)
    chips.addStretch()
    box.addLayout(chips)

    today = dt.date.today()
    calendar = QCalendarWidget()
    calendar.setMinimumDate(today)
    calendar.setGridVisible(False)
    calendar.setVerticalHeaderFormat(QCalendarWidget.NoVerticalHeader)
    for day in (Qt.Saturday, Qt.Sunday):  # no red weekends
        calendar.setWeekdayTextFormat(day, calendar.weekdayTextFormat(Qt.Monday))
    calendar.hide()
    box.addWidget(calendar)

    def pick(button, checked):
        if not checked:
            return
        calendar.setVisible(DUE[due.id(button)][1] == "pick")
        win.adjustSize()

    def picked(date):
        chip = due.button(len(DUE) - 1)
        chip.setText(date.toString("d MMM" if date.year() == today.year else "d MMM yy"))

    due.buttonToggled.connect(pick)
    calendar.clicked.connect(picked)

    cancel = QPushButton("Cancel", autoDefault=False)
    ok = QPushButton("Save", objectName="save", default=True)
    sync_button = QPushButton("Sync", autoDefault=False)
    process = QProcess(win)

    def start_sync():
        if not URI.exists():
            QMessageBox.information(win, "Sync not set up", f"Put your MongoDB connection string in {URI}")
            return
        sync_button.setEnabled(False)
        sync_button.setText("Syncing…")
        process.start(sys.executable, [__file__, "--sync"])

    def sync_done(code, _status):
        sync_button.setEnabled(True)
        sync_button.setText("Synced ✓" if code == 0 else "Sync failed")

    sync_button.clicked.connect(start_sync)
    process.finished.connect(sync_done)

    actions = QHBoxLayout()
    actions.addWidget(sync_button)
    actions.addStretch()
    actions.addWidget(cancel)
    actions.addWidget(ok)
    box.addLayout(actions)
    text.setFocus()

    def save():
        if not text.text().strip():
            return
        days = DUE[due.checkedId()][1]
        if days == "pick":
            date = calendar.selectedDate().toString("yyyy-MM-dd")
        else:
            date = "" if days is None else str(today + dt.timedelta(days=days))
        try:
            add(text.text().strip(), date)
        except (OSError, ValueError) as e:
            QMessageBox.critical(win, "Not saved", str(e))
            return
        if URI.exists():  # push in the background so the window closes at once
            subprocess.Popen([sys.executable, __file__, "--sync"], start_new_session=True,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        win.accept()

    ok.clicked.connect(save)
    cancel.clicked.connect(win.reject)
    win.show()
    app.exec()


if __name__ == "__main__":
    main()
CAELESTIA_EOF
}

# ---- menu --------------------------------------------------------------

selected=()

is_selected() {
  local key="$1"
  for s in "${selected[@]:-}"; do
    [[ "$s" == "$key" ]] && return 0
  done
  return 1
}

toggle() {
  local key="$1"
  if is_selected "$key"; then
    local new=()
    for s in "${selected[@]}"; do
      [[ "$s" != "$key" ]] && new+=("$s")
    done
    selected=("${new[@]:-}")
  else
    selected+=("$key")
  fi
}

print_menu() {
  echo "===== Custom Caelestia file deployer ====="
  echo "Target base: $TARGET_QML_BASE"
  echo
  local i=1
  for key in "${ORDER[@]}"; do
    local mark=" "
    is_selected "$key" && mark="x"
    printf "  [%s] %d) %s\n" "$mark" "$i" "${LABELS[$key]}"
    i=$((i + 1))
  done
  echo
}

while true; do
  clear
  print_menu
  echo "Enter a number to toggle it, 'a' to apply the selected files, 'q' to quit."
  read -r -p "> " input
  case "$input" in
    q | Q)
      echo "Nothing applied. Bye."
      exit 0
      ;;
    a | A)
      break
      ;;
    '' | *[!0-9]*)
      echo "Invalid input."
      sleep 1
      ;;
    *)
      idx=$((input))
      if ((idx >= 1 && idx <= ${#ORDER[@]})); then
        toggle "${ORDER[$((idx - 1))]}"
      fi
      ;;
  esac
done

if [[ ${#selected[@]} -eq 0 ]]; then
  echo "Nothing selected, exiting."
  exit 0
fi

echo
echo "About to apply:"
for key in "${selected[@]}"; do
  echo "  - ${LABELS[$key]}  ->  ${TARGETS[$key]}"
done
echo
read -r -p "Proceed? [y/N] " confirm
if [[ ! "$confirm" =~ ^[Yy]$ ]]; then
  echo "Aborted."
  exit 0
fi

mkdir -p "$BACKUP_DIR"
echo "Backups (of whatever is currently there) -> $BACKUP_DIR"
echo

for key in "${selected[@]}"; do
  target="${TARGETS[$key]}"
  mode="${MODES[$key]}"
  needs_sudo="${NEEDS_SUDO[$key]}"

  echo "-> ${LABELS[$key]}"
  echo "   target: $target"

  if [[ -f "$target" ]]; then
    backup_name="$(echo "$target" | sed 's#^/##; s#/#_#g')"
    if [[ "$needs_sudo" == "yes" ]]; then
      sudo cp "$target" "$BACKUP_DIR/$backup_name"
    else
      cp "$target" "$BACKUP_DIR/$backup_name"
    fi
    echo "   backed up existing file."
  fi

  tmpfile="$(mktemp)"
  "write_${key}" >"$tmpfile"

  if [[ "$needs_sudo" == "yes" ]]; then
    sudo install -D -m "$mode" -o root -g root "$tmpfile" "$target"
  else
    install -D -m "$mode" "$tmpfile" "$target"
  fi
  rm -f "$tmpfile"
  echo "   applied."
  echo
done

echo "All selected files applied."
read -r -p "Reload Caelestia shell now? [y/N] " reload
if [[ "$reload" =~ ^[Yy]$ ]]; then
  caelestia shell -k && caelestia shell -d
fi
