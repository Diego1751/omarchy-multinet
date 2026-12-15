import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

BarWidget {
  id: root
  moduleName: "diego1751.multinet"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  property bool actionBusy: false
  property bool wifiBusy: false
  property bool backendInstalled: true
  property string statusError: ""
  property string demoMode: ""
  property var knownWifi: []
  property var netStatus: ({
    mode: "auto",
    effective_mode: "auto",
    lowlat_device: "",
    lowlat_isp: "",
    nft_udp_pin_active: false,
    primary_route_dev: "",
    nexthops: [],
    interfaces: []
  })

  readonly property bool showCompactLabel: setting("showCompactLabel", true) !== false
  readonly property int refreshIntervalMs: Math.max(2, Number(setting("refreshIntervalSec", 3)) || 3) * 1000
  readonly property string currentMode: demoMode !== "" ? demoMode : String((netStatus && netStatus.mode) || "auto")
  readonly property color popupText: Commons.Color.popups.text
  readonly property color popupDim: Qt.alpha(Commons.Color.popups.text, 0.65)
  readonly property color popupSurface: Qt.alpha(Commons.Color.popups.text, 0.06)
  readonly property color popupBorder: Qt.alpha(Commons.Color.popups.text, 0.14)
  readonly property color accentColor: Commons.Color.accent

  function close() {
    popupOpen = false
  }

  function fmtNum(value, decimals) {
    return Commons.I18n.formatNumber(value, decimals)
  }

  function refreshStatus() {
    if (!statusProc.running) {
      statusProc.running = true
    }
  }

  function refreshWifiList() {
    if (!wifiListProc.running) {
      wifiListProc.running = true
    }
  }

  function connectWifi(uuid) {
    var cleanUuid = String(uuid || "").trim()
    if (wifiBusy || !/^[0-9a-fA-F-]{8,64}$/.test(cleanUuid)) return
    statusError = ""
    wifiBusy = true
    wifiActionProc.command = ["nmcli", "connection", "up", "uuid", cleanUuid]
    wifiActionProc.running = true
  }

  function disconnectWifi(uuid) {
    var cleanUuid = String(uuid || "").trim()
    if (wifiBusy || !/^[0-9a-fA-F-]{8,64}$/.test(cleanUuid)) return
    statusError = ""
    wifiBusy = true
    wifiActionProc.command = ["nmcli", "connection", "down", "uuid", cleanUuid]
    wifiActionProc.running = true
  }

  function setMode(targetMode) {
    if (actionBusy || !targetMode) return
    statusError = ""
    actionBusy = true
    actionProc.command = ["sudo", "-n", "/usr/local/bin/omarchy-multinet", "set-mode", String(targetMode), "--json"]
    actionProc.running = true
  }

  function probeNow() {
    if (actionBusy) return
    statusError = ""
    actionBusy = true
    actionProc.command = ["sudo", "-n", "/usr/local/bin/omarchy-multinet", "probe-and-apply", "--json"]
    actionProc.running = true
  }

  function handleStatusOutput(rawText) {
    var parsed = Model.parseStatusJson(rawText)
    if (parsed) {
      netStatus = parsed
      backendInstalled = true
    } else {
      backendInstalled = false
    }
  }

  function handleActionOutput(rawText, errText, exitCode) {
    actionBusy = false
    var parsed = Model.parseStatusJson(rawText)
    if (parsed) {
      netStatus = parsed
      backendInstalled = true
      statusError = ""
    } else if (exitCode !== 0) {
      statusError = Model.safePlainText(errText) || Model.safePlainText(rawText) || strings.t("backend.missing")
    }
    refreshStatus()
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  Process {
    id: statusProc
    command: ["sh", "-c", "cat /run/omarchy-multinet/status.json 2>/dev/null || true"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.handleStatusOutput(text)
    }
  }

  Process {
    id: wifiListProc
    command: ["omarchy-network-wifi", "list", "--known", "--json"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.knownWifi = Model.parseKnownWifiJson(text)
    }
  }

  Process {
    id: wifiActionProc
    stdout: StdioCollector { id: wifiActionStdout; waitForEnd: true }
    stderr: StdioCollector { id: wifiActionStderr; waitForEnd: true }
    onExited: function(exitCode) {
      root.wifiBusy = false
      if (exitCode !== 0) {
        root.statusError = Model.safePlainText(wifiActionStderr.text) || Model.safePlainText(wifiActionStdout.text)
      } else {
        root.statusError = ""
      }
      root.refreshWifiList()
      root.probeNow()
    }
  }

  Process {
    id: actionProc
    stdout: StdioCollector { id: actionStdout; waitForEnd: true }
    stderr: StdioCollector { id: actionStderr; waitForEnd: true }
    onExited: function(exitCode) {
      root.handleActionOutput(actionStdout.text, actionStderr.text, exitCode)
    }
  }

  Timer {
    id: pollTimer
    interval: root.refreshIntervalMs
    repeat: true
    triggeredOnStart: true
    running: true
    onTriggered: root.refreshStatus()
  }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: Model.barLabel(root.netStatus, root.showCompactLabel, strings)
    active: !root.backendInstalled || root.statusError !== ""
    tooltipText: Model.tooltipSummary(root.netStatus, strings, root.fmtNum)
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) {
        root.probeNow()
      } else {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen) {
          root.refreshStatus()
          root.refreshWifiList()
        }
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(376))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Flickable {
      id: scrollArea
      width: parent.width
      height: parent.height
      contentWidth: width
      contentHeight: column.implicitHeight
      clip: true
      interactive: contentHeight > height

      Column {
        id: column
        width: scrollArea.width
        spacing: Style.space(10)

      // Header
      RowLayout {
        width: parent.width
        spacing: Style.space(8)

        Column {
          Layout.fillWidth: true
          spacing: Style.space(2)

          Text {
            textFormat: Text.PlainText
            text: strings.t("title")
            color: root.popupText
            font.family: Style.font.family
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }

          Text {
            textFormat: Text.PlainText
            text: Model.modeTitle(root.netStatus, strings)
            color: root.popupDim
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }

        Button {
          text: strings.t("action.refresh")
          iconText: "󰑐"
          iconSpinning: root.actionBusy
          bordered: true
          foreground: root.popupText
          onClicked: root.probeNow()
        }
      }

      // Routing Mode Selector
      Column {
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          text: strings.t("mode.section")
          color: root.popupDim
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        RowLayout {
          width: parent.width
          spacing: Style.space(6)

          Button {
            Layout.fillWidth: true
            text: strings.t("mode.auto")
            selected: root.currentMode === "auto"
            bordered: true
            foreground: root.popupText
            onClicked: root.setMode("auto")
          }

          Button {
            Layout.fillWidth: true
            text: strings.t("mode.google")
            selected: root.currentMode === "google"
            bordered: true
            foreground: root.popupText
            onClicked: root.setMode("google")
          }

          Button {
            Layout.fillWidth: true
            text: strings.t("mode.spectrum")
            selected: root.currentMode === "spectrum"
            bordered: true
            foreground: root.popupText
            onClicked: root.setMode("spectrum")
          }
        }
      }

      // Default Route & UDP QoS Card
      Rectangle {
        width: parent.width
        implicitHeight: routeCol.implicitHeight + Style.space(16)
        radius: Style.cornerRadius
        color: root.popupSurface
        border.color: root.popupBorder
        border.width: 1

        Column {
          id: routeCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.space(8)
          spacing: Style.space(4)

          Text {
            textFormat: Text.PlainText
            text: strings.t("route.section")
            color: root.popupDim
            font.family: Style.font.family
            font.pixelSize: Style.font.caption
            font.bold: true
          }

          Text {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: strings.t("route.primary") + ": " + Model.defaultRouteSummary(root.netStatus, root.fmtNum)
            color: root.popupText
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Text {
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: strings.t("route.udpPin") + ": " + (
              root.netStatus && root.netStatus.nft_udp_pin_active && root.netStatus.lowlat_device
                ? Model.safePlainText(root.netStatus.lowlat_isp || root.netStatus.lowlat_device) + " (" + Model.safePlainText(root.netStatus.lowlat_device) + ")"
                : strings.t("route.off")
            )
            color: root.netStatus && root.netStatus.nft_udp_pin_active ? root.accentColor : root.popupDim
            font.family: Style.font.family
            font.pixelSize: Style.font.bodySmall
          }
        }
      }

      // Active & Available Interfaces
      Column {
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          text: strings.t("interfaces.section")
          color: root.popupDim
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          visible: !root.netStatus || !root.netStatus.interfaces || root.netStatus.interfaces.length === 0
          textFormat: Text.PlainText
          text: strings.t("interfaces.empty")
          color: root.popupDim
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Repeater {
          model: root.netStatus && root.netStatus.interfaces ? root.netStatus.interfaces : []

          delegate: Rectangle {
            required property var modelData
            width: column.width
            implicitHeight: rowLayout.implicitHeight + Style.space(14)
            radius: Style.cornerRadius
            color: modelData.in_default_route ? Qt.alpha(root.accentColor, 0.10) : root.popupSurface
            border.color: modelData.is_lowlat_pin ? root.accentColor : root.popupBorder
            border.width: 1

            RowLayout {
              id: rowLayout
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(8)
              spacing: Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: Model.interfaceGlyph(modelData)
                color: modelData.healthy ? root.popupText : root.popupDim
                font.family: Style.font.family
                font.pixelSize: Style.font.subtitle
              }

              Column {
                Layout.fillWidth: true
                spacing: Style.space(2)

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: Model.safePlainText(modelData.isp_label || modelData.device) + " · " + Model.safePlainText(modelData.device)
                  color: root.popupText
                  font.family: Style.font.family
                  font.pixelSize: Style.font.body
                  font.bold: true
                }

                Text {
                  width: parent.width
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                  text: {
                    if (!modelData.connected) {
                      return modelData.state === "unavailable"
                        ? strings.t("iface.unavailable")
                        : strings.t("iface.disconnected")
                    }
                    var parts = []
                    var detail = Model.safePlainText(modelData.ssid || modelData.connection)
                    if (detail !== "") parts.push(detail)
                    if (modelData.degraded) {
                      parts.push(strings.t("iface.degraded"))
                    } else if (!modelData.healthy) {
                      parts.push(strings.t("iface.down"))
                    }
                    if (modelData.avg_ms !== null && modelData.avg_ms !== undefined) {
                      parts.push(root.fmtNum(modelData.avg_ms, 1) + " ms")
                    }
                    if (modelData.share_pct > 0) {
                      parts.push(root.fmtNum(modelData.share_pct, 0) + "%")
                    }
                    if (modelData.is_lowlat_pin) {
                      parts.push("UDP")
                    }
                    if (modelData.loss_pct > 0) {
                      parts.push(strings.t("iface.loss").replace("%1", root.fmtNum(modelData.loss_pct, 0)))
                    }
                    return parts.join(" · ")
                  }
                  color: root.popupDim
                  font.family: Style.font.family
                  font.pixelSize: Style.font.bodySmall
                }
              }

              Button {
                visible: !!modelData.connected
                text: (root.currentMode === "iface-" + modelData.device || root.currentMode === "iface:" + modelData.device)
                  ? strings.t("iface.pinned")
                  : strings.t("iface.pin")
                selected: root.currentMode === "iface-" + modelData.device || root.currentMode === "iface:" + modelData.device
                bordered: true
                foreground: root.popupText
                onClicked: root.setMode("iface-" + modelData.device)
              }
            }
          }
        }
      }

      // Saved Wi-Fi Networks (switchable even when Ethernet is connected)
      Column {
        width: parent.width
        spacing: Style.space(6)

        Text {
          textFormat: Text.PlainText
          text: strings.t("wifi.section")
          color: root.popupDim
          font.family: Style.font.family
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          visible: root.knownWifi.length === 0
          textFormat: Text.PlainText
          text: strings.t("wifi.empty")
          color: root.popupDim
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
        }

        Repeater {
          model: root.knownWifi

          delegate: Rectangle {
            required property var modelData
            width: column.width
            implicitHeight: wifiRow.implicitHeight + Style.space(12)
            radius: Style.cornerRadius
            color: modelData.active ? Qt.alpha(root.accentColor, 0.10) : root.popupSurface
            border.color: modelData.active ? root.accentColor : root.popupBorder
            border.width: 1

            RowLayout {
              id: wifiRow
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              anchors.margins: Style.space(8)
              spacing: Style.space(8)

              Text {
                textFormat: Text.PlainText
                text: modelData.active ? "󰤨" : "󰤢"
                color: modelData.active ? root.popupText : root.popupDim
                font.family: Style.font.family
                font.pixelSize: Style.font.body
              }

              Text {
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: modelData.name + (modelData.active && modelData.device !== "" ? " (" + modelData.device + ")" : "")
                color: root.popupText
                font.family: Style.font.family
                font.pixelSize: Style.font.body
                font.bold: modelData.active
              }

              Button {
                text: modelData.active ? strings.t("wifi.disconnect") : strings.t("wifi.connect")
                selected: modelData.active
                bordered: true
                foreground: root.popupText
                onClicked: modelData.active ? root.disconnectWifi(modelData.uuid) : root.connectWifi(modelData.uuid)
              }
            }
          }
        }
      }

      // Backend / Error Notice
      Text {
        visible: !root.backendInstalled || root.statusError !== ""
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        text: root.statusError !== "" ? root.statusError : strings.t("backend.missing")
        color: Commons.Color.urgent
        font.family: Style.font.family
        font.pixelSize: Style.font.bodySmall
      }
    }
    }
  }
}
