-- FruitWatch SC v2.0
-- Source-based detection: only messages from ONE chosen chat channel (your "Di sini" tab)
-- are ever read. Text matching is a secondary check, never the primary filter.
--
-- How it works:
--   1. Hooks TextChatService TextChannel.MessageReceived events (not GUI scanning).
--   2. Ignores every message that has a TextSource (= any message typed by a player).
--   3. Before reading message text, checks the channel name. If it is not the chosen
--      source channel, the message is dropped without being read.
--   4. Never touches Backpack, Inventory, or any other game GUI.
--
-- FIRST-TIME SETUP: press "PILIH SUMBER", wait for the real notification to appear in
-- "Di sini", then tap that entry in the list. The script remembers the channel.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local StarterGui = game:GetService("StarterGui")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local LocalPlayer = Players.LocalPlayer

---------------------------------------------------------------------
-- Settings
---------------------------------------------------------------------
local SAVE_FILE = "FruitWatchSC.json"
local ANCHOR = "appeared in zone"   -- secondary text check (set to "" to disable)
local DUPLICATE_COOLDOWN = 5
local MUTATIONS = {"Divine", "Astral", "Big 1000%", "Glitch", "Nebula", "Shiny"}

local CONFIG = {
    Divine = true,
    Astral = true,
    ["Big 1000%"] = true,
    Glitch = true,
    Nebula = true,
    Shiny = true
}
local WEBHOOK = ""
local SOURCE = nil          -- { channel = "<TextChannel.Name>", metadata = "<string>" }
local running = true
local captureMode = false
local connections = {}
local requestFn = (syn and syn.request) or (http and http.request) or http_request or request

---------------------------------------------------------------------
-- Persistence (optional; only if the executor supports file functions)
---------------------------------------------------------------------
local function saveState()
    if type(writefile) ~= "function" then return end
    pcall(function()
        writefile(SAVE_FILE, HttpService:JSONEncode({
            config = CONFIG, webhook = WEBHOOK, source = SOURCE
        }))
    end)
end

local function loadState()
    if type(isfile) ~= "function" or type(readfile) ~= "function" then return end
    pcall(function()
        if not isfile(SAVE_FILE) then return end
        local data = HttpService:JSONDecode(readfile(SAVE_FILE))
        if type(data) ~= "table" then return end
        if type(data.config) == "table" then
            for _, m in ipairs(MUTATIONS) do
                if type(data.config[m]) == "boolean" then CONFIG[m] = data.config[m] end
            end
        end
        if type(data.webhook) == "string" then WEBHOOK = data.webhook end
        if type(data.source) == "table" and type(data.source.channel) == "string" then
            SOURCE = {
                channel = data.source.channel,
                metadata = type(data.source.metadata) == "string" and data.source.metadata or ""
            }
        end
    end)
end

loadState()

---------------------------------------------------------------------
-- Helpers
---------------------------------------------------------------------
local function notify(title, body)
    task.spawn(function()
        for _ = 1, 8 do
            local ok = pcall(function()
                StarterGui:SetCore("SendNotification", {Title = title, Text = body, Duration = 6})
            end)
            if ok then return end
            task.wait(0.5)
        end
    end)
end

local function cleanMessage(messageText)
    messageText = string.gsub(messageText, "<[^>]->", "")
    messageText = string.gsub(messageText, "&lt;", "<")
    messageText = string.gsub(messageText, "&gt;", ">")
    messageText = string.gsub(messageText, "&quot;", '"')
    messageText = string.gsub(messageText, "&amp;", "&")
    return messageText
end

