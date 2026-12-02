--[[
Quest chain window, restyled to look like the game's own quest dialog
(local overlay over the stock ChainWindow.lua of Quest Chain Tip).

Look: ButtonFrameTemplate (metal border, title bar, close button, book portrait),
quest parchment inside the inset, native scroll bar, QuestTitleFont / QuestFont text,
quest reward buttons with icons, a timeline with quest markers down the left side.

Public surface kept identical to the stock file (other files call it):
  W:Open / Close / IsShown / Toggle / Render / ResolveWidth / ApplyWidth / SetTabs,
  fields frame, questId, fromMap, userMoved, showCompleted.

Every Blizzard template is created through pcall with a plain fallback, so a client
that lacks one of them still gets a working (just less decorated) window.
]]

local ADDON, ns = ...
local QCT = ns
local L = QCT.Locale
local F = QCT.Format
local D = QCT.Data

local W = {}
QCT.Window = W

local WINDOW_NAME = "QuestChainTipWindow"

local DEFAULT_WIDTH, DEFAULT_HEIGHT = 580, 640
local MIN_WIDTH, MAX_WIDTH = 420, 900
local MIN_HEIGHT, MAX_HEIGHT = 360, 1100
local ATTIC = 60            -- strip between the title bar and the parchment
local GUTTER = 34           -- left column of the parchment that holds the timeline
local RIGHT_PAD = 12
local SCROLL_PAD_LEFT, SCROLL_PAD_RIGHT = 8, 26
local LINE_GAP = 3
local BLOCK_PAD = 8
local ITEM_W, ITEM_H, ITEM_GAP = 147, 41, 6
local DEFAULT_DESC_LINES = 8
local MAX_OBJECTIVES = 12

local width, height = DEFAULT_WIDTH, DEFAULT_HEIGHT
local contentWidth = DEFAULT_WIDTH - 10 - SCROLL_PAD_LEFT - SCROLL_PAD_RIGHT

-- Colours picked for dark text on parchment.
local INK = { 0.00, 0.00, 0.00 }
local LABEL = { 0.30, 0.18, 0.00 }
local FAINT = { 0.38, 0.30, 0.20 }
local REP = { 0.10, 0.25, 0.60 }

local STATE = {
    active = { text = L["进行中"], r = 0.55, g = 0.33, b = 0.00, icon = "Interface\\GossipFrame\\ActiveQuestIcon" },
    completed = { text = L["已完成"], r = 0.33, g = 0.33, b = 0.33, icon = "Interface\\RaidFrame\\ReadyCheck-Ready" },
    available = { text = L["可接"], r = 0.05, g = 0.40, b = 0.05, icon = "Interface\\GossipFrame\\AvailableQuestIcon" },
    locked = { text = L["条件不足"], r = 0.60, g = 0.10, b = 0.10, icon = "Interface\\GossipFrame\\AvailableQuestIcon", grey = true },
    unknown = { text = L["未知"], r = 0.40, g = 0.40, b = 0.40, icon = "Interface\\GossipFrame\\IncompleteQuestIcon" },
}

local KIND = {
    prereq = L["前置"],
    current = L["当前"],
    next = L["后续"],
}

--------------------------------------------------------------------------------
-- Helpers
--------------------------------------------------------------------------------

local function Hex(c, text)
    return F.Hex(c[1], c[2], c[3], text)
end

local function FontObject(name, fallback)
    return _G[name] or _G[fallback or "GameFontNormal"] or _G.GameFontNormal
end

local function TryCreate(frameType, name, parent, template)
    local ok, frame = pcall(CreateFrame, frameType, name, parent, template)
    if ok and frame then return frame end
    return nil
end

local function DescLines()
    local value = tonumber(QCT.db and QCT.db.windowDescLines)
    if not value then return DEFAULT_DESC_LINES end
    if value < 1 then return 1 end
    if value > 40 then return 40 end
    return math.floor(value)
end

local function ItemInfo(itemID)
    local fn = (_G.C_Item and _G.C_Item.GetItemInfo) or _G.GetItemInfo
    if type(fn) ~= "function" then return nil end
    local ok, name, link, quality = pcall(fn, itemID)
    if ok then return name, link, quality end
    return nil
end

local function ItemIcon(itemID)
    local fn = (_G.C_Item and _G.C_Item.GetItemIconByID) or _G.GetItemIcon
    if type(fn) == "function" then
        local ok, icon = pcall(fn, itemID)
        if ok and icon then return icon end
    end
    return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function QualityColor(quality)
    if type(quality) ~= "number" then return 1, 1, 1 end
    local colors = _G.ITEM_QUALITY_COLORS
    local entry = colors and colors[quality]
    if entry and entry.r then return entry.r, entry.g, entry.b end
    return 1, 1, 1
end

---Split what Data.lua gives us ("|c..|Hitem:123..|h[Name]|h|rx3" or "[Name]") into parts.
local function ItemParts(item)
    local text = (type(item) == "table" and item.text) or ""
    local itemID = (type(item) == "table" and tonumber(item.itemID)) or tonumber(text:match("|Hitem:(%d+)"))
    local name = text:match("%[(.-)%]")
    local count = tonumber(text:match("x(%d+)%s*$"))
    local link, quality
    if itemID then
        local infoName, infoLink, infoQuality = ItemInfo(itemID)
        name = infoName or name
        link = infoLink
        quality = infoQuality
    end
    if not link then
        link = text:match("(|c.-|Hitem:.-|h.-|h|r)") or (itemID and ("item:" .. itemID)) or nil
    end
    return itemID, name or "?", count, link, quality
