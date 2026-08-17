// Pure formatting and row shaping for the Vercel panel.

function stringValue(value) { return String(value === undefined || value === null ? "" : value) }

function deploymentState(item) {
  return stringValue(item.readyState || item.state || item.status || "UNKNOWN").toUpperCase()
}

function isFailed(item) {
  var state = deploymentState(item)
  return state === "ERROR" || state === "CANCELED" || state === "FAILED"
}

function isBuilding(item) {
  var state = deploymentState(item)
  return state === "BUILDING" || state === "QUEUED" || state === "INITIALIZING"
}

function isTerminal(item) {
  var state = deploymentState(item)
  return state === "READY" || state === "ERROR" || state === "FAILED" || state === "CANCELED"
}

function activeCount(deployments) {
  var count = 0
  for (var i = 0; i < deployments.length; i++) if (isBuilding(deployments[i])) count++
  return count
}

function stateSnapshot(deployments) {
  var snapshot = {}
  for (var i = 0; i < deployments.length; i++) {
    var item = deployments[i]
    var id = stringValue(item.uid || item.id)
    if (id) snapshot[id] = { state: deploymentState(item), name: stringValue(item.name || "deployment") }
  }
  return snapshot
}

function completedTransitions(previous, deployments) {
  var transitions = []
  for (var i = 0; i < deployments.length; i++) {
    var item = deployments[i]
    var id = stringValue(item.uid || item.id)
    var before = previous ? previous[id] : null
    if (!before || !isBuilding({ readyState: before.state }) || !isTerminal(item)) continue
    var after = deploymentState(item)
    if (after !== before.state) transitions.push({ id: id, name: stringValue(item.name || before.name), state: after })
  }
  return transitions
}

function timestamp(item) {
  return Number(item.createdAt || item.created || item.ready || 0) || 0
}

function relativeTime(thenMs, nowMs) {
  var then = Number(thenMs)
  if (!isFinite(then) || then <= 0) return ""
  var delta = Math.max(0, Number(nowMs) - then)
  var minutes = Math.floor(delta / 60000)
  if (minutes < 1) return "now"
  if (minutes < 60) return minutes + "m"
  var hours = Math.floor(minutes / 60)
  if (hours < 24) return hours + "h"
  var days = Math.floor(hours / 24)
  if (days < 30) return days + "d"
  return Math.floor(days / 30) + "mo"
}

function projectLiveHost(project) {
  var targets = project && project.targets ? project.targets : {}
  var production = targets.production || {}
  var alias = production.alias
  if (Array.isArray(alias) && alias.length) return stringValue(alias[0])
  if (typeof alias === "string") return alias
  if (Array.isArray(project.alias) && project.alias.length) return stringValue(project.alias[0])
  return ""
}