local function sendDiscord(mutationList, message, channelName)
    if WEBHOOK == "" then return end
    if type(requestFn) ~= "function" then
        notify("FruitWatch", "HTTP request tidak tersedia di executor.")
        return
    end
    local payload = {
        username = "FruitWatch",
        embeds = {{
            title = "Mutation detected: " .. table.concat(mutationList, ", "),
            description = message,
            color = 5793266,
            fields = {
                {name = "Channel", value = tostring(channelName), inline = true},
                {name = "Place ID", value = tostring(game.PlaceId), inline = true},
                {name = "Server Job ID", value = tostring(game.JobId ~= "" and game.JobId or "Unavailable"), inline = false}
            },
            footer = {text = "FruitWatch SC"},
            timestamp = DateTime.now():ToIsoDate()
        }}
    }
    local body = HttpService:JSONEncode(payload)
    local url = WEBHOOK
    -- Sent immediately in its own thread: no queue, no waiting on other alerts.
    task.spawn(function()
        local ok, response = pcall(function()
            return requestFn({
                Url = url, Method = "POST",
                Headers = {["Content-Type"] = "application/json"},
                Body = body
            })
        end)
        if not ok then
            warn("[FruitWatch] Discord error:", response)
            notify("FruitWatch", "Gagal kirim Discord. Cek webhook/executor.")
            return
        end
        local code = tonumber(response and (response.StatusCode or response.Status))
        if code and code >= 200 and code < 300 then
            notify("FruitWatch", "Alert terkirim ke Discord.")
        else
            warn("[FruitWatch] Discord response:", code or "unknown")
            notify("FruitWatch", "Discord menolak pesan. Cek webhook.")
        end
    end)
end

---------------------------------------------------------------------
-- UI (kept from v1.7, extended with source selection)
---------------------------------------------------------------------
pcall(function()
    local old = CoreGui:FindFirstChild("FruitWatchUI")
    if old then old:Destroy() end
end)
pcall(function()
    if gethui then
        local old = gethui():FindFirstChild("FruitWatchUI")
        if old then old:Destroy() end
    end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "FruitWatchUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function()
    gui.Parent = (gethui and gethui()) or CoreGui
end)
if not gui.Parent then pcall(function() gui.Parent = CoreGui end) end
if not gui.Parent then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(285, 466)
main.Position = UDim2.new(0.5, -142, 0.5, -233)
main.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
main.BorderSizePixel = 0
main.Parent = gui
Instance.new("UICorner", main).CornerRadius = UDim.new(0, 12)

local stroke = Instance.new("UIStroke", main)
stroke.Color = Color3.fromRGB(68, 82, 110)
stroke.Thickness = 1

local function label(parent, text, size, position, fontSize, color)
    local obj = Instance.new("TextLabel")
    obj.BackgroundTransparency = 1
    obj.Text = text
    obj.Size = size
    obj.Position = position
    obj.Font = Enum.Font.GothamSemibold
    obj.TextSize = fontSize
    obj.TextColor3 = color or Color3.fromRGB(235, 238, 245)
    obj.TextXAlignment = Enum.TextXAlignment.Left
    obj.Parent = parent
    return obj
end

local header = Instance.new("Frame")
header.Size = UDim2.new(1, 0, 0, 42)
header.BackgroundColor3 = Color3.fromRGB(31, 37, 49)
header.BorderSizePixel = 0
header.Parent = main
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 12)
label(header, "FRUITWATCH", UDim2.new(1, -55, 1, 0), UDim2.fromOffset(14, 0), 15)

local close = Instance.new("TextButton")
close.Size = UDim2.fromOffset(34, 30)
close.Position = UDim2.new(1, -40, 0, 6)
close.BackgroundColor3 = Color3.fromRGB(170, 55, 65)
close.Text = "×"
close.TextColor3 = Color3.new(1, 1, 1)
close.TextSize = 22
close.Font = Enum.Font.GothamBold
close.Parent = header
Instance.new("UICorner", close).CornerRadius = UDim.new(0, 7)
close.MouseButton1Click:Connect(function()
    running = false
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    gui:Destroy()
end)

-- Drag window.
local dragging, dragStart, startPos = false, nil, nil
header.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        dragStart = input.Position
        startPos = main.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then dragging = false end
        end)
    end
end)
header.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
    end
end)

label(main, "PILIH MUTASI YANG MAU DIPANTAU", UDim2.new(1, -24, 0, 22), UDim2.fromOffset(14, 52), 10, Color3.fromRGB(155, 168, 190))