end

local function StateInfo(state)
    return STATE[state] or STATE.unknown
end

--------------------------------------------------------------------------------
-- Size
--------------------------------------------------------------------------------

local function ScreenSize()
    local w, h = 1280, 768
    if UIParent and type(UIParent.GetWidth) == "function" then
        local ok, value = pcall(UIParent.GetWidth, UIParent)
        if ok and tonumber(value) and value > 200 then w = value end
        local ok2, value2 = pcall(UIParent.GetHeight, UIParent)
        if ok2 and tonumber(value2) and value2 > 200 then h = value2 end
    end
    return w, h
end

---Width from the settings ("AUTO" = 44% of the screen), height from the last manual resize.
---@return number
function W:ResolveWidth()
    local screenW, screenH = ScreenSize()
    local value = QCT.db and QCT.db.windowWidth

    local result
    if value == "AUTO" or value == nil or value == 0 then
        result = math.floor(screenW * 0.44)
    else
        result = tonumber(value) or DEFAULT_WIDTH
    end
    if result < MIN_WIDTH then result = MIN_WIDTH end
    if result > MAX_WIDTH then result = MAX_WIDTH end
    width = result

    local h = tonumber(QCT.db and QCT.db.windowHeight) or DEFAULT_HEIGHT
    if h > screenH - 60 then h = screenH - 60 end
    if h < MIN_HEIGHT then h = MIN_HEIGHT end
    if h > MAX_HEIGHT then h = MAX_HEIGHT end
    height = h

    contentWidth = width - 10 - SCROLL_PAD_LEFT - SCROLL_PAD_RIGHT
    return width
end

function W:ApplyWidth()
    local newWidth = self:ResolveWidth()
    if not self.frame then return newWidth end
    self.frame:SetSize(newWidth, height)
    if self.content then self.content:SetWidth(contentWidth) end
    if self.questId and self:IsShown() then
        local ok, err = pcall(self.Render, self, self.questId)
        if not ok then QCT.Log:Add("window", "re-layout after width change failed:", tostring(err)) end
    end
    return newWidth
end

---Re-flow the text for the size the frame has right now (used while dragging the grip).
function W:Reflow(keepScroll)
    local frame = self.frame
    if not frame then return end
    local w = frame:GetWidth() or width
    local h = frame:GetHeight() or height
    if w < MIN_WIDTH then w = MIN_WIDTH end
    width, height = w, h
    contentWidth = width - 10 - SCROLL_PAD_LEFT - SCROLL_PAD_RIGHT
    if self.content then self.content:SetWidth(contentWidth) end
    if not self.questId then return end

    local offset = keepScroll and self.scroll and self.scroll:GetVerticalScroll() or 0
    local ok, err = pcall(self.Render, self, self.questId)
    if not ok then
        QCT.Log:Add("window", "reflow failed:", tostring(err))
        return
    end
    pcall(self.SetTabs, self, self.tabList, self.questId)
    if keepScroll then self:ScrollTo(offset) end
end

--------------------------------------------------------------------------------
-- Frame
--------------------------------------------------------------------------------

local function PlainBackdrop(frame)
    if frame.SetBackdrop then
        frame:SetBackdrop({
            bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background",
            edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border",
            tile = true,
            tileSize = 32,
            edgeSize = 32,
            insets = { left = 11, right = 12, top = 12, bottom = 11 },
        })
        return
    end
    local background = frame:CreateTexture(nil, "BACKGROUND")
    background:SetTexture("Interface\\DialogFrame\\UI-DialogBox-Background")
    background:SetAllPoints()
end

local function SetParchment(texture)
    local done = false
    if texture.SetAtlas and _G.C_Texture and type(_G.C_Texture.GetAtlasInfo) == "function" then
        local ok, info = pcall(_G.C_Texture.GetAtlasInfo, "QuestBG-Parchment")
        if ok and info then
            done = pcall(texture.SetAtlas, texture, "QuestBG-Parchment")
        end
    end
    if not done then
        -- Same art by file: the parchment sits in the top-left of QuestBG (512x512).
        texture:SetTexture("Interface\\QuestFrame\\QuestBG")
        texture:SetTexCoord(0, 0.5859, 0, 0.6543)
    end
end

