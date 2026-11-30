-- Migrated from Ghostty (~/.config/ghostty/config)
rex.bind("cmd+f", "pane.zoom")
rex.bind("cmd+j", "pane.focus_next")
rex.bind("shift+cmd+j", "pane.focus_previous")
rex.bind("cmd+l", "pane.focus", { direction = "right" })
rex.bind("ctrl+1", "client.tab.goto", { index = 1 })
rex.bind("ctrl+2", "client.tab.goto", { index = 2 })
rex.bind("ctrl+3", "client.tab.goto", { index = 3 })
rex.bind("ctrl+4", "client.tab.goto", { index = 4 })
rex.bind("ctrl+5", "client.tab.goto", { index = 5 })
rex.bind("ctrl+6", "client.tab.goto", { index = 6 })
rex.bind("ctrl+7", "client.tab.goto", { index = 7 })
rex.bind("ctrl+8", "client.tab.goto", { index = 8 })
rex.bind("cmd+r", "client.config.reload")
rex.bind("cmd+q", "pane.close")
rex.bind("cmd+o", "pane.close_others")
rex.bind("cmd+p", "pane.go_to")

local function focused_block(ctx)
  local block = ctx.block_id
  if not block then
    local view = assert(rex.call("session.view", { session_id = ctx.session_id }))
    for _, w in ipairs(view.windows or {}) do
      if w.window_id == view.active_window_id then block = w.focused_block_id end
    end
  end
  return assert(block, "no focused pane")
end

-- Run command(dir) in a new pane at the focused pane's working directory, split
-- like cmd+enter (pane.split.auto): along the pane's longer side in pixels.
local function split_in_dir(ctx, command)
  local block = focused_block(ctx)
  local function method(name)
    return assert(rex.call("block.method", { session_id = ctx.session_id, block_id = block, method = name }))
  end
  local p = method("process")
  local dir = (p.foreground and p.foreground.cwd) or (p.child and p.child.cwd)
  -- Prefer the directory the foreground program reported with OSC 7 (Emacs
  -- reports its buffer's default-directory); skip stale reports from exited ones.
  local pwd = method("pwd")
  if pwd.pwd and pwd.owner and p.foreground and pwd.owner.pid == p.foreground.pid then
    local path = pwd.pwd:match("^file://[^/]*(/.*)$")
    if path then dir = path:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end) end
  end
  assert(dir, "the focused pane has no working directory")
  local s = method("size")
  local wide = s.columns * s.cell_width_px >= s.rows * s.cell_height_px
  assert(rex.session.new_split{
    anchor_id = block, direction = wide and "horizontal" or "vertical", side = "after", focus = true,
    layout = rex.layout.block{
      flavor = "com.superlogical.terminal.shell",
      options = { cwd = dir, command = command(dir) },
    },
  })
  return dir
end

rex.action{
  name  = "open_dir_in_emacs",
  title = "Open Directory in Emacs",
  run   = function(ctx)
    return split_in_dir(ctx, function(dir) return { "emacsclient", "-nw", "-a", "", dir } end)
  end,
}
rex.bind("shift+cmd+e", "open_dir_in_emacs")

-- The rex server has no EDITOR and no ~/.local/bin on PATH, so go through a login shell.
rex.action{
  name  = "open_magit",
  title = "Open Magit",
  run   = function(ctx)
    return split_in_dir(ctx, function() return { "bash", "-lc", "exec m" } end)
  end,
}
rex.bind("cmd+g", "open_magit")

-- Export the transcript of the Claude Code agent in the focused pane (plain
-- `claude`, or the job open in `claude agents`) and open it with ~/.local/bin/EDITOR.
rex.action{
  name  = "export_agent_transcript",
  title = "Export Agent Transcript",
  run   = function(ctx)
    local block = focused_block(ctx)
    assert(rex.exec.start({ os.getenv("HOME") .. "/.local/bin/rex-agent-transcript", block }, { detach = true }))
    return block
  end,
}
rex.bind("shift+cmd+x", "export_agent_transcript")

-- Move the active tab (with its running panes) to another session, chosen from a list.
rex.action{
  name  = "move_tab_to_session",
  title = "Move Tab to Session…",
  run   = function(ctx)
    local view = assert(rex.call("session.view", { session_id = ctx.session_id }))
    local items = {}
    for _, s in ipairs(assert(rex.call("session.list", {})).sessions or {}) do
      if s.session_id ~= ctx.session_id then
        items[#items + 1] = { id = s.session_id, title = s.label }
      end
    end
    assert(#items > 0, "no other session to move to")
    local to = rex.ui.pick{ title = "Move tab to session", placeholder = "Filter sessions", items = items }
    if not to then return end
    assert(rex.call("session.transfer_window", {
      session_id = ctx.session_id, window_id = view.active_window_id, to_session_id = to, focus = true,
    }))
    return to
  end,
}
rex.bind("shift+cmd+m", "move_tab_to_session")
