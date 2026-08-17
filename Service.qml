import QtQuick
import Quickshell
import Quickshell.Io
import "Api.js" as Api
import "Model.js" as Model

// Credentials, network requests, and actions for the Vercel widget.
Item {
  id: root
  visible: false

  property var settings: ({})

  readonly property string home: Quickshell.env("HOME")
  readonly property string xdgData: Quickshell.env("XDG_DATA_HOME") || home + "/.local/share"
  readonly property string authPath: xdgData + "/com.vercel.cli/auth.json"
  readonly property string cliConfigPath: xdgData + "/com.vercel.cli/config.json"

  property string token: ""
  property string cliCurrentTeam: ""
  property bool authLoaded: false
  property bool configLoaded: false

  readonly property string teamId: {
    var configured = String(setting("teamId", "") || "").trim()
    return configured || cliCurrentTeam || "personal"
  }

  property string accountName: ""
  property string accountSlug: ""
  property var projects: []
  property var deployments: []
  property bool refreshing: false
  property double lastRefreshMs: 0
  property string lastError: ""
  property string actionStatus: ""

  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 60, 15, 3600)
  readonly property int deploymentRowLimit: intSetting("deploymentRows", 20, 5, 100)
  readonly property int failedDeploys: Model.failedCount(deployments)
  readonly property bool loggedIn: token !== ""
  readonly property bool busy: refreshing

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function intSetting(name, fallback, min, max) {
    var number = parseInt(String(setting(name, fallback)), 10)
    if (!isFinite(number)) number = fallback
    return Math.max(min, Math.min(max, number))
  }

  FileView {
    id: authFile
    path: root.authPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.authLoaded = true
      root.token = Api.parseAuth(text())
      if (root.token) Qt.callLater(root.refresh)
    }
    onLoadFailed: {
      root.authLoaded = true
      root.token = ""
      root.lastError = "Vercel CLI is not logged in — run `vercel login`"
    }
  }

  FileView {
    id: cliConfigFile
    path: root.cliConfigPath
    watchChanges: true
    printErrors: false
    onFileChanged: reload()
    onLoaded: {
      root.configLoaded = true
      root.cliCurrentTeam = Api.parseConfig(text())
      if (root.token) Qt.callLater(root.refresh)
    }
    onLoadFailed: root.configLoaded = true
  }

  component Request: Process {
    id: request
    property string configText: ""
    property var handler: null

    command: ["curl", "-K", "-"]
    stdinEnabled: true
    stdout: StdioCollector { id: requestOut; waitForEnd: true }
    stderr: StdioCollector { id: requestErr; waitForEnd: true }

    function send(token, url, callback) {
      if (request.running || !token) return false
      request.configText = Api.curlConfig(token, url)
      request.handler = callback
      request.stdinEnabled = true
      request.running = true
      return true
    }

    onStarted: {
      write(configText)
      configText = ""
      stdinEnabled = false
    }

    onExited: function(exitCode) {
      var callback = request.handler
      request.handler = null
      if (callback) callback(exitCode, String(requestOut.text || ""), String(requestErr.text || "").trim())
    }
  }

  Request { id: accountRequest }
  Request { id: projectsRequest }
  Request { id: deploymentsRequest }

  property int pending: 0

  function finishRequest() {
    pending = Math.max(0, pending - 1)
    if (pending === 0) {
      refreshing = false
      lastRefreshMs = Date.now()
    }
  }

  function handleVercel(label, assign) {
    return function(exitCode, text, errorText) {
      if (exitCode !== 0) {
        root.lastError = label + ": " + (errorText || "curl exited " + exitCode)
        root.finishRequest()
        return
      }
      var response = Api.parseResponse(text)
      if (!response.ok) root.lastError = label + ": " + response.error
      else assign(response.data)
      root.finishRequest()
    }
  }

  function refresh() {
    if (refreshing || !token) return
    refreshing = true
    lastError = ""
    pending = 3

    accountRequest.send(token, Api.accountUrl(teamId), handleVercel("account", function(data) {
      var source = data.team || data.user || data || {}
      root.accountName = Api.accountName(data)
      root.accountSlug = String(source.slug || source.username || "")
    }))

    projectsRequest.send(token, Api.projectsUrl(teamId), handleVercel("projects", function(data) {
      root.projects = Api.projectsFrom(data)
    }))

    deploymentsRequest.send(token, Api.deploymentsUrl(teamId, deploymentRowLimit), handleVercel("deployments", function(data) {
      root.deployments = Api.deploymentsFrom(data)
    }))
  }

  function openUrl(url) {
    if (url) Quickshell.execDetached(["omarchy-launch-browser", String(url)])
  }

  function openProject(projectName) {
    openUrl(Api.projectDashboard(teamId, accountSlug, projectName))
  }

  function openDeployment(deployment) {
    if (!deployment) return
    var url = deployment.liveUrl || ""
    if (url) openUrl(url)
  }

  function redeploy(deploymentId) {
    if (!deploymentId) return
    Quickshell.execDetached([
      "omarchy-launch-floating-terminal-with-presentation",
      "vercel redeploy " + String(deploymentId).replace(/[^A-Za-z0-9_-]/g, "")
    ])
    flashStatus("Opening redeploy in a terminal")
  }

  function copy(value, label) {
    var text = String(value || "")
    if (!text) return
    clipboard.payload = text
    clipboard.stdinEnabled = true
    clipboard.running = true
    flashStatus("Copied " + (label || "value"))
  }

  Process {
    id: clipboard
    property string payload: ""
    command: ["wl-copy"]
    stdinEnabled: true
    onStarted: {
      write(payload)
      payload = ""
      stdinEnabled = false
    }
  }

  function flashStatus(message) {
    actionStatus = String(message || "")
    statusTimer.restart()
  }

  Timer { id: statusTimer; interval: 2600; onTriggered: root.actionStatus = "" }

  Timer {
    interval: root.refreshIntervalSec * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }
}
