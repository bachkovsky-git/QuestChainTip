-- Smoke test: load the patched addon against a stub WoW API and exercise the restyled code paths.
local DIR = arg[1]
local MODE = arg[2] or "native"     -- "native": all Blizzard templates exist; "plain": none do
local calls = {}
local NUM = { GetWidth = 600, GetHeight = 400, GetStringWidth = 60, GetUnboundedStringWidth = 60, GetStringHeight = 14,
    GetVerticalScroll = 0, GetVerticalScrollRange = 300, GetLeft = 100, GetRight = 400, GetTop = 500, GetBottom = 300,
    GetFrameLevel = 5, GetEffectiveScale = 1, GetScale = 1, GetTextWidth = 80, GetNumPoints = 0, GetAlpha = 1 }
local frames = {}
local function mock(kind, name)
    local o = { __kind = kind, __name = name, __scripts = {}, __shown = true }
    return setmetatable(o, { __index = function(t, k)
        if k == "SetScript" then return function(self, ev, fn) self.__scripts[ev] = fn end end
        if k == "GetScript" then return function(self, ev) return self.__scripts[ev] end end
        if k == "HookScript" then return function(self, ev, fn) self.__hooks = self.__hooks or {}; self.__hooks[ev] = fn end end
        if k == "IsMouseOver" then return function(self) return self.__over end end
        if k == "Show" then return function(self) self.__shown = true end end
        if k == "Hide" then return function(self) self.__shown = false end end
        if k == "SetShown" then return function(self, v) self.__shown = v and true or false end end
        if k == "IsShown" or k == "IsVisible" then return function(self) return self.__shown end end
        if k == "GetName" then return function(self) return self.__name end end
        if k == "GetFont" then return function() return "Fonts\\FRIZQT___CYR.TTF", 12, "" end end
        if k == "SetText" then return function(self, v) self.__text = v; calls[#calls + 1] = tostring(v) end end
        if k == "GetText" then return function(self) return self.__text end end
        if k == "CreateTexture" or k == "CreateFontString" then return function(self) return mock(k) end end
        if k == "GetBackdropColor" or k == "GetBackdropBorderColor" then return function() return 0, 0, 0, 1 end end
        if k == "GetOwner" then return function() return nil end end
        if k == "GetItem" then return function() return nil end end
        if k == "IsForbidden" then return function() return false end end
        if k == "GetObjectType" then return function() return kind end end
        if type(k) == "string" and NUM[k] then return function() return NUM[k] end end
        if type(k) == "string" and (k:match("^Set") or k:match("^Enable") or k:match("^Register") or k:match("^Clear")
            or k:match("^Start") or k:match("^Stop") or k:match("^Update") or k == "Init" or k:match("^Unregister")) then
            return function() end
        end
        return nil
    end })
end
local KNOWN = { ButtonFrameTemplate = true, ScrollFrameTemplate = true, UIPanelButtonTemplate = true,
    PanelResizeButtonTemplate = true, LargeItemButtonTemplate = true, UIPanelCloseButton = true, BackdropTemplate = true,
    GameTooltipTemplate = true }
function CreateFrame(kind, name, parent, template)
    if template and (MODE == "plain" or not KNOWN[template]) and template ~= "BackdropTemplate" then
        error("Couldn't find inherited node: " .. tostring(template))
    end
    local f = mock(kind, name)
    if template == "ButtonFrameTemplate" then
        rawset(f, "Inset", mock("Frame")); rawset(f, "CloseButton", mock("Button"))
        rawset(f, "TitleContainer", { TitleText = mock("FontString") })
    elseif template == "ScrollFrameTemplate" then rawset(f, "ScrollBar", mock("EventFrame"))
    elseif template == "LargeItemButtonTemplate" then
        rawset(f, "Icon", mock("Texture")); rawset(f, "Name", mock("FontString")); rawset(f, "Count", mock("FontString"))
    end
    if name then _G[name] = f end
    frames[#frames + 1] = f
    return f
end
UIParent = mock("Frame", "UIParent"); WorldFrame = mock("Frame", "WorldFrame")
GameTooltip = mock("GameTooltip", "GameTooltip"); GameTooltipTextLeft1 = mock("FontString")
WorldMapFrame = mock("Frame", "WorldMapFrame"); Minimap = mock("Frame", "Minimap")
DEFAULT_CHAT_FRAME = mock("Frame"); DEFAULT_CHAT_FRAME.AddMessage = function() end
UISpecialFrames = {}; SlashCmdList = {}; BackdropTemplateMixin = {}
MENUS = {}
Menu = { ModifyMenu = function(tag, cb) MENUS[tag] = cb end }
HOOKS = {}
ChatFrameUtil = { TryInsertQuestLinkForQuestID = function() return false end }
function hooksecurefunc(tbl, name, fn)
    if type(tbl) == "table" and type(name) == "string" and fn then
        local orig = tbl[name]; tbl[name] = function(...) local r = orig(...); fn(...); return r end
    end
end
for _, n in ipairs({ "GameFontNormal", "GameFontHighlight", "GameFontHighlightSmall", "GameFontNormalSmall", "GameFontNormalLarge",
    "QuestFont", "QuestTitleFont", "QuestFontNormalSmall", "NumberFontNormal", "GameFontDisableSmall", "GameTooltipText" }) do _G[n] = mock("Font", n) end
function GetLocale() return "ruRU" end
function UnitLevel() return 30 end
function GetTime() return os.clock() end
function GetCursorPosition() return 500, 500 end
function IsShiftKeyDown() return false end
IsAltKeyDown, IsControlKeyDown, IsModifierKeyDown = IsShiftKeyDown, IsShiftKeyDown, IsShiftKeyDown
function GetCoinTextureString(c) return c .. "c" end
function GetAddOnMetadata() return "1.5.74" end
function InCombatLockdown() return false end
function GetBindingKey() return nil end
function SetBinding() return true end
function SetBindingClick() return true end
function SaveBindings() end
function GetCurrentBindingSet() return 1 end
ITEM_QUALITY_COLORS = { [2] = { r = 0.12, g = 1, b = 0 } }
C_Timer = { After = function(_, fn) fn() end, NewTicker = function() return {} end }
C_Item = { GetItemInfo = function(id) return "Перчатки охотника на тигров", "|cff1eff00|Hitem:" .. id .. "::::::::|h[Перчатки охотника на тигров]|h|r", 2 end,
    GetItemIconByID = function() return 132938 end }
C_Texture = { GetAtlasInfo = function() return MODE ~= "plain" and {} or nil end }
strsplit = function(sep, s) return s end
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
date = os.date; time = os.time; format = string.format; floor = math.floor; tinsert = table.insert

local ns = {}
local order = {}
for line in io.lines(DIR .. "/QuestChainTip.toc") do
    line = line:gsub("\r", "")
    if line:match("^[%w_]+%.lua$") then order[#order + 1] = line end
end
for _, file in ipairs(order) do
    local chunk, err = loadfile(DIR .. "/" .. file)
    assert(chunk, err)
    local ok, e = pcall(chunk, "QuestChainTip", ns)
    assert(ok, "load " .. file .. ": " .. tostring(e))
end
print("loaded:", table.concat(order, " "))

-- fire addon events
for _, f in ipairs(frames) do
    local h = f.__scripts.OnEvent
    if h then
        for _, ev in ipairs({ "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD" }) do
            local ok, e = pcall(h, f, ev, "QuestChainTip")
            if not ok then print("event error", ev, e) end
        end
    end
end
local QCT = ns
assert(QCT.db, "db not initialised")
assert(QCT.db.fontDelta == 0 and QCT.db.windowDescLines == 8, "new defaults missing")
local L, F, D, T, W = QCT.Locale, QCT.Format, QCT.Data, QCT.Tooltip, QCT.Window
assert(L.Current() == "ruRU", "locale is " .. tostring(L.Current()))
assert(L["任务奖励"] == "Награды" and L["Quest chain"] == "Цепочка заданий")
assert(L["  |cffffff00/qct health|r - 血量显示诊断（框体/血条/文字状态）"]:find("health display"), "enUS fallback broken")
print("locale ok:", L["后续任务"], "|", L.F("Level %d", 33), "|", L["(进行中)"])

-- fake quest data
local Q = {
    [1] = { name = "Добро пожаловать в джунгли", level = 30, state = "completed" },
    [2] = { name = "Охота на тигров", level = 31, state = "active" },
    [3] = { name = "Охота на тигров", level = 33, state = "available" },
    [4] = { name = "Охота на тигров: Син'Далл", level = 37, state = "locked" },
}
function D:GetQuest(id) return Q[id] end
function D:GetName(id) return Q[id] and Q[id].name end
function D:GetLevel(id) return Q[id] and Q[id].level or 0 end
function D:GetState(id) return Q[id] and Q[id].state or "unknown" end
function D:GetXP(id) return 1000 + id * 100 end
function D:GetMoney(id) return id == 4 and 12000 or 0 end
function D:GetStartPlace(id) return "Аджек Роук", "Тернистая долина" end
function D:GetEndPlace(id) return "Аджек Роук", "Тернистая долина" end
function D:GetDescription(id) return { "Аджек Роук из экспедиции Эрнестуэя просит вас убить 10 тигров Тернистой долины.", "Второй абзац." } end
function D:GetRewardItems(id) return id == 4 and { { text = "|cff1eff00|Hitem:4107::::::::|h[Перчатки охотника на тигров]|h|r", itemID = 4107 }, { text = "|cffffffff[Неизвестный предмет]|rx3" } } or {} end
function D:GetReputationReward(id) return id == 4 and { { value = 250, faction = "Пиратская бухта" } } or {} end
function D:BuildChain(id, depth) local out = {} for i = id + 1, math.min(4, id + depth) do out[#out + 1] = i end return out, false end
function D:BuildPrerequisiteChain(id) return id > 1 and { id - 1 } or {} end
function D:GetObjectiveLines(id) return { "Тигр Тернистой долины: 3/10" } end
function D:GetQuestTag(id) if id == 4 then return 81, "Подземелье", true end return nil, nil, false end
function D:BuildFullChain(id) return { { id = 1, kind = "prereq" }, { id = 2, kind = "current" }, { id = 3, kind = "next" }, { id = 4, kind = "next" } } end
D.mod = D.mod or {}

-- 1) chain window
calls = {}
W:Open(2, { 2, 3 })
assert(W.frame and W:IsShown(), "window did not open")
print("window mode:", W.native and "native" or "plain", "| scroll:", W.nativeScroll and "native" or "plain",
    "| texts:", W.textIndex, "textures:", W.textureIndex, "items:", W.itemIndex, "| height:", W.cursorY)
assert(W.textIndex > 20 and W.itemIndex == 2, "unexpected counts")
local shownTexts = {}
for i = 1, W.textIndex do shownTexts[#shownTexts + 1] = W.texts[i].__text end
print("  window lines: " .. table.concat(shownTexts, " ¦ "):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
print("  title:", (W.title.__text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")), "| toggle:", W.completedToggle.__text)
W:ToggleShowCompleted()
assert(W.blocks == 4, "show completed should give 4 blocks, got " .. tostring(W.blocks))
print("  after toggle: blocks", W.blocks, "| toggle:", W.completedToggle.__text)
W:Reflow(true); W:ApplyWidth(); W:Scroll(1); W:ScrollTo(50); W:UpdateScrollbar(); W:PlaceWindow()
local grip = W.grip
if grip and grip.__scripts.OnMouseUp then grip.__scripts.OnMouseUp(grip) end
W:Close(); assert(not W:IsShown())
W:Toggle(3); assert(W:IsShown()); W:Close()

-- 2) hover panel
calls = {}
local panel = T:CreatePanel()
T.cycleList = nil
local ok, err = pcall(T.Build, T, 4, panel, {})
assert(ok, "panel build: " .. tostring(err))
local lines, rules = {}, 0
for i, row in ipairs(panel.rows) do
    if row.rule and row.rule.__shown then rules = rules + 1 end
    local l, r = row.left.__text or "", row.right.__text or ""
    if l ~= "" or r ~= "" then lines[#lines + 1] = l .. (r ~= "" and ("  >>  " .. r) or "") end
end
print("panel rows:", #panel.rows, "| rules:", rules)
for _, l in ipairs(lines) do print("   " .. l:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end
assert(rules >= 3, "expected header rules")
QCT.db.fontDelta = 3
local ok2, err2 = pcall(T.Build, T, 2, panel, {})
assert(ok2, "panel rebuild after font change: " .. tostring(err2))
assert(panel.rows[1].fontSize == 15, "font size not applied: " .. tostring(panel.rows[1].fontSize))
-- 3) options window builds with the new steppers
local okO, errO = pcall(QCT.Options.Open, QCT.Options)
assert(okO, "options: " .. tostring(errO))
print("SMOKE OK (" .. MODE .. ")")

-- 4) no glyph that the game's Russian fonts lack may reach the screen
local BAD = { "·", "→", "←", "、", "（", "）", "−", "●", "：", "，" }
local function scan(what, text)
    for _, ch in ipairs(BAD) do
        assert(not tostring(text):find(ch, 1, true), what .. " contains missing glyph " .. ch .. ": " .. tostring(text))
    end
end
T.cycleList = { 2, 3 }; T.cycleIndex = 1; T.extraQuests = { 3 }
assert(pcall(T.Build, T, 2, panel, {}))
for _, row in ipairs(panel.rows) do scan("panel", row.left.__text or ""); scan("panel", row.right.__text or "") end
W:Open(2, { 2, 3 }); W:ToggleShowCompleted()
for i = 1, W.textIndex do scan("window", W.texts[i].__text or "") end
scan("window title", W.title.__text); scan("toggle", W.completedToggle.__text)
for _, text in ipairs(calls) do scan("any SetText", text) end
print("GLYPHS OK")

-- 5) "Quest chain" entry in the native right-click menus
local function fakeRoot()
    local root = { entries = {} }
    function root:CreateDivider() self.entries[#self.entries + 1] = "---" end
    function root:CreateButton(text, fn)
        local b = { text = text, fn = fn, enabled = true }
        function b:SetEnabled(v) self.enabled = v end
        self.entries[#self.entries + 1] = b
        return b
    end
    return root
end
assert(MENUS.MENU_QUEST_MAP_LOG_TITLE and MENUS.MENU_QUEST_OBJECTIVE_TRACKER, "menu hooks not registered")
W:Close()
local root = fakeRoot(); MENUS.MENU_QUEST_MAP_LOG_TITLE({ questID = 3 }, root)
assert(#root.entries == 2 and root.entries[2].text == "Цепочка заданий" and root.entries[2].enabled, "log menu entry")
root.entries[2].fn(); assert(W:IsShown() and W.questId == 3 and W.fromMap == false, "menu did not open the chain")
W:Close()
root = fakeRoot(); MENUS.MENU_QUEST_MAP_LOG_TITLE({}, root); assert(#root.entries == 0, "no quest id => no entry")
root = fakeRoot(); MENUS.MENU_QUEST_MAP_LOG_TITLE({ questID = 999 }, root); assert(root.entries[2].enabled == false, "unknown quest must be greyed")
ChatFrameUtil.TryInsertQuestLinkForQuestID(2)
root = fakeRoot(); MENUS.MENU_QUEST_OBJECTIVE_TRACKER({}, root)
assert(#root.entries == 2, "tracker menu entry"); root.entries[2].fn(); assert(W.questId == 2)
print("MENUS OK")

-- 6) hover guard: the panel is tied to the map icon
local G = QCT.HoverGuard
assert(G and G.frame.__scripts.OnUpdate, "hover guard not loaded")
W:Close()
local function hover(icon)
    T.cycleList = nil; T.extraQuests = nil
    assert(pcall(T.Build, T, 2, panel, {})); assert(panel:IsShown())
    T.mapHoverOwner = icon; T.mapHoverCursor = { x = 500, y = 500 }
    G.frame.__scripts.OnUpdate()
end
QuestMapFrame = mock("Frame", "QuestMapFrame"); QuestMapFrame.__over = false
local icon = mock("Button", "QuestieFrame1"); icon.__over = true
hover(icon); assert(panel:IsShown() and icon.__hooks and icon.__hooks.OnLeave, "icon not hooked")
icon.__hooks.OnLeave(icon); assert(not panel:IsShown() and T.mapHoverOwner == nil, "OnLeave must close the panel")
hover(icon); icon.__over = false
G.frame.__scripts.OnUpdate(); assert(panel:IsShown(), "one missed frame is tolerated")
G.frame.__scripts.OnUpdate(); assert(not panel:IsShown(), "cursor off the icon must close the panel")
icon.__over = true; hover(icon); QuestMapFrame.__over = true
G.frame.__scripts.OnUpdate(); assert(not panel:IsShown(), "panel must not stay over the quest list")
QuestMapFrame.__over = false
local odd = mock("Button", "QuestieFrame2"); odd.__over = false        -- client says "not over" from the start: do not trust it
hover(odd); G.frame.__scripts.OnUpdate(); G.frame.__scripts.OnUpdate(); assert(panel:IsShown(), "untrusted check must not close")
local other = mock("Button", "QuestieFrame3"); other.__over = true
hover(other); odd.__hooks.OnLeave(odd); assert(panel:IsShown(), "a stale OnLeave of another icon must not close the new panel")
other.__hooks.OnHide(other); assert(not panel:IsShown())
print("GUARD OK")

-- 7) Shift over a quest icon on the world map opens the chain of the quest under the cursor,
--    not of the tracked / selected one. Regression test for the bug fixed in 72004c1 + fbe8186.
--    Frame layout mirrors this client's map:  pin(Button) > Frame > ScrollFrame > WorldMapFrame,
--    plus a canvas-sized highlight layer that carries the questID of the tracked quest.
local QUEST_A, QUEST_B = 4, 2           -- A is under the cursor, B is tracked and selected in the log
assert(Q[QUEST_A].name ~= Q[QUEST_B].name, "the two quests must differ by title")
local function child(kind, parent, rect, name)
    local f = mock(kind, name)
    rawset(f, "GetParent", function() return parent end)
    rawset(f, "GetRect", function() return rect[1], rect[2], rect[3], rect[4] end)
    return f
end
local canvasScroll = child("ScrollFrame", WorldMapFrame, { 0, 0, 1000, 700 })
local canvas = child("Frame", canvasScroll, { 0, 0, 1000, 700 })
local highlight = child("Frame", canvas, { 0, 0, 1000, 700 })    -- covers the whole map, sits above the pins
rawset(highlight, "questID", QUEST_B); rawset(highlight, "GetFrameLevel", function() return 9 end)
highlight.__over = true
local mapFrames = {}
function EnumerateFrames(current)
    if current == nil then return mapFrames[1] end
    for i, f in ipairs(mapFrames) do if f == current then return mapFrames[i + 1] end end
end
C_QuestLog = { GetSelectedQuest = function() return QUEST_B end }
C_SuperTrack = { GetSuperTrackedQuestID = function() return QUEST_B end }
D.logByTitle = { [F.NormalizeTitle(Q[QUEST_A].name)] = QUEST_A, [F.NormalizeTitle(Q[QUEST_B].name)] = QUEST_B }
rawset(GameTooltip, "NumLines", function() return 1 end)
local tipOwner
rawset(GameTooltip, "GetOwner", function() return tipOwner end)

---Hover `pin`, press and release Shift, return the quest whose chain window opened (nil if none).
---@param takenOver boolean? true: the addon panel replaced the tooltip (GameTooltip hidden, no owner)
local function shiftOver(pin, title, takenOver)
    W:Close(); T:Hide()
    mapFrames = { canvasScroll, canvas, highlight, pin }
    WorldMapFrame.__shown = true
    GameTooltip.__shown = not takenOver
    tipOwner = (not takenOver) and pin or nil
    GameTooltipTextLeft1.__text = title
    T.mapHoverOwner = takenOver and pin or nil
    T.cycleList = nil; T.extraQuests = nil; T.builtQuestId = nil
    T:OnModifierChanged("SHIFT", true)
    assert(not W:IsShown(), "pressing Shift must not open the window (only releasing does)")
    T:OnModifierChanged("SHIFT", false)
    local opened = W:IsShown() and W.questId or nil
    W:Close(); T.mapHoverOwner = nil; tipOwner = nil
    return opened
end
local function expectA(what, opened)
    assert(opened == QUEST_A, what .. ": expected the chain of quest " .. QUEST_A .. " (under the cursor), got "
        .. tostring(opened) .. (opened == QUEST_B and " (the tracked quest)" or ""))
end
local PIN_RECT = { 490, 490, 20, 20 }   -- the cursor stub is at 500,500
-- a) native pin: nameless button with no quest id at all, only the tooltip title tells which quest it is
local barePin = child("Button", canvas, PIN_RECT)
assert(T:ResolveQuestIdFromOwner(barePin) == nil, "the bare pin must carry no quest id")
expectA("pin without questID", shiftOver(barePin, Q[QUEST_A].name))
-- b) pin that carries questID itself
local idPin = child("Button", canvas, PIN_RECT); rawset(idPin, "questID", QUEST_A); idPin.__over = true
expectA("pin with questID", shiftOver(idPin, Q[QUEST_A].name))
-- c) same pin when the tooltip title is unreadable (secret value on this client): the field alone must do
expectA("pin with questID, no title", shiftOver(idPin, nil))
-- d) Questie icon whose tooltip the addon took over: GameTooltip is hidden and has no owner
local questiePin = child("Button", canvas, PIN_RECT, "QuestieFrame77")
rawset(questiePin, "data", { Id = QUEST_A }); rawset(questiePin, "miniMapIcon", false); questiePin.__over = true
expectA("Questie icon, tooltip taken over", shiftOver(questiePin, nil, true))
-- e) map closed: releasing Shift must not open anything
W:Close(); mapFrames = { canvasScroll, canvas, highlight, idPin }; tipOwner = idPin; GameTooltip.__shown = true
WorldMapFrame.__shown = false
T:OnModifierChanged("SHIFT", false); assert(not W:IsShown(), "closed map must not open the window")
WorldMapFrame.__shown = true; tipOwner = nil; mapFrames = {}
print("MAP SHIFT OK")