function W:Create()
    if self.frame then return self.frame end

    self:ResolveWidth()

    local frame = TryCreate("Frame", WINDOW_NAME, UIParent, "ButtonFrameTemplate")
    local native = frame ~= nil
    if not frame then
        frame = CreateFrame("Frame", WINDOW_NAME, UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        PlainBackdrop(frame)
    end
    self.native = native

    frame:SetSize(width, height)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    frame:SetFrameStrata("DIALOG")
    frame:SetToplevel(true)
    frame:SetClampedToScreen(true)
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function(self)
        W.userMoved = true
        self:StartMoving()
    end)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    self.frame = frame

    -- Title bar, close button, book portrait.
    local windowTitle = L["Quest chain"]
    if native then
        if frame.SetTitle then
            pcall(frame.SetTitle, frame, windowTitle)
        elseif frame.TitleContainer and frame.TitleContainer.TitleText then
            frame.TitleContainer.TitleText:SetText(windowTitle)
        end
        -- Same trick as the game's own quest popup: the book is a plain texture under the portrait ring.
        local book = frame:CreateTexture(nil, "OVERLAY", nil, -1)
        book:SetTexture("Interface\\QuestFrame\\UI-QuestLog-BookIcon")
        book:SetSize(64, 64)
        book:SetPoint("TOPLEFT", frame, "TOPLEFT", -6, 7)
        if frame.CloseButton then
            frame.CloseButton:SetScript("OnClick", function() W:Close() end)
        end
    else
        local caption = frame:CreateFontString(nil, "OVERLAY")
        caption:SetFontObject(FontObject("GameFontNormal"))
        caption:SetPoint("TOP", frame, "TOP", 0, -16)
        caption:SetText(windowTitle)
        local close = TryCreate("Button", nil, frame, "UIPanelCloseButton")
        if close then
            close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -6, -6)
            close:SetScript("OnClick", function() W:Close() end)
        end
    end

    -- Inset: the area the parchment and the text live in.
    local inset = native and frame.Inset or nil
    if not inset then
        inset = CreateFrame("Frame", nil, frame)
        inset:SetPoint("TOPLEFT", frame, "TOPLEFT", 14, -ATTIC)
        inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 40)
    end
    self.inset = inset
    self.insetLeft = native and 4 or 14

    local parchment = inset:CreateTexture(nil, "BACKGROUND", nil, 1)
    parchment:SetPoint("TOPLEFT", inset, "TOPLEFT", 3, -2)
    parchment:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -3, 2)
    SetParchment(parchment)
    self.parchment = parchment

    -- Strip above the parchment: which chain this is + how many links.
    local title = frame:CreateFontString(nil, "OVERLAY")
    title:SetFontObject(FontObject("GameFontHighlight"))
    title:SetJustifyH("LEFT")
    title:SetWordWrap(false)
    self.title = title
    self.titleLeft = native and 66 or 18

    -- Scroll area with the native scroll bar.
    local scroll = TryCreate("ScrollFrame", WINDOW_NAME .. "Scroll", frame, "ScrollFrameTemplate")
    if scroll then
        self.nativeScroll = true
        if scroll.ScrollBar then
            scroll.ScrollBar:ClearAllPoints()
            scroll.ScrollBar:SetPoint("TOPLEFT", scroll, "TOPRIGHT", 7, -4)
            scroll.ScrollBar:SetPoint("BOTTOMLEFT", scroll, "BOTTOMRIGHT", 7, 4)
            if scroll.ScrollBar.SetHideIfUnscrollable then
                pcall(scroll.ScrollBar.SetHideIfUnscrollable, scroll.ScrollBar, true)
            end
        end
        -- Quest blocks are tall: two default wheel steps per notch.
        if scroll.SetPanExtent then pcall(scroll.SetPanExtent, scroll, 60) end
    else
        scroll = CreateFrame("ScrollFrame", WINDOW_NAME .. "Scroll", frame)
        scroll:EnableMouseWheel(true)
        scroll:SetScript("OnMouseWheel", function(_, delta) W:Scroll(delta) end)
    end
    scroll:SetPoint("TOPLEFT", inset, "TOPLEFT", SCROLL_PAD_LEFT, -6)
    scroll:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -SCROLL_PAD_RIGHT, 6)
    self.scroll = scroll

    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(contentWidth, 100)
    scroll:SetScrollChild(content)
    self.content = content

    -- Bottom bar: "show completed" toggle on the left, resize grip in the corner.
    local toggle = TryCreate("Button", nil, frame, "UIPanelButtonTemplate")
    if not toggle then
        toggle = CreateFrame("Button", nil, frame)
        toggle:SetNormalFontObject(FontObject("GameFontNormal"))
        toggle:SetHighlightFontObject(FontObject("GameFontHighlight"))
    end
    toggle:SetSize(170, 22)
    toggle:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", native and 6 or 16, native and 4 or 14)
    toggle:SetScript("OnClick", function() W:ToggleShowCompleted() end)
    self.completedToggle = toggle

    local hint = frame:CreateFontString(nil, "OVERLAY")
    hint:SetFontObject(FontObject("GameFontDisableSmall", "GameFontNormalSmall"))
    hint:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", native and -26 or -34, native and 9 or 19)
    hint:SetJustifyH("RIGHT")
    hint:SetWordWrap(false)
    hint:SetText(L["Drag the corner to resize"])
    self.hint = hint

    self:CreateGrip(frame, native)

    self.texts = {}
    self.textures = {}
    self.items = {}

    if UISpecialFrames then
        local found = false
        for _, name in ipairs(UISpecialFrames) do
            if name == WINDOW_NAME then found = true break end
        end
        if not found then table.insert(UISpecialFrames, WINDOW_NAME) end
    end

    self:LayoutAttic(1, false)
    return frame
end

