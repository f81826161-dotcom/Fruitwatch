-- FruitWatch SC v1.1
-- Chat listener + optional Discord webhook.
-- Set getgenv().FruitWatchWebhook in the local Delta loader; never put a real webhook in this public file.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local StarterGui = game:GetService("StarterGui")
local HttpService = game:GetService("HttpService")

local TARGETS = { "Divine", "Astral", "Big 1000%", "Glitch", "Nebula" }
local WEBHOOK = ""
pcall(function()
    if getgenv and type(getgenv().FruitWatchWebhook) == "string" then
        WEBHOOK = getgenv().FruitWatchWebhook
    end
end)

local seen = {}
local requestFn = (syn and syn.request) or http_request or request

local function notify(title, body)
    task.spawn(function()
        for _ = 1, 8 do
            local ok = pcall(function()
                StarterGui:SetCore("SendNotification", {
                    Title = title, Text = body, Duration = 8
                })
            end)
            if ok then return end
            task.wait(0.5)
        end
    end)
end

local function sendDiscord(mutation, message)
    if WEBHOOK == "" then
        warn("[FruitWatch] Discord webhook belum diatur.")
        return
    end
    if type(requestFn) ~= "function" then
        warn("[FruitWatch] HTTP request API tidak tersedia di executor ini.")
        notify("FruitWatch", "Executor tidak menyediakan HTTP request.")
        return
    end

    local payload = {
        username = "FruitWatch",
        embeds = {{
            title = "Mutation detected: " .. mutation,
            description = message,
            color = 5793266,
            fields = {
                { name = "Place ID", value = tostring(game.PlaceId), inline = true },
                { name = "Server Job ID", value = tostring(game.JobId ~= "" and game.JobId or "Unavailable"), inline = false }
            },
            footer = { text = "FruitWatch SC" },
            timestamp = DateTime.now():ToIsoDate()
        }}
    }

    task.spawn(function()
        local ok, response = pcall(function()
            return requestFn({
                Url = WEBHOOK,
                Method = "POST",
                Headers = { ["Content-Type"] = "application/json" },
                Body = HttpService:JSONEncode(payload)
            })
        end)
        if not ok then
            warn("[FruitWatch] Discord send failed:", response)
            notify("FruitWatch", "Gagal mengirim Discord. Cek executor/webhook.")
            return
        end
        local status = tonumber(response and (response.StatusCode or response.Status))
        if status and status >= 200 and status < 300 then
            print("[FruitWatch] Discord alert sent.")
        else
            warn("[FruitWatch] Discord response:", status or "unknown")
            notify("FruitWatch", "Discord menolak pesan. Cek webhook.")
        end
    end)
end

local function inspect(text)
    if type(text) ~= "string" or text == "" then return end
    local lower = string.lower(text)

    for _, mutation in ipairs(TARGETS) do
        if string.find(lower, string.lower(mutation), 1, true) then
            local key = string.lower(text)
            if not seen[key] then
                seen[key] = true
                notify("FruitWatch | " .. mutation, text)
                sendDiscord(mutation, text)
                warn("[FruitWatch ALERT] " .. mutation .. " :: " .. text)
            end
            return
        end
    end
end

local connected = false
pcall(function()
    TextChatService.MessageReceived:Connect(function(message)
        if message and message.Text then inspect(message.Text) end
    end)
    connected = true
end)

local function hookPlayer(player)
    player.Chatted:Connect(inspect)
end
for _, player in ipairs(Players:GetPlayers()) do hookPlayer(player) end
Players.PlayerAdded:Connect(hookPlayer)

if WEBHOOK ~= "" then
    notify("FruitWatch SC v1.1", "Listener aktif + Discord dikonfigurasi.")
else
    notify("FruitWatch SC v1.1", "Listener aktif, webhook belum diatur.")
end

print("[FruitWatch] Loaded. Targets: Divine, Astral, Big 1000%, Glitch, Nebula")