for i, mutation in ipairs(MUTATIONS) do
    local y = 78 + (i - 1) * 34
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1, -28, 0, 29)
    row.Position = UDim2.fromOffset(14, y)
    row.BackgroundColor3 = Color3.fromRGB(30, 35, 45)
    row.BorderSizePixel = 0
    row.Parent = main
    Instance.new("UICorner", row).CornerRadius = UDim.new(0, 6)
    label(row, mutation, UDim2.new(1, -55, 1, 0), UDim2.fromOffset(10, 0), 12)
    local toggle = Instance.new("TextButton")
    toggle.Size = UDim2.fromOffset(48, 22)
    toggle.Position = UDim2.new(1, -56, 0.5, -11)
    toggle.BorderSizePixel = 0
    toggle.Font = Enum.Font.GothamBold
    toggle.TextSize = 10
    toggle.Parent = row
    Instance.new("UICorner", toggle).CornerRadius = UDim.new(0, 6)
    local function refresh()
        toggle.Text = CONFIG[mutation] and "ON" or "OFF"
        toggle.BackgroundColor3 = CONFIG[mutation] and Color3.fromRGB(45, 155, 105) or Color3.fromRGB(75, 80, 92)
        toggle.TextColor3 = Color3.new(1, 1, 1)
    end
    refresh()
    toggle.MouseButton1Click:Connect(function()
        CONFIG[mutation] = not CONFIG[mutation]
        refresh()
        saveState()
    end)
end

label(main, "DISCORD WEBHOOK", UDim2.new(1, -24, 0, 18), UDim2.fromOffset(14, 284), 10, Color3.fromRGB(155, 168, 190))
local webhookBox = Instance.new("TextBox")
webhookBox.Size = UDim2.new(1, -28, 0, 32)
webhookBox.Position = UDim2.fromOffset(14, 305)
webhookBox.BackgroundColor3 = Color3.fromRGB(30, 35, 45)
webhookBox.BorderSizePixel = 0
webhookBox.PlaceholderText = "Tempel webhook Discord di sini"
webhookBox.Text = WEBHOOK
webhookBox.ClearTextOnFocus = false
webhookBox.TextColor3 = Color3.fromRGB(240, 242, 248)
webhookBox.PlaceholderColor3 = Color3.fromRGB(125, 135, 153)
webhookBox.TextSize = 10
webhookBox.Font = Enum.Font.Gotham
webhookBox.Parent = main
Instance.new("UICorner", webhookBox).CornerRadius = UDim.new(0, 6)
local pad = Instance.new("UIPadding", webhookBox)
pad.PaddingLeft = UDim.new(0, 8)
pad.PaddingRight = UDim.new(0, 8)

local status = label(main, "Status: ...", UDim2.new(1, -28, 0, 18), UDim2.fromOffset(14, 343), 10, Color3.fromRGB(80, 210, 145))
local save = Instance.new("TextButton")
save.Size = UDim2.new(1, -28, 0, 30)
save.Position = UDim2.fromOffset(14, 365)
save.BackgroundColor3 = Color3.fromRGB(65, 105, 190)
save.BorderSizePixel = 0
save.Text = "SIMPAN WEBHOOK"
save.TextColor3 = Color3.new(1, 1, 1)
save.TextSize = 11
save.Font = Enum.Font.GothamBold
save.Parent = main
Instance.new("UICorner", save).CornerRadius = UDim.new(0, 7)

local sourceLabel = label(main, "", UDim2.new(1, -28, 0, 18), UDim2.fromOffset(14, 403), 10, Color3.fromRGB(155, 168, 190))
local capture = Instance.new("TextButton")
capture.Size = UDim2.new(1, -28, 0, 30)
capture.Position = UDim2.fromOffset(14, 425)
capture.BackgroundColor3 = Color3.fromRGB(95, 80, 165)
capture.BorderSizePixel = 0
capture.Text = "PILIH SUMBER (\"Di sini\")"
capture.TextColor3 = Color3.new(1, 1, 1)
capture.TextSize = 11
capture.Font = Enum.Font.GothamBold
capture.Parent = main
Instance.new("UICorner", capture).CornerRadius = UDim.new(0, 7)

-- Capture list (hidden until "PILIH SUMBER" is pressed). Child of main, so it moves with it.
local logPanel = Instance.new("Frame")
logPanel.Size = UDim2.new(1, 0, 0, 220)
logPanel.Position = UDim2.new(0, 0, 1, 6)
logPanel.BackgroundColor3 = Color3.fromRGB(20, 23, 30)
logPanel.BorderSizePixel = 0
logPanel.Visible = false
logPanel.Parent = main
Instance.new("UICorner", logPanel).CornerRadius = UDim.new(0, 12)
local logStroke = Instance.new("UIStroke", logPanel)
logStroke.Color = Color3.fromRGB(68, 82, 110)
label(logPanel, "Tap notifikasi asli dari tab \"Di sini\":", UDim2.new(1, -20, 0, 20), UDim2.fromOffset(10, 4), 10, Color3.fromRGB(155, 168, 190))
local logList = Instance.new("ScrollingFrame")
logList.Size = UDim2.new(1, -16, 1, -32)
logList.Position = UDim2.fromOffset(8, 26)
logList.BackgroundTransparency = 1
logList.BorderSizePixel = 0
logList.ScrollBarThickness = 4
logList.CanvasSize = UDim2.new(0, 0, 0, 0)
logList.AutomaticCanvasSize = Enum.AutomaticSize.Y
logList.Parent = logPanel
local logLayout = Instance.new("UIListLayout", logList)
logLayout.Padding = UDim.new(0, 4)
logLayout.SortOrder = Enum.SortOrder.LayoutOrder

