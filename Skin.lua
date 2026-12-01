--[[
Small helpers for the local restyle of Quest Chain Tip (not part of the stock addon).
Loaded right after Format.lua; the patched Tooltip.lua calls into F from here.
]]

local ADDON, ns = ...
local QCT = ns
local F = QCT.Format
if not F then return end

local QUESTION_MARK = "Interface\\Icons\\INV_Misc_QuestionMark"

local function IconFor(itemID)
    local fn = (_G.C_Item and _G.C_Item.GetItemIconByID) or _G.GetItemIcon
    if type(fn) == "function" then
        local ok, icon = pcall(fn, itemID)
        if ok and icon then return icon end
    end
    return QUESTION_MARK
end

---Reward item as shown in the hover panel: icon in front of the coloured item link.
---@param item table { text = string, itemID = number? } from Data.lua
---@param size number? icon size in pixels
function F.ItemWithIcon(item, size)
    local text = (type(item) == "table" and item.text) or tostring(item or "")
    local itemID = (type(item) == "table" and tonumber(item.itemID)) or tonumber(text:match("|Hitem:(%d+)"))
    size = size or 16
    local icon = itemID and IconFor(itemID) or QUESTION_MARK
    return "|T" .. tostring(icon) .. ":" .. size .. ":" .. size .. ":0:0:64:64:5:59:5:59|t " .. text
end

local DOT = {
    active = "Yellow",
    completed = "Gray",
    available = "Green",
    locked = "Red",
    unknown = "Gray",
}

---Coloured status dot (the game's own indicator gems) for a quest state.
function F.StateDot(state, size)
    size = size or 16
    return "|TInterface\\COMMON\\Indicator-" .. (DOT[state] or "Gray") .. ":" .. size .. ":" .. size .. ":0:0|t"
end

---Hover panel font size: the tooltip font plus the player's adjustment from the settings.
function F.PanelFontSize(size)
    local delta = tonumber(QCT.db and QCT.db.fontDelta) or 0
    local result = (tonumber(size) or 12) + delta
    if result < 8 then result = 8 end
    if result > 28 then result = 28 end
    return result
end

--------------------------------------------------------------------------------
-- Hover guard
--------------------------------------------------------------------------------

--[[
Exact "mouse left the map icon" handling for the hover panel (local addition to Quest Chain Tip).

Stock behaviour: once the panel replaces Questie's tooltip on a map icon, it follows the cursor
and is only dropped after the cursor has moved ~140 px from where it appeared; on the way the
stock code re-fires the icon's OnEnter, so the panel flickers, lingers, and can ride along into
the quest list where it covers the game's own tooltip.

Here the panel is tied to the icon itself:
  * the icon's own OnLeave / OnHide closes the panel at once;
  * as a safety net, every frame the icon is asked whether the cursor is still over it;
  * the panel never stays up while the cursor is over the quest list next to the map.
]]

do
    local G = {}
    QCT.HoverGuard = G

    local hooked = setmetatable({}, { __mode = "k" })
    local tracked, trusted, misses = nil, false, 0

    ---true / false, or nil when the client cannot tell.
    local function Over(frame)
        if not frame or type(frame.IsMouseOver) ~= "function" then return nil end
        if type(frame.IsVisible) == "function" then
            local okV, visible = pcall(frame.IsVisible, frame)
            if okV and not visible then return false end
        end
        local ok, value = pcall(frame.IsMouseOver, frame, 2, -2, -2, 2)
        if not ok then return nil end
        return value and true or false
    end

    local function OverQuestList()
        if QCT.db and QCT.db.panelMode == "all" then return false end
        local list = _G.QuestMapFrame
        return list ~= nil and Over(list) == true
    end

    ---Drop the panel that was shown for this icon and forget the takeover.
    function G.Leave(icon)
        local T = QCT.Tooltip
        if not T then return end
        if icon and T.mapHoverOwner ~= icon then return end
        T.mapHoverOwner = nil
        T.mapHoverCursor = nil
        T.extrasCache = nil
        T.cycleList = nil
        T.cycleIndex = nil
        T.panelAtCursor = nil
        tracked = nil
        pcall(T.Hide, T)
        if QCT.Log then QCT.Log:Add("map", "hover guard: cursor left the icon, panel closed") end
    end

    local function Hook(icon)
        if hooked[icon] then return end
        hooked[icon] = true
        if type(icon.HookScript) ~= "function" then return end
        pcall(icon.HookScript, icon, "OnLeave", function(self) G.Leave(self) end)
        pcall(icon.HookScript, icon, "OnHide", function(self) G.Leave(self) end)
    end

    function G.OnUpdate()
        local T = QCT.Tooltip
        if not T then return end
        local panel = T.panel
        local icon = T.mapHoverOwner
        if not icon then
            tracked = nil
            return
        end
        Hook(icon)
        if not (panel and panel:IsShown()) then return end

        if tracked ~= icon then
            -- Only rely on the per-frame check if it agrees that we start on the icon.
            tracked, trusted, misses = icon, Over(icon) == true, 0
        end

        if OverQuestList() then
            G.Leave(icon)
            return
        end

        if trusted then
            if Over(icon) == false then
                misses = misses + 1
                if misses >= 2 then G.Leave(icon) end
            else
                misses = 0
            end
        end
    end

    local frame = CreateFrame("Frame")
    frame:SetScript("OnUpdate", function() pcall(G.OnUpdate) end)
    G.frame = frame
end
