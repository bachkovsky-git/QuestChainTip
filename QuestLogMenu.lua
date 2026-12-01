--[[
"Quest chain" entry in the game's own right-click menus (local addition to Quest Chain Tip):
  * a quest in the quest log next to the world map   (menu tag MENU_QUEST_MAP_LOG_TITLE)
  * a quest in the objective tracker on the screen   (menu tag MENU_QUEST_OBJECTIVE_TRACKER)

Uses Menu.ModifyMenu, the API the client gives addons for extending its context menus.
Everything is wrapped in pcall: a failure here must never break the native menu.
]]

local ADDON, ns = ...
local QCT = ns
local L = QCT.Locale

local function KnownQuest(questID)
    local D = QCT.Data
    if not (D and type(D.GetQuest) == "function") then return false end
    local ok, quest = pcall(D.GetQuest, D, questID)
    return ok and quest ~= nil
end

local function OpenChain(questID)
    if not questID or not QCT.Window then return end
    if QCT.db and (QCT.db.muted or QCT.db.enabled == false) then return end
    -- Opened from a menu, not from a map icon: keep it open when the map closes.
    QCT.Window.fromMap = false
    local ok, err = pcall(QCT.Window.Open, QCT.Window, questID)
    if not ok and QCT.Log then QCT.Log:Add("window", "open from menu failed:", tostring(err)) end
end

local function AddEntry(rootDescription, questID)
    questID = tonumber(questID)
    if not questID or questID <= 0 or not rootDescription then return end
    if type(rootDescription.CreateButton) ~= "function" then return end
    if type(rootDescription.CreateDivider) == "function" then rootDescription:CreateDivider() end
    local button = rootDescription:CreateButton(L["Quest chain"], function() OpenChain(questID) end)
    -- Questie does not know every quest; grey the entry out instead of opening an empty window.
    if button and type(button.SetEnabled) == "function" and not KnownQuest(questID) then
        button:SetEnabled(false)
    end
end

local menu = _G.Menu
if type(menu) ~= "table" or type(menu.ModifyMenu) ~= "function" then return end

pcall(menu.ModifyMenu, "MENU_QUEST_MAP_LOG_TITLE", function(owner, rootDescription)
    pcall(AddEntry, rootDescription, type(owner) == "table" and owner.questID or nil)
end)

-- The tracker builds its menu from a closure and gives us no quest id. Its click handler
-- calls ChatFrameUtil.TryInsertQuestLinkForQuestID(block.id) right before it opens the menu,
-- so remember the id from there.
local lastTrackerQuest, lastTrackerTime = nil, 0
local chatUtil = _G.ChatFrameUtil
if type(chatUtil) == "table" and type(chatUtil.TryInsertQuestLinkForQuestID) == "function"
    and type(hooksecurefunc) == "function" then
    pcall(hooksecurefunc, chatUtil, "TryInsertQuestLinkForQuestID", function(questID)
        lastTrackerQuest = questID
        lastTrackerTime = (type(GetTime) == "function" and GetTime()) or 0
    end)

    pcall(menu.ModifyMenu, "MENU_QUEST_OBJECTIVE_TRACKER", function(owner, rootDescription)
        local now = (type(GetTime) == "function" and GetTime()) or 0
        if lastTrackerQuest and now - lastTrackerTime < 1 then
            pcall(AddEntry, rootDescription, lastTrackerQuest)
        end
    end)
end