function projectRows(projects) {
  var rows = []
  for (var i = 0; i < projects.length; i++) {
    var p = projects[i]
    var latest = Array.isArray(p.latestDeployments) && p.latestDeployments.length ? p.latestDeployments[0] : null
    var host = projectLiveHost(p)
    rows.push({
      kind: "project",
      id: stringValue(p.id),
      name: stringValue(p.name),
      detail: latest ? deploymentState(latest).toLowerCase() + "  ·  " + stringValue(p.framework || "project") : stringValue(p.framework || "project"),
      liveUrl: host ? "https://" + host.replace(/^https?:\/\//, "") : "",
      liveHost: host,
      faviconUrl: host ? "https://favicon.im/" + encodeURIComponent(host.replace(/^https?:\/\//, "")) : "",
      alarming: latest ? isFailed(latest) : false,
      whenMs: Number(p.updatedAt || p.createdAt || 0)
    })
  }
  rows.sort(function(a, b) { return b.whenMs - a.whenMs })
  return rows
}

function firstLine(value) {
  return stringValue(value).split("\n")[0].trim()
}

function deploymentRows(deployments) {
  var rows = []
  for (var i = 0; i < deployments.length; i++) {
    var d = deployments[i]
    var state = deploymentState(d)
    var meta = d.meta || {}
    rows.push({
      kind: "deployment",
      id: stringValue(d.uid || d.id),
      projectId: stringValue(d.projectId),
      projectName: stringValue(d.name || "deployment"),
      name: stringValue(d.name || "deployment"),
      detail: state.toLowerCase() + (meta.githubCommitRef ? "  ·  " + meta.githubCommitRef : ""),
      state: state,
      branch: stringValue(meta.githubCommitRef),
      commitMessage: firstLine(meta.githubCommitMessage),
      commitSha: stringValue(meta.githubCommitSha).slice(0, 7),
      commitAuthor: stringValue(meta.githubCommitAuthorName || meta.githubCommitAuthorLogin),
      environment: stringValue(d.target || (d.customEnvironment && d.customEnvironment.name) || "preview"),
      errorDetail: firstLine(d.errorMessage || d.errorCode),
      creator: d.creator ? stringValue(d.creator.username || d.creator.email) : "",
      liveUrl: d.url ? "https://" + stringValue(d.url).replace(/^https?:\/\//, "") : "",
      liveHost: stringValue(d.url),
      dashboardUrl: stringValue(d.inspectorUrl),
      alarming: isFailed(d),
      building: isBuilding(d),
      whenMs: timestamp(d)
    })
  }
  rows.sort(function(a, b) { return b.whenMs - a.whenMs })
  return rows
}

function formatEnvironment(value) {
  return value === "production" ? "prod" : value
}

function overviewDeploymentRows(deployments) {
  var rows = deploymentRows(deployments)
  for (var i = 0; i < rows.length; i++) {
    var row = rows[i]
    var environment = formatEnvironment(row.environment)
    row.name = row.commitMessage || row.projectName
    var details = []
    if (row.commitMessage) details.push(row.projectName)
    details.push(row.state.toLowerCase(), environment)
    if (row.branch) details.push(row.branch)
    if (row.commitSha) details.push(row.commitSha)
    if (row.alarming && row.errorDetail) details.push(row.errorDetail)
    row.detail = details.join("  ·  ")
  }
  return rows
}

function projectDeploymentRows(deployments) {
  var rows = deploymentRows(deployments)
  for (var i = 0; i < rows.length; i++) {
    var row = rows[i]
    var environment = formatEnvironment(row.environment)
    row.name = row.commitMessage || (environment.charAt(0).toUpperCase() + environment.slice(1) + " deployment")
    var details = [row.state.toLowerCase(), environment]
    if (row.branch) details.push(row.branch)
    if (row.commitSha) details.push(row.commitSha)
    if (row.alarming && row.errorDetail) details.push(row.errorDetail)
    row.detail = details.join("  ·  ")
  }
  return rows
}

function deploymentSummary(deployments) {
  var ready = 0, failed = 0, active = 0
  for (var i = 0; i < deployments.length; i++) {
    if (isFailed(deployments[i])) failed++
    else if (isBuilding(deployments[i])) active++
    else if (deploymentState(deployments[i]) === "READY") ready++
  }
  var parts = [deployments.length + " recent"]
  if (active) parts.push(active + " running")
  if (ready) parts.push(ready + " ready")
  if (failed) parts.push(failed + " failed")
  return parts.join("  ·  ")
}

function failedCount(deployments, acknowledged) {
  var count = 0
  for (var i = 0; i < deployments.length; i++) {
    var id = stringValue(deployments[i].uid || deployments[i].id)
    if (isFailed(deployments[i]) && !(acknowledged && acknowledged[id] === true)) count++
  }
  return count
}

function projectDeploymentCount(deployments, projectId) {
  var count = 0
  for (var i = 0; i < deployments.length; i++)
    if (stringValue(deployments[i].projectId) === stringValue(projectId)) count++
  return count
}

function matches(row, filter) {
  var needle = stringValue(filter).toLowerCase()
  if (!needle) return true
  return stringValue(row.name).toLowerCase().indexOf(needle) >= 0
    || stringValue(row.detail).toLowerCase().indexOf(needle) >= 0
    || stringValue(row.creator).toLowerCase().indexOf(needle) >= 0
}

function filterRows(rows, filter) {
  if (!filter) return rows
  var out = []
  for (var i = 0; i < rows.length; i++) if (matches(rows[i], filter)) out.push(rows[i])
  return out
}

function withSection(rows, title) {
  var out = []
  for (var i = 0; i < rows.length; i++) {
    var copy = {}
    for (var key in rows[i]) copy[key] = rows[i][key]
    copy.sectionTitle = i === 0 ? title : ""
    out.push(copy)
  }
  return out
}

function buildRows(projects, deployments, route, filter, selectedProjectId, selectedProjectDeployments, acknowledged) {
  var projectList = projectRows(projects)
  var deploymentList = deploymentRows(deployments)
  var overviewDeployments = overviewDeploymentRows(deployments)

  if (filter) {
    return withSection(filterRows(projectList.concat(deploymentList), filter), "SEARCH")
  }
  if (route === "projects") return withSection(projectList, "PROJECTS")
  if (route === "deployments") return withSection(deploymentList, "DEPLOYMENTS")
  if (route === "project") {
    var projectDeployments = projectDeploymentRows(selectedProjectDeployments || [])
    if (!projectDeployments.length)
      return withSection([{ kind: "empty", name: "No recent deployments", detail: "", selectable: false }], "DEPLOYMENTS")
    return withSection(projectDeployments, "DEPLOYMENTS")
  }

  var failed = []
  for (var i = 0; i < overviewDeployments.length; i++)
    if (overviewDeployments[i].alarming && !(acknowledged && acknowledged[overviewDeployments[i].id] === true)) failed.push(overviewDeployments[i])
  var rows = withSection(failed.slice(0, 5), "NEEDS ATTENTION")
  rows = rows.concat(withSection(projectList.slice(0, 5), "RECENT PROJECTS"))
  rows = rows.concat(withSection(overviewDeployments.slice(0, 8), "RECENT DEPLOYMENTS"))
  return rows
}
