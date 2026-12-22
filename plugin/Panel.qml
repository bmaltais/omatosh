import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The Glassy settings: a bar icon and a panel with the six knobs of the Glassy look.
// The values live in ~/.config/omatosh/glassy.conf, written by glassy-settings (beside this file),
// which also tells Hyprland and the terminals. The panel only talks to that script.
Panel {
  id: root
  moduleName: "io.github.bmaltais.glassy"
  ipcTarget: "io.github.bmaltais.glassy"

  Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string homeDir: Quickshell.env("HOME") || ""
  readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (homeDir + "/.local/state")
  readonly property string script: String(Qt.resolvedUrl("glassy-settings")).replace(/^file:\/\//, "")

  readonly property color foreground: bar ? bar.foreground : Commons.Color.popups.text
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  // ---- state
  readonly property var defaults: ({ corners: 18, shadow: 50, glass: 50, blur: 50, buttons: "left" })
  property var values: defaults
  property string theme: ""
  // A dressed theme (./dress makes macos-THEME) is a Glassy theme too: the sliders apply to it; Appearance does not, as its mode is the theme's own.
  // Matched by the name prefix, as QML cannot cheaply look for the .dressed file: a community theme named macos-something is taken for one,
  // and the sliders then change terminal files it does not include.
  readonly property bool dressed: theme.indexOf("macos-") === 0
  readonly property bool glassyOn: theme === "glassy" || theme === "glassy-light" || dressed
  readonly property bool isDefault: {
    for (var key in defaults) if (values[key] !== defaults[key]) return false
    return true
  }
  property bool switching: false
  property bool saveFailed: false

  // ---- keyboard cursor: one row per control
  readonly property var rows: ["appearance", "corners", "shadow", "glass", "blur", "buttons", "reset"]
  property int cursor: 0
  property bool cursorActive: false
  // The Appearance row is hidden on a dressed theme, so the cursor never rests on it.
  readonly property int firstRow: dressed ? 1 : 0
  readonly property string cursorRow: rows[Math.max(cursor, firstRow)]

  function moveCursor(delta) {
    cursor = Math.max(firstRow, Math.min(rows.length - 1, Math.max(cursor, firstRow) + delta))
  }

  function setCursorTo(name) {
    cursorActive = true
    cursor = rows.indexOf(name)
  }

  // Left and right: a slider's value, or the other choice of a pair.
  function adjust(delta) {
    var row = cursorRow
    if (row === "appearance") { if (glassyOn && !dressed) setTheme(delta > 0 ? "glassy-light" : "glassy") }
    else if (row === "buttons") { if (glassyOn) change("buttons", delta > 0 ? "right" : "left") }
    else if (row === "corners" || row === "shadow" || row === "glass" || row === "blur") {
      if (!glassyOn) return
      var step = row === "corners" ? 1 : 5
      var max = row === "corners" ? 28 : 100
      change(row, Math.max(0, Math.min(max, values[row] + delta * step)))
    }
  }

  function activate() {
    if (cursorRow === "reset") reset()
    else if (cursorRow === "appearance" && !glassyOn) setTheme("glassy")
  }

  // ---- saving. One glassy-settings runs at a time; changes that arrive meanwhile are merged and sent
  // when it ends, so the last value always wins and a slider drag costs a few runs, not hundreds.
  property var pending: ({})

  function change(key, value) {
    if (values[key] === value) return
    var next = Object.assign({}, values)
    next[key] = value
    values = next
    var queued = Object.assign({}, pending)
    queued[key] = value
    pending = queued
    flush()
  }

  function flush() {
    if (saveProc.running) return
    var args = []
    for (var key in pending) args.push(key, String(pending[key]))
    if (args.length === 0) return
    pending = ({})
    saveProc.command = [root.script, "set"].concat(args)
    saveProc.running = true
  }

  function reset() {
    pending = ({})
    values = defaults
    if (saveProc.running) resetAfterSave = true
    else runReset()
  }
  property bool resetAfterSave: false

  function runReset() {
    resetAfterSave = false
    saveProc.command = [root.script, "reset"]
    saveProc.running = true
  }

  function parseSettings(text) {
    var next = Object.assign({}, defaults)
    var lines = String(text).split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^(\w+) = (\w+)$/)
      if (!m || !(m[1] in defaults)) continue
      next[m[1]] = m[1] === "buttons" ? m[2] : parseInt(m[2], 10)
    }
    return next
  }

  function setTheme(name) {
    if (switching || theme === name) return
    switching = true
    themeProc.command = ["omarchy", "theme", "set", name]
    themeProc.running = true
  }

  Process {
    id: loadProc
    command: [root.script, "get"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (!saveProc.running && Object.keys(root.pending).length === 0) root.values = root.parseSettings(text)
    }
  }

  Process {
    id: saveProc
    onExited: function(code) {
      root.saveFailed = code !== 0
      if (code !== 0) { root.pending = ({}); root.resetAfterSave = false; loadProc.running = true }
      else if (root.resetAfterSave) root.runReset()
      else root.flush()
    }
  }

  Process {
    id: themeProc
    onExited: { root.switching = false; themeFile.reload() }
  }

  FileView {
    id: themeFile
    path: root.stateHome + "/omarchy/current/theme.name"
    watchChanges: true
    printErrors: false
    onLoaded: root.theme = String(text()).trim()
    onLoadFailed: root.theme = ""
    onFileChanged: reload()
  }

  Connections {
    target: root.bar
    ignoreUnknownSignals: true
    function onActivePopoutChanged() {
      if (root.opened && root.bar && root.bar.activePopout !== root) root.close()
    }
  }

  onOpenedChanged: if (opened) {
    cursor = 0
    cursorActive = false
    loadProc.running = true
    themeFile.reload()
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "󰌨"
    tooltipText: strings.t("glassy.tooltip")
    onPressed: function(b) { if (b === Qt.LeftButton) root.toggle() }
  }

  // One labelled row of the panel. Mouse hover moves the same cursor the keyboard does.
  component PanelRow: CursorSurface {
    id: row
    property string name: ""
    default property alias content: holder.data
    readonly property int rowIndex: root.rows.indexOf(name)
    width: parent ? parent.width : 0
    implicitHeight: holder.implicitHeight + Style.spacing.controlGap
    hasCursor: root.cursorActive && root.cursor === rowIndex
    foreground: root.foreground
    Item {
      id: holder
      anchors.fill: parent
      anchors.leftMargin: Style.space(8)
      anchors.rightMargin: Style.space(8)
      implicitHeight: childrenRect.height
    }
    HoverHandler {
      onHoveredChanged: if (hovered) root.setCursorTo(row.name)
    }
  }

  component SliderRow: PanelRow {
    id: sliderRow
    property string label: ""
    property string key: name
    property int maximum: 100
    property string valueText: Commons.I18n.formatNumber(root.values[key])
    implicitHeight: column.implicitHeight + Style.spacing.controlGap

    Column {
      id: column
      width: parent.width
      y: Style.spacing.controlGap / 2
      spacing: Style.space(2)
      opacity: root.glassyOn ? 1 : 0.45

      Item {
        width: parent.width
        height: nameText.implicitHeight
        Text {
          id: nameText
          textFormat: Text.PlainText
          text: sliderRow.label
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
          anchors.left: parent.left
        }
        Text {
          textFormat: Text.PlainText
          text: sliderRow.valueText
          color: Qt.darker(root.foreground, 1.4)
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          anchors.right: parent.right
        }
      }

      PanelSlider {
        id: slider
        width: parent.width
        bar: root.bar
        minimum: 0
        maximum: sliderRow.maximum
        step: sliderRow.key === "corners" ? 1 : 5
        integer: true
        enabled: root.glassyOn
        value: root.values[sliderRow.key]
        onMoved: function(v) { root.setCursorTo(sliderRow.name); root.change(sliderRow.key, Math.round(v)) }
      }
    }
  }

  component ChoiceRow: PanelRow {
    id: choiceRow
    property string label: ""
    property var options: []
    property string current: ""
    signal picked(string value)
    implicitHeight: choiceColumn.implicitHeight + Style.spacing.controlGap

    Column {
      id: choiceColumn
      width: parent.width
      y: Style.spacing.controlGap / 2
      spacing: Style.space(4)

      Text {
        textFormat: Text.PlainText
        text: choiceRow.label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }
      ButtonGroup {
        options: choiceRow.options
        value: choiceRow.current
        focusable: false
        foreground: root.foreground
        fontFamily: root.fontFamily
        fontSize: Style.font.bodySmall
        enabled: root.glassyOn && !root.switching
        opacity: enabled ? 1 : 0.45
        onChanged: function(v) { root.setCursorTo(choiceRow.name); choiceRow.picked(v) }
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(340))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dy !== 0) root.moveCursor(dy)
        else root.adjust(dx)
      }
      onActivateRequested: if (root.cursorActive) root.activate()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(10)

        PanelHero {
          width: parent.width
          title: strings.t("glassy.title")
          meta: root.dressed ? strings.t("glassy.dressed").arg(root.theme.slice(6)) : root.glassyOn ? strings.t("glassy.active").arg(root.theme === "glassy" ? strings.t("glassy.dark") : strings.t("glassy.light")) : strings.t("glassy.inactive")
          foreground: root.foreground
          fontFamily: root.fontFamily
          iconComponent: Component {
            Text {
              textFormat: Text.PlainText
              text: "󰌨"
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.display
            }
          }
          trailingControl: Component {
            PanelActionButton {
              iconText: "󰑐"
              tooltipText: strings.t("glassy.reset")
              foreground: root.foreground
              fontFamily: root.fontFamily
              bordered: true
              hasCursor: root.cursorActive && root.cursorRow === "reset"
              enabled: root.glassyOn && !root.isDefault
              onClicked: root.reset()
              onHovered: function(h) { if (h) root.setCursorTo("reset") }
            }
          }
        }

        PanelSeparator { foreground: root.foreground }

        // No Glassy theme on: say so, and offer it.
        Column {
          visible: !root.glassyOn
          width: parent.width
          spacing: Style.space(8)
          Text {
            x: Style.space(8)
            width: parent.width - Style.space(16)
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            text: strings.t("glassy.inactiveHint")
            color: Qt.darker(root.foreground, 1.4)
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
          Button {
            x: Style.space(8)
            text: root.switching ? strings.t("glassy.switching") : strings.t("glassy.switch")
            bordered: true
            foreground: root.foreground
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            enabled: !root.switching
            hasCursor: root.cursorActive && root.cursorRow === "appearance"
            onClicked: root.setTheme("glassy")
            onHovered: function(h) { if (h) root.setCursorTo("appearance") }
          }
        }

        ChoiceRow {
          visible: root.glassyOn && !root.dressed
          name: "appearance"
          label: strings.t("glassy.appearance")
          options: [{ value: "glassy", label: strings.t("glassy.dark") }, { value: "glassy-light", label: strings.t("glassy.light") }]
          current: root.theme
          onPicked: function(v) { root.setTheme(v) }
        }

        SliderRow { name: "corners"; label: strings.t("glassy.corners"); maximum: 28; valueText: strings.t("glassy.pixels").arg(Commons.I18n.formatNumber(root.values.corners)) }
        SliderRow { name: "shadow"; label: strings.t("glassy.shadow") }
        SliderRow { name: "glass"; label: strings.t("glassy.glass") }
        SliderRow { name: "blur"; label: strings.t("glassy.blur") }

        ChoiceRow {
          name: "buttons"
          label: strings.t("glassy.buttons")
          options: [{ value: "left", label: strings.t("glassy.left") }, { value: "right", label: strings.t("glassy.right") }]
          current: root.values.buttons
          onPicked: function(v) { root.change("buttons", v) }
        }

        Text {
          x: Style.space(8)
          width: parent.width - Style.space(16)
          textFormat: Text.PlainText
          wrapMode: Text.WordWrap
          text: root.saveFailed ? strings.t("glassy.failed") : strings.t("glassy.terminals")
          color: root.saveFailed ? Commons.Color.urgent : Qt.darker(root.foreground, 1.6)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }
    }
  }
}
