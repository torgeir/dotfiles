// tmux integration, same as the claude code hooks in claude/settings.json:
// - sets @claude_busy on the pane while working, tmux.conf shows 󰔟 in the window tab
// - rings the bell when done, so the window tab turns red
import { spawnSync } from "node:child_process"
import { Plugin } from "@opencode/plugin/tui"

export default Plugin.define({
  id: "local.tmux",
  setup({ data, ui }) {
    const pane = process.env.TMUX_PANE
    if (!pane) return

    const busySessions = new Set()
    const tmux = (...args) => spawnSync("tmux", args, { stdio: "ignore", timeout: 1000 })
    const setBusy = (busy) => {
      if (busy) tmux("set-option", "-p", "-t", pane, "@claude_busy", "1")
      else tmux("set-option", "-pu", "-t", pane, "@claude_busy")
    }

    const route = ui.router.current()
    if (route.type === "session") {
      const status = data.session.status(route.sessionID)
      if (status?.type === "busy" || status?.type === "retry") busySessions.add(route.sessionID)
    }
    setBusy(busySessions.size > 0)

    const stop = data.listen(({ details: event }) => {
      switch (event.type) {
        case "session.execution.started": {
          const current = ui.router.current()
          if (current.type !== "session" || current.sessionID !== event.data.sessionID) return
          if (busySessions.size === 0) setBusy(true)
          busySessions.add(current.sessionID)
          return
        }
        case "session.execution.succeeded":
        case "session.execution.failed":
        case "session.execution.interrupted":
          if (!busySessions.delete(event.data.sessionID) || busySessions.size > 0) return
          setBusy(false)
          process.stdout.write("\x07")
          tmux("if-shell", "-F", "-t", pane, "#{window_active}", "display-message 'OpenCode ferdig'")
      }
    })

    return () => {
      stop()
      setBusy(false)
    }
  },
})
