pragma ComponentBehavior: Bound

import QtQuick
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

// Five-segment gauge with the number beside it (the "segments" panel style),
// or under it when stacked. Each segment stands for 20% and fills from the
// bottom as usage moves through its step; the unused part stays in the theme's
// text colour (white on a dark panel). With "Show remaining" the colours are
// inverted: the white part is what is left and the status colour is what has
// been used.
Grid {
    id: meter

    property real percent: 0
    property color litColor: Kirigami.Theme.positiveTextColor
    property color numberColor: Kirigami.Theme.textColor
    property int segmentWidth: 4
    property int segmentHeight: 12
    property int fontSize: Kirigami.Theme.defaultFont.pixelSize
    property bool stacked: false
    property bool inverted: false
    property int segmentGap: Math.max(1, Math.round(segmentWidth / 2))
    property int numberGap: Math.max(3, segmentWidth)
    property string numberText: ""   // shown instead of the number when set
    property string label: ""        // small caption before the gauge, above it when stacked
    property int labelSize: Kirigami.Theme.smallFont.pixelSize

    readonly property int segments: 5
    // From the number shown, so the gauge and the number always agree
    readonly property int shownPercent: Math.round(percent)
    readonly property color trackColor: inverted ? litColor : Kirigami.Theme.textColor
    readonly property color fillColor: inverted ? Kirigami.Theme.textColor : litColor

    columns: stacked ? 1 : (label !== "" ? 3 : 2)
    columnSpacing: numberGap
    rowSpacing: 1
    horizontalItemAlignment: Grid.AlignHCenter
    verticalItemAlignment: Grid.AlignVCenter

    PlasmaComponents.Label {
        visible: meter.label !== ""
        text: meter.label
        font.pixelSize: meter.labelSize
        font.bold: true
        opacity: 0.7
    }

    Row {
        spacing: meter.segmentGap

        Repeater {
            model: meter.segments

            Rectangle {
                id: segment

                required property int index

                // Share of this segment's step that is used, 0 to 1
                readonly property real fill: Math.max(0, Math.min(1,
                    meter.shownPercent / (100 / meter.segments) - index))

                width: meter.segmentWidth
                height: meter.segmentHeight
                radius: Math.min(2, width / 2)
                color: meter.trackColor

                Rectangle {
                    visible: segment.fill > 0
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: Math.max(2, Math.round(parent.height * segment.fill))
                    radius: Math.min(segment.radius, height / 2)
                    color: meter.fillColor
                }
            }
        }
    }

    PlasmaComponents.Label {
        text: meter.numberText !== "" ? meter.numberText : meter.shownPercent
        font.pixelSize: meter.fontSize
        font.bold: true
        color: meter.numberColor
    }
}
