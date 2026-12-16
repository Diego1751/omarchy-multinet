// Pure helper functions for formatting and neutralizing multi-network state in QML.

function safePlainText(value) {
  return String(value === undefined || value === null ? "" : value)
    .replace(/[\r\n\t]+/g, " ")
    .replace(/[<>]/g, "")
    .trim()
}

function parseStatusJson(raw) {
  try {
    var obj = JSON.parse(String(raw || ""))
    if (!obj || typeof obj !== "object") return null
    if (!Array.isArray(obj.interfaces)) obj.interfaces = []
    if (!Array.isArray(obj.nexthops)) obj.nexthops = []
    return obj
  } catch (e) {
    return null
  }
}

function parseKnownWifiJson(raw) {
  try {
    var arr = JSON.parse(String(raw || ""))
    if (!Array.isArray(arr)) return []
    var out = []
    var limit = Math.min(arr.length, 16)
    for (var i = 0; i < limit; i++) {
      var item = arr[i]
      if (!item || typeof item !== "object") continue
      var uuid = String(item.uuid || "").trim()
      if (!/^[0-9a-fA-F-]{8,64}$/.test(uuid)) continue
      var label = safePlainText(item.ssid || item.name)
      if (label === "") continue
      out.push({
        name: label.slice(0, 64),
        uuid: uuid,
        device: safePlainText(item.device).slice(0, 32),
        active: item.active === true
      })
    }
    return out
  } catch (e) {
    return []
  }
}

function interfaceGlyph(iface) {
  if (!iface) return "󰤮"
  if (iface.type === "ethernet") {
    return iface.connected ? (iface.healthy !== false ? "󰈀" : "󰈂") : "󰈂"
  }
  if (!iface.connected) return "󰤮"
  if (iface.healthy === false) return "󰤩"
  var sig = Number(iface.signal)
  if (!isFinite(sig) || sig < 0) return "󰤨"
  if (sig >= 60) return "󰤨"
  if (sig >= 50) return "󰤥"
  if (sig >= 40) return "󰤢"
  if (sig >= 15) return "󰤟"
  return "󰤯"
}

function modeShortTag(status, strings) {
  if (!status || !status.interfaces || status.interfaces.length === 0) return strings.t("bar.offline")
  var connectedCount = 0
  for (var i = 0; i < status.interfaces.length; i++) {
    if (status.interfaces[i].connected) connectedCount++
  }
  if (connectedCount === 0) return strings.t("bar.offline")
  var mode = String(status.mode || "auto")
  if (mode === "link1") return strings.t("bar.link1")
  if (mode === "link2") return strings.t("bar.link2")
  if (mode.indexOf("iface-") === 0 || mode.indexOf("iface:") === 0) {
    return safePlainText(mode.slice(6)).toUpperCase()
  }
  if (mode.indexOf("net:") === 0) {
    return safePlainText(mode.slice(4)).toUpperCase().slice(0, 8)
  }
  return strings.t("bar.auto")
}

function barLabel(status, showLabel, strings) {
  var icons = []
  var ifaces = status && Array.isArray(status.interfaces) ? status.interfaces : []
  for (var i = 0; i < ifaces.length; i++) {
    var item = ifaces[i]
    if (item.connected || item.type === "wifi") {
      icons.push(interfaceGlyph(item))
    }
  }
  if (icons.length === 0) icons.push("󰤮")
  var glyphPart = icons.join(" ")
  if (!showLabel) return glyphPart
  return glyphPart + " " + modeShortTag(status, strings)
}

function modeTitle(status, strings) {
  if (!status) return strings.t("subtitle.offline")
  var mode = String(status.mode || "auto")
  if (mode === "auto") return strings.t("subtitle.auto")
  if (mode === "link1") return strings.t("subtitle.link1")
  if (mode === "link2") return strings.t("subtitle.link2")
  if (mode.indexOf("iface-") === 0 || mode.indexOf("iface:") === 0) {
    return strings.t("subtitle.custom") + " (" + safePlainText(mode.slice(6)) + ")"
  }
  if (mode.indexOf("net:") === 0) {
    return safePlainText(mode.slice(4))
  }
  return safePlainText(mode)
}

function defaultRouteSummary(status, fmt) {
  if (!status) return "--"
  var nh = Array.isArray(status.nexthops) ? status.nexthops : []
  var ifaces = Array.isArray(status.interfaces) ? status.interfaces : []
  var byDev = {}
  for (var i = 0; i < ifaces.length; i++) byDev[ifaces[i].device] = ifaces[i]

  if (nh.length > 1) {
    var parts = []
    for (var j = 0; j < nh.length; j++) {
      var dev = safePlainText(nh[j].dev)
      var info = byDev[dev]
      var label = info ? safePlainText(info.isp_label || dev) : dev
      var pct = info && info.share_pct > 0 ? " " + fmt(info.share_pct, 0) + "%" : ""
      parts.push(label + " (" + dev + pct + ")")
    }
    return "ECMP: " + parts.join(" + ")
  }
  var pdev = safePlainText(status.primary_route_dev || (nh[0] ? nh[0].dev : ""))
  if (!pdev) return "--"
  var pinfo = byDev[pdev]
  return pinfo ? safePlainText(pinfo.isp_label) + " (" + pdev + ")" : pdev
}

function tooltipSummary(status, strings, fmt) {
  if (!status) return strings.t("title")
  var lines = [
    strings.t("tooltip.header").replace("%1", modeTitle(status, strings)),
    strings.t("tooltip.route").replace("%1", defaultRouteSummary(status, fmt))
  ]
  if (status.nft_udp_pin_active && status.lowlat_device) {
    var pinText = safePlainText(status.lowlat_isp || status.lowlat_device) + " (" + safePlainText(status.lowlat_device) + ")"
    lines.push(strings.t("tooltip.udp").replace("%1", pinText))
  }
  var ifaces = Array.isArray(status.interfaces) ? status.interfaces : []
  for (var i = 0; i < ifaces.length; i++) {
    var it = ifaces[i]
    if (!it.connected && it.state === "unavailable") continue
    var lat = it.avg_ms !== null && it.avg_ms !== undefined ? fmt(it.avg_ms, 1) + " ms" : "--"
    var tag = it.degraded ? " [DEGRADED]" : ""
    var detail = safePlainText(it.ssid || it.connection || it.state)
    lines.push(safePlainText(it.device) + " · " + safePlainText(it.isp_label) + " · " + lat + tag + " (" + detail + ")")
  }
  return lines.join("\n")
}
