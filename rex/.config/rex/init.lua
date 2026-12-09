-- Rex configuration
-- Docs: https://www.superlogical.com/rex/docs.md
-- Visual settings (font, theme, opacity, blur, padding) are managed in Rex.app Settings.

local prefix = "ctrl+b>"
local terminal = "com.superlogical.terminal"

rex.bind(prefix .. "ctrl+b", "pane.send_key", { key = "ctrl+b" })

rex.bind(prefix .. "v", "pane.split", { direction = "right" })
rex.bind(prefix .. "-", "pane.split", { direction = "down" })
rex.bind(prefix .. "x", "pane.close")
rex.bind(prefix .. "z", "pane.zoom")
rex.bind(prefix .. "c", "pane.copy_mode.enter")
rex.bind(prefix .. "shift+p", "pane.rename")

rex.bind(prefix .. "h", "pane.focus", { direction = "left", wrap = false })
rex.bind(prefix .. "j", "pane.focus", { direction = "down", wrap = false })
rex.bind(prefix .. "k", "pane.focus", { direction = "up", wrap = false })
rex.bind(prefix .. "l", "pane.focus", { direction = "right", wrap = false })

rex.bind(prefix .. "shift+h", "pane.move", { direction = "left" })
rex.bind(prefix .. "shift+j", "pane.move", { direction = "down" })
rex.bind(prefix .. "shift+k", "pane.move", { direction = "up" })
rex.bind(prefix .. "shift+l", "pane.move", { direction = "right" })

rex.bind(prefix .. "tab", "pane.focus_next")
rex.bind(prefix .. "shift+tab", "pane.focus_previous")

rex.mode("resize", { exclusive = true })
rex.bind(prefix .. "r", "client.mode.enter", { name = "resize" })

for direction, vim in pairs({ left = "h", down = "j", up = "k", right = "l" }) do
  rex.bind("resize/" .. vim, "pane.resize", { direction = direction })
  rex.bind("resize/" .. direction, "pane.resize", { direction = direction })
  rex.bind("resize/shift+" .. vim, "pane.resize", { direction = direction, amount = 15 })
  rex.bind("resize/shift+" .. direction, "pane.resize", { direction = direction, amount = 15 })
end

rex.bind("resize/=", "pane.balance")
rex.bind("resize/enter", "client.mode.exit")
rex.bind("resize/q", "client.mode.exit")

rex.bind(prefix .. "n", "client.tab.new")
rex.bind(prefix .. "[", "client.tab.previous")
rex.bind(prefix .. "]", "client.tab.next")
rex.bind(prefix .. "shift+x", "client.tab.close")
rex.bind(prefix .. "shift+t", "client.tab.rename")

for i = 1, 9 do
  rex.bind(prefix .. tostring(i), "client.tab.goto", { index = i })
end

rex.bind(prefix .. "shift+[", "session.previous")
rex.bind(prefix .. "shift+]", "session.next")
rex.bind(prefix .. "shift+n", "session.new")
rex.bind(prefix .. "shift+w", "session.rename")
rex.bind(prefix .. "shift+d", "session.close")
rex.bind(prefix .. "w", "session.switch")

rex.bind(prefix .. "q", "client.window.close")
rex.bind(prefix .. "d", "client.window.close")

rex.bind(prefix .. "b", "client.sidebar.toggle")
rex.bind(prefix .. "g", "pane.go_to")
rex.bind(prefix .. "s", "client.settings")
rex.bind(prefix .. "shift+r", "client.config.reload")

-- Seamless Ctrl+h/j/k/l navigation with Vim/Neovim and Herdr.
-- When Vim/Neovim or Herdr is active (including inside a :terminal buffer),
-- return false so the key falls through; inner apps hand focus back to Rex at
-- their outer edges.
local function is_passthrough_name(raw)
  if not raw or raw == "" then
    return false
  end
  local name = (raw:match("[^/]+$") or raw):lower()
  if name == "herdr" then
    return true
  end
  name = name:gsub("^g", ""):gsub("diff$", "")
  return name == "view" or name:match("^[ln]?vim?x?$") ~= nil
