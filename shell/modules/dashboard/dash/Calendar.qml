pragma ComponentBehavior: Bound

import QtQuick
import "../../../utils/scripts/wheel.js" as WheelSteps
import QtQuick.Controls
import QtQuick.Layouts
import M3Shapes
import Hyprstack.Config
import Hyprstack.I18n
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services

MouseArea {
    id: root

    required property ScreenState screenState

    property bool scrollPage: false
    readonly property int systemMonth: Time.date.getFullYear() * 12 + Time.date.getMonth()
    readonly property int today: Time.date.getDate()
    readonly property int selectedMonth: screenState.dashboardMonth < 0 ? systemMonth : screenState.dashboardMonth
    property int currentMonth: selectedMonth

    function browse(delta: int): void {
        const next = selectedMonth + delta;
        screenState.dashboardMonth = next === systemMonth ? -1 : next;
    }

    onSystemMonthChanged: {
        if (screenState && screenState.dashboardMonth === systemMonth)
            screenState.dashboardMonth = -1;
    }

    readonly property real columnWidth: Math.max(0, (grid.availableWidth - 6 * grid.spacing) / 7)
    readonly property real dayHeight: dayMetrics.height + Tokens.padding.small

    FontMetrics {
        id: dayMetrics
        font: Tokens.font.body.small
    }

    readonly property int animDirection: selectedMonth > currentMonth ? -1 : 1
    property real animTranslate
    property real animOpacity: 1

    readonly property var wheelState: ({})
    onWheel: event => {
        if (!event.angleDelta.y || (scrollPage && !(event.modifiers & Qt.ControlModifier))) {
            wheelState.rest = 0;
            event.accepted = false;
            return;
        }
        const stride = event.modifiers & Qt.ShiftModifier ? 12 : 1;
        const direction = WheelSteps.step(wheelState, event.angleDelta.y, stride);
        if (direction) browse(-direction * stride);
    }

    anchors.left: parent.left
    anchors.right: parent.right
    implicitHeight: inner.implicitHeight + inner.anchors.margins * 2

    acceptedButtons: Qt.MiddleButton
    onClicked: root.screenState.dashboardMonth = -1

    Anim {
        id: trOutAnim

        running: false
        target: root
        property: "animTranslate"
        to: root.Tokens.padding.extraLarge * root.animDirection
        type: Anim.FastSpatial
    }

    Behavior on currentMonth {
        SequentialAnimation {
            ParallelAnimation {
                ScriptAction {
                    script: Qt.callLater(() => trOutAnim.start())
                }
                Anim {
                    target: root
                    property: "animOpacity"
                    to: 0
                    type: Anim.FastEffects
                }
            }
            ScriptAction {
                script: {
                    trOutAnim.complete();
                    root.animTranslate = root.Tokens.padding.extraLarge * -root.animDirection;
                }
            }
            PropertyAction {}
            ParallelAnimation {
                Anim {
                    target: root
                    property: "animTranslate"
                    to: 0
                    type: Anim.DefaultSpatial
                }
                Anim {
                    target: root
                    property: "animOpacity"
                    to: 1
                    type: Anim.DefaultEffects
                }
            }
        }
    }

    ColumnLayout {
        id: inner

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.extraSmall

        RowLayout {
            id: monthNavigationRow

            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            IconButton {
                isRound: true
                icon: "chevron_left"
                type: IconButton.Text
                font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
                padding: Tokens.padding.small
                onClicked: root.browse(-1)
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                implicitWidth: monthYearDisplay.implicitWidth + Tokens.padding.large * 2
                implicitHeight: monthYearDisplay.implicitHeight + Tokens.padding.extraSmall * 2

                transform: ButtonPress { input: pressArea1; down: pressArea1.motionPressed }
                StateLayer {
                    id: pressArea1
                    color: Colours.palette.m3primary
                    radius: pressed ? Tokens.rounding.small : height / 2
                    disabled: root.selectedMonth === root.systemMonth
                    onClicked: root.screenState.dashboardMonth = -1

                    Behavior on radius {
                        Anim {
                            type: Anim.DefaultEffects
                        }
                    }
                }

                StyledText {
                    id: monthYearDisplay

                    opacity: root.animOpacity
                    transform: Translate {
                        x: root.animTranslate
                    }

                    anchors.centerIn: parent
                    text: Tr.locale.standaloneMonthName(root.currentMonth % 12) + " " + Math.floor(root.currentMonth / 12)
                    color: Colours.palette.m3primary
                    font: Tokens.font.title.builders.small.capitalisation(Font.Capitalize).build()
                }
            }

            IconButton {
                isRound: true
                icon: "chevron_right"
                type: IconButton.Text
                font: Tokens.font.icon.builders.small.weight(Font.Bold).build()
                padding: Tokens.padding.small
                onClicked: root.browse(1)
            }
        }

        DayOfWeekRow {
            id: daysRow
            objectName: "calendarWeekdays"

            Layout.fillWidth: true
            Layout.minimumWidth: 0
            padding: 0
            spacing: grid.spacing
            locale: grid.locale

            // Asynchronous creation can leave delegates at implicit size.
            // Keep the same seven equal columns even before Qt resizes them.
            delegate: Item {
                id: weekday
                required property var model
                implicitWidth: root.columnWidth
                implicitHeight: label.implicitHeight

                StyledText {
                    id: label
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: weekday.model.shortName
                    font: Tokens.font.body.builders.small.weight(Font.Medium).build()
                    color: (weekday.model.day === 0 || weekday.model.day === 6) ? Colours.palette.m3tertiary : Colours.palette.m3onSurface
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.minimumWidth: 0
            implicitHeight: grid.implicitHeight

            opacity: root.animOpacity
            transform: Translate {
                x: root.animTranslate
            }

            MonthGrid {
                id: grid
                objectName: "calendarDates"

                month: root.currentMonth % 12
                year: Math.floor(root.currentMonth / 12)

                anchors.fill: parent

                padding: 0
                spacing: 3 * Tokens.scale
                locale: Tr.locale
                implicitHeight: root.dayHeight * 6 + spacing * 5

                delegate: Item {
                    id: dayItem

                    required property var model
                    readonly property bool isToday: model.year * 12 + model.month === root.systemMonth && model.day === root.today

                    implicitWidth: root.columnWidth
                    implicitHeight: root.dayHeight

                    StyledText {
                        id: text

                        anchors.centerIn: parent

                        horizontalAlignment: Text.AlignHCenter
                        text: grid.locale.toString(dayItem.model.day)
                        color: {
                            const dayOfWeek = dayItem.model.date.getDay();
                            if (dayOfWeek === 0 || dayOfWeek === 6)
                                return Colours.palette.m3tertiary;

                            return Colours.palette.m3onSurfaceVariant;
                        }
                        opacity: dayItem.isToday || dayItem.model.month === grid.month ? 1 : 0.4
                        font: Tokens.font.body.small
                    }
                }
            }

            MaterialShape {
                id: todayIndicator
                objectName: "calendarToday"

                readonly property Item todayItem: grid.contentItem.children.find(c => c.isToday) ?? null
                property Item today

                onTodayItemChanged: {
                    if (todayItem)
                        today = todayItem;
                }

                x: today ? today.x + (today.width - implicitWidth) / 2 : 0
                y: today ? today.y - Tokens.padding.extraSmall - 1 : 0

                implicitSize: today ? today.implicitHeight + Tokens.padding.extraSmall * 2 : 0
                shape: MaterialShape.Sunny

                clip: true
                color: Colours.palette.m3primary

                opacity: todayItem ? 1 : 0

                Colouriser {
                    x: -todayIndicator.x
                    y: -todayIndicator.y

                    implicitWidth: grid.width
                    implicitHeight: grid.height

                    source: grid
                    sourceColor: Colours.palette.m3onSurface
                    colorizationColor: Colours.palette.m3onPrimary
                }
            }
        }
    }
}
