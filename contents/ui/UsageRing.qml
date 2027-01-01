/*
    SPDX-FileCopyrightText: 2026 Hody
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Shapes
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

// Anti-aliased progress ring with the percentage centered.
Item {
    id: ring

    property real percent: 0
    property real lineWidth: 4
    property color ringColor: Kirigami.Theme.positiveTextColor
    property color trackColor: Qt.alpha(Kirigami.Theme.textColor, 0.15)
    property bool showPercentSign: false
    property real fontScale: 0.3
    property string centerIcon: ""
    property bool centerPercentOverlay: false
    property real logoScale: 0.85   // logo size as a fraction of the ring's inner diameter
    property string cornerLabel: ""
    property string centerText: ""   // shown instead of the percentage when set
    property real markerRel: -1   // elapsed-time fraction 0..1 shown as a dot; < 0 hides it

    readonly property real arcRadius: Math.min(width, height) / 2 - lineWidth / 2

    // Qt 6.8's CurveRenderer can leave the Shape undrawn if it was first laid
    // out while hidden (e.g. the OpenCode rings, which only become visible
    // after the first poll) or at size 0, and keeps painting the geometry of
    // its first size after a resize (the panel shrinks rings after a fresh
    // start). Create the Shape only when the ring is visible and has a real
    // size, and recreate it after a resize, once per burst of changes.
    property bool shapeStale: false

    function refreshShape() {
        shapeStale = false
    }

    function invalidateShape() {
        shapeStale = true
        Qt.callLater(ring.refreshShape)
    }

    onWidthChanged: invalidateShape()
    onHeightChanged: invalidateShape()

    Component {
        id: shapeComponent

        Shape {
            width: ring.width
            height: ring.height
            preferredRendererType: Shape.CurveRenderer

            // Track
            ShapePath {
                strokeColor: ring.trackColor
                strokeWidth: ring.lineWidth
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.width / 2
                    centerY: ring.height / 2
                    radiusX: ring.arcRadius
                    radiusY: ring.arcRadius
                    startAngle: 0
                    sweepAngle: 360
                }
            }

            // Progress
            ShapePath {
                strokeColor: ring.ringColor
                strokeWidth: ring.lineWidth
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.width / 2
                    centerY: ring.height / 2
                    radiusX: ring.arcRadius
                    radiusY: ring.arcRadius
                    startAngle: -90
                    sweepAngle: 360 * Math.max(0, Math.min(ring.percent, 100)) / 100
                }
            }
        }
    }

    Loader {
        anchors.fill: parent
        active: ring.visible && ring.width > 0 && ring.height > 0 && !ring.shapeStale
        sourceComponent: shapeComponent
    }

    // Elapsed-time marker dot on the ring track
    Rectangle {
        visible: ring.markerRel >= 0
        width: Math.max(3, ring.lineWidth * 0.75)
        height: width
        radius: width / 2
        color: Kirigami.Theme.textColor
        border.color: Qt.alpha("#000000", 0.4)
        border.width: 0.5
        x: ring.width / 2 + ring.arcRadius * Math.cos(ring.markerRel * 2 * Math.PI - Math.PI / 2) - width / 2
        y: ring.height / 2 + ring.arcRadius * Math.sin(ring.markerRel * 2 * Math.PI - Math.PI / 2) - height / 2
    }

    // Measures where the glyphs actually land, so the number can be centred on
    // the ink it draws rather than on the font's bounding box. The box reserves
    // room for descenders that digits never use, which is what pushes a
    // box-centred number visually upwards.
    TextMetrics {
        id: percentMetrics
        font: percentLabel.font
        text: percentLabel.text
    }

    FontMetrics {
        id: percentFont
        font: percentLabel.font
    }

    PlasmaComponents.Label {
        id: percentLabel
        visible: ring.centerIcon === "" || ring.centerPercentOverlay
        z: 1

        x: ring.width / 2
           - percentMetrics.tightBoundingRect.x
           - percentMetrics.tightBoundingRect.width / 2
        y: ring.height / 2
           - percentMetrics.tightBoundingRect.y
           - percentMetrics.tightBoundingRect.height / 2
           - percentFont.ascent

        text: ring.centerText !== "" ? ring.centerText : Math.round(ring.percent) + (ring.showPercentSign ? "%" : "")
        font.pixelSize: Math.max(8, ring.height * ring.fontScale)
        font.bold: true
        style: ring.centerIcon !== "" ? Text.Outline : Text.Normal
        styleColor: Kirigami.Theme.backgroundColor
    }

    // Optional provider logo instead of the percentage
    Image {
        visible: ring.centerIcon !== ""
        anchors.centerIn: parent
        width: 2 * (ring.arcRadius - ring.lineWidth / 2) * ring.logoScale
        height: width
        source: ring.centerIcon
        sourceSize: Qt.size(width * 2, height * 2)
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: ring.centerPercentOverlay ? 0.55 : 1.0
    }

    // Small window label (e.g. "5h" / "7d") in the bottom-right corner
    PlasmaComponents.Label {
        visible: ring.cornerLabel !== ""
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.rightMargin: -1
        anchors.bottomMargin: -1
        z: 2
        text: ring.cornerLabel
        font.pixelSize: Math.max(7, ring.height * 0.26)
        font.bold: true
        style: Text.Outline
        styleColor: Kirigami.Theme.backgroundColor
        opacity: 0.85
    }
}