end

local function is_passthrough_proc(proc)
  return proc ~= nil
    and (is_passthrough_name(proc.argv0) or is_passthrough_name(proc.name))
end

local function is_passthrough(block_id)
  if not block_id then
    return false
  end
  local proc = rex.block.call(terminal, "process", { block_id = block_id })
  if not proc then
    return false
  end
  if is_passthrough_proc(proc.foreground) then
    return true
  end
  if proc.ancestors then
    for _, ancestor in ipairs(proc.ancestors) do
      if is_passthrough_proc(ancestor) then
        return true
      end
    end
  end
  return false
end

local last_herdr_session_id = nil

local function is_herdr_proc(proc)
  if not proc then
    return false
  end
  local a = proc.argv0 and (proc.argv0:match("[^/]+$") or proc.argv0):lower()
  local n = proc.name and (proc.name:match("[^/]+$") or proc.name):lower()
  return a == "herdr" or n == "herdr"
end

local function is_herdr(block_id)
  if not block_id then
    return false
  end
  local proc = rex.block.call(terminal, "process", { block_id = block_id })
  if not proc then
    return false
  end
  if is_herdr_proc(proc.foreground) then
    return true
  end
  if proc.ancestors then
    for _, ancestor in ipairs(proc.ancestors) do
      if is_herdr_proc(ancestor) then
        return true
      end
    end
  end
  return false
end

local function find_herdr_session()
  local list = rex.call("session.list")
  for _, s in ipairs((list and list.sessions) or {}) do
    local attached = rex.call("session.attach", { session_id = s.session_id })
    local view = attached and attached.view
    for _, w in ipairs((view and view.windows) or {}) do
      if w.window_id == view.active_window_id and w.focused_block_id then
        local proc = rex.call("block.method", {
          session_id = s.session_id,
          block_id = w.focused_block_id,
          method = "process",
        })
        if proc and is_herdr_proc(proc.foreground) then
          return s.session_id
        end
        if proc and proc.ancestors then
          for _, ancestor in ipairs(proc.ancestors) do
            if is_herdr_proc(ancestor) then
              return s.session_id
            end
          end
        end
      end
    end
  end
  return nil
end

local function navigate(direction)
  return function(ctx)
    if is_passthrough(ctx.block_id) then
      if is_herdr(ctx.block_id) then
        last_herdr_session_id = ctx.session_id
      end
      return false
    end
    rex.session.focus_direction({ direction = direction, wrap = false })
    return true
  end
end

-- Called by herdr / Neovim-inside-herdr when navigation hits an outer herdr
-- edge. Prefers the Rex session that just passed Ctrl+h/j/k/l into herdr,
-- falling back to scanning active sessions for a focused herdr block.
rex.action({
  name = "herdr_edge_focus",
  title = "Focus Rex Pane From Herdr Edge",
  args = { direction = "string" },
  run = function(ctx, args)
    local sid = last_herdr_session_id or find_herdr_session() or ctx.session_id
    if not sid then
      error("no target Rex session for herdr edge focus", 0)
    end
    local _, attach_err = rex.call("session.attach", { session_id = sid })
    if attach_err ~= nil and not tostring(attach_err):find("already attached") then
      error(attach_err, 0)
    end
    local _, err = rex.call("session.focus_direction", {
      session_id = sid,
      direction = args.direction,
      wrap = false,
    })
    if err ~= nil then
      error(err, 0)
    end
    return { session_id = sid, direction = args.direction }
  end,
})

rex.bind("ctrl+h", navigate("left"))
rex.bind("ctrl+j", navigate("down"))
rex.bind("ctrl+k", navigate("up"))
rex.bind("ctrl+l", navigate("right"))
