//kate /etc/xdg/quickshell/caelestia/modules/dashboard/Tasks.qml
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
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
            color: Colours.palette.m3primary
        }

        StyledText {
            Layout.fillWidth: true
            text: parent.label
            color: Colours.palette.m3onSurfaceVariant
        }

        StyledText {
            text: parent.value
            color: Colours.palette.m3onSurface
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
            color: Colours.tPalette.m3surfaceContainer

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 2

                MaterialIcon {
                    Layout.alignment: Qt.AlignHCenter
                    text: "check_circle"
                    color: Colours.palette.m3primary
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
                    color: Colours.palette.m3onSurfaceVariant
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 10
                    Layout.bottomMargin: 8
                    implicitHeight: 1
                    color: Colours.palette.m3outlineVariant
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
                    color: Colours.palette.m3primary

                    StateLayer {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Colours.palette.m3onPrimary
                        onClicked: Quickshell.execDetached(["/usr/bin/python3", `${Quickshell.env("HOME")}/.local/bin/add-task.py`])
                    }

                    RowLayout {
                        anchors.centerIn: parent
                        spacing: Tokens.spacing.small

                        MaterialIcon {
                            text: "add"
                            color: Colours.palette.m3onPrimary
                        }

                        StyledText {
                            text: Tr.tr("Add Task")
                            color: Colours.palette.m3onPrimary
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
            color: Colours.palette.m3onSurfaceVariant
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
                        color: Colours.tPalette.m3surfaceContainerHigh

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
                                    color: taskDelegate.modelData.done ? Colours.palette.m3primary : "transparent"
                                    border.width: taskDelegate.modelData.done ? 0 : 2
                                    border.color: Colours.palette.m3onSurfaceVariant

                                    Behavior on color {
                                        Anim {}
                                    }
                                }

                                MaterialIcon {
                                    anchors.centerIn: parent
                                    visible: taskDelegate.modelData.done
                                    text: "check"
                                    color: Colours.palette.m3onPrimary
                                    fontStyle: Tokens.font.icon.builders.small.build()
                                }
                            }

                            StyledText {
                                Layout.fillWidth: true
                                text: taskDelegate.modelData.text
                                font: Tokens.font.body.small
                                color: taskDelegate.modelData.done ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3onSurface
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
                                color: taskDelegate.modelData.done ? Colours.tPalette.m3surfaceContainer : Colours.palette.m3primaryContainer

                                RowLayout {
                                    id: badgeRow

                                    anchors.centerIn: parent
                                    spacing: Tokens.spacing.extraSmall

                                    MaterialIcon {
                                        text: taskDelegate.modelData.done ? "check" : "calendar_today"
                                        color: taskDelegate.modelData.done ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3onPrimaryContainer
                                        fontStyle: Tokens.font.icon.builders.small.build()
                                    }

                                    StyledText {
                                        text: taskDelegate.modelData.done ? Tr.tr("Done") : root.dueLabel(taskDelegate.modelData.due)
                                        font: Tokens.font.label.small
                                        color: taskDelegate.modelData.done ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3onPrimaryContainer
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
                                    color: Colours.palette.m3onSurfaceVariant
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
                    color: Colours.palette.m3outlineVariant
                }

                MaterialIcon {
                    text: "format_quote"
                    fill: 1
                    color: Colours.palette.m3primary
                }

                StyledText {
                    text: Tr.tr("Small steps make big progress.")
                    font: Tokens.font.body.small
                    color: Colours.palette.m3onSurfaceVariant
                }
            }
        }
    }
}
