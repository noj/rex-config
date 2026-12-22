-- Migrated from tmux, Herdr and Ghostty.

-- Prefix ctrl+b: pass it through to programs when pressed twice.
rex.bind("ctrl+b>ctrl+b", "pane.send_key", { key = "ctrl+b" })

-- tmux (~/.config/tmux/tmux.conf)
rex.bind("ctrl+b>shift+'", "pane.split", { direction = "down" })
rex.bind("ctrl+b>shift+5", "pane.split", { direction = "right" })

-- Herdr (~/.config/herdr/config.toml)
rex.bind("ctrl+b>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+alt+h", "pane.focus", { direction = "left" })
rex.bind("ctrl+b>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+alt+j", "pane.focus", { direction = "down" })
rex.bind("ctrl+b>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+alt+k", "pane.focus", { direction = "up" })
rex.bind("ctrl+b>l", "pane.focus", { direction = "right" })
rex.bind("ctrl+alt+l", "pane.focus", { direction = "right" })
rex.bind("ctrl+b>p", "client.tab.previous")
rex.bind("ctrl+alt+[", "client.tab.previous")
rex.bind("ctrl+b>n", "client.tab.next")
rex.bind("ctrl+alt+]", "client.tab.next")
rex.bind("ctrl+b>c", "client.tab.new")
rex.bind("ctrl+alt+c", "client.tab.new")
rex.bind("ctrl+b>v", "pane.split", { direction = "right" })
rex.bind("ctrl+alt+d", "pane.split", { direction = "right" })
rex.bind("ctrl+b>-", "pane.split", { direction = "down" })
rex.bind("ctrl+alt+shift+d", "pane.split", { direction = "down" })
rex.bind("ctrl+b>z", "pane.zoom")
rex.bind("ctrl+alt+z", "pane.zoom")
rex.bind("ctrl+b>w", "session.switch")
rex.bind("ctrl+alt+w", "session.switch")

-- Agents
rex.bind("ctrl+b>a", "pane.view_activity")
rex.bind("ctrl+b>g", "pane.go_to")