function W:CreateGrip(frame, native)
    if type(frame.SetResizable) ~= "function" then return end
    pcall(frame.SetResizable, frame, true)
    if type(frame.SetResizeBounds) == "function" then
        pcall(frame.SetResizeBounds, frame, MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
    end

    local lastReflow = 0
    local function live()
        local now = (type(GetTime) == "function" and GetTime()) or 0
        if now - lastReflow < 0.08 then return end
        lastReflow = now
        W:Reflow(true)
    end
    local function done()
        W.userMoved = true
        W:Reflow(true)
        if QCT.db and W.frame then
            QCT.db.windowWidth = math.floor((W.frame:GetWidth() or width) + 0.5)
            QCT.db.windowHeight = math.floor((W.frame:GetHeight() or height) + 0.5)
        end
    end

    local grip = TryCreate("Button", nil, frame, "PanelResizeButtonTemplate")
    if grip and type(grip.Init) == "function" then
        grip:Init(frame, MIN_WIDTH, MIN_HEIGHT, MAX_WIDTH, MAX_HEIGHT)
        if grip.SetOnResizeCallback then grip:SetOnResizeCallback(live) end
        if grip.SetOnResizeStoppedCallback then grip:SetOnResizeStoppedCallback(done) end
    else
        grip = grip or CreateFrame("Button", nil, frame)
        grip:SetSize(16, 16)
        grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
        grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
        grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
        grip:SetScript("OnMouseDown", function() frame:StartSizing("BOTTOMRIGHT") end)
        grip:SetScript("OnMouseUp", function()
            frame:StopMovingOrSizing()
            done()
        end)
        frame:SetScript("OnSizeChanged", live)
    end
    grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", native and -5 or -12, native and 5 or 12)
    grip:SetFrameLevel((frame:GetFrameLevel() or 1) + 20)
    self.grip = grip
end

---Position the chain name (and make room for tab rows) in the strip above the parchment.
function W:LayoutAttic(tabRows, hasTabs)
    local frame = self.frame
    if not frame then return end
    local rows = hasTabs and (tabRows or 1) or 0
    local attic = ATTIC + math.max(0, rows - 1) * 20

    self.inset:ClearAllPoints()
    self.inset:SetPoint("TOPLEFT", frame, "TOPLEFT", self.insetLeft, -attic)
    if self.native then
        self.inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, 26)
    else
        self.inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -14, 40)
    end

    self.title:ClearAllPoints()
    local titleY = hasTabs and -25 or -34
    self.title:SetPoint("TOPLEFT", frame, "TOPLEFT", self.titleLeft, titleY)
    self.title:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -16, titleY)
end

--------------------------------------------------------------------------------
-- Item tooltip
--------------------------------------------------------------------------------

local function ItemTipFrame()
    return _G.GameTooltip or _G.ItemRefTooltip
end

local function IsForbidden(obj)
    if not obj or type(obj.IsForbidden) ~= "function" then return false end
    local ok, value = pcall(obj.IsForbidden, obj)
    return ok and value == true
end

function W:HideItemTip(owner)
    local tip = ItemTipFrame()
    if not tip then return end
    local sameOwner = true
    if owner and type(tip.GetOwner) == "function" then
        local ok, current = pcall(tip.GetOwner, tip)
        sameOwner = ok and current == owner
    end
    if sameOwner and not IsForbidden(tip) then
        tip:Hide()
    end
end

local function ShowItemTip(button)
    local tip = ItemTipFrame()
    if not tip or IsForbidden(tip) or not button.itemLink then return end
    tip:SetOwner(button, "ANCHOR_RIGHT")
    local ok = pcall(tip.SetHyperlink, tip, button.itemLink)
    if not ok then
        tip:Hide()
        return
    end
    -- The window is on the DIALOG strata; keep the item tooltip above it.
    if type(tip.SetFrameStrata) == "function" then pcall(tip.SetFrameStrata, tip, "TOOLTIP") end
    if type(tip.SetFrameLevel) == "function" then pcall(tip.SetFrameLevel, tip, 900) end
    tip:Show()
end

--------------------------------------------------------------------------------
-- Pools
--------------------------------------------------------------------------------

function W:ResetRows()
    for _, fs in ipairs(self.texts) do
        fs:SetText("")
        fs:Hide()
    end
    for _, texture in ipairs(self.textures) do
        texture:Hide()
    end
    for _, button in ipairs(self.items) do
        button:Hide()
    end
    self.textIndex = 0
    self.textureIndex = 0
    self.itemIndex = 0
    self.cursorY = 0
    self.blocks = 0
    self.firstNodeY = nil
    self.lastNodeY = nil
end

---@param style string font object name
function W:Text(style, text, x, y, w, color, maxLines, justify)
    self.textIndex = self.textIndex + 1
    local fs = self.texts[self.textIndex]
    if not fs then
        fs = self.content:CreateFontString(nil, "ARTWORK")
        fs:SetJustifyV("TOP")
        self.texts[self.textIndex] = fs
    end
    fs:SetFontObject(FontObject(style, "QuestFont"))
    fs:SetJustifyH(justify or "LEFT")
    fs:SetWordWrap(true)
    if fs.SetMaxLines then fs:SetMaxLines(maxLines or 0) end
    fs:SetWidth(w)
    fs:SetTextColor(color[1], color[2], color[3])
    fs:SetText(text)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", self.content, "TOPLEFT", x, -y)
    fs:Show()

    local h = fs:GetStringHeight() or 0
    if h <= 0 then h = 14 end
    return h, fs
end

---One line/paragraph in the text column; moves the cursor down.
function W:Push(style, text, indent, color, maxLines)
    if not text or text == "" then return 0 end
    local x = GUTTER + (indent or 0)
    local w = contentWidth - x - RIGHT_PAD
    local h = self:Text(style, text, x, self.cursorY, w, color or INK, maxLines)
    self.cursorY = self.cursorY + h + LINE_GAP
    return h
end

