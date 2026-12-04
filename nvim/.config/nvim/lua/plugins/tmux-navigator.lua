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

      -- At a Neovim split edge: hand off to the enclosing multiplexer.
      if vim.env.TMUX and vim.env.TMUX ~= "" then
        pcall(vim.cmd, tmux_cmd[dir])
      elseif
        (vim.env.REX_BLOCK and vim.env.REX_BLOCK ~= "")
        or (vim.env.REX_SESSION and vim.env.REX_SESSION ~= "")
      then
        local rex = find_rex()
        if rex then
          vim.system({ rex, "focus", dir }, nil, function(res)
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
      elseif vim.env.HERDR_PANE_ID and vim.env.HERDR_PANE_ID ~= "" then
        local herdr = vim.env.HERDR_BIN_PATH
        if not herdr or herdr == "" then
          herdr = "herdr"
        end
        vim.system({ herdr, "pane", "focus", "--direction", dir, "--current" })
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
