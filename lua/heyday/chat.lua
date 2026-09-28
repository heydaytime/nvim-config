local M = {}

local model = "claude/opus-5.5"
local highlight_ns = vim.api.nvim_create_namespace("heyday_chat")
local state = {
  messages = {},
  display = {},
  source = nil,
  selection = nil,
  busy = false,
  generation = 0,
}

local function valid_window(win)
  return win and vim.api.nvim_win_is_valid(win)
end

local function is_open()
  return valid_window(state.output_win) and valid_window(state.input_win)
end

local function update_input_header()
  if not valid_window(state.input_win) then
    return
  end
  local title = "Ask about your code"
  if state.selection then
    title = string.format("Ask about %s:%d-%d", state.selection.name, state.selection.first, state.selection.last)
  end
  vim.wo[state.input_win].winbar = " " .. title:gsub("%%", "%%%%") .. " "
end

local function set_buffer_lines(buf, lines)
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

local function plain_line(line)
  local output, spans, pos = "", {}, 1
  while pos <= #line do
    local code = line:find("`", pos, true)
    local bold = line:find("**", pos, true)
    local first = code and bold and math.min(code, bold) or code or bold
    if not first then
      output = output .. line:sub(pos)
      break
    end
    local marker = first == code and "`" or "**"
    local last = line:find(marker, first + #marker, true)
    if not last then
      output = output .. line:sub(pos)
      break
    end
    output = output .. line:sub(pos, first - 1)
    local start_col = #output
    output = output .. line:sub(first + #marker, last - 1)
    spans[#spans + 1] = {
      start_col = start_col,
      end_col = #output,
      group = marker == "`" and "HeydayChatInlineCode" or "HeydayChatBold",
    }
    pos = last + #marker
  end
  return output, spans
end

local function render()
  if not state.output_buf or not vim.api.nvim_buf_is_valid(state.output_buf) then
    return
  end

  local lines = { "" }
  local headings, inline_marks, code_rows = {}, {}, {}
  local function append_content(content)
    local in_code = false
    for _, raw in ipairs(vim.split(content, "\n", { plain = true })) do
      if raw:match("^%s*```") then
        in_code = not in_code
      elseif in_code then
        code_rows[#code_rows + 1] = #lines
        lines[#lines + 1] = "  " .. raw
      else
        local heading = raw:match("^%s*#+%s+(.+)$")
        local line, spans = plain_line(heading or raw)
        local row = #lines
        lines[#lines + 1] = line
        if heading then
          inline_marks[#inline_marks + 1] = { row = row, start_col = 0, end_col = #line, group = "HeydayChatBold" }
        end
        for _, span in ipairs(spans) do
          span.row = row
          inline_marks[#inline_marks + 1] = span
        end
      end
    end
  end
  if #state.display > 0 then
    for _, message in ipairs(state.display) do
      local heading = message.role == "user" and "YOU" or ("AI  ·  " .. (message.model or model))
      if message.context then
        heading = heading .. "  ·  " .. message.context
      end
      headings[#headings + 1] = { row = #lines, role = message.role }
      vim.list_extend(lines, { "  " .. heading, "" })
      append_content(message.content)
      vim.list_extend(lines, { "", "" })
    end
  end
  if state.busy then
    headings[#headings + 1] = { row = #lines, role = "assistant" }
    vim.list_extend(lines, { "  AI  ·  " .. (state.pending_model or model), "", "  Thinking…", "" })
  end

  set_buffer_lines(state.output_buf, lines)
  vim.api.nvim_buf_clear_namespace(state.output_buf, highlight_ns, 0, -1)
  for _, heading in ipairs(headings) do
    vim.api.nvim_buf_set_extmark(state.output_buf, highlight_ns, heading.row, 0, {
      line_hl_group = heading.role == "user" and "HeydayChatUser" or "HeydayChatAssistant",
    })
  end
  for _, row in ipairs(code_rows) do
    vim.api.nvim_buf_set_extmark(state.output_buf, highlight_ns, row, 0, {
      line_hl_group = "HeydayChatCodeBlock",
    })
  end
  for _, mark in ipairs(inline_marks) do
    if mark.end_col > mark.start_col then
      vim.api.nvim_buf_set_extmark(state.output_buf, highlight_ns, mark.row, mark.start_col, {
        end_col = mark.end_col,
        hl_group = mark.group,
      })
    end
  end
  if valid_window(state.output_win) then
    vim.api.nvim_win_set_cursor(state.output_win, { #lines, 0 })
  end
end

local function with_hdt_host(callback)
  vim.system({ "hdt-host", "server3" }, { text = true }, function(host_result)
    vim.schedule(function()
      local host = vim.trim(host_result.stdout or "")
      if host_result.code ~= 0 or host == "" then
        callback(nil, "Could not locate the HDT head. Check hdt-host server3.")
        return
      end
      callback("http://" .. host .. ":8888")
    end)
  end)
end

local function hdt_request(messages, request_model, callback)
  with_hdt_host(function(base_url, host_error)
    if host_error then
      callback(nil, host_error)
      return
    end
    local key = vim.trim(vim.fn.system("uuidgen"))
    local body = vim.json.encode({ model = request_model, messages = messages })
    vim.system({
      "curl",
      "--silent",
      "--show-error",
      "--fail-with-body",
      "--max-time",
      "120",
      "--header",
      "Content-Type: application/json",
      "--header",
      "Idempotency-Key: " .. key,
      "--data-binary",
      "@-",
      base_url .. "/v1/chat/completions",
    }, { text = true, stdin = body }, function(result)
      vim.schedule(function()
        local ok, response = pcall(vim.json.decode, result.stdout or "")
        local answer = ok
          and response
          and response.choices
          and response.choices[1]
          and response.choices[1].message
          and response.choices[1].message.content
        if result.code == 0 and type(answer) == "string" and answer ~= "" then
          callback(answer)
        else
          local issue = ok and response and response.error and response.error.message
          callback(nil, issue or vim.trim(result.stderr or "HDT AI returned no answer"))
        end
      end)
    end)
  end)
end

function M.select_model()
  with_hdt_host(function(base_url, host_error)
    if host_error then
      vim.notify(host_error, vim.log.levels.ERROR)
      return
    end
    vim.system(
      { "curl", "--silent", "--show-error", "--fail-with-body", "--max-time", "10", base_url .. "/v1/models" },
      { text = true },
      function(result)
        vim.schedule(function()
          local ok, catalog = pcall(vim.json.decode, result.stdout or "")
          if result.code ~= 0 or not ok or type(catalog) ~= "table" or type(catalog.data) ~= "table" then
            vim.notify(
              "Could not load HDT models: " .. vim.trim(result.stderr or "Invalid catalog"),
              vim.log.levels.ERROR
            )
            return
          end
          local choices = {}
          for _, entry in ipairs(catalog.data) do
            if type(entry.id) == "string" then
              choices[#choices + 1] = entry.id
            end
          end
          table.sort(choices)
          vim.ui.select(choices, {
            prompt = "HDT chat model",
            format_item = function(id)
              return (id == model and "● " or "  ") .. id
            end,
          }, function(choice)
            if not choice then
              return
            end
            model = choice
            if valid_window(state.output_win) then
              vim.wo[state.output_win].winbar = "  HDT AI  ·  " .. model .. " "
            end
            vim.notify("HDT chat model: " .. model)
          end)
        end)
      end
    )
  end)
end

local function context_for_question()
  if state.selection then
    local selection = state.selection
    state.selection = nil
    local label = selection.name .. ":" .. selection.first .. "-" .. selection.last
    local text = string.format(
      "Selected code from %s (lines %d-%d):\n```%s\n%s\n```",
      selection.name,
      selection.first,
      selection.last,
      selection.filetype,
      selection.text
    )
    return text, label
  end

  if #state.messages == 0 and state.source and vim.api.nvim_buf_is_valid(state.source) then
    local name = vim.api.nvim_buf_get_name(state.source)
    if name ~= "" then
      local lines = vim.api.nvim_buf_get_lines(state.source, 0, -1, false)
      local source = table.concat(lines, "\n")
      if #source > 12000 then
        source = source:sub(1, 12000) .. "\n[truncated]"
      end
      local label = vim.fn.fnamemodify(name, ":t")
      return string.format("Current file %s:\n```%s\n%s\n```", name, vim.bo[state.source].filetype, source), label
    end
  end
end

function M.send()
  if state.busy or not state.input_buf or not vim.api.nvim_buf_is_valid(state.input_buf) then
    return
  end
  local question = vim.trim(table.concat(vim.api.nvim_buf_get_lines(state.input_buf, 0, -1, false), "\n"))
  if question == "" then
    return
  end

  local context, label = context_for_question()
  update_input_header()
  local content = context and (context .. "\n\nQuestion: " .. question) or question
  table.insert(state.display, { role = "user", content = question, context = label })
  vim.api.nvim_buf_set_lines(state.input_buf, 0, -1, false, { "" })
  vim.api.nvim_win_set_cursor(state.input_win, { 1, 0 })
  state.busy = true
  local generation = state.generation
  local request_model = model
  state.pending_model = request_model
  render()

  local messages = {
    {
      role = "system",
      content = "You are a patient coding tutor. Answer questions directly and clearly. Use short examples when useful.",
    },
  }
  vim.list_extend(messages, state.messages)
  table.insert(messages, { role = "user", content = content })
  hdt_request(messages, request_model, function(answer, err)
    if generation ~= state.generation then
      return
    end
    state.busy = false
    state.pending_model = nil
    table.insert(state.display, {
      role = "assistant",
      model = request_model,
      content = answer or ("Error: " .. err),
    })
    if answer then
      table.insert(state.messages, { role = "user", content = content })
      table.insert(state.messages, { role = "assistant", content = answer })
    end
    render()
  end)
end

function M.clear()
  state.generation = state.generation + 1
  state.messages = {}
  state.display = {}
  state.source = nil
  state.selection = nil
  state.busy = false
  state.pending_model = nil
  if state.input_buf and vim.api.nvim_buf_is_valid(state.input_buf) then
    vim.api.nvim_buf_set_lines(state.input_buf, 0, -1, false, { "" })
    if valid_window(state.input_win) then
      vim.api.nvim_win_set_cursor(state.input_win, { 1, 0 })
    end
  end
  update_input_header()
  render()
end

local function chat_buffer(name, filetype, editable)
  local buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_name(buf, name)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "hide"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = filetype
  vim.bo[buf].modifiable = editable
  vim.b[buf].copilot_enabled = 0
  return buf
end

local function configure_window(win, title)
  vim.wo[win].number = false
  vim.wo[win].relativenumber = false
  vim.wo[win].signcolumn = "no"
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  vim.wo[win].conceallevel = 0
  vim.wo[win].cursorline = false
  vim.wo[win].cursorcolumn = false
  vim.wo[win].fillchars = "eob: "
  vim.wo[win].winbar = " " .. title .. " "
  vim.wo[win].statusline = " "
end

local function chat_highlights()
  vim.api.nvim_set_hl(0, "HeydayChatUser", { bg = "#143652", fg = "#8bd5ff", bold = true })
  vim.api.nvim_set_hl(0, "HeydayChatAssistant", { bg = "#173a38", fg = "#9ce1c1", bold = true })
  vim.api.nvim_set_hl(0, "HeydayChatInput", { bg = "#102b42", fg = "#cbe0f0" })
  vim.api.nvim_set_hl(0, "HeydayChatTitle", { bg = "#183c58", fg = "#cbe0f0", bold = true })
  vim.api.nvim_set_hl(0, "HeydayChatCodeBlock", { bg = "#102b42", fg = "#b4d0e9" })
  vim.api.nvim_set_hl(0, "HeydayChatInlineCode", { bg = "#24415c", fg = "#a9c7ff" })
  vim.api.nvim_set_hl(0, "HeydayChatBold", { fg = "#e5f0ff", bold = true })
  vim.api.nvim_set_hl(0, "HeydayChatResponseCursor", { bg = "#0b2438" })
end

function M.close()
  vim.cmd("stopinsert")
  if valid_window(state.input_win) then
    vim.api.nvim_win_close(state.input_win, true)
  end
  if valid_window(state.output_win) then
    vim.api.nvim_win_close(state.output_win, true)
  end
  state.input_win, state.output_win = nil, nil
  if valid_window(state.source_win) then
    vim.api.nvim_set_current_win(state.source_win)
  end
end

local function focus_input()
  if not valid_window(state.input_win) then
    return
  end
  vim.api.nvim_set_current_win(state.input_win)
end

function M.open(selection)
  if not is_open() and not valid_window(state.source_win) then
    state.source_win = vim.api.nvim_get_current_win()
  end
  if selection then
    state.selection = selection
  end
  if is_open() then
    update_input_header()
    focus_input()
    return
  end

  if not state.output_buf or not vim.api.nvim_buf_is_valid(state.output_buf) then
    state.output_buf = chat_buffer("HeyDay AI Chat", "heyday_chat_output", false)
    state.input_buf = chat_buffer("HeyDay Chat Input", "heyday_chat_input", true)
    vim.keymap.set("n", "<C-g>q", M.close, { buffer = state.input_buf, desc = "Close AI chat" })
    vim.keymap.set(
      "i",
      "<C-g>q",
      "<C-\\><C-n><Cmd>lua require('heyday.chat').close()<CR>",
      { buffer = state.input_buf, desc = "Close AI chat" }
    )
    vim.keymap.set("n", "q", M.close, { buffer = state.input_buf, desc = "Close AI chat" })
    vim.keymap.set({ "n", "i" }, "<CR>", M.send, { buffer = state.input_buf, desc = "Send AI question" })
    vim.keymap.set("n", "<C-j>", function()
      focus_input()
    end, { buffer = state.output_buf, desc = "Focus chat input" })
    for _, direction in ipairs({ "h", "j", "k", "l" }) do
      vim.keymap.set("i", "<C-" .. direction .. ">", function()
        vim.cmd("stopinsert")
        vim.cmd("wincmd " .. direction)
      end, { buffer = state.input_buf, desc = "Move to adjacent window" })
    end
  end

  chat_highlights()
  local width = math.min(72, math.max(40, math.floor(vim.o.columns * 0.44)))
  vim.cmd("botright " .. width .. "vsplit")
  state.output_win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(state.output_win, state.output_buf)
  configure_window(state.output_win, " HDT AI  ·  " .. model)
  vim.wo[state.output_win].cursorline = true
  vim.wo[state.output_win].winhighlight =
    "WinBar:HeydayChatTitle,WinBarNC:HeydayChatTitle,CursorLine:HeydayChatResponseCursor"
  vim.wo[state.output_win].winfixwidth = true

  vim.cmd("belowright 5split")
  state.input_win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(state.input_win, state.input_buf)
  configure_window(state.input_win, "Ask about your code")
  vim.wo[state.input_win].winhighlight =
    "Normal:HeydayChatInput,NormalNC:HeydayChatInput,EndOfBuffer:HeydayChatInput,WinBar:HeydayChatTitle,WinBarNC:HeydayChatTitle"
  vim.wo[state.input_win].winfixheight = true
  vim.wo[state.input_win].winfixwidth = true
  vim.wo[state.input_win].statusline = "  Enter: send    ·    Ctrl-G Q: close "
  update_input_header()
  render()
  vim.cmd("startinsert")
end

function M.toggle()
  if is_open() then
    M.close()
    return
  end
  state.source = vim.api.nvim_get_current_buf()
  state.source_win = vim.api.nvim_get_current_win()
  state.selection = nil
  M.open()
end

function M.open_selection()
  local buf = vim.api.nvim_get_current_buf()
  local first = vim.fn.getpos("v")[2]
  local last = vim.fn.getpos(".")[2]
  if first > last then
    first, last = last, first
  end
  local text = table.concat(vim.api.nvim_buf_get_lines(buf, first - 1, last, false), "\n")
  local name = vim.api.nvim_buf_get_name(buf)
  local selection = {
    text = text,
    first = first,
    last = last,
    name = name ~= "" and vim.fn.fnamemodify(name, ":t") or "current buffer",
    filetype = vim.bo[buf].filetype,
  }
  state.source = buf
  state.source_win = vim.api.nvim_get_current_win()
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
  vim.schedule(function()
    M.open(selection)
  end)
end

return M
