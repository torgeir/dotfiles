// tmux integration, same as the claude code hooks in claude/settings.json:
// - sets @ai_busy on the pane while working, tmux.conf shows 󰔟 in the window tab
// - sets @ai_wait while a permission prompt waits for you, tmux.conf shows 
// - rings the bell when done or waiting, so the window tab turns red
import { spawnSync } from "node:child_process"
import { Plugin } from "@opencode/plugin/tui"

export default Plugin.define({
  id: "local.tmux",
  setup({ data, ui }) {
    const pane = process.env.TMUX_PANE
    // opencode also loads this as a server plugin, which gets no ui
    if (!pane || !ui?.router) return

    const busySessions = new Set()
    const waiting = new Set()
    const tmux = (...args) => spawnSync("tmux", args, { stdio: "ignore", timeout: 1000 })
    const setOpt = (name, on) => {
      if (on) tmux("set-option", "-p", "-t", pane, name, "1")
      else tmux("set-option", "-pu", "-t", pane, name)
    }
    const setBusy = (busy) => setOpt("@ai_busy", busy)
    const setWait = () => setOpt("@ai_wait", waiting.size > 0)
    // permission prompts can come from subagents, compare the root sessions
    const root = (id) => data.session.root?.(id) ?? id
    const isCurrent = (id) => {
      const current = ui.router.current()
      return current.type === "session" && root(current.sessionID) === root(id)
    }

    const route = ui.router.current()
    if (route.type === "session") {
      // newer versions return "running" | "idle", older ones { type: "busy" | "retry" | ... }
      const status = data.session.status(route.sessionID)
      if (status === "running" || status?.type === "busy" || status?.type === "retry") busySessions.add(route.sessionID)
    }
    setBusy(busySessions.size > 0)
    setWait()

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
          waiting.clear()
          setWait()
          process.stdout.write("\x07")
          tmux("if-shell", "-F", "-t", pane, "#{window_active}", "display-message 'OpenCode ferdig'")
          return
        case "permission.asked":
          if (!isCurrent(event.data.sessionID)) return
          waiting.add(event.data.id)
          setWait()
          process.stdout.write("\x07")
          return
        case "permission.replied":
          if (waiting.delete(event.data.requestID)) setWait()
      }
    })

    return () => {
      stop()
      setBusy(false)
      waiting.clear()
      setWait()
    }
  },
})
