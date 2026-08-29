import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Api.js" as Api
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.wesleycole.vercel"
  ipcTarget: "io.github.wesleycole.vercel"
  manageIpc: false

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property color hoverFill: bar ? Style.hoverFillFor(bar.foreground, Color.accent) : "transparent"
  readonly property color selectedFill: bar ? Style.selectedFillFor(bar.foreground, Color.accent) : "transparent"
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family

  property string route: ""
  property string filter: ""
  property bool filtering: false
  property bool cursorActive: false
  property int cursorIndex: 0
  property var selectedProject: null
  property string parentRoute: ""
  property int parentCursor: 0
  property var pendingRedeploy: null
  property double nowMs: Date.now()

  readonly property var rows: Model.buildRows(
    vercel.projects, vercel.deployments, route, filter,
    selectedProject ? selectedProject.id : "", vercel.projectDeployments,
    vercel.acknowledgedFailures)
  readonly property var currentRow: rows.length && cursorIndex >= 0 && cursorIndex < rows.length ? rows[cursorIndex] : null
  readonly property bool showProjectIdentity: route === "project" && selectedProject !== null && !filtering && filter === ""

  readonly property string heroTitle: {
    if (filtering || filter) return "Search"
    if (route === "projects") return "Projects"
    if (route === "deployments") return "Deployments"
    if (route === "project" && selectedProject) return selectedProject.name
    return vercel.accountName || "Vercel"
  }

  readonly property string heroMeta: {
    if (!vercel.authLoaded) return "Reading Vercel CLI credentials"
    if (!vercel.loggedIn) return "Not logged in — run vercel login"
    if (vercel.lastError) return vercel.lastError
    if (filtering || filter) return rows.length + " matching  ·  esc to leave search"
    if (route === "project") {
      if (vercel.projectDeploymentsLoading) return "Loading deployments…"
      return Model.deploymentSummary(vercel.projectDeployments) + "  ·  h or esc to projects"
    }
    if (route) return rows.length + " items  ·  h or esc to overview"
    return vercel.projects.length + " projects  ·  " + vercel.deployments.length + " recent deployments"
  }

  readonly property string heroDetail: vercel.busy ? "SYNC" : (vercel.failedDeploys ? vercel.failedDeploys + " FAILED" : "")

  function clampCursor() {
    if (!rows.length) { cursorIndex = 0; return }
    cursorIndex = Math.max(0, Math.min(cursorIndex, rows.length - 1))
  }

  function moveCursor(dy) {
    cursorActive = true
    if (rows.length) cursorIndex = Math.max(0, Math.min(rows.length - 1, cursorIndex + (dy > 0 ? 1 : -1)))
  }

  function setRoute(next) {
    route = next
    if (next !== "project") { selectedProject = null; vercel.clearSelectedProject() }
    filter = ""
    filtering = false
    filterField.text = ""
    cursorIndex = 0
    cursorActive = true
  }

  function enterProject(row) {
    if (!row || row.kind !== "project") return
    parentRoute = route
    parentCursor = cursorIndex
    selectedProject = { id: row.id, name: row.name, faviconUrl: String(row.faviconUrl || "") }
    vercel.loadProjectDeployments(row.id)
    route = "project"
    filter = ""
    filtering = false
    filterField.text = ""
    cursorIndex = 0
    cursorActive = true
  }

  function goBack() {
    if (filtering || filter) {
      filtering = false
      filter = ""
      filterField.text = ""
      cursorIndex = 0
      keyCatcher.forceActiveFocus()
      return true
    }
    if (route === "project") {
      route = parentRoute
      selectedProject = null
      vercel.clearSelectedProject()
      cursorIndex = parentCursor
      clampCursor()
      return true
    }
    if (route) { setRoute(""); return true }
    return false
  }

  function activate(row) {
    if (!row || row.kind === "empty") return
    if (row.kind === "project") { enterProject(row); return }
    vercel.openDeployment(row)
    close()
  }

  function openLive(row) {
    if (!row || !row.liveUrl) { vercel.flashStatus("No live URL for this item"); return }
    vercel.openUrl(row.liveUrl)
    close()
  }

  function openDashboard(row) {
    if (!row || row.kind === "empty") return
    if (row.kind === "project") vercel.openProject(row.name)
    else if (row.dashboardUrl) vercel.openUrl(row.dashboardUrl)
    else vercel.flashStatus("No dashboard URL for this deployment")
    if (row.kind === "project" || row.dashboardUrl) close()
  }

  function deploymentAction(action) {
    var row = currentRow
    if (!row || row.kind !== "deployment") {
      vercel.flashStatus("Select a deployment first")
      return
    }
    if (action === "inspect") vercel.inspectDeployment(row.id)
    else if (action === "buildLogs") vercel.showBuildLogs(row.id)
    else if (action === "followLogs") vercel.followRuntimeLogs(row.id)
    close()
  }

  function requestRedeploy() {
    if (!currentRow || currentRow.kind !== "deployment") {
      vercel.flashStatus("Redeploy applies to a deployment")
      return
    }
    pendingRedeploy = currentRow
    confirm.message = "Redeploy " + currentRow.name + "?"
    confirm.confirmText = "Redeploy"
    confirm.selectedIndex = 0
    confirm.opened = true
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  onOpenedChanged: if (opened) {
    route = ""
    selectedProject = null
    vercel.clearSelectedProject()
    parentRoute = ""
    parentCursor = 0
    filter = ""
    filtering = false
    cursorIndex = 0
    cursorActive = false
    pendingRedeploy = null
    confirm.opened = false
    nowMs = Date.now()
    vercel.refresh()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }
  onRowsChanged: clampCursor()

  Timer {
    interval: 30000
    repeat: true
    running: root.opened
    onTriggered: root.nowMs = Date.now()
  }

  Service { id: vercel; settings: root.settings }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { vercel.refresh(); return "ok" }
    function status(): string {
      return vercel.loggedIn
        ? vercel.projects.length + " projects, " + vercel.failedDeploys + " failed deployments"
        : "not logged in"
    }
    function diagnose(): string {
      return JSON.stringify({
        loggedIn: vercel.loggedIn,
        teamId: vercel.teamId,
        account: vercel.accountName,
        projects: vercel.projects.length,
        deployments: vercel.deployments.length,
        failedDeployments: vercel.failedDeploys,
        activeDeployments: vercel.activeDeployments,
        notificationsEnabled: vercel.notificationsEnabled,
        badge: vercel.badgeMode,
        acknowledgedFailures: Object.keys(vercel.acknowledgedFailures).length,
        selectedProject: root.selectedProject ? root.selectedProject.name : "",
        projectDeployments: vercel.projectDeployments.length,
        projectDeploymentsLoading: vercel.projectDeploymentsLoading,
        lastError: vercel.lastError,
        route: root.route,
        rows: root.rows.length
      })
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: vercel.loggedIn
      ? "Vercel — " + (vercel.accountName || "account")
      : "Vercel — not logged in"
    iconComponent: Component {
      Item {
        VercelIcon {
          anchors.centerIn: parent
          iconSize: Style.space(12)
          color: root.barForeground
          badgeColor: root.urgent
          crossed: !vercel.loggedIn
          warning: vercel.attentionBadge === "Dot"
          highlight: vercel.attentionBadge === "Highlight"
          busy: vercel.busy
        }
      }
    }
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) vercel.refresh()
      else if (buttonCode === Qt.MiddleButton) vercel.openUrl(Api.dashboardRoot(vercel.teamId, vercel.accountSlug))
      else root.toggle()
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(460))
    contentHeight: panel.fittedContentHeight(Style.space(700))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.filtering || confirm.opened
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dx < 0) root.goBack()
        else root.moveCursor(dy)
      }
      onActivateRequested: if (root.cursorActive) root.activate(root.currentRow)
      onCloseRequested: if (!root.goBack()) root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) {
        if (text === "/") { root.filtering = true; Qt.callLater(function() { filterField.forceActiveFocus() }) }
        else if (text === "p") root.setRoute("projects")
        else if (text === "d") root.setRoute("deployments")
        else if (text === "r") vercel.refresh()
        else if (text === "C") vercel.clearAttention()
        else if (text === "o") root.openLive(root.currentRow)
        else if (text === "b") root.openDashboard(root.currentRow)
        else if (text === "i") root.deploymentAction("inspect")
        else if (text === "l") root.deploymentAction("buildLogs")
        else if (text === "f") root.deploymentAction("followLogs")
        else if (text === "c" && root.currentRow) vercel.copy(root.currentRow.liveUrl || root.currentRow.id, root.currentRow.name)
        else if (text === "R") root.requestRedeploy()
      }

      Column {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Style.space(10)

        PanelHero {
          width: parent.width
          title: root.heroTitle
          meta: root.heroMeta
          detail: root.heroDetail
          foreground: root.foreground
          fontFamily: root.fontFamily
          iconOpacity: vercel.loggedIn ? 1 : 0.45
          iconComponent: Component {
            Item {
              implicitWidth: Style.font.display
              implicitHeight: Style.font.display

              Image {
                id: projectHeroFavicon
                visible: root.showProjectIdentity && status === Image.Ready
                anchors.fill: parent
                source: root.showProjectIdentity && root.selectedProject
                  ? String(root.selectedProject.faviconUrl || "") : ""
                sourceSize.width: Math.round(width * 2)
                sourceSize.height: Math.round(height * 2)
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: true
                mipmap: true
              }

              VercelIcon {
                visible: !root.showProjectIdentity || projectHeroFavicon.status !== Image.Ready
                anchors.fill: parent
                iconSize: Style.font.display
                color: root.foreground
                badgeColor: root.urgent
                crossed: !vercel.loggedIn
                warning: vercel.attentionBadge === "Dot"
                highlight: vercel.attentionBadge === "Highlight"
                busy: vercel.busy
              }
            }
          }
        }

        Text {
          visible: vercel.actionStatus !== ""
          width: parent.width
          text: vercel.actionStatus
          color: root.dim
          font.family: root.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
        }

        TextField {
          id: filterField
          visible: root.filtering
          height: visible ? implicitHeight : 0
          width: parent.width
          placeholderText: "Search projects and deployments"
          foreground: root.foreground
          font.family: root.fontFamily
          onTextChanged: { root.filter = text; root.cursorIndex = 0; root.cursorActive = true }
          Keys.onPressed: function(event) {
            if (event.key === Qt.Key_Escape) { root.goBack(); event.accepted = true }
            else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up) {
              root.moveCursor(event.key === Qt.Key_Down ? 1 : -1)
              event.accepted = true
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              root.activate(root.currentRow)
              event.accepted = true
            }
          }
        }

      }

      Text {
        id: legend
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        text: root.route || root.filter
          ? "j/k move   h back   ⏎ open   o live   b dash   i inspect\n"
            + "l build logs   f follow logs   c copy   R redeploy"
          : "j/k move   p projects   d deployments   / search   r refresh   C clear alerts"
        color: root.dim
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
        wrapMode: Text.WordWrap
      }

      ListView {
        id: list
        anchors.top: header.bottom
        anchors.topMargin: Style.space(10)
        anchors.bottom: legend.top
        anchors.bottomMargin: Style.space(8)
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: Style.space(4)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
        model: root.rows
        currentIndex: root.cursorIndex
        onCurrentIndexChanged: if (currentIndex >= 0) Qt.callLater(keepCurrentVisible)
        function keepCurrentVisible() {
          if (currentIndex >= 0 && currentIndex < count) positionViewAtIndex(currentIndex, ListView.Contain)
        }

        delegate: Item {
          id: rowItem
          required property var modelData
          required property int index
          width: ListView.view.width
          height: rowColumn.implicitHeight

          Column {
            id: rowColumn
            width: parent.width
            spacing: Style.space(4)

            Item {
              visible: rowItem.index > 0 && rowItem.modelData.sectionTitle !== ""
              width: 1
              height: visible ? Style.space(8) : 0
            }
            PanelSeparator {
              visible: rowItem.index > 0 && rowItem.modelData.sectionTitle !== ""
              foreground: root.foreground
            }
            PanelSectionHeader {
              visible: rowItem.modelData.sectionTitle !== ""
              text: rowItem.modelData.sectionTitle
              foreground: root.foreground
              fontFamily: root.fontFamily
            }

            CursorSurface {
              id: entry
              width: parent.width
              implicitHeight: entryContent.implicitHeight + Style.spacing.lg
              hasCursor: root.cursorActive && root.cursorIndex === rowItem.index
              foreground: root.foreground
              fill: root.hoverFill
              currentFill: root.selectedFill

              Row {
                id: entryContent
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Style.space(8)
                anchors.rightMargin: Style.space(8)
                spacing: Style.space(8)

                Item {
                  width: Style.space(20)
                  height: Style.space(20)
                  anchors.verticalCenter: parent.verticalCenter

                  Image {
                    id: projectFavicon
                    visible: rowItem.modelData.kind === "project" && status === Image.Ready
                    anchors.centerIn: parent
                    width: Style.space(16)
                    height: width
                    source: rowItem.modelData.kind === "project" ? String(rowItem.modelData.faviconUrl || "") : ""
                    sourceSize.width: Math.round(width * 2)
                    sourceSize.height: Math.round(height * 2)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: true
                    mipmap: true
                  }

                  Text {
                    visible: rowItem.modelData.kind !== "project" || projectFavicon.status !== Image.Ready
                    anchors.fill: parent
                    text: rowItem.modelData.kind === "project" ? "◼" : (rowItem.modelData.alarming ? "×" : (rowItem.modelData.building ? "…" : "✓"))
                    color: rowItem.modelData.alarming ? root.urgent : root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                  }
                }

                Column {
                  width: parent.width - Style.space(76)
                  spacing: Style.space(1)
                  Text {
                    width: parent.width
                    text: rowItem.modelData.name
                    color: rowItem.modelData.alarming ? root.urgent : root.foreground
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.body
                    elide: Text.ElideRight
                  }
                  Text {
                    width: parent.width
                    text: rowItem.modelData.detail
                    color: root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.caption
                    elide: Text.ElideRight
                  }
                }

                Text {
                  text: Model.relativeTime(rowItem.modelData.whenMs, root.nowMs)
                  color: root.dim
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  anchors.verticalCenter: parent.verticalCenter
                }
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: { root.cursorActive = true; root.cursorIndex = rowItem.index }
                onClicked: { root.cursorIndex = rowItem.index; root.activate(rowItem.modelData) }
              }
            }
          }
        }
      }

      ConfirmDialog {
        id: confirm
        anchors.fill: parent
        foreground: root.foreground
        fontFamily: root.fontFamily
        cancelText: "Cancel"
        onCanceled: {
          opened = false
          root.pendingRedeploy = null
          keyCatcher.forceActiveFocus()
        }
        onConfirmed: {
          var row = root.pendingRedeploy
          opened = false
          root.pendingRedeploy = null
          if (row) { vercel.redeploy(row.id); root.close() }
        }
        Keys.onPressed: function(event) { if (confirm.handleKey(event)) event.accepted = true }
        focus: opened
        onOpenedChanged: if (opened) forceActiveFocus()
      }
    }
  }
}
