-- FruitWatch SC v1.7
-- In-game settings UI: mutation toggles + Discord webhook.
-- Client-side announcement listener; actual system-message visibility depends on the game/chat implementation.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local StarterGui = game:GetService("StarterGui")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")
local LocalPlayer = Players.LocalPlayer

local CONFIG = {
    Divine = true,
    Astral = true,
    ["Big 1000%"] = true,
    Glitch = true,
    Nebula = true,
    Shiny = true
}
local WEBHOOK = ""
local lastAlert = {}
local DUPLICATE_COOLDOWN = 5
local running = true
local requestFn = (syn and syn.request) or (http and http.request) or http_request or request

local function notify(title, body)
    task.spawn(function()
        for _ = 1, 8 do
            local ok = pcall(function()
                StarterGui:SetCore("SendNotification", {Title=title, Text=body, Duration=6})
            end)
            if ok then return end
            task.wait(0.5)
        end
    end)
end

local function sendDiscord(mutation, message)
    if WEBHOOK == "" then return end
    if type(requestFn) ~= "function" then
        notify("FruitWatch", "HTTP request tidak tersedia di executor.")
        return
    end
    local payload = {
        username = "FruitWatch",
        embeds = {{
            title = "Mutation detected: " .. mutation,
            description = message,
            color = 5793266,
            fields = {
                {name="Place ID", value=tostring(game.PlaceId), inline=true},
                {name="Server Job ID", value=tostring(game.JobId ~= "" and game.JobId or "Unavailable"), inline=false}
            },
            footer = {text="FruitWatch SC"},
            timestamp = DateTime.now():ToIsoDate()
        }}
    }
    task.spawn(function()
        local ok, response = pcall(function()
            return requestFn({
                Url=WEBHOOK, Method="POST",
                Headers={["Content-Type"]="application/json"},
                Body=HttpService:JSONEncode(payload)
            })
        end)
        if not ok then
            warn("[FruitWatch] Discord error:", response)
            notify("FruitWatch", "Gagal kirim Discord. Cek webhook/executor.")
            return
        end
        local status = tonumber(response and (response.StatusCode or response.Status))
        if status and status >= 200 and status < 300 then
            notify("FruitWatch", "Alert " .. mutation .. " terkirim ke Discord.")
        else
            warn("[FruitWatch] Discord response:", status or "unknown")
            notify("FruitWatch", "Discord menolak pesan. Cek webhook.")
        end
    end)
end

local function cleanMessage(messageText)
    -- Roblox system announcements may contain RichText markup; strip it for readable alerts.
    messageText = string.gsub(messageText, "<[^>]->", "")
    messageText = string.gsub(messageText, "&lt;", "<")
    messageText = string.gsub(messageText, "&gt;", ">")
    messageText = string.gsub(messageText, "&quot;", '"')
    messageText = string.gsub(messageText, "&amp;", "&")
    return messageText
end

local function inspect(messageText)
    if not running or type(messageText) ~= "string" or messageText == "" then return end
    local cleanText = cleanMessage(messageText)
    local lower = string.lower(cleanText)

    -- Strict allowlist: only the world-spawn announcement format shown in
    -- the user's screenshot. Ignore hatch, player, friend, pet and other chat text.
    if not string.find(lower, "appeared in zone", 1, true) then return end
    if not string.match(lower, "^%s*a%s+") then return end

    for mutation, enabled in pairs(CONFIG) do
        if enabled and string.find(lower, string.lower(mutation), 1, true) then
            local key = string.lower(mutation .. "|" .. cleanText)
            local now = os.clock()
            if not lastAlert[key] or (now - lastAlert[key]) >= DUPLICATE_COOLDOWN then
                lastAlert[key] = now
                notify("FruitWatch | " .. mutation, cleanText)
                sendDiscord(mutation, cleanText)
                warn("[FruitWatch ALERT] " .. mutation .. " :: " .. cleanText)
            end
            return
        end
    end
end

-- Remove previous UI when re-executed.
pcall(function()
    local old = CoreGui:FindFirstChild("FruitWatchUI")
    if old then old:Destroy() end
end)

local gui = Instance.new("ScreenGui")
gui.Name = "FruitWatchUI"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function() gui.Parent = CoreGui end)
if not gui.Parent then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

local main = Instance.new("Frame")
main.Name = "Main"
main.Size = UDim2.fromOffset(285, 405)
main.Position = UDim2.new(0.5, -142, 0.5, -202)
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
close.TextColor3 = Color3.new(1,1,1)
close.TextSize = 22
close.Font = Enum.Font.GothamBold
close.Parent = header
Instance.new("UICorner", close).CornerRadius = UDim.new(0, 7)
close.MouseButton1Click:Connect(function() gui:Destroy() end)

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

label(main, "PILIH MUTASI YANG MAU DIPANTAU", UDim2.new(1,-24,0,22), UDim2.fromOffset(14,52), 10, Color3.fromRGB(155,168,190))

