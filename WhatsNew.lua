-- "What's New" popup: shown once after an update (ns.WHATS_NEW_ID in
-- ReportAnnouncer.lua). new installs skip it. reopen: /reportannouncer new
local ADDON, ns = ...

local ENTRIES = {
    { "Achievements", "40 of them, on the new Achievements tab. Most unlock from the reports you already made." },
    { "Group finder marks", "Players you reported are marked in the Looking For Group list, with a warning if you apply to their group." },
    { "New presets", "Caveman, Discord Mod and Sigma. UGH." },
    { "Chaos mode", "Every report uses a random preset, never the same one twice in a row. Your own messages are kept for when you turn it off." },
    { "Bigger preset menu", "Preset buttons now wrap onto a second row, with room for more." },
}

local popup

local function Build()
    local d = CreateFrame("Frame", "ReportAnnouncerWhatsNew", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    d:SetSize(420, 120)
    d:SetPoint("CENTER", 0, 20) -- leaves room for the achievement popup at the top
    d:SetFrameStrata("DIALOG")
    d:EnableMouse(true)
    d:SetMovable(true)
    d:RegisterForDrag("LeftButton")
    d:SetScript("OnDragStart", d.StartMoving)
    d:SetScript("OnDragStop", d.StopMovingOrSizing)
    ns.DialogBackdrop(d)

    local title = d:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("Report Announcer: What's New")

    -- one heading + text per entry, stacked
    local anchor, height = title, 50
    for _, e in ipairs(ENTRIES) do
        local head = d:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        head:SetPoint("TOPLEFT", anchor == title and d or anchor, anchor == title and "TOPLEFT" or "BOTTOMLEFT",
            anchor == title and 24 or 0, anchor == title and -52 or -10)
        head:SetText(e[1])
        local body = d:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        body:SetPoint("TOPLEFT", head, "BOTTOMLEFT", 0, -3)
        body:SetWidth(372)
        body:SetJustifyH("LEFT")
        body:SetText(e[2])
        height = height + head:GetStringHeight() + body:GetStringHeight() + 13
        anchor = body
    end

    local try = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    try:SetSize(120, 24)
    try:SetPoint("BOTTOMRIGHT", -126, 18)
    try:SetText("Achievements")
    try:SetScript("OnClick", function()
        d:Hide()
        if ns.ShowTab then ns.ShowTab("achievements") end
    end)

    local close = CreateFrame("Button", nil, d, "UIPanelButtonTemplate")
    close:SetSize(100, 24)
    close:SetPoint("BOTTOMRIGHT", -22, 18)
    close:SetText("Close")
    close:SetScript("OnClick", function() d:Hide() end)

    d:SetHeight(math.max(height + 62, 240)) -- floor in case text height isn't measured yet
    tinsert(UISpecialFrames, "ReportAnnouncerWhatsNew")
    d:Hide()
    ns.ApplyTheme()
    return d
end

function ns.ShowWhatsNew()
    popup = popup or Build()
    popup:Show()
    ns.InitDB().whatsNew = ns.WHATS_NEW_ID
end

-- after login, once you're out of combat
local function TryShow()
    if (ns.InitDB().whatsNew or 0) >= ns.WHATS_NEW_ID then return end
    if InCombatLockdown() then
        C_Timer.After(5, TryShow)
        return
    end
    ns.ShowWhatsNew()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    C_Timer.After(4, TryShow)
end)
