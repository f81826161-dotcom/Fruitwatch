-- FruitWatch SC v1.0
-- Monitors Roblox chat announcements for selected mutations.
-- Client-side listener only; it cannot read announcements that the game does not expose to the client chat events.

local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")
local StarterGui = game:GetService("StarterGui")

local TARGETS = {
    "Divine",
    "Astral",
    "Big 1000%",
    "Glitch",
    "Nebula"
}

local seen = {}
local startedAt = os.clock()

local function notify(title, body)
    task.spawn(function()
        for _ = 1, 8 do
            local ok = pcall(function()
                StarterGui:SetCore("SendNotification", {
                    Title = title,
                    Text = body,
                    Duration = 8
                })
            end)
            if ok then return end
            task.wait(0.5)
        end
        warn("[FruitWatch] Could not display Roblox notification.")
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
                warn("[FruitWatch ALERT] " .. mutation .. " :: " .. text)
            end
            return
        end
    end
end

-- Modern Roblox TextChatService, including system messages when exposed here.
local connected = false
pcall(function()
    TextChatService.MessageReceived:Connect(function(message)
        if message and message.Text then
            inspect(message.Text)
        end
    end)
    connected = true
end)

-- Legacy player chat fallback. System announcements may not fire through this event.
local function hookPlayer(player)
    player.Chatted:Connect(inspect)
end

for _, player in ipairs(Players:GetPlayers()) do
    hookPlayer(player)
end
Players.PlayerAdded:Connect(hookPlayer)

if connected then
    notify("FruitWatch SC v1.0", "Listener aktif. Menunggu 5 mutasi target.")
else
    notify("FruitWatch SC v1.0", "Chat listener modern tidak tersedia; fallback aktif.")
end

print("[FruitWatch] Loaded. Targets: Divine, Astral, Big 1000%, Glitch, Nebula")