local mutationNames = {"Divine", "Astral", "Big 1000%", "Glitch", "Nebula", "Shiny"}
for i, mutation in ipairs(mutationNames) do
    local y = 78 + (i-1)*34
    local row = Instance.new("Frame")
    row.Size = UDim2.new(1,-28,0,29)
    row.Position = UDim2.fromOffset(14,y)
    row.BackgroundColor3 = Color3.fromRGB(30,35,45)
    row.BorderSizePixel = 0
    row.Parent = main
    Instance.new("UICorner", row).CornerRadius = UDim.new(0,6)
    label(row, mutation, UDim2.new(1,-55,1,0), UDim2.fromOffset(10,0), 12)
    local toggle = Instance.new("TextButton")
    toggle.Size = UDim2.fromOffset(48,22)
    toggle.Position = UDim2.new(1,-56,0.5,-11)
    toggle.BorderSizePixel = 0
    toggle.Font = Enum.Font.GothamBold
    toggle.TextSize = 10
    toggle.Parent = row
    Instance.new("UICorner", toggle).CornerRadius = UDim.new(0,6)
    local function refresh()
        toggle.Text = CONFIG[mutation] and "ON" or "OFF"
        toggle.BackgroundColor3 = CONFIG[mutation] and Color3.fromRGB(45,155,105) or Color3.fromRGB(75,80,92)
        toggle.TextColor3 = Color3.new(1,1,1)
    end
    refresh()
    toggle.MouseButton1Click:Connect(function()
        CONFIG[mutation] = not CONFIG[mutation]
        refresh()
    end)
end

label(main, "DISCORD WEBHOOK", UDim2.new(1,-24,0,18), UDim2.fromOffset(14,284), 10, Color3.fromRGB(155,168,190))
local webhookBox = Instance.new("TextBox")
webhookBox.Size = UDim2.new(1,-28,0,32)
webhookBox.Position = UDim2.fromOffset(14,305)
webhookBox.BackgroundColor3 = Color3.fromRGB(30,35,45)
webhookBox.BorderSizePixel = 0
webhookBox.PlaceholderText = "Tempel webhook Discord di sini"
webhookBox.Text = ""
webhookBox.ClearTextOnFocus = false
webhookBox.TextColor3 = Color3.fromRGB(240,242,248)
webhookBox.PlaceholderColor3 = Color3.fromRGB(125,135,153)
webhookBox.TextSize = 10
webhookBox.Font = Enum.Font.Gotham
webhookBox.Parent = main
Instance.new("UICorner", webhookBox).CornerRadius = UDim.new(0,6)
local pad = Instance.new("UIPadding", webhookBox)
pad.PaddingLeft = UDim.new(0,8)
pad.PaddingRight = UDim.new(0,8)

local status = label(main, "Status: LISTENER AKTIF", UDim2.new(1,-28,0,18), UDim2.fromOffset(14,343), 10, Color3.fromRGB(80,210,145))
local save = Instance.new("TextButton")
save.Size = UDim2.new(1,-28,0,30)
save.Position = UDim2.fromOffset(14,365)
save.BackgroundColor3 = Color3.fromRGB(65,105,190)
save.BorderSizePixel = 0
save.Text = "SIMPAN WEBHOOK"
save.TextColor3 = Color3.new(1,1,1)
save.TextSize = 11
save.Font = Enum.Font.GothamBold
save.Parent = main
Instance.new("UICorner", save).CornerRadius = UDim.new(0,7)
save.MouseButton1Click:Connect(function()
    WEBHOOK = string.gsub(webhookBox.Text, "^%s*(.-)%s*$", "%1")
    if WEBHOOK ~= "" and not string.match(WEBHOOK, "^https://discord%.com/api/webhooks/") and not string.match(WEBHOOK, "^https://discordapp%.com/api/webhooks/") then
        status.Text = "Status: FORMAT WEBHOOK TIDAK VALID"
        status.TextColor3 = Color3.fromRGB(245,105,105)
        return
    end
    status.Text = WEBHOOK == "" and "Status: WEBHOOK KOSONG" or "Status: WEBHOOK TERSIMPAN"
    status.TextColor3 = Color3.fromRGB(80,210,145)
    notify("FruitWatch", WEBHOOK == "" and "Webhook dikosongkan." or "Webhook disimpan untuk sesi ini.")
end)

-- Listen only to system messages (TextSource == nil).
-- Player/global chat is intentionally ignored to avoid false alerts from other players' pet trades.
pcall(function()
    TextChatService.MessageReceived:Connect(function(message)
        if message and message.Text and message.TextSource == nil then
            inspect(message.Text)
        end
    end)
end)

notify("FruitWatch SC v1.7", "Hanya alert appeared in Zone yang dipantau.")
print("[FruitWatch] v1.7 loaded; strict world-spawn announcement filter.")
