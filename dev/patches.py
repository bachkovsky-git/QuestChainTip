"""Local patches for Quest Chain Tip (text pairs for wow-addons-update). Authored with LF line ends."""
P = {}
def add(f, old, new): P.setdefault("QuestChainTip/" + f, []).append([old, new])

# --- toc: load the two extra files ------------------------------------------------
add("QuestChainTip.toc", "Locale.lua\nCore.lua", "Locale.lua\nLocale_ruRU.lua\nCore.lua")
add("QuestChainTip.toc", "Format.lua\nData.lua", "Format.lua\nSkin.lua\nData.lua")

# --- Locale.lua: accept ruRU and let extra packs register ---------------------------
add("Locale.lua",
    'if loc == "zhCN" or loc == "zhTW" or loc == "enUS" then return loc end',
    'if loc == "zhCN" or loc == "zhTW" or loc == "enUS" or loc == "ruRU" then return loc end')
add("Locale.lua",
    "local function Lookup(key)\n",
    "---Local patch: extra language packs register here; missing keys fall back to English.\n"
    "function L.AddPack(loc, pack)\n"
    "    PACKS[loc] = setmetatable(pack, { __index = enUS })\n"
    "end\n\n"
    "local function Lookup(key)\n")
add("Locale.lua", 'L.LANGUAGES = { "zhCN", "zhTW", "enUS" }', 'L.LANGUAGES = { "zhCN", "zhTW", "enUS", "ruRU" }')

# --- Core.lua: defaults for the two new settings -----------------------------------
add("Core.lua", "    descLines = 3,",
    "    fontDelta = 0,          -- local patch: hover panel font size adjustment, pt\n"
    "    windowDescLines = 8,    -- local patch: description lines per quest in the chain window\n"
    "    descLines = 3,")

# --- Options.lua: two steppers, taller window --------------------------------------
add("Options.lua", "frame:SetSize(WIDTH, 670)", "frame:SetSize(WIDTH, 730)")
add("Options.lua",
    '    NewStepper(frame, L["描述最多行数"], "descLines", 1, 12, 200, y + 3)\n    y = y - ROW\n',
    '    NewStepper(frame, L["描述最多行数"], "descLines", 1, 12, 200, y + 3)\n    y = y - ROW\n'
    '\n    NewStepper(frame, L["Panel font size"], "fontDelta", -4, 10, 40, y + 3)\n    y = y - ROW\n')
add("Options.lua",
    '    NewStepper(frame, L["详情窗最多显示环数"], "chainDepthShift", 1, 40, 40, y + 3)\n    y = y - ROW\n',
    '    NewStepper(frame, L["详情窗最多显示环数"], "chainDepthShift", 1, 40, 40, y + 3)\n    y = y - ROW\n'
    '\n    NewStepper(frame, L["Description lines (window)"], "windowDescLines", 1, 40, 40, y + 3)\n    y = y - ROW\n')

# --- Tooltip.lua: hover panel look --------------------------------------------------
# status as a coloured dot (word kept only on the title line)
add("Tooltip.lua",
    "local function StateText(questId)\n"
    "    local state = D:GetState(questId)\n"
    "    local info = STATE_TEXT[state] or STATE_TEXT.unknown\n"
    "    return F.Hex(info.r, info.g, info.b, info.text)\n"
    "end\n",
    "local function StateText(questId, withWord)\n"
    "    local state = D:GetState(questId)\n"
    "    local info = STATE_TEXT[state] or STATE_TEXT.unknown\n"
    "    if not F.StateDot then return F.Hex(info.r, info.g, info.b, info.text) end\n"
    "    local dot = F.StateDot(STATE_TEXT[state] and state or \"unknown\")\n"
    "    if withWord then return F.Hex(info.r, info.g, info.b, info.text) .. \" \" .. dot end\n"
    "    return dot\n"
    "end\n")
add("Tooltip.lua",
    "        addDouble(QuestTitle(questId), StateText(questId))\n        local label = self:CycleLabel()",
    "        addDouble(QuestTitle(questId), StateText(questId, true))\n        local label = self:CycleLabel()")
# gold section headers with a thin rule under them
add("Tooltip.lua",
    "        if #content > 0 then addGap(7) end\n"
    "        addLine(F.Hex(0.78, 0.66, 0.42, text), 1, 1, 1)\n",
    "        if #content > 0 then addGap(7) end\n"
    "        addLine(F.Hex(1.00, 0.82, 0.00, text), 1, 1, 1)\n"
    "        if #content < MAX_ROWS then content[#content + 1] = { left = \"\", gap = 5, rule = true } end\n")
add("Tooltip.lua",
    "        if item.gap then\n"
    "            row:Hide()\n"
    "            row.left:SetText(\"\")\n"
    "            row.right:SetText(\"\")\n"
    "            y = y - item.gap\n",
    "        if row.rule then row.rule:Hide() end\n"
    "        if item.gap then\n"
    "            row.left:SetText(\"\")\n"
    "            row.right:SetText(\"\")\n"
    "            if item.rule then\n"
    "                -- local patch: thin gold line under a section header\n"
    "                if not row.rule then\n"
    "                    row.rule = row:CreateTexture(nil, \"ARTWORK\")\n"
    "                    row.rule:SetTexture(\"Interface\\\\Buttons\\\\WHITE8X8\")\n"
    "                    row.rule:SetVertexColor(1, 0.82, 0, 0.35)\n"
    "                    row.rule:SetHeight(1)\n"
    "                end\n"
    "                row.rule:ClearAllPoints()\n"
    "                row.rule:SetPoint(\"TOPLEFT\", panel, \"TOPLEFT\", PAD_X, y - 1)\n"
    "                row.rule:SetPoint(\"TOPRIGHT\", panel, \"TOPRIGHT\", -PAD_X, y - 1)\n"
    "                row.rule:Show()\n"
    "                row:Show()\n"
    "            else\n"
    "                row:Hide()\n"
    "            end\n"
    "            y = y - item.gap\n")