local logButtons = {}
local logCount = 0

---------------------------------------------------------------------
-- Status
---------------------------------------------------------------------
local hookedCount = 0

local function refreshSource()
    sourceLabel.Text = "SUMBER: " .. (SOURCE and SOURCE.channel or "BELUM DIPILIH")
end

local function refreshStatus()
    if not running then return end
    local legacy = false
    pcall(function()
        legacy = (TextChatService.ChatVersion == Enum.ChatVersion.LegacyChatService)
    end)
    if legacy then
        status.Text = "Status: GAME PAKAI LEGACY CHAT (tidak didukung)"
        status.TextColor3 = Color3.fromRGB(245, 105, 105)
    elseif hookedCount == 0 then
        status.Text = "Status: MENUNGGU CHANNEL CHAT..."
        status.TextColor3 = Color3.fromRGB(240, 190, 80)
    elseif not SOURCE then
        status.Text = "Status: AKTIF - SUMBER BELUM DIPILIH"
        status.TextColor3 = Color3.fromRGB(240, 190, 80)
    else
        status.Text = "Status: AKTIF - memantau 1 sumber"
        status.TextColor3 = Color3.fromRGB(80, 210, 145)
    end
end

refreshSource()
refreshStatus()

save.MouseButton1Click:Connect(function()
    WEBHOOK = string.gsub(webhookBox.Text, "^%s*(.-)%s*$", "%1")
    if WEBHOOK ~= "" and not string.match(WEBHOOK, "^https://discord%.com/api/webhooks/") and not string.match(WEBHOOK, "^https://discordapp%.com/api/webhooks/") then
        status.Text = "Status: FORMAT WEBHOOK TIDAK VALID"
        status.TextColor3 = Color3.fromRGB(245, 105, 105)
        WEBHOOK = ""
        task.delay(3, refreshStatus)
        return
    end
    saveState()
    status.Text = WEBHOOK == "" and "Status: WEBHOOK KOSONG" or "Status: WEBHOOK TERSIMPAN"
    status.TextColor3 = Color3.fromRGB(80, 210, 145)
    notify("FruitWatch", WEBHOOK == "" and "Webhook dikosongkan." or "Webhook disimpan.")
    task.delay(3, refreshStatus)
end)

---------------------------------------------------------------------
-- Source selection
---------------------------------------------------------------------
local function setSource(info)
    SOURCE = {channel = info.channel, metadata = info.metadata}
    captureMode = false
    logPanel.Visible = false
    capture.Text = "PILIH SUMBER (\"Di sini\")"
    saveState()
    refreshSource()
    refreshStatus()
    notify("FruitWatch", "Sumber dikunci: " .. info.channel)
end

local function addLog(info)
    logCount = logCount + 1
    local shown = info.text
    if #shown > 160 then shown = string.sub(shown, 1, 160) .. "..." end
    local btn = Instance.new("TextButton")
    btn.Size = UDim2.new(1, -6, 0, 0)
    btn.AutomaticSize = Enum.AutomaticSize.Y
    btn.LayoutOrder = -logCount          -- newest on top
    btn.BackgroundColor3 = Color3.fromRGB(30, 35, 45)
    btn.BorderSizePixel = 0
    btn.Font = Enum.Font.Gotham
    btn.TextSize = 10
    btn.TextColor3 = Color3.fromRGB(235, 238, 245)
    btn.TextWrapped = true
    btn.RichText = false
    btn.TextXAlignment = Enum.TextXAlignment.Left
    btn.TextYAlignment = Enum.TextYAlignment.Top
    btn.Text = "[" .. info.channel .. "] " .. shown .. (info.metadata ~= "" and ("\nmeta: " .. info.metadata) or "")
    btn.Parent = logList
    Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 5)
    local p = Instance.new("UIPadding", btn)
    p.PaddingLeft = UDim.new(0, 6)
    p.PaddingRight = UDim.new(0, 6)
    p.PaddingTop = UDim.new(0, 4)
    p.PaddingBottom = UDim.new(0, 4)
    btn.MouseButton1Click:Connect(function() setSource(info) end)
    table.insert(logButtons, btn)
    if #logButtons > 30 then
        local oldest = table.remove(logButtons, 1)
        oldest:Destroy()
    end
