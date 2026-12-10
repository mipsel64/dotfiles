return function()
  local function window_index(view, block_id)
    if block_id then
      for i, window in ipairs(view.windows) do
        for _, layer in ipairs(window.layers) do
          for _, block in ipairs(layer.blocks or {}) do
            if block.block_id == block_id then
              return i, window.window_id
            end
          end
        end
      end
    end
    for i, window in ipairs(view.windows) do
      if window.window_id == view.active_window_id then
        return i, window.window_id
      end
    end
    return nil, nil
  end

  local function find_window_index(view, window_id)
    for i, window in ipairs(view.windows) do
      if window.window_id == window_id then
        return i
      end
    end
    return nil
  end

  local function select_remote_window(ctx, session_id, window_id)
    local local_label
    if ctx.client_id then
      local inspected = rex.client.inspect {}
      if inspected and inspected.client and inspected.client.info then
        local_label = inspected.client.info.label
      end
    end
    local listed = rex.call("client.list", { session_id = session_id, kinds = { "app" } })
    if not listed or not listed.clients then return false end

    local connected = {}
    local matched
    for _, client in ipairs(listed.clients) do
      if client.connection_state == "connected" then
        connected[#connected + 1] = client.client_id
        if local_label and client.info and client.info.label == local_label then
          matched = client.client_id
          break
        end
      end
    end
    local remote_client_id = matched or (#connected == 1 and connected[1] or nil)
    if not remote_client_id then return false end

    local res = rex.call("client.perform", {
      client_id = remote_client_id,
      action = "session.select",
      args = { session_id = session_id, window_id = window_id },
      timeout_ms = 2000,
    })
    return res ~= nil
  end

  local function step_to_window(cur_idx, dst_idx)
    if not cur_idx or not dst_idx or cur_idx == dst_idx then return end
    local action = dst_idx > cur_idx and "client.tab.next" or "client.tab.previous"
    for _ = 1, math.abs(dst_idx - cur_idx) do
      rex.client.queue(action)
    end
  end

  -- Back-and-forth between the last two tabs, like tmux last-window. The server keeps the focus
  -- history, so this also works for sessions on remote hosts: Rex for Mac runs this action from the
  -- local config and sends its calls to the server that owns the session.
  rex.action {
    name = "tab_last",
    title = "Go to Last Tab",
    run = function(ctx)
      local view, err = rex.session.view {}
      if not view then error(err, 0) end
      local cur_idx, cur_id = window_index(view, ctx.block_id)
      if not cur_id then return end
      local back, err = rex.call("focus_history.reverse", {
        session_id = ctx.session_id,
        not_window_id = cur_id,
      })
      if not back then error(err, 0) end
      if not back.reversed then return end

      if not ctx.server then
        rex.client.queue("session.select", { session_id = back.session_id, window_id = back.window_id })
        return
      end

      -- Rex for Mac resolves queued session.select against the local server, so remote sessions
      -- step directly for adjacent tabs and otherwise try remote client.perform before stepping.
      local dst_idx = find_window_index(view, back.window_id)
      if cur_idx and dst_idx and math.abs(dst_idx - cur_idx) == 1 then
        step_to_window(cur_idx, dst_idx)
      elseif not select_remote_window(ctx, back.session_id, back.window_id) then
        step_to_window(cur_idx, dst_idx)
      end
    end,
  }

  local function block_order(node, out)
    if node.block_id then
      out[#out + 1] = node.block_id
    elseif node.split then
      block_order(node.split.before, out)
      block_order(node.split.after, out)
    end
    return out
  end

  rex.action {
    name = "pane_swap",
    title = "Swap Pane",
    args = { delta = "integer" },
    run = function(ctx, args)
      local view, err = rex.session.view {}
      if not view then error(err, 0) end
      for _, window in ipairs(view.windows) do
        for _, layer in ipairs(window.layers) do
          local order = block_order(layer.layout or {}, {})
          for i, id in ipairs(order) do
            if id == ctx.block_id then
              if #order < 2 then return end
              local _, err = rex.session.swap_blocks {
                block_id = id,
                other_block_id = order[(i - 1 + args.delta) % #order + 1],
              }
              if err then error(err, 0) end
              return
            end
          end
        end
      end
    end,
  }
end