-- Lists { cwd, session_id, window_id } of every pane. An action is attached only to its
-- own session, and must attach to another one to use it.
local function openPanes(ctx)
  local panes = {}
  for _, session in ipairs(rex.call("session.list").sessions) do
    local id = session.session_id
    if id ~= ctx.session_id then rex.call("session.attach", { session_id = id }) end
    local blocks = rex.call("session.list_blocks", { session_id = id }).blocks
    for _, block in ipairs(blocks) do
      local process = rex.block.call("com.superlogical.terminal", "process",
        { session_id = id, block_id = block.block_id })
      local cwd = process and process.foreground and process.foreground.cwd
      if cwd and block.window_id then
        panes[#panes + 1] = { cwd = cwd, session_id = id, window_id = block.window_id }
      end
    end
  end
  return panes
end

local function showTab(ctx, session_id, window_id)
  rex.call("session.focus_window", { session_id = session_id, window_id = window_id })
  if ctx.client_id then
    rex.client.queue(
      "session.select", { session_id = session_id, window_id = window_id })
  end
end

-- Go to the tab of a worktree, or open one: Claude on the left, shell on the right.
-- A new one is created by wtn (~/.zshrc) in the pane, because actions stop after 30 s.
rex.action{
  name = "worktree",
  title = "Open Worktree…",
  run = function(ctx)
    local repo = os.getenv("HOME") .. "/work/endra"
    local r = rex.exec({ "git", "worktree", "list", "--porcelain" }, { cwd = repo })
    local panes = openPanes(ctx)
    local function findPane(path)
      for _, pane in ipairs(panes) do
        if (pane.cwd .. "/"):sub(1, #path + 1) == path .. "/" then return pane end
      end
    end

    local items, dir = { { id = "new", title = "New branch…", icon = "plus" } }, nil
    for line in r.stdout:gmatch("[^\n]+") do
      dir = line:match("^worktree (.+)") or dir
      local branch = line:match("^branch refs/heads/(.+)")
      if branch then
        items[#items + 1] = {
          id = dir, title = branch, icon = "branch",
          subtitle = (findPane(dir) and "open · " or "") .. dir,
        }
      end
    end
    local pick = rex.ui.pick{ title = "Worktree", items = items }
    if not pick then return end

    local shell = "com.superlogical.terminal.shell"
    if pick == "new" then
      local branch = rex.ui.input{ title = "New branch from origin/main" }
      if not branch or not branch:match("^%w[%w._/-]*$") then return end

      local created = rex.session.new_window{
        window_label = branch:match("[^/]+$"),
        layout = rex.layout.block{
          flavor = shell, options = { cwd = repo, initial_input = "wtn " .. branch .. "\n" },
        },
      }
      showTab(ctx, ctx.session_id, created.window_id)
      return
    end

    local pane = findPane(pick)
    if pane then
      showTab(ctx, pane.session_id, pane.window_id)
      return
    end

    local created = rex.session.new_window{
      window_label = pick:match("[^/]+$"),
      layout = rex.layout.horizontal(0.6,
        rex.layout.block{
          flavor = shell, options = { cwd = pick, initial_input = "claude\n" },
        },
        rex.layout.block{ flavor = shell, options = { cwd = pick } }),
    }
    showTab(ctx, ctx.session_id, created.window_id)
  end,
}
rex.bind("ctrl+b>t", "worktree")

-- Pick an open PR and review it in its own tab. PRs that wait for my review come first.
rex.action{
  name = "review",
  title = "Review PR…",
  run = function(ctx)
    local r = rex.exec({ "/bin/sh", "-c", [[
      PATH=/opt/homebrew/bin:$PATH
      gh pr list --limit 200 --search "review-requested:@me" --json number \
        --jq '.[] | "requested\t\(.number)"' &&
      gh pr list --limit 200 --json number,title,author,isDraft \
        --jq '.[] | "\(.number)\t\(.author.login)\t\(.isDraft)\t\(.title)"'
    ]] }, { cwd = os.getenv("HOME") .. "/work/endra", timeout = 20 })
    if not r.ok then error(r.stderr) end

    local requested, mine, others = {}, {}, {}
    for line in r.stdout:gmatch("[^\n]+") do
      local n = line:match("^requested\t(%d+)$")
      if n then requested[n] = true end
      local number, author, draft, title = line:match("^(%d+)\t(.-)\t(.-)\t(.*)$")
      if number then
        local subtitle = author .. (draft == "true" and " · draft" or "")
          .. (requested[number] and " · review requested" or "")
        local group = requested[number] and mine or others
        group[#group + 1] = {
          id = number, title = "#" .. number .. " " .. title, subtitle = subtitle,
        }
      end
    end
    for _, item in ipairs(others) do mine[#mine + 1] = item end

    local pick = rex.ui.pick{ title = "Review PR", items = mine }
    if not pick then return end

    rex.session.new_window{
      window_label = "PR " .. pick,
      layout = rex.layout.block{
        flavor = "com.superlogical.terminal.shell",
        options = {
          cwd = os.getenv("HOME") .. "/work/endra", initial_input = "rvw " .. pick .. "\n",
        },
      },
    }
  end,
}
rex.bind("ctrl+b>r", "review")

-- Open nvim beside the pane, in the directory of the program that runs there. The
-- pane closes with nvim.
local function openEditor(ctx, args)
  local process = rex.block.call(
    "com.superlogical.terminal", "process", { block_id = ctx.block_id })
  return rex.session.new_split{
    anchor_id = ctx.block_id,
    direction = "horizontal",
    side = "after",
    focus = true,
    layout = rex.layout.block{
      flavor = "com.superlogical.terminal.shell",
      options = {
        cwd = process.foreground.cwd, initial_input = " nvim " .. args .. " && exit\n",
      },
    },
  }
end

rex.action{
  name = "editor",
  title = "Open Editor",
  run = function(ctx) openEditor(ctx, "") end,
}
rex.bind("ctrl+b>e", "editor")

rex.action{
  name = "diff",
  title = "Review Uncommitted Changes",
  run = function(ctx)
    local split = openEditor(ctx, "+DiffviewOpen '+au User DiffviewViewClosed qa'")
    rex.session.zoom_block{ block_id = split.block_ids[1], zoom = true }
  end,
}
rex.bind("ctrl+b>d", "diff")
