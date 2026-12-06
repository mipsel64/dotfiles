return function(tab_history)
  rex.action {
    name = "tab_last",
    title = "Go to Last Tab",
    run = function(ctx)
      local file = io.open(tab_history, "r")
      if not file then
        return
      end
      local ok, data = pcall(rex.json.decode, file:read("*a"))
      file:close()
      if not ok or type(data) ~= "table" then
        return
      end
      local h = data[ctx.session_id]
      if type(h) ~= "table" or type(h.history) ~= "table" then
        return
      end
      local view, err = rex.session.view {}
      if not view then error(err, 0) end
      local open = {}
      for _, window in ipairs(view.windows) do
        open[window.window_id] = true
      end
      for i = #h.history, 1, -1 do
        local id = h.history[i]
        if id ~= view.active_window_id and open[id] then
          -- client.tab.goto counts tabs across all sessions in the sidebar, so select by id.
          rex.client.queue("session.select", { session_id = ctx.session_id, window_id = id })
          return
        end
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

  -- TEMP DEBUG TRACE (remote pane_swap); remove after diagnosis.
  local trace_path = os.getenv("TMPDIR") .. "rex-action-trace.jsonl"
  local function trace(t)
    t.t = os.time()
    local f = io.open(trace_path, "a")
    if f then
      f:write((rex.json.encode(t) or "encode-failed") .. "\n")
      f:close()
    end
  end

  rex.action {
    name = "pane_swap",
    title = "Swap Pane",
    args = { delta = "integer" },
    run = function(ctx, args)
      local ok_servers, servers = pcall(function() return rex.servers() end)
      trace { ev = "pane_swap.enter", ctx = ctx, args = args, servers = ok_servers and servers or tostring(servers) }
      local view, err = rex.session.view {}
      trace { ev = "pane_swap.view", ok = view ~= nil, err = err, active = view and view.active_window_id }
      if not view then error(err, 0) end
      for _, window in ipairs(view.windows) do
        for _, layer in ipairs(window.layers) do
          local order = block_order(layer.layout or {}, {})
          for i, id in ipairs(order) do
            if id == ctx.block_id then
              if #order < 2 then
                trace { ev = "pane_swap.single" }
                return
              end
              local other = order[(i - 1 + args.delta) % #order + 1]
              local _, err = rex.session.swap_blocks {
                block_id = id,
                other_block_id = other,
              }
              trace { ev = "pane_swap.swap", block = id, other = other, err = err }
              if err then error(err, 0) end
              return
            end
          end
        end
      end
      trace { ev = "pane_swap.nomatch", block = ctx.block_id }
    end,
  }
end
