// Pure Vercel request and response helpers. Secrets are passed to curl through
// stdin as config, never through argv where /proc/<pid>/cmdline can expose them.

var API = "https://api.vercel.com"
var DASH = "https://vercel.com"

function parseJson(text, fallback) {
  try { return JSON.parse(String(text || "")) } catch (e) { return fallback }
}

function parseAuth(text) {
  var value = parseJson(text, {})
  return String(value && value.token || "")
}

function parseConfig(text) {
  var value = parseJson(text, {})
  return String(value && value.currentTeam || "")
}

function curlConfig(token, url) {
  return [
    "silent",
    "show-error",
    "max-time = 25",
    'header = "Authorization: Bearer ' + String(token || "") + '"',
    'header = "Accept: application/json"',
    'url = "' + url + '"'
  ].join("\n") + "\n"
}

function parseResponse(text) {
  var raw = String(text || "").trim()
  if (!raw) return { ok: false, data: null, error: "empty response" }
  var value = parseJson(raw, null)
  if (!value) return { ok: false, data: null, error: "unparseable response" }
  if (value.error) {
    var message = typeof value.error === "string" ? value.error : (value.error.message || value.error.code)
    return { ok: false, data: value, error: String(message || "request failed") }
  }
  return { ok: true, data: value, error: "" }
}

function teamQuery(teamId) {
  var id = String(teamId || "")
  return id && id !== "personal" ? "?teamId=" + encodeURIComponent(id) : ""
}

function appendQuery(url, teamId) {
  var id = String(teamId || "")
  if (!id || id === "personal") return url
  return url + (url.indexOf("?") >= 0 ? "&" : "?") + "teamId=" + encodeURIComponent(id)
}

function accountUrl(teamId) {
  var id = String(teamId || "")
  return id && id !== "personal" ? API + "/v2/teams/" + encodeURIComponent(id) : API + "/v2/user"
}

function projectsUrl(teamId) {
  return appendQuery(API + "/v10/projects?limit=100", teamId)
}

function deploymentsUrl(teamId, limit) {
  return appendQuery(API + "/v7/deployments?limit=" + Math.max(5, Number(limit) || 20), teamId)
}

function projectDeploymentsUrl(teamId, projectId, limit) {
  var url = API + "/v7/deployments?limit=" + Math.max(5, Number(limit) || 20)
    + "&projectId=" + encodeURIComponent(String(projectId || ""))
  return appendQuery(url, teamId)
}

function projectsFrom(data) {
  if (Array.isArray(data)) return data
  return data && Array.isArray(data.projects) ? data.projects : []
}

function deploymentsFrom(data) {
  return data && Array.isArray(data.deployments) ? data.deployments : (Array.isArray(data) ? data : [])
}

function accountName(data) {
  if (!data) return "Vercel"
  var source = data.team || data.user || data
  return String(source.name || source.username || source.slug || source.email || "Vercel")
}

function dashboardRoot(teamId, accountSlug) {
  var slug = String(accountSlug || "")
  if (slug) return DASH + "/" + encodeURIComponent(slug)
  return DASH + "/dashboard"
}

function projectDashboard(teamId, accountSlug, name) {
  return dashboardRoot(teamId, accountSlug) + "/" + encodeURIComponent(String(name || ""))
}

function deploymentUrl(item) {
  var url = String(item && item.url || "")
  return url ? "https://" + url.replace(/^https?:\/\//, "") : ""
}