end

capture.MouseButton1Click:Connect(function()
    captureMode = not captureMode
    logPanel.Visible = captureMode
    capture.Text = captureMode and "BATAL PILIH SUMBER" or "PILIH SUMBER (\"Di sini\")"
    if captureMode then
        notify("FruitWatch", "Tunggu notifikasi asli muncul di \"Di sini\", lalu tap di daftar.")
    end
end)

---------------------------------------------------------------------
-- Detection
---------------------------------------------------------------------
local seenIds, seenCount = {}, 0
local lastAlert = {}

local function isDuplicate(message, text)
    local id = message.MessageId
    if type(id) == "string" and id ~= "" then
        if seenIds[id] then return true end
        seenIds[id] = true
        seenCount = seenCount + 1
        if seenCount > 500 then seenIds = {}; seenCount = 0 end
    end
    local key = string.lower(text)
    local now = os.clock()
    if lastAlert[key] and (now - lastAlert[key]) < DUPLICATE_COOLDOWN then return true end
    lastAlert[key] = now
    return false
end

local function handle(message)
    if not running or not message then return end

    -- (1) Any message with a TextSource was typed by a player: drop it, text unread.
    local okSrc, textSource = pcall(function() return message.TextSource end)
    if not okSrc or textSource ~= nil then return end

    -- (2) Channel check happens BEFORE the text is read.
    local okCh, channel = pcall(function() return message.TextChannel end)
    if not okCh or not channel then return end
    local channelName = channel.Name
    if not captureMode and (not SOURCE or channelName ~= SOURCE.channel) then return end

    local okTxt, rawText = pcall(function() return message.Text end)
    if not okTxt or type(rawText) ~= "string" or rawText == "" then return end
    local metadata = ""
    pcall(function() metadata = message.Metadata or "" end)
    local info = {channel = channelName, metadata = metadata, text = cleanMessage(rawText)}

    if captureMode then addLog(info) end

    -- (3) Must match the chosen source exactly.
    if not SOURCE or channelName ~= SOURCE.channel then return end
    if SOURCE.metadata ~= "" and metadata ~= SOURCE.metadata then return end

    -- (4) Secondary text check + mutation match.
    local lower = string.lower(info.text)
    if ANCHOR ~= "" and not string.find(lower, ANCHOR, 1, true) then return end
    local matched = {}
    for _, m in ipairs(MUTATIONS) do
        if CONFIG[m] and string.find(lower, string.lower(m), 1, true) then
            table.insert(matched, m)
        end
    end
    if #matched == 0 then return end

    -- (5) Dedup, then send right away.
    if isDuplicate(message, info.text) then return end
    sendDiscord(matched, info.text, channelName)
    notify("FruitWatch | " .. table.concat(matched, ", "), info.text)
    warn("[FruitWatch ALERT] " .. table.concat(matched, ", ") .. " :: " .. info.text)
end

local hooked = {}
local function hookChannel(ch)
    if hooked[ch] then return end
    hooked[ch] = true
    hookedCount = hookedCount + 1
    table.insert(connections, ch.MessageReceived:Connect(handle))
    refreshStatus()
end

task.spawn(function()
    local ok, err = pcall(function()
        local folder = TextChatService:WaitForChild("TextChannels", 15)
        if not folder then
            refreshStatus()
            return
        end
        for _, d in ipairs(folder:GetDescendants()) do
            if d:IsA("TextChannel") then hookChannel(d) end
        end
        table.insert(connections, folder.DescendantAdded:Connect(function(d)
            if d:IsA("TextChannel") then hookChannel(d) end
        end))
    end)
    if not ok then warn("[FruitWatch] hook error:", err) end
    refreshStatus()
end)

notify("FruitWatch SC v2.0", SOURCE and ("Sumber: " .. SOURCE.channel) or "Pilih sumber dulu (tombol ungu).")
print("[FruitWatch] v2.0 loaded; source-locked detection.")