function W:Texture(layer, sublevel)
    self.textureIndex = self.textureIndex + 1
    local texture = self.textures[self.textureIndex]
    if not texture then
        texture = self.content:CreateTexture(nil, "ARTWORK")
        self.textures[self.textureIndex] = texture
    end
    texture:SetDrawLayer(layer or "ARTWORK", sublevel or 0)
    texture:SetTexCoord(0, 1, 0, 1)
    texture:SetVertexColor(1, 1, 1, 1)
    texture:SetBlendMode("BLEND")
    if texture.SetDesaturated then texture:SetDesaturated(false) end
    texture:SetAlpha(1)
    texture:ClearAllPoints()
    texture:Show()
    return texture
end

function W:ItemButton()
    self.itemIndex = self.itemIndex + 1
    local button = self.items[self.itemIndex]
    if button then
        button:Show()
        return button
    end

    button = TryCreate("Button", nil, self.content, "LargeItemButtonTemplate")
    if not button then
        -- Hand-built copy of the quest reward button.
        button = CreateFrame("Button", nil, self.content)
        button:SetSize(ITEM_W, ITEM_H)
        button.Icon = button:CreateTexture(nil, "BACKGROUND")
        button.Icon:SetSize(39, 39)
        button.Icon:SetPoint("TOPLEFT")
        button.NameFrame = button:CreateTexture(nil, "BACKGROUND")
        button.NameFrame:SetTexture("Interface\\QuestFrame\\UI-QuestItemNameFrame")
        button.NameFrame:SetSize(128, 64)
        button.NameFrame:SetPoint("LEFT", button.Icon, "RIGHT", -10, 0)
        button.Name = button:CreateFontString(nil, "ARTWORK")
        button.Name:SetFontObject(FontObject("GameFontHighlight"))
        button.Name:SetJustifyH("LEFT")
        button.Name:SetSize(90, 36)
        button.Name:SetPoint("LEFT", button.NameFrame, "LEFT", 15, 0)
        button.Count = button:CreateFontString(nil, "OVERLAY")
        button.Count:SetFontObject(FontObject("NumberFontNormal"))
        button.Count:SetPoint("BOTTOMRIGHT", button.Icon, "BOTTOMRIGHT", -1, 1)
    end

    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetTexture("Interface\\Buttons\\ButtonHilight-Square")
    highlight:SetBlendMode("ADD")
    if button.Icon then highlight:SetAllPoints(button.Icon) else highlight:SetAllPoints() end

    button:SetScript("OnEnter", ShowItemTip)
    button:SetScript("OnLeave", function(self) W:HideItemTip(self) end)
    button:SetScript("OnClick", function(self)
        if self.itemLink and type(HandleModifiedItemClick) == "function" then
            pcall(HandleModifiedItemClick, self.itemLink)
        end
    end)

    self.items[self.itemIndex] = button
    return button
end

--------------------------------------------------------------------------------
-- Content
--------------------------------------------------------------------------------

