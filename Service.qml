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
  readonly property string xdgState: Quickshell.env("XDG_STATE_HOME") || home + "/.local/state"
  readonly property string authPath: xdgData + "/com.vercel.cli/auth.json"
  readonly property string cliConfigPath: xdgData + "/com.vercel.cli/config.json"
  readonly property string attentionStatePath: xdgState + "/omarchy/vercel.json"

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
  property var projectDeployments: []
  property string selectedProjectId: ""
  property bool projectDeploymentsLoading: false
  property var previousDeploymentStates: ({})
  property var acknowledgedFailures: ({})
  property bool attentionStateLoaded: false
  property bool deploymentBaselineReady: false
  property bool refreshing: false
  property double lastRefreshMs: 0
  property string lastError: ""
  property string actionStatus: ""

  readonly property int refreshIntervalSec: intSetting("refreshIntervalSec", 60, 15, 3600)
  readonly property int activeRefreshIntervalSec: intSetting("activeRefreshIntervalSec", 8, 5, 60)
  readonly property int deploymentRowLimit: intSetting("deploymentRows", 20, 5, 100)
  readonly property bool notificationsEnabled: boolSetting("notifications", true)
  readonly property string badgeMode: enumSetting("badge", "Dot", ["Dot", "Highlight", "None"])
  readonly property int failedDeploys: Model.failedCount(deployments, acknowledgedFailures)
  // "None" whenever nothing needs attention, so the icon paints normally.
  readonly property string attentionBadge: failedDeploys > 0 ? badgeMode : "None"
  readonly property int activeDeployments: Model.activeCount(deployments)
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

  function enumSetting(name, fallback, allowed) {
    var value = String(setting(name, fallback)).trim().toLowerCase()
    for (var i = 0; i < allowed.length; i++)
      if (allowed[i].toLowerCase() === value) return allowed[i]
    return fallback
  }

  function boolSetting(name, fallback) {
    var value = setting(name, fallback)
    if (typeof value === "string") return value.toLowerCase() === "true"
    return value === true
  }

  function loadAttentionState(raw) {
    if (attentionStateLoaded) return
    var ids = []
    try {
      var parsed = JSON.parse(String(raw || "{}"))
      ids = parsed && Array.isArray(parsed.acknowledgedFailures) ? parsed.acknowledgedFailures : []
    } catch (e) {
      ids = []
    }
    var next = {}
    for (var i = 0; i < ids.length; i++) next[String(ids[i])] = true
    acknowledgedFailures = next
    attentionStateLoaded = true
  }

  function saveAttentionState() {
    var ids = Object.keys(acknowledgedFailures)
    attentionFile.setText(JSON.stringify({ version: 1, acknowledgedFailures: ids }, null, 2) + "\n")
  }

  function clearAttention() {
    var next = {}
    for (var key in acknowledgedFailures) next[key] = acknowledgedFailures[key]
    var cleared = 0
    for (var i = 0; i < deployments.length; i++) {
      var deployment = deployments[i]
      var id = String(deployment.uid || deployment.id || "")
      if (id && Model.isFailed(deployment) && next[id] !== true) {
        next[id] = true
        cleared++
      }
    }
    acknowledgedFailures = next
    saveAttentionState()
    flashStatus(cleared > 0 ? "Cleared " + cleared + " attention item" + (cleared === 1 ? "" : "s") : "Nothing needs attention")
  }

  FileView {
    id: attentionFile
    path: root.attentionStatePath
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadAttentionState(text())
    onLoadFailed: root.loadAttentionState("")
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
  Request { id: projectDeploymentsRequest }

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
      var nextDeployments = Api.deploymentsFrom(data)
      if (root.deploymentBaselineReady && root.notificationsEnabled) {
        var transitions = Model.completedTransitions(root.previousDeploymentStates, nextDeployments)
        for (var i = 0; i < transitions.length; i++) root.notifyDeployment(transitions[i])
      }
      root.previousDeploymentStates = Model.stateSnapshot(nextDeployments)
      root.deploymentBaselineReady = true
      root.deployments = nextDeployments
    }))

    if (selectedProjectId) loadProjectDeployments(selectedProjectId)
  }

  function loadProjectDeployments(projectId) {
    var id = String(projectId || "")
    if (!/^prj_[A-Za-z0-9_-]+$/.test(id) || !token || projectDeploymentsRequest.running) return
    selectedProjectId = id
    projectDeployments = []
    projectDeploymentsLoading = true
    projectDeploymentsRequest.send(token, Api.projectDeploymentsUrl(teamId, id, deploymentRowLimit), function(exitCode, text, errorText) {
      root.projectDeploymentsLoading = false
      if (exitCode !== 0) {
        root.flashStatus("Project deployments: " + (errorText || "curl exited " + exitCode))
        return
      }
      var response = Api.parseResponse(text)
      if (!response.ok) {
        root.flashStatus("Project deployments: " + response.error)
        return
      }
      root.projectDeployments = Api.deploymentsFrom(response.data)
    })
  }

  function clearSelectedProject() {
    selectedProjectId = ""
    projectDeployments = []
    projectDeploymentsLoading = false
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

  function notifyDeployment(transition) {
    var state = String(transition.state || "")
    var title = state === "READY" ? "Vercel deployment ready" : "Vercel deployment " + state.toLowerCase()
    Quickshell.execDetached(["omarchy-notification-send", title, String(transition.name || "deployment")])
  }

  function safeDeploymentId(deploymentId) {
    var id = String(deploymentId || "")
    return /^dpl_[A-Za-z0-9_-]+$/.test(id) ? id : ""
  }

  function runDeploymentCommand(deploymentId, action, suffix) {
    var id = safeDeploymentId(deploymentId)
    if (!id) { flashStatus("Invalid deployment ID"); return false }
    var allowed = { inspect: true, redeploy: true, logs: true }
    if (!allowed[action]) return false
    // The presentation terminal is launched through uwsm with a minimal PATH,
    // so package-manager bins available in the interactive shell are absent.
    // Add the standard user-level locations before invoking the CLI.
    var pathPrefix = 'export PATH="$HOME/.local/share/pnpm:$HOME/.local/share/mise/shims:$HOME/.local/bin:$HOME/.bun/bin:$PATH"; '
    Quickshell.execDetached([
      "omarchy-launch-floating-terminal-with-presentation",
      pathPrefix + "vercel " + action + " " + id + String(suffix || "")
    ])
    return true
  }

  function inspectDeployment(deploymentId) {
    if (runDeploymentCommand(deploymentId, "inspect", "")) flashStatus("Opening deployment details")
  }

  function showBuildLogs(deploymentId) {
    if (runDeploymentCommand(deploymentId, "inspect", " --logs")) flashStatus("Opening build logs")
  }

  function followRuntimeLogs(deploymentId) {
    if (runDeploymentCommand(deploymentId, "logs", " --follow")) flashStatus("Following runtime logs")
  }

  function redeploy(deploymentId) {
    if (runDeploymentCommand(deploymentId, "redeploy", "")) flashStatus("Opening redeploy in a terminal")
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
    interval: (root.activeDeployments > 0 ? root.activeRefreshIntervalSec : root.refreshIntervalSec) * 1000
    repeat: true
    running: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }
}
