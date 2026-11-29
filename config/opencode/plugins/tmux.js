// tmux integration, same as the claude code hooks in claude/settings.json:
// - sets @claude_busy on the pane while working, tmux.conf shows 󰔟 in the window tab
// - rings the bell when done, so the window tab turns red
export const Tmux = async ({ $ }) => {
  const pane = process.env.TMUX_PANE
  if (!pane) return {} // not in tmux, do nothing

  return {
    event: async ({ event }) => {
      if (event.type !== "session.status") return
      const status = event.properties.status.type

      if (status === "busy") {
        await $`tmux set -p -t ${pane} @claude_busy 1`.quiet().nothrow()
      } else if (status === "idle") {
        await $`tmux set -p -u -t ${pane} @claude_busy`.quiet().nothrow()
        const tty = (await $`tmux display -p -t ${pane} '#{pane_tty}'`.quiet().nothrow().text()).trim()
        if (tty) await Bun.write(tty, "\x07")
      }
    },
  }
}