---Reward buttons in a grid, like the reward list of a quest dialog.
function W:PushItems(items)
    if type(items) ~= "table" or #items == 0 then return end

    local x0 = GUTTER + 2
    local avail = contentWidth - x0 - RIGHT_PAD
    local columns = math.max(1, math.floor((avail + ITEM_GAP) / (ITEM_W + ITEM_GAP)))

    local y = self.cursorY + 2
    for index, item in ipairs(items) do
        local column = (index - 1) % columns
        local row = math.floor((index - 1) / columns)
        local itemID, name, count, link, quality = ItemParts(item)

        local button = self:ItemButton()
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", self.content, "TOPLEFT",
            x0 + column * (ITEM_W + ITEM_GAP), -(y + row * (ITEM_H + ITEM_GAP)))
        button.itemLink = link
        if button.Icon then
            button.Icon:SetTexture(itemID and ItemIcon(itemID) or "Interface\\Icons\\INV_Misc_QuestionMark")
        end
        if button.Name then
            button.Name:SetText(name)
            button.Name:SetTextColor(QualityColor(quality))
        end
        if button.Count then
            button.Count:SetText((count and count > 1) and tostring(count) or "")
        end
    end

    local rows = math.ceil(#items / columns)
    self.cursorY = y + rows * (ITEM_H + ITEM_GAP)
end

function W:PushBreak()
    local texture = self:Texture("ARTWORK")
    texture:SetTexture("Interface\\QuestFrame\\UI-HorizontalBreak")
    texture:SetSize(256, 32)
    local textWidth = contentWidth - GUTTER - RIGHT_PAD
    texture:SetPoint("TOP", self.content, "TOPLEFT", GUTTER + textWidth / 2, -(self.cursorY - 4))
    texture:SetAlpha(0.9)
    self.cursorY = self.cursorY + 24
end

function W:RenderQuestBlock(detail, kind)
    if not detail then return end

    if self.blocks > 0 then self:PushBreak() end
    self.blocks = self.blocks + 1

    local isCurrent = (kind == "current")
    local info = StateInfo(detail.state)
    local top = self.cursorY
    self.cursorY = self.cursorY + BLOCK_PAD

    -- Title row: marker on the timeline, quest name, state on the right.
    local stateText = F.Hex(info.r, info.g, info.b, info.text)
    local titleY = self.cursorY
    local _, stateFS = self:Text("QuestFontNormalSmall", stateText, GUTTER, titleY + 4,
        contentWidth - GUTTER - RIGHT_PAD, LABEL, 1, "RIGHT")
    local stateWidth = (stateFS.GetUnboundedStringWidth and stateFS:GetUnboundedStringWidth())
        or (stateFS.GetStringWidth and stateFS:GetStringWidth()) or 80

    local titleWidth = contentWidth - GUTTER - RIGHT_PAD - stateWidth - 12
    if titleWidth < 120 then titleWidth = 120 end
    local titleHeight = self:Text("QuestTitleFont", detail.name or "?", GUTTER, titleY, titleWidth, INK)
    self.cursorY = titleY + titleHeight + LINE_GAP

    local nodeSize = isCurrent and 22 or 16
    local nodeY = titleY + math.min(titleHeight, 20) / 2
    local node = self:Texture("OVERLAY", 2)
    node:SetTexture(info.icon)
    node:SetSize(nodeSize, nodeSize)
    node:SetPoint("CENTER", self.content, "TOPLEFT", GUTTER / 2 - 2, -nodeY)
    if info.grey and node.SetDesaturated then node:SetDesaturated(true) end
    if not self.firstNodeY then self.firstNodeY = nodeY end
    self.lastNodeY = nodeY

    -- Line under the title: where it sits in the chain, level, dungeon/raid tag.
    local meta = {}
    if KIND[kind] then meta[#meta + 1] = KIND[kind] end
    if detail.level and detail.level > 0 then
        local r, g, b = F.DifficultyColor(detail.level, detail.id)
        meta[#meta + 1] = F.Hex(r * 0.55, g * 0.55, b * 0.55, L.F("Level %d", detail.level))
    end
    if detail.isDungeon then
        meta[#meta + 1] = F.Hex(0.62, 0.22, 0.02, detail.tagId == 81 and L["副本任务"] or L["团队副本"])
    elseif detail.tagText then
        meta[#meta + 1] = L[detail.tagText]
    end
    if #meta > 0 then
        self:Push("QuestFontNormalSmall", table.concat(meta, ",  "), 0, LABEL)
    end

    local function place(label, name, zone)
        local where
        if name then
            where = name .. (zone and zone ~= "" and (", " .. zone) or "")
        elseif zone and zone ~= "" then
            where = zone
        end
        if where then
            self:Push("QuestFontNormalSmall", Hex(LABEL, label) .. " " .. Hex(INK, where), 0, INK)
        end
    end
    place(L["接取："], detail.startName, detail.startZone)
    place(L["交付："], detail.endName, detail.endZone)

    -- Quest text.
    local desc = detail.description or {}
    if #desc > 0 then
        self.cursorY = self.cursorY + 4
        self:Push("QuestFontNormalSmall", L["任务详情"], 0, LABEL)
        local budget = DescLines()
        for _, paragraph in ipairs(desc) do
            if budget <= 0 then break end
            local clean = tostring(paragraph):gsub("\r", ""):gsub("\n", " ")
            local h = self:Push("QuestFont", clean, 8, INK, budget)
            budget = budget - math.max(1, math.floor(h / 13 + 0.5))
        end
    end

    -- Objectives.
    local objectives = detail.objectives or {}
    if #objectives > 0 then
        self.cursorY = self.cursorY + 4
        self:Push("QuestFontNormalSmall", L["完成条件"], 0, LABEL)
        for index, line in ipairs(objectives) do
            if index > MAX_OBJECTIVES then
                self:Push("QuestFontNormalSmall", L["…（条件较多，已截断）"], 8, FAINT)
                break
            end
            local bullet = self:Texture("ARTWORK")
            bullet:SetTexture("Interface\\QuestFrame\\UI-Quest-BulletPoint")
            bullet:SetSize(13, 13)
            bullet:SetPoint("TOPLEFT", self.content, "TOPLEFT", GUTTER + 6, -(self.cursorY + 1))
            self:Push("QuestFont", tostring(line), 22, INK)
        end
    end

    -- Rewards.
    local hasXP = detail.xp and detail.xp > 0
    local hasMoney = detail.money and detail.money > 0
    local items = detail.items or {}
    local reputations = detail.reputations or {}
    if hasXP or hasMoney or #items > 0 or #reputations > 0 then
        self.cursorY = self.cursorY + 4
        self:Push("QuestFontNormalSmall", L["奖励"], 0, LABEL)

        local parts = {}
        if hasXP then
            -- some packs carry their own leading space in the unit ("1,250 XP" either way)
            parts[#parts + 1] = ((F.Number(detail.xp) .. " " .. L["经验"]):gsub("%s+", " "))
        end
        if hasMoney then parts[#parts + 1] = F.Coins(detail.money) end
        if #parts > 0 then
            self:Push("QuestFont", table.concat(parts, "     "), 8, INK)
        end
        for _, rep in ipairs(reputations) do
            local text = (rep.value > 0 and "+" or "") .. rep.value .. " " .. tostring(rep.faction)
            self:Push("QuestFont", text, 8, REP)
        end
        self:PushItems(items)
    end

    self.cursorY = self.cursorY + BLOCK_PAD

    -- The quest you opened the window for gets the quest-log selection glow.
    if isCurrent then
        local glow = self:Texture("BACKGROUND", 1)
        glow:SetTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
        glow:SetBlendMode("ADD")
        glow:SetAlpha(0.45)
        glow:SetPoint("TOPLEFT", self.content, "TOPLEFT", 0, -top)
        glow:SetPoint("BOTTOMRIGHT", self.content, "TOPRIGHT", 0, -self.cursorY)
    end
end

---Vertical line that strings the quest markers together.
function W:DrawTimeline()
    if not self.firstNodeY or not self.lastNodeY or self.lastNodeY <= self.firstNodeY then return end
    local line = self:Texture("ARTWORK", -1)
    line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(0.35, 0.22, 0.08, 0.55)
    line:SetWidth(2)
    line:SetPoint("TOP", self.content, "TOPLEFT", GUTTER / 2 - 2, -self.firstNodeY)
    line:SetPoint("BOTTOM", self.content, "TOPLEFT", GUTTER / 2 - 2, -self.lastNodeY)
end

function W:Render(questId)
    self:Create()
    self:ResetRows()

    local maxDepth = tonumber(QCT.db.chainDepthShift) or 30
    if maxDepth < 1 then maxDepth = 30 end
    local entries = D:BuildFullChain(questId, maxDepth)

    local rendered = 0
    local hiddenCompleted = 0
    local completedTotal = 0

    for _, entry in ipairs(entries) do
        local detail = D:GetQuestDetail(entry.id)
        if detail then
            -- Completed quests are folded away by default; the opened quest is always shown.
            local isCompleted = (detail.state == "completed")
            if isCompleted then completedTotal = completedTotal + 1 end

            if isCompleted and entry.kind ~= "current" and not self.showCompleted then
                hiddenCompleted = hiddenCompleted + 1
            else
                self:RenderQuestBlock(detail, entry.kind)
                rendered = rendered + 1
            end
        end
    end

    self:DrawTimeline()

    self.hiddenCompleted = hiddenCompleted
    self.completedCount = completedTotal

    if rendered == 0 then
        self.cursorY = self.cursorY + 12
        self:Push("QuestFont", L["没有取到任务数据（Questie 数据源可能未就绪）"], 0, { 0.6, 0.1, 0.1 })
    end

    self.content:SetWidth(contentWidth)
    self.content:SetHeight(math.max(1, self.cursorY + 10))
    self.questId = questId

    local name = D:GetName(questId) or L.F("任务 %s", tostring(questId))
    local suffix
    if hiddenCompleted > 0 then
        suffix = L.F("（%d 环，已隐藏 %d 个已完成）", rendered, hiddenCompleted)
    else
        suffix = L.F("（%d 环）", rendered)
    end
    self.title:SetText(F.Hex(1, 0.82, 0, name) .. "  " .. F.Hex(0.7, 0.7, 0.7, suffix))

    self:UpdateCompletedToggle()

    self.scroll:SetVerticalScroll(0)
    self:UpdateScrollbar()

    QCT.Log:Add("window", "render chain window | quest:", questId, "| shown:", rendered,
        "| hidden completed:", hiddenCompleted, "| expanded:", self.showCompleted and "yes" or "no")
end

function W:UpdateCompletedToggle()
    local toggle = self.completedToggle
    if not toggle then return end

    if (self.completedCount or 0) == 0 then
        toggle:Hide()
        return
    end

    toggle:Show()
    if self.showCompleted then
        toggle:SetText(L["隐藏已完成"])
    else
        toggle:SetText(L.F("显示全部 (%d)", self.hiddenCompleted or 0))
    end
    local textWidth = (toggle.GetTextWidth and toggle:GetTextWidth()) or 120
    toggle:SetWidth(math.max(130, textWidth + 36))
end

function W:ToggleShowCompleted()
    self.showCompleted = not self.showCompleted
    if self.questId then
        local ok, err = pcall(self.Render, self, self.questId)
        if not ok then QCT.Log:Add("window", "toggle completed failed:", tostring(err)) end
    end
end

--------------------------------------------------------------------------------
-- Scrolling
--------------------------------------------------------------------------------

local function ScrollRange(self)
    local range = 0
    if self.scroll and self.scroll.GetVerticalScrollRange then
        range = self.scroll:GetVerticalScrollRange() or 0
    end
    if range <= 0 and self.scroll and self.content then
        range = (self.content:GetHeight() or 0) - (self.scroll:GetHeight() or 0)
    end
    if range < 0 then range = 0 end
    return range
end

function W:Scroll(delta)
    if not self.scroll then return end
    self:ScrollTo((self.scroll:GetVerticalScroll() or 0) - delta * 40)
end

function W:ScrollTo(value)
    if not self.scroll then return end
    local maxScroll = ScrollRange(self)
    value = tonumber(value) or 0
    if value > maxScroll then value = maxScroll end
    if value < 0 then value = 0 end
    self.scroll:SetVerticalScroll(value)
end

---The native scroll bar tracks the scroll frame by itself; just make sure the range is fresh.
function W:UpdateScrollbar()
    local scroll = self.scroll
    if not scroll then return end
    if scroll.UpdateScrollChildRect then pcall(scroll.UpdateScrollChildRect, scroll) end
    local bar = scroll.ScrollBar
    if bar and type(bar.Update) == "function" then pcall(bar.Update, bar) end
end

--------------------------------------------------------------------------------
-- Placement
--------------------------------------------------------------------------------

function W:PlaceWindow()
    local frame = self.frame
    if not frame then return end
    if self.userMoved then return end

    local screenWidth, screenHeight = ScreenSize()
    local frameWidth = frame:GetWidth() or 0
    local frameHeight = frame:GetHeight() or 0
    if frameWidth <= 0 then frameWidth = width or 480 end
    if frameHeight <= 0 then frameHeight = height or 500 end

    local x = (screenWidth - frameWidth) / 2
    local y = (screenHeight + frameHeight) / 2
    if y - frameHeight < 12 then y = 12 + frameHeight end
    if y > screenHeight - 12 then y = screenHeight - 12 end

    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, y)
    QCT.Log:Add("window", "place window (screen centre):", string.format("%.0f,%.0f", x, y))
end

--------------------------------------------------------------------------------
-- Tabs: several quests on the same map spot
--------------------------------------------------------------------------------

function W:CreateTab(index)
    local tab = CreateFrame("Button", nil, self.frame)
    tab:SetSize(80, 18)

    local label = tab:CreateFontString(nil, "OVERLAY")
    label:SetFontObject(FontObject("GameFontNormalSmall"))
    label:SetPoint("CENTER")
    label:SetJustifyH("CENTER")

    local underline = tab:CreateTexture(nil, "ARTWORK")
    underline:SetTexture("Interface\\Buttons\\WHITE8X8")
    underline:SetHeight(2)
    underline:SetPoint("BOTTOMLEFT", tab, "BOTTOMLEFT", 0, -1)
    underline:SetPoint("BOTTOMRIGHT", tab, "BOTTOMRIGHT", 0, -1)
    underline:SetVertexColor(1, 0.82, 0.2, 1)
    underline:Hide()

    tab.label = label
    tab.underline = underline
    return tab
end

---@param list number[]? quest ids on the same spot
function W:SetTabs(list, activeId)
    local frame = self.frame
    if not frame then return end
    self.tabList = list
    self.tabButtons = self.tabButtons or {}

    local count = type(list) == "table" and #list or 0
    if count < 2 then
        for _, button in ipairs(self.tabButtons) do button:Hide() end
        self:LayoutAttic(1, false)
        return
    end

    local shown = math.min(count, 4)
    local frameWidth = frame:GetWidth() or width or 480
    local left = self.titleLeft
    local maxX = frameWidth - 16
    local cursorX, cursorY = left, -41
    local rows = 1

    for index = 1, shown do
        local button = self.tabButtons[index] or self:CreateTab(index)
        self.tabButtons[index] = button

        local questId = list[index]
        local name = D:GetName(questId) or ("#" .. tostring(questId))
        button.label:SetText(name)

        local textWidth = button.label:GetStringWidth() or 0
        local tabWidth = math.max(48, textWidth + 16)
        button:SetSize(tabWidth, 16)

        if cursorX + tabWidth > maxX and cursorX > left then
            cursorX = left
            cursorY = cursorY - 20
            rows = rows + 1
        end

        local active = (questId == activeId)
        if active then
            button.label:SetTextColor(1, 0.82, 0)
            button.underline:Show()
        else
            button.label:SetTextColor(0.75, 0.75, 0.75)
            button.underline:Hide()
        end

        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", frame, "TOPLEFT", cursorX, cursorY)
        cursorX = cursorX + tabWidth + 8

        button:SetScript("OnClick", function()
            if questId ~= activeId then
                W:Open(questId, list)
            end
        end)
        button:SetScript("OnEnter", function()
            if questId ~= activeId then button.label:SetTextColor(1, 1, 1) end
        end)
        button:SetScript("OnLeave", function()
            if questId ~= activeId then button.label:SetTextColor(0.75, 0.75, 0.75) end
        end)
        button:Show()
    end

    for index = shown + 1, #self.tabButtons do
        self.tabButtons[index]:Hide()
    end

    self.tabRows = rows
    self:LayoutAttic(rows, true)
end

--------------------------------------------------------------------------------
-- Open / close
--------------------------------------------------------------------------------

function W:Open(questId, tabList)
    if not questId then return end
    if not QCT.db.enabled then return end

    self.showCompleted = false

    self:Create()
    self:ResolveWidth()
    if self.frame then self.frame:SetSize(width, height) end
    if self.content then self.content:SetWidth(contentWidth) end

    local ok, err = pcall(self.Render, self, questId)
    if not ok then
        QCT.Log:Add("window", "render error:", tostring(err))
        if self.lastPrintedError ~= tostring(err) then
            self.lastPrintedError = tostring(err)
            QCT:Print(L.F("任务链窗口渲染出错：%s", tostring(err)))
        end
        return
    end

    self.frame:Show()
    pcall(self.SetTabs, self, tabList, questId)
    pcall(self.PlaceWindow, self)
    -- Layout settles one frame later: place again with the real size and refresh the scroll range.
    if C_Timer and C_Timer.After then
        C_Timer.After(0, function()
            if W.frame and W.frame:IsShown() then
                pcall(W.PlaceWindow, W)
                pcall(W.UpdateScrollbar, W)
            end
        end)
    end

    -- The window already shows the same information in full, so fold the hover panel.
    if QCT.Tooltip and QCT.Tooltip.Hide then
        pcall(QCT.Tooltip.Hide, QCT.Tooltip)
    end
end

function W:Close()
    QCT.Log:Add("window", "Close() | quest:", tostring(self.questId),
        "| from:", self.fromMap and "map" or "elsewhere")
    self:HideItemTip()
    if self.frame then self.frame:Hide() end
end

function W:IsShown()
    return self.frame ~= nil and self.frame:IsShown() == true
end

function W:Toggle(questId)
    if self:IsShown() then
        self:Close()
    else
        self:Open(questId)
    end
end
