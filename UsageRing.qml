import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.Commons

// Two arcs pinned to the top-left corner of every screen, no text:
//   outer (accent colour)      = Claude "Session (5-hour)" allowance used
//   inner (foreground colour)  = how much of the current 5-hour window has
//                                elapsed, i.e. where average consumption
//                                would sit
// Reads the same usage record the stock agents panel draws
// (~/.local/state/omarchy/agents/usage/claude.json) and asks
// omarchy-agent-usage-update to refresh the limits once a minute. The
// window is click-through, so the hot corner underneath keeps working.
Item {
  id: root

  readonly property int diameter: 90
  readonly property int margin: 8
  readonly property int ringWidth: 8
  readonly property int ringGap: 3
  readonly property int refreshSeconds: 60
  readonly property real windowMs: 5 * 3600 * 1000
  readonly property string recordPath: Quickshell.env("HOME") + "/.local/state/omarchy/agents/usage/claude.json"

  // -1 = no data yet
  property real percent: -1
  property string resetsAt: ""
  property real nowMs: Date.now()

  // Fraction of the 5-hour window elapsed; -1 when no window is running.
  readonly property real elapsed: {
    if (!root.resetsAt) return -1
    var remaining = Date.parse(root.resetsAt) - root.nowMs
    if (isNaN(remaining)) return -1
    return Math.max(0, Math.min(1, 1 - remaining / root.windowMs))
  }

  function parse(content) {
    try {
      var rec = JSON.parse(String(content || ""))
      var limits = rec.limits || []
      var found = null
      for (var i = 0; i < limits.length; i++) {
        var l = limits[i] || {}
        if (String(l.label || "").indexOf("5-hour") >= 0) { found = l; break }
      }
      if (!found) for (var j = 0; j < limits.length; j++) {
        var m = limits[j] || {}
        if (String(m.label || "").toLowerCase().indexOf("session") >= 0) { found = m; break }
      }
      root.percent = found ? Math.max(0, Math.min(1, Number(found.percent))) : -1
      root.resetsAt = found ? String(found.resetsAt || "") : ""
    } catch (e) {
      root.percent = -1
      root.resetsAt = ""
    }
  }

  FileView {
    path: root.recordPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: root.parse(text())
    onLoadFailed: root.percent = -1
  }

  Process {
    id: refreshProcess
    command: ["omarchy-agent-usage-update", "--limits-only", "claude"]
  }

  Timer {
    interval: root.refreshSeconds * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: if (!refreshProcess.running) refreshProcess.running = true
  }

  // Keeps the elapsed arc moving between refreshes.
  Timer {
    interval: 30000
    running: true
    repeat: true
    onTriggered: root.nowMs = Date.now()
  }

  Variants {
    // Not on the invisible AI test screen: it would cover the apps being screenshotted.
    model: Quickshell.screens.filter(s => s.name !== "AITEST")

    delegate: Component {
      PanelWindow {
        required property var modelData

        // Hidden while the workspace shown on this screen has a fullscreen window.
        readonly property var hyprMonitor: Hyprland.monitorFor(modelData)
        readonly property bool covered: !!(hyprMonitor && hyprMonitor.activeWorkspace
                                           && hyprMonitor.activeWorkspace.hasFullscreen)
        visible: !covered

        screen: modelData
        anchors { top: true; left: true }
        margins { top: root.margin; left: root.margin }
        implicitWidth: root.diameter
        implicitHeight: root.diameter
        color: "transparent"
        WlrLayershell.namespace: "omarchy-usagering"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        // Empty input region: pointer events fall through to whatever is below.
        mask: Region {}

        Canvas {
          id: canvas
          anchors.fill: parent
          antialiasing: true

          readonly property color usageColor: Color.accent
          readonly property color timeColor: Color.foreground
          readonly property color dotColor: Color.urgent
          readonly property color trackColor: Qt.rgba(Color.foreground.r, Color.foreground.g, Color.foreground.b, 0.18)

          function arc(ctx, cx, cy, r, fraction, colour) {
            if (fraction <= 0) return
            var start = -Math.PI / 2
            ctx.beginPath()
            ctx.arc(cx, cy, r, start, start + Math.PI * 2 * fraction)
            ctx.strokeStyle = colour
            ctx.stroke()
          }

          onPaint: {
            var ctx = getContext("2d")
            var w = width, h = height
            var cx = w / 2, cy = h / 2
            var rOuter = Math.min(w, h) / 2 - root.ringWidth / 2 - 1
            var rInner = rOuter - root.ringWidth - root.ringGap
            ctx.reset()
            ctx.clearRect(0, 0, w, h)
            ctx.lineWidth = root.ringWidth
            ctx.lineCap = "round"
            // faint full track for the usage arc only; the time arc has none
            ctx.beginPath()
            ctx.arc(cx, cy, rOuter, 0, Math.PI * 2)
            ctx.strokeStyle = trackColor
            ctx.stroke()
            arc(ctx, cx, cy, rOuter, root.percent, usageColor)
            arc(ctx, cx, cy, rInner, root.elapsed, timeColor)

            // clock dot: sits on the outer ring where the hour hand would be
            var now = new Date(root.nowMs)
            var hourFrac = ((now.getHours() % 12) + now.getMinutes() / 60) / 12
            var a = -Math.PI / 2 + Math.PI * 2 * hourFrac
            var dx = cx + rOuter * Math.cos(a), dy = cy + rOuter * Math.sin(a)
            ctx.beginPath()
            ctx.arc(dx, dy, root.ringWidth / 2 + 1.5, 0, Math.PI * 2)
            ctx.fillStyle = Color.background
            ctx.fill()
            ctx.beginPath()
            ctx.arc(dx, dy, root.ringWidth / 2 - 0.5, 0, Math.PI * 2)
            ctx.fillStyle = dotColor
            ctx.fill()
          }

          Connections {
            target: root
            function onPercentChanged() { canvas.requestPaint() }
            function onElapsedChanged() { canvas.requestPaint() }
            function onNowMsChanged() { canvas.requestPaint() }
          }
          Connections {
            target: Color
            function onForegroundChanged() { canvas.requestPaint() }
            function onAccentChanged() { canvas.requestPaint() }
            function onUrgentChanged() { canvas.requestPaint() }
          }
          Component.onCompleted: requestPaint()
        }
      }
    }
  }
}