# reward items: one per line, with the item icon
add("Tooltip.lua",
    "        if #items > 0 then\n"
    "            local texts = {}\n"
    "            for _, item in ipairs(items) do\n"
    "                texts[#texts + 1] = item.text\n"
    "            end\n"
    "            addLine(\"  \" .. table.concat(texts, \"   \"), 1, 1, 1)\n"
    "        end\n",
    "        for _, item in ipairs(items) do\n"
    "            addLine(\"  \" .. (F.ItemWithIcon and F.ItemWithIcon(item) or item.text), 1, 1, 1)\n"
    "        end\n")
# font size from the settings
add("Tooltip.lua",
    "            fontPath, fontSize, fontFlags = path, size, flags or \"\"\n",
    "            fontPath, fontSize, fontFlags = path, (F.PanelFontSize and F.PanelFontSize(size) or size), flags or \"\"\n")
add("Tooltip.lua",
    "    local row = panel.rows[index]\n"
    "    if row then return row end\n"
    "\n"
    "    row = CreateFrame(\"Frame\", nil, panel)\n"
    "\n"
    "    local path, size, flags = GetFont()\n",
    "    local row = panel.rows[index]\n"
    "    if row then\n"
    "        -- local patch: follow a font size change without /reload\n"
    "        local path, size, flags = GetFont()\n"
    "        if row.fontSize ~= size then\n"
    "            row.fontSize = size\n"
    "            SafeCall(row.left, \"SetFont\", path, size, flags)\n"
    "            SafeCall(row.right, \"SetFont\", path, size, flags)\n"
    "            if F.ClearWrapCache then F.ClearWrapCache() end\n"
    "        end\n"
    "        return row\n"
    "    end\n"
    "\n"
    "    row = CreateFrame(\"Frame\", nil, panel)\n"
    "\n"
    "    local path, size, flags = GetFont()\n"
    "    row.fontSize = size\n")
add("Tooltip.lua",
    "F.Wrap(paragraph, \"  \", textWidth - 10, nil)",
    "F.Wrap(paragraph, \"  \", textWidth - 10, AcquireRow(panel, 1).left)")

# --- glyphs the game's Russian fonts lack (drawn as boxes): arrows, middle dot, CJK punctuation, U+2212 ---
add("Tooltip.lua",
    '                .. "（" .. label .. "）|r", 1, 1, 1)',
    '                .. " (" .. label .. ")|r", 1, 1, 1)')
add("Tooltip.lua",
    'addDouble("  " .. F.DIM .. "·|r " .. QuestTitle(otherId), StateText(otherId))',
    'addDouble("  " .. F.DIM .. "•|r " .. QuestTitle(otherId), StateText(otherId))')
add("Tooltip.lua",
    'addLine("      " .. F.DIM .. "→|r " .. table.concat(names, F.DIM .. "、|r "), 1, 1, 1)',
    'addLine("      " .. F.DIM .. "»|r " .. table.concat(names, F.DIM .. ",|r "), 1, 1, 1)')
add("Tooltip.lua",
    'addLine("      " .. F.DIM .. "←|r " .. table.concat(names, F.DIM .. "、|r "), 1, 1, 1)',
    'addLine("      " .. F.DIM .. "«|r " .. table.concat(names, F.DIM .. ",|r "), 1, 1, 1)')
add("Tooltip.lua",
    'addDouble("  " .. F.DIM .. "→|r " .. QuestTitle(nextId), right .. StateText(nextId))',
    'addDouble("  " .. F.DIM .. "»|r " .. QuestTitle(nextId), right .. StateText(nextId))')
add("Tooltip.lua",
    'addDouble("  " .. F.DIM .. "←|r " .. QuestTitle(preId), StateText(preId))',
    'addDouble("  " .. F.DIM .. "«|r " .. QuestTitle(preId), StateText(preId))')
add("Options.lua", 'minus:SetText("−")', 'minus:SetText("-")')

# --- toc: "Quest chain" entry in the native quest log / tracker right-click menus ---
add("QuestChainTip.toc", "ChainWindow.lua\n", "ChainWindow.lua\nQuestLogMenu.lua\n")

# --- hover panel: exact leave detection (HoverGuard.lua), smooth following, no fake re-enter ---
# (the guard itself lives in Skin.lua, so a /reload is enough to pick it up)
add("Tooltip.lua",
    "        if acc < 0.03 then return end\n        acc = 0\n        if T.panelFollows",
    "        acc = 0 -- local patch: follow the cursor every frame (was throttled to 30 fps)\n        if T.panelFollows")
add("Tooltip.lua",
    '                        if near and type(owner.GetScript) == "function" then',
    '                        -- local patch: only bring Questie\'s tooltip back if the cursor really is on the icon\n'
    '                        if near and IsHovered(owner) and type(owner.GetScript) == "function" then')
