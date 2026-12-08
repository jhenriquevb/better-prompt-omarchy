import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

// Better Prompt: a bar icon and a popup that turn rough text into a polished
// prompt with the coding agent Omarchy is configured with.
//
//   left click    open the panel (prefilled from the clipboard when empty)
//   right click   polish the clipboard in place, with a notification
//   middle click  cycle the default facet
//
// The heavy lifting lives in bin/better-prompt. Its answer is collected in
// the background and revealed whole once the agent finishes.
Panel {
  id: root
  moduleName: "better-prompt"
  ipcTarget: "better-prompt"
  // We own the IpcHandler so it can carry the clipboard action too.
  manageIpc: false

  readonly property string engine: String(Qt.resolvedUrl("bin/better-prompt")).replace(/^file:\/\//, "")
  // Built-ins until the engine reports the full list, custom facets included.
  property var facets: Model.facets

  property int facetIndex: Math.max(0, Model.indexOfFacet(Model.facets, setting("facet", "polish")))
  property bool english: setting("english", false) === true
  readonly property var facet: facets[Math.min(facetIndex, facets.length - 1)]
  readonly property int shortcutFacets: Math.min(facets.length, 9)

  property string agentName: ""
  property string output: ""
  // The answer as it arrives; copied into `output` only when the run ends.
  property string pending: ""
  property string error: ""
  property string sourceText: ""
  property bool refining: false
  property string resultFacetName: ""
  property bool unseen: false
  property bool canceled: false
  property string stderrText: ""
  property bool copiedFlash: false

  property var history: []
  property bool showingHistory: false
  property int historyCursor: 0
  property real historyNow: Date.now()

  readonly property bool running: cutProc.running
  readonly property bool quickRunning: quickProc.running
  readonly property bool busy: running || quickRunning
  readonly property var cut: Model.parseCut(output)
  readonly property bool hasResult: cut.prompt !== ""
  readonly property bool showResult: !showingHistory && (hasResult || running || error !== "")

  property int phraseIndex: 0
  readonly property string statusText: {
    if (copiedFlash) return "Copied to clipboard"
    if (running) return Model.workingPhrases[phraseIndex % Model.workingPhrases.length]
    if (error !== "") return "Something went wrong"
    if (cut.score) return "Better by " + Math.max(0, cut.score.after - cut.score.before) + " points"
    if (hasResult) return "Ready"
    return agentName !== "" ? "Powered by " + agentName : "No agent configured"
  }

  // --- actions ---------------------------------------------------------------

  function persist(patch) {
    root.settings = Object.assign({}, root.settings, patch)
    var host = root.bar ? root.bar.shell : null
    if (host && typeof host.updateEntryInline === "function") host.updateEntryInline(root.moduleName, root.settings)
  }

  function selectFacet(index) {
    if (index < 0 || index >= facets.length) return
    facetIndex = index
    persist({ facet: facets[index].id })
  }

  function toggleEnglish() {
    english = !english
    persist({ english: english })
  }

  function start(refineRequest) {
    if (cutProc.running) return
    var refine = String(refineRequest || "").trim()
    var text = refine !== "" ? sourceText : inputArea.text
    if (text.trim() === "") {
      error = "Paste some rough text first."
      return
    }

    var command = ["bash", root.engine, "--stream", "--facet", facet.id]
    if (english) command.push("--english")
    var environment = { BETTER_PROMPT_INPUT: text, BETTER_PROMPT_PREVIOUS: null }
    if (refine !== "") {
      command.push("--refine", refine)
      environment.BETTER_PROMPT_PREVIOUS = cut.prompt
    }

    sourceText = text
    refining = refine !== ""
    resultFacetName = facet.name
    output = ""
    pending = ""
    error = ""
    stderrText = ""
    canceled = false
    phraseIndex = Math.floor(Math.random() * Model.workingPhrases.length)
    cutProc.environment = environment
    cutProc.command = command
    cutProc.running = true
  }

  function cancel() {
    if (!cutProc.running) return
    canceled = true
    cutProc.signal(15)
  }

  function primaryAction() {
    if (running) cancel()
    else if (hasResult && refineField.text.trim() !== "") refine()
    else start("")
  }

  function refine() {
    var request = refineField.text
    refineField.text = ""
    start(request)
  }

  function copyResult(andClose) {
    if (!hasResult) return
    Quickshell.execDetached(["wl-copy", "--", cut.prompt])
    copiedFlash = true
    copiedTimer.restart()
    if (andClose) close()
  }

  function reuseResult() {
    if (!hasResult) return
    inputArea.text = cut.prompt
    output = ""
    inputArea.forceActiveFocus()
  }

  function clearAll() {
    if (running) cancel()
    inputArea.text = ""
    output = ""
    error = ""
    inputArea.forceActiveFocus()
  }

  function pasteClipboard() {
    pasteProc.running = false
    pasteProc.running = true
  }

  function polishClipboard() {
    if (quickProc.running) return
    var command = ["bash", root.engine, "--clipboard", "--facet", facet.id]
    if (english) command.push("--english")
    quickProc.command = command
    quickProc.running = true
  }

  function cycleFacet() {
    selectFacet((facetIndex + 1) % facets.length)
    if (root.bar) root.bar.showTooltip(button, "Facet: " + facet.name)
  }

  function openHistory() {
    showingHistory = true
    historyCursor = 0
    historyNow = Date.now()
    historyProc.running = false
    historyProc.running = true
    Qt.callLater(function() { if (root.showingHistory) historyList.forceActiveFocus() })
  }

  function closeHistory() {
    showingHistory = false
    inputArea.forceActiveFocus()
  }

  function toggleHistory() {
    if (showingHistory) closeHistory()
    else openHistory()
  }

  function moveHistoryCursor(delta) {
    if (history.length === 0) return
    historyCursor = Math.max(0, Math.min(history.length - 1, historyCursor + delta))
    historyList.positionViewAtIndex(historyCursor, ListView.Contain)
  }

  function facetName(id) {
    var index = Model.indexOfFacet(facets, id)
    return index >= 0 ? facets[index].name : String(id || "")
  }

  function facetGlyph(id) {
    var index = Model.indexOfFacet(facets, id)
    return index >= 0 ? facets[index].glyph : Model.customGlyph
  }

  // Puts a past result back on the bench, ready to copy or refine.
  function restoreHistory(index) {
    var entry = history[index]
    if (!entry || running) return
    inputArea.text = entry.input || ""
    sourceText = entry.input || ""
    refining = String(entry.refine || "") !== ""
    resultFacetName = facetName(entry.facet)
    error = ""
    output = Model.historyOutput(entry)
    showingHistory = false
    revealAnimation.restart()
    inputArea.forceActiveFocus()
  }

  function clearHistory() {
    Quickshell.execDetached(["bash", root.engine, "--clear-history"])
    history = []
    historyCursor = 0
  }

  // Shortcuts shared by every editor in the panel. Returns true when handled.
  function handleKey(event) {
    var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
    if (event.key === Qt.Key_Escape && showingHistory) {
      closeHistory()
      return true
    }
    if (event.key === Qt.Key_Escape) {
      close()
      return true
    }
    if (!ctrl) return false
    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
      primaryAction()
      return true
    }
    if (event.key === Qt.Key_Y) {
      copyResult(true)
      return true
    }
    if (event.key === Qt.Key_H) {
      toggleHistory()
      return true
    }
    if (event.key === Qt.Key_E) {
      toggleEnglish()
      return true
    }
    if (event.key === Qt.Key_R && hasResult && !running) {
      reuseResult()
      return true
    }
    if (event.key >= Qt.Key_1 && event.key <= Qt.Key_1 + shortcutFacets - 1) {
      selectFacet(event.key - Qt.Key_1)
      return true
    }
    return false
  }

  // Picking a facet assigns facetIndex and breaks its binding, so edits that
  // arrive through shell.json (`omarchy bar set`) are applied here instead.
  onSettingsChanged: {
    var index = Model.indexOfFacet(facets, setting("facet", "polish"))
    if (index >= 0) facetIndex = index
    english = setting("english", false) === true
  }

  // Swaps in a fresh facet list, keeping the selection on the same facet id
  // (or the configured one) even when facets were added or removed.
  function applyFacets(list) {
    var wanted = facet ? facet.id : setting("facet", "polish")
    facets = list
    var index = Model.indexOfFacet(list, wanted)
    if (index < 0) index = Model.indexOfFacet(list, setting("facet", "polish"))
    facetIndex = Math.max(0, index)
  }

  function reloadFacets() {
    if (!facetsProc.running) facetsProc.running = true
  }

  Component.onCompleted: reloadFacets()

  onOpenedChanged: {
    if (!opened) return
    unseen = false
    agentProc.running = true
    reloadFacets()
    Qt.callLater(function() {
      if (!root.opened) return
      inputArea.forceActiveFocus()
      if (inputArea.text === "" && !root.running) root.pasteClipboard()
    })
  }

  IpcHandler {
    target: "better-prompt"

    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function clipboard(): void { root.polishClipboard() }
  }

  // --- processes -------------------------------------------------------------

  Process {
    id: cutProc
    stdout: SplitParser {
      onRead: function(line) {
        if (root.canceled) return
        try {
          var chunk = JSON.parse(line)
          if (typeof chunk === "string") root.pending += chunk
        } catch (e) {}
      }
    }
    // Exit and stream end arrive in no fixed order: whichever lands second
    // upgrades the generic error to the engine's own message.
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.stderrText = Model.cleanError(text)
        if (root.error !== "" && root.stderrText !== "") root.error = root.stderrText
      }
    }
    onExited: function(exitCode) {
      if (root.canceled) {
        root.canceled = false
        root.pending = ""
        return
      }
      if (exitCode === 0) {
        root.output = root.pending
        root.pending = ""
        revealAnimation.restart()
      }
      if (exitCode !== 0) root.error = root.stderrText || "The agent exited with code " + exitCode + "."
      else if (!root.hasResult) root.error = root.stderrText || "The agent returned nothing."
      if (!root.opened && root.hasResult) root.unseen = true
    }
  }

  Process {
    id: quickProc
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var message = Model.cleanError(text)
        if (message !== "") Quickshell.execDetached(["notify-send", "-a", "Better Prompt", "-u", "critical", "Better Prompt failed", message])
      }
    }
  }

  Process {
    id: pasteProc
    command: ["wl-paste", "--no-newline", "--type", "text"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var value = String(text || "")
        if (value.trim() === "") return
        inputArea.text = value
        inputArea.deselect()
        inputArea.cursorPosition = inputArea.length
      }
    }
  }

  Process {
    id: historyProc
    command: ["bash", root.engine, "--history"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.history = Model.parseHistory(text)
        root.historyCursor = Math.min(root.historyCursor, Math.max(0, root.history.length - 1))
      }
    }
  }

  Process {
    id: facetsProc
    command: ["bash", root.engine, "--facets", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyFacets(Model.parseFacets(text))
    }
  }

  Process {
    id: agentProc
    command: ["bash", root.engine, "--agent"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.agentName = String(text || "").trim()
    }
  }

  ParallelAnimation {
    id: revealAnimation
    NumberAnimation { target: resultEditor; property: "opacity"; from: 0; to: 1; duration: 320; easing.type: Easing.OutCubic }
    NumberAnimation { target: resultEditor; property: "scale"; from: 0.985; to: 1; duration: 320; easing.type: Easing.OutCubic }
  }

  Timer {
    id: copiedTimer
    interval: 1600
    onTriggered: root.copiedFlash = false
  }

  Timer {
    interval: 1900
    repeat: true
    running: root.running && root.opened
    onTriggered: phraseSwap.restart()
  }

  SequentialAnimation {
    id: phraseSwap
    NumberAnimation { target: heroStatus; property: "opacity"; to: 0; duration: 160; easing.type: Easing.OutQuad }
    ScriptAction { script: root.phraseIndex = (root.phraseIndex + 1) % Model.workingPhrases.length }
    NumberAnimation { target: heroStatus; property: "opacity"; to: 1; duration: 240; easing.type: Easing.InQuad }
  }

  // --- bar icon --------------------------------------------------------------

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: Model.glyphs.bar
    active: root.unseen
    tooltipText: root.opened ? "" : (root.busy ? "Improving your prompt…" : "Better Prompt · right click polishes the clipboard")
    onPressed: function(b) {
      if (b === Qt.RightButton) root.polishClipboard()
      else if (b === Qt.MiddleButton) root.cycleFacet()
      else root.toggle()
    }

    SequentialAnimation on opacity {
      running: root.busy
      loops: Animation.Infinite
      alwaysRunToEnd: true
      NumberAnimation { from: 1.0; to: 0.35; duration: 700; easing.type: Easing.InOutSine }
      NumberAnimation { from: 0.35; to: 1.0; duration: 700; easing.type: Easing.InOutSine }
    }
  }

  // --- panel -----------------------------------------------------------------

  readonly property color fg: root.bar ? root.bar.foreground : Color.foreground
  readonly property string fontFamily: root.bar && root.bar.fontFamily ? root.bar.fontFamily : Style.font.family

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: inputArea
    contentWidth: panel.fittedContentWidth(Style.space(600))
    contentHeight: panel.fittedContentHeight(column.implicitHeight)

    Item {
      anchors.fill: parent
      focus: true
      Keys.onPressed: function(event) { if (root.handleKey(event)) event.accepted = true }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(14)

        // ---------- Hero ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroGlyph.implicitHeight, heroLabels.implicitHeight)

          Text {
            id: heroGlyph
            textFormat: Text.PlainText
            text: Model.glyphs.bar
            color: Color.accent
            font.family: root.fontFamily
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            SequentialAnimation on rotation {
              running: root.running
              loops: Animation.Infinite
              alwaysRunToEnd: true
              NumberAnimation { from: 0; to: 360; duration: 1600; easing.type: Easing.InOutCubic }
            }
          }

          Column {
            id: heroLabels
            anchors.left: heroGlyph.right
            anchors.leftMargin: Style.space(14)
            anchors.right: heroAgent.left
            anchors.rightMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              text: "Better Prompt"
              color: root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
            }

            Text {
              id: heroStatus
              textFormat: Text.PlainText
              text: root.statusText.toUpperCase()
              color: root.error !== "" && !root.running ? Color.urgent : Qt.darker(root.fg, 1.4)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }

          Text {
            id: heroAgent
            visible: root.agentName !== ""
            textFormat: Text.PlainText
            text: root.agentName + (root.english ? "  ·  EN" : "")
            color: Qt.darker(root.fg, 1.4)
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        // ---------- Facets ----------
        // Each chip keeps its natural width and only the leftover space is
        // shared, so a long name like "Interrogate" never overflows its cell.
        // Past six facets the chips wrap onto another row.
        GridLayout {
          id: facetRow
          width: parent.width
          columns: Math.min(root.facets.length, 6)
          columnSpacing: Style.space(6)
          rowSpacing: Style.space(6)

          Repeater {
            model: root.facets

            Button {
              required property var modelData
              required property int index
              Layout.fillWidth: true
              Layout.minimumWidth: implicitWidth
              Layout.preferredWidth: implicitWidth
              iconText: modelData.glyph
              iconSize: Style.font.body
              text: modelData.name
              fontSize: Style.font.bodySmall
              foreground: root.fg
              fontFamily: root.fontFamily
              horizontalPadding: Style.spacing.sm
              bordered: true
              active: root.facetIndex === index
              tooltipText: modelData.hint + (index < 9 ? "  ·  Ctrl+" + (index + 1) : "")
              onClicked: root.selectFacet(index)
            }
          }
        }

        // ---------- Rough text ----------
        Editor {
          id: inputEditor
          width: parent.width
          height: root.showResult || root.showingHistory ? Style.space(96) : Style.space(180)
          area: inputArea

          Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

          TextArea {
            id: inputArea
            placeholderText: "Paste a rough idea, a messy prompt, a voice-note ramble…"
            Keys.onPressed: function(event) { if (root.handleKey(event)) event.accepted = true }
          }
        }

        Row {
          id: actionRow
          width: parent.width
          spacing: Style.space(6)

          Button {
            id: pasteButton
            iconText: Model.glyphs.paste
            text: "Paste"
            fontSize: Style.font.bodySmall
            foreground: root.fg
            fontFamily: root.fontFamily
            bordered: true
            onClicked: root.pasteClipboard()
          }

          Button {
            id: clearButton
            iconText: Model.glyphs.clear
            text: "Clear"
            fontSize: Style.font.bodySmall
            foreground: root.fg
            fontFamily: root.fontFamily
            bordered: true
            onClicked: root.clearAll()
          }

          Button {
            id: historyButton
            iconText: Model.glyphs.history
            text: "History"
            fontSize: Style.font.bodySmall
            foreground: root.fg
            fontFamily: root.fontFamily
            bordered: true
            active: root.showingHistory
            tooltipText: "Past results  ·  Ctrl+H"
            onClicked: root.toggleHistory()
          }

          Item {
            width: Math.max(0, actionRow.width - pasteButton.width - clearButton.width - historyButton.width - englishButton.width - goButton.width - actionRow.spacing * 5)
            height: 1
          }

          Button {
            id: englishButton
            iconText: Model.glyphs.english
            text: "English"
            fontSize: Style.font.bodySmall
            foreground: root.fg
            fontFamily: root.fontFamily
            bordered: true
            active: root.english
            tooltipText: "Always write the prompt in English  ·  Ctrl+E"
            onClicked: root.toggleEnglish()
          }

          Button {
            id: goButton
            iconText: root.running ? Model.glyphs.stop : Model.glyphs.bar
            text: root.running ? "Stop" : (root.hasResult && refineField.text.trim() !== "" ? "Refine" : "Improve")
            fontSize: Style.font.bodySmall
            foreground: root.fg
            fontFamily: root.fontFamily
            bordered: true
            selected: true
            tooltipText: "Ctrl+Enter"
            onClicked: root.primaryAction()
          }
        }

        // ---------- History ----------
        Column {
          visible: root.showingHistory
          width: parent.width
          spacing: Style.space(10)

          PanelSeparator { foreground: root.fg }

          Item {
            width: parent.width
            implicitHeight: Math.max(historyHeader.implicitHeight, clearHistoryButton.implicitHeight)

            PanelSectionHeader {
              id: historyHeader
              anchors.verticalCenter: parent.verticalCenter
              text: "HISTORY" + (root.history.length > 0 ? "  ·  " + root.history.length : "")
              foreground: root.fg
              fontFamily: root.fontFamily
            }

            Button {
              id: clearHistoryButton
              visible: root.history.length > 0
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              iconText: Model.glyphs.trash
              text: "Clear history"
              fontSize: Style.font.caption
              foreground: root.fg
              fontFamily: root.fontFamily
              verticalPadding: Style.spacing.xs
              onClicked: root.clearHistory()
            }
          }

          Text {
            visible: root.history.length === 0
            width: parent.width
            topPadding: Style.space(10)
            bottomPadding: Style.space(10)
            textFormat: Text.PlainText
            text: "Nothing here yet. Every prompt you improve is kept here, on this machine only."
            color: Qt.darker(root.fg, 1.5)
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
          }

          ListView {
            id: historyList
            visible: root.history.length > 0
            width: parent.width
            height: Math.min(contentHeight, Style.space(340))
            clip: true
            spacing: Style.space(2)
            model: root.history
            boundsBehavior: Flickable.StopAtBounds

            Keys.onPressed: function(event) {
              if (event.key === Qt.Key_Down || event.text === "j") root.moveHistoryCursor(1)
              else if (event.key === Qt.Key_Up || event.text === "k") root.moveHistoryCursor(-1)
              else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ControlModifier)) root.restoreHistory(root.historyCursor)
              else if (!root.handleKey(event)) return
              event.accepted = true
            }

            delegate: Rectangle {
              id: historyRow
              required property var modelData
              required property int index
              readonly property bool current: index === root.historyCursor

              width: historyList.width
              height: historyText.implicitHeight + Style.space(14)
              radius: Style.cornerRadius
              color: current ? Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.08) : "transparent"

              Rectangle {
                visible: historyRow.current
                width: Style.space(2)
                height: parent.height - Style.space(10)
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                color: Color.accent
                radius: width / 2
              }

              Text {
                id: historyGlyph
                anchors.left: parent.left
                anchors.leftMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                width: Style.font.body * 1.4
                textFormat: Text.PlainText
                text: root.facetGlyph(historyRow.modelData.facet)
                color: historyRow.current ? Color.accent : Qt.darker(root.fg, 1.4)
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              Column {
                id: historyText
                anchors.left: historyGlyph.right
                anchors.leftMargin: Style.space(8)
                anchors.right: historyScore.left
                anchors.rightMargin: Style.space(12)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Style.space(2)

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: Model.historyTitle(historyRow.modelData)
                  color: root.fg
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  elide: Text.ElideRight
                }

                Text {
                  width: parent.width
                  textFormat: Text.PlainText
                  text: root.facetName(historyRow.modelData.facet)
                    + (historyRow.modelData.refine ? " · refined" : "")
                    + (historyRow.modelData.english ? " · EN" : "")
                    + "  ·  " + Model.timeAgo(historyRow.modelData.time, root.historyNow)
                  color: Qt.darker(root.fg, 1.6)
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }
              }

              Text {
                id: historyScore
                anchors.right: parent.right
                anchors.rightMargin: Style.space(10)
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: historyRow.modelData.score ? historyRow.modelData.score.before + " → " + historyRow.modelData.score.after : ""
                color: Qt.darker(root.fg, 1.3)
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: root.historyCursor = historyRow.index
                onClicked: root.restoreHistory(historyRow.index)
              }
            }
          }
        }

        // ---------- Result ----------
        Column {
          visible: root.showResult
          width: parent.width
          spacing: Style.space(10)

          PanelSeparator { foreground: root.fg }

          Item {
            width: parent.width
            implicitHeight: resultHeader.implicitHeight

            PanelSectionHeader {
              id: resultHeader
              text: (root.refining ? "REFINED · " : "") + (root.resultFacetName || root.facet.name).toUpperCase() + " PROMPT"
              foreground: root.fg
              fontFamily: root.fontFamily
            }

            Text {
              visible: !!root.cut.score
              anchors.right: parent.right
              anchors.verticalCenter: resultHeader.verticalCenter
              textFormat: Text.PlainText
              text: root.cut.score ? root.cut.score.before + "  →  " + root.cut.score.after : ""
              color: root.fg
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.bold: true
            }
          }

          // Before/after meter: the faint bar is the rough text, the accent
          // bar is the improved prompt.
          Item {
            visible: !!root.cut.score
            width: parent.width
            implicitHeight: Style.space(6)

            Rectangle {
              id: track
              anchors.fill: parent
              radius: height / 2
              color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.10)
            }

            Rectangle {
              anchors.left: track.left
              height: track.height
              radius: track.radius
              color: Color.accent
              width: root.cut.score ? track.width * Math.min(100, root.cut.score.after) / 100 : 0
              Behavior on width { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
            }

            Rectangle {
              anchors.left: track.left
              height: track.height
              radius: track.radius
              color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.45)
              width: root.cut.score ? track.width * Math.min(100, root.cut.score.before) / 100 : 0
              Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }
            }
          }

          Text {
            visible: !!root.cut.score && root.cut.score.note !== ""
            width: parent.width
            textFormat: Text.PlainText
            text: root.cut.score ? root.cut.score.note : ""
            color: Qt.darker(root.fg, 1.3)
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            font.italic: true
            wrapMode: Text.Wrap
          }

          // Placeholder lines that breathe while the agent works.
          Column {
            visible: root.running
            width: parent.width
            spacing: Style.space(9)
            topPadding: Style.space(4)
            bottomPadding: Style.space(4)

            Repeater {
              model: [0.92, 0.78, 0.97, 0.64, 0.85, 0.42]

              Rectangle {
                required property var modelData
                required property int index
                width: parent.width * modelData
                height: Style.space(8)
                radius: height / 2
                color: Qt.rgba(root.fg.r, root.fg.g, root.fg.b, 0.10)

                SequentialAnimation on opacity {
                  running: root.running
                  loops: Animation.Infinite
                  alwaysRunToEnd: true
                  PauseAnimation { duration: index * 110 }
                  NumberAnimation { from: 1.0; to: 0.35; duration: 650; easing.type: Easing.InOutSine }
                  NumberAnimation { from: 0.35; to: 1.0; duration: 650; easing.type: Easing.InOutSine }
                }
              }
            }
          }

          Editor {
            id: resultEditor
            visible: root.hasResult
            width: parent.width
            height: Math.min(Style.space(320), Math.max(Style.space(120), outputArea.contentHeight + Style.space(24)))
            area: outputArea

            TextArea {
              id: outputArea
              readOnly: true
              text: root.cut.prompt
              Keys.onPressed: function(event) { if (root.handleKey(event)) event.accepted = true }
            }
          }

          Text {
            visible: root.error !== ""
            width: parent.width
            textFormat: Text.PlainText
            text: root.error
            color: Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.Wrap
          }

          Row {
            id: resultRow
            visible: root.hasResult && !root.running
            width: parent.width
            spacing: Style.space(6)

            TextField {
              id: refineField
              width: resultRow.width - reuseButton.width - copyButton.width - resultRow.spacing * 2
              height: copyButton.height
              verticalPadding: 0
              font.pixelSize: Style.font.bodySmall
              foreground: root.fg
              placeholderText: "Refine: shorter, add examples, aim it at Codex…"
              Keys.onPressed: function(event) {
                if (root.handleKey(event)) { event.accepted = true; return }
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  if (text.trim() !== "") root.refine()
                  event.accepted = true
                }
              }
            }

            Button {
              id: reuseButton
              iconText: Model.glyphs.reuse
              text: "Reuse"
              fontSize: Style.font.bodySmall
              foreground: root.fg
              fontFamily: root.fontFamily
              bordered: true
              tooltipText: "Move the result into the input  ·  Ctrl+R"
              onClicked: root.reuseResult()
            }

            Button {
              id: copyButton
              iconText: root.copiedFlash ? Model.glyphs.check : Model.glyphs.copy
              text: root.copiedFlash ? "Copied" : "Copy"
              fontSize: Style.font.bodySmall
              foreground: root.fg
              fontFamily: root.fontFamily
              bordered: true
              selected: true
              tooltipText: "Ctrl+Y copies and closes"
              onClicked: root.copyResult(false)
            }
          }
        }

        Text {
          width: parent.width
          textFormat: Text.PlainText
          text: root.showingHistory
            ? "↑↓ choose · enter restore · ctrl+h or esc back"
            : "ctrl+enter improve · ctrl+y copy · ctrl+1–" + root.shortcutFacets + " facet · ctrl+e english · ctrl+h history"
          color: Qt.darker(root.fg, 1.8)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
        }
      }
    }
  }

  // A scrolling multi-line editor in the kit's control chrome. The TextArea
  // declared inside becomes the scroll view's content.
  component Editor: BorderSurface {
    id: editor
    property TextArea area: null
    default property alias content: scroll.contentData
    readonly property var _spec: Border.controlSpec(area && area.activeFocus ? "focus" : "normal", root.fg, Color.accent)

    color: Style.controlFill(area && area.activeFocus, false, root.fg, Color.accent)
    borderSpec: _spec
    radius: Style.cornerRadius

    ScrollView {
      id: scroll
      anchors.fill: parent
      anchors.margins: Border.left(editor._spec)
      clip: true
      ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
    }

    onAreaChanged: {
      if (!area) return
      area.wrapMode = TextEdit.Wrap
      area.selectByMouse = true
      area.color = Qt.binding(function() { return root.fg })
      area.selectionColor = Qt.binding(function() { return Style.selectionFillFor(root.fg, Color.accent) })
      area.selectedTextColor = Qt.binding(function() { return root.fg })
      area.placeholderTextColor = Qt.binding(function() { return Qt.darker(root.fg, 1.6) })
      area.font.family = Qt.binding(function() { return root.fontFamily })
      area.font.pixelSize = Style.font.body
      area.padding = Style.spacing.controlPaddingX
      area.background = null
    }
  }
}
