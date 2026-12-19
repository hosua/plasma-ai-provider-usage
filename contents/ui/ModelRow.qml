/*
    SPDX-FileCopyrightText: 2026 Hody
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

// One "name | bar | percent | note" row for the compact provider cards and
// the model breakdown. Text columns can shrink (minimumWidth 0) so a long
// label or note never forces the popup wider than its window.
RowLayout {
    id: row

    property string label: ""
    property real percent: 0
    property color barColor: Kirigami.Theme.positiveTextColor
    property int barHeight: 6
    property string note: ""  // optional small text after the percent, e.g. a reset countdown
    property string percentText: ""  // shown instead of "N%" when set (e.g. "—")
    property real labelWidth: Kirigami.Units.gridUnit * 3.5

    spacing: Kirigami.Units.smallSpacing
    Layout.fillWidth: true
    Layout.minimumWidth: 0

    PlasmaComponents.Label {
        text: row.label
        Layout.preferredWidth: row.labelWidth
        Layout.maximumWidth: row.labelWidth
        Layout.minimumWidth: 0
        elide: Text.ElideRight
    }

    Rectangle {
        Layout.fillWidth: true
        Layout.minimumWidth: 0
        Layout.preferredHeight: row.barHeight
        radius: row.barHeight / 2
        color: Qt.alpha(Kirigami.Theme.textColor, 0.15)

        Rectangle {
            width: parent.width * Math.min(row.percent / 100, 1)
            height: parent.height
            radius: row.barHeight / 2
            color: row.barColor
        }
    }

    PlasmaComponents.Label {
        text: row.percentText !== "" ? row.percentText : Math.round(row.percent) + "%"
        font.bold: true
        Layout.preferredWidth: Kirigami.Units.gridUnit * 2
        Layout.maximumWidth: Kirigami.Units.gridUnit * 2
        Layout.minimumWidth: 0
        horizontalAlignment: Text.AlignRight
    }

    PlasmaComponents.Label {
        visible: row.note !== ""
        text: row.note
        font.pixelSize: Kirigami.Theme.smallFont.pixelSize
        opacity: 0.55
        elide: Text.ElideRight
        Layout.maximumWidth: Kirigami.Units.gridUnit * 7
        Layout.minimumWidth: 0
    }
}
