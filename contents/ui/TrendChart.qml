/*
    SPDX-FileCopyrightText: 2026 Hody
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick

// Sparklines (line + soft area fill) of weekly-usage samples, one per series,
// on a shared time axis.
// series: array of {samples: [{t: ms-epoch, weekly: percent}], color,
//                   paceColor, resetTime}
// resetTime is the weekly reset (Date). When set, a dashed line shows the even
// pace: 0% at the start of each 7-day window, 100% at its reset. Usage above
// the line is faster than the limit allows; below it is slower. null hides it.
Canvas {
    id: chart

    property var series: []

    readonly property real periodMs: 604800000

    onSeriesChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        var ctx = getContext("2d")
        ctx.reset()
        var drawn = (series || []).filter(function(s) { return s.samples && s.samples.length >= 2 })
        if (drawn.length === 0) {
            return
        }

        var pad = 2
        var t0 = Math.min.apply(null, drawn.map(function(s) { return s.samples[0].t }))
        var tEnd = Math.max.apply(null, drawn.map(function(s) { return s.samples[s.samples.length - 1].t }))
        var span = Math.max(tEnd - t0, 1)

        function pxT(t) { return pad + (width - 2 * pad) * (t - t0) / span }
        function pyPct(p) { return height - pad - (height - 2 * pad) * p / 100 }
        function px(s) { return pxT(s.t) }
        function py(s) { return pyPct(Math.min(s.weekly !== undefined ? s.weekly : s.session, 100)) }

        drawn.forEach(function(line) {
            var samples = line.samples

            // Area fill
            ctx.beginPath()
            ctx.moveTo(px(samples[0]), height)
            for (var i = 0; i < samples.length; i++) {
                ctx.lineTo(px(samples[i]), py(samples[i]))
            }
            ctx.lineTo(px(samples[samples.length - 1]), height)
            ctx.closePath()
            ctx.fillStyle = Qt.alpha(line.color, 0.15)
            ctx.fill()

            // Line
            ctx.beginPath()
            ctx.moveTo(px(samples[0]), py(samples[0]))
            for (var j = 1; j < samples.length; j++) {
                ctx.lineTo(px(samples[j]), py(samples[j]))
            }
            ctx.strokeStyle = line.color
            ctx.lineWidth = 2
            ctx.lineJoin = "round"
            ctx.stroke()

            // Even-pace reference: a sawtooth that restarts at each weekly reset
            if (line.resetTime && line.resetTime.getTime) {
                var reset = line.resetTime.getTime()
                var P = chart.periodMs
                ctx.beginPath()
                var t = samples[0].t
                while (t < tEnd) {
                    var elapsed = ((t - reset) % P + P) % P
                    var boundary = t + (P - elapsed)
                    var segEnd = Math.min(boundary, tEnd)
                    ctx.moveTo(pxT(t), pyPct(elapsed / P * 100))
                    ctx.lineTo(pxT(segEnd), pyPct((elapsed + segEnd - t) / P * 100))
                    t = boundary
                }
                ctx.strokeStyle = line.paceColor
                ctx.lineWidth = 1
                ctx.setLineDash([4, 3])
                ctx.stroke()
                ctx.setLineDash([])
            }
        })
    }
}
