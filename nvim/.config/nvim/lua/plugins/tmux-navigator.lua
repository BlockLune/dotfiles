return {
  "christoomey/vim-tmux-navigator",
  lazy = false,
  init = function()
    vim.g.tmux_navigator_no_mappings = 1
  end,
  config = function()
    local tmux_cmd = {
      left = "TmuxNavigateLeft",
      down = "TmuxNavigateDown",
      up = "TmuxNavigateUp",
      right = "TmuxNavigateRight",
    }

    local function find_rex()
      if vim.env.REX_BIN_DIR and vim.env.REX_BIN_DIR ~= "" then
        local bin = vim.env.REX_BIN_DIR .. "/rex"
        if vim.fn.executable(bin) == 1 then
          return bin
        end
      end
      if vim.fn.executable("rex") == 1 then
        return "rex"
      end
      local app_rex =
        "/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
      if vim.fn.executable(app_rex) == 1 then
        return app_rex
      end
      return nil
    end

    local function win_rect(win)
      local pos = vim.api.nvim_win_get_position(win)
      return {
        row = pos[1],
        col = pos[2],
        height = vim.api.nvim_win_get_height(win),
        width = vim.api.nvim_win_get_width(win),
      }
    end

    local function is_in_direction(from, to, dir)
      if dir == "left" then
        return to.col + to.width <= from.col + 1
      elseif dir == "right" then
        return to.col >= from.col + from.width - 1
      elseif dir == "up" then
        return to.row + to.height <= from.row + 1
      elseif dir == "down" then
        return to.row >= from.row + from.height - 1
      end
      return false
    end

    local function navigate(wincmd, dir)
      local prev = vim.api.nvim_get_current_win()
      local prev_cfg = vim.api.nvim_win_get_config(prev)
      local prev_rect = win_rect(prev)

      vim.cmd("wincmd " .. wincmd)
      local cur = vim.api.nvim_get_current_win()

      -- Floating windows (e.g. snacks.nvim explorer) always jump back to the
      -- previous normal window on any `wincmd h/j/k/l`, even when no window
      -- lies in that direction. Verify the jump actually moved in `dir`.
      if cur ~= prev then
        if
          prev_cfg.relative == ""
          or is_in_direction(prev_rect, win_rect(cur), dir)
        then
          return
        end
        vim.api.nvim_set_current_win(prev)
      end

      local has_rex_target = (vim.env.REX_BLOCK and vim.env.REX_BLOCK ~= "")
        or (vim.env.REX_SESSION and vim.env.REX_SESSION ~= "")
      local in_rex = has_rex_target or vim.env.TERM_PROGRAM == "rex"
      local rex_bin = in_rex and find_rex() or nil

      local function focus_rex_direct()
        if not rex_bin then
          return
        end
        vim.system({ rex_bin, "focus", dir }, nil, function(res)
          if res.code ~= 0 then
            vim.schedule(function()
              vim.notify(
                "rex focus " .. dir .. " failed: " .. (res.stderr or ""),
                vim.log.levels.WARN
              )
            end)
          end
        end)
      end

      -- Inside herdr, inherited REX_BLOCK can be stale if herdr server outlived
      -- the Rex block that spawned it; invoke Rex's herdr_edge_focus action
      -- (which remembers the active herdr session), falling back to `rex focus`.
      local function focus_rex_from_herdr()
        if not rex_bin then
          return
        end
        vim.system(
          {
            "env",
            "-u",
            "REX_BLOCK",
            "-u",
            "REX_SESSION",
            rex_bin,
            "do",
            "herdr_edge_focus",
            "direction=" .. dir,
          },
          nil,
          function(res)
            if res.code ~= 0 and has_rex_target then
              focus_rex_direct()
            end
          end
        )
      end

      -- At a Neovim split edge: hand off to the innermost enclosing multiplexer.
      -- Herdr can run inside Rex (never vice versa), so check Herdr first and
      -- fall through to Rex when Herdr itself is at an edge.
      if vim.env.TMUX and vim.env.TMUX ~= "" then
        pcall(vim.cmd, tmux_cmd[dir])
      elseif vim.env.HERDR_PANE_ID and vim.env.HERDR_PANE_ID ~= "" then
        local herdr = vim.env.HERDR_BIN_PATH
        if not herdr or herdr == "" then
          herdr = "herdr"
        end
        vim.system(
          { herdr, "pane", "focus", "--direction", dir, "--current" },
          { text = true },
          vim.schedule_wrap(function(res)
            local ok, decoded = pcall(vim.json.decode, res.stdout or "")
            local changed = ok
              and type(decoded) == "table"
              and decoded.result
              and decoded.result.focus
              and decoded.result.focus.changed
            if changed then
              return
            end
            focus_rex_from_herdr()
          end)
        )
      elseif has_rex_target then
        focus_rex_direct()
      end
    end

    local function map(lhs, wincmd, dir, desc)
      vim.keymap.set("n", lhs, function()
        navigate(wincmd, dir)
      end, { silent = true, noremap = true, desc = desc })
    end

    map("<C-h>", "h", "left", "Navigate left (vim/mux)")
    map("<C-j>", "j", "down", "Navigate down (vim/mux)")
    map("<C-k>", "k", "up", "Navigate up (vim/mux)")
    map("<C-l>", "l", "right", "Navigate right (vim/mux)")
  end,
}
