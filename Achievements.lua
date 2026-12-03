-- achievements: 40 of them, most worked out from your report history (so old
-- reports count, dated when they happened). a few count events from now on
-- (callouts, group finder warnings, exports, presets used, chaos mode).
-- imported lists never earn anything. popups can be turned off in Options.
local ADDON, ns = ...

local DAY = 86400
local ICON = "Interface\\Icons\\"
-- English zone names, so these two only work on English clients
local SANCTUARIES = { "Dalaran", "Shattrath City", "Valdrakken", "Oribos", "Dornogal" }

local function State()
    local db = ns.InitDB()
    db.ach = db.ach or {}
    local s = db.ach
    s.earned = s.earned or {}
    s.presets = s.presets or {}
    if db.achPopups == nil then db.achPopups = true end
    return s, db
end

local function PlayerKey(name)
    return strlower((name or "?"):match("^([^%-]+)") or "?")
end

local function MainZone(z)
    return z and strtrim(z:match("([^,]+)$") or z) or ""
end

local function DayIndex(t)
    local d = date("*t", t)
    return math.floor(time({ year = d.year, month = d.month, day = d.day, hour = 12 }) / DAY)
end

-- how many major report categories this client has (4 on current clients)
local function CategoryCount()
    local n = 0
    if Enum and Enum.ReportMajorCategory and C_ReportSystem and C_ReportSystem.GetMajorCategoryString then
        for _, v in pairs(Enum.ReportMajorCategory) do
            if type(v) == "number" and C_ReportSystem.GetMajorCategoryString(v) then n = n + 1 end
        end
    end
    return n > 0 and n or 4
end

---------------------------------------------------------------------------
-- one pass over the history: when each condition was first met
---------------------------------------------------------------------------
local function Analyze()
    local s, db = State()
    local list = {}
    for i = #db.history, 1, -1 do -- history is newest first
        local e = db.history[i]
        if e.t then list[#list + 1] = e end
    end
    local d = { s = s, db = db, n = #list, hit = {}, prog = {} }
    d.lifetime = math.max(s.lifetime or 0, #list)
    d.trimmed = d.lifetime > #list -- the 500 cap dropped older ones

    local function hit(id, t) if not d.hit[id] then d.hit[id] = t end end
    local function best(id, v) if (d.prog[id] or 0) < v then d.prog[id] = v end end

    local imported = {}
    for _, l in ipairs(db.imports) do
        for _, e in ipairs(l.entries) do imported[PlayerKey(e.name)] = true end
    end

    local needCats = CategoryCount()
    local players, cats, ncats, reasons, nreasons = {}, {}, 0, {}, 0
    local zones, nzones, zoneCount = {}, 0, {}
    local weekend, comments, silent = 0, 0, 0
    local lastDay, streak, prevT = nil, 0, nil

    for idx, e in ipairs(list) do
        local t = e.t
        local key = PlayerKey(e.name)
        local p = players[key]
        if not p then
            p = { n = 0, cats = {}, ncats = 0, first = t }
            players[key] = p
        end
        p.n = p.n + 1
        best("repeat", p.n)
        if p.n == 2 then hit("meetagain", t) end
        if p.n == 3 then hit("thirdstrike", t) end
        if p.n == 5 then hit("nemesis", t) end
        if e.category and not p.cats[e.category] then
            p.cats[e.category] = true
            p.ncats = p.ncats + 1
            best("personal", p.ncats)
            if p.ncats == 3 then hit("personal", t) end
        end
        if p.last and t - p.last >= 182 * DAY then hit("coldcase", t) end
        if t - p.first >= 365 * DAY then hit("fullcircle", t) end
        p.last = t

        if prevT and t - prevT >= 30 * DAY then hit("touchgrass", t) end
        prevT = t

        local dt = date("*t", t)
        if dt.hour >= 2 and dt.hour < 5 then hit("nightshift", t) end
        if dt.hour >= 5 and dt.hour < 7 then hit("earlybird", t) end
        if dt.wday == 1 or dt.wday == 7 then
            weekend = weekend + 1
            if weekend == 10 then hit("weekend", t) end
        end
        if (dt.month == 12 and dt.day == 25) or (dt.month == 1 and dt.day == 1) then hit("holiday", t) end
        if not d.trimmed and idx == 13 and dt.wday == 6 and dt.day == 13 then hit("unlucky", t) end

        local day = DayIndex(t)
        if lastDay and day == lastDay + 1 then
            streak = streak + 1
        elseif lastDay ~= day then
            streak = 1
        end
        lastDay = day
        best("patrol", streak)
        if streak >= 7 then hit("patrol", t) end

        local cm = e.comment and strtrim(e.comment) or ""
        if cm ~= "" then
            comments = comments + 1
            if comments == 25 then hit("paperwork", t) end
            if #cm >= 150 then hit("novelist", t) end
            if not cm:find("%s") then hit("micdrop", t) end
            silent = 0
        else
            silent = silent + 1
            best("speechless", silent)
            if silent == 25 then hit("speechless", t) end
        end

        if e.category and not cats[e.category] then
            cats[e.category] = true
            ncats = ncats + 1
            if ncats == needCats then hit("rounded", t) end
        end
        if e.reasons then
            for r in e.reasons:gmatch("[^,]+") do
                r = strtrim(r)
                if r ~= "" and not reasons[r] then
                    reasons[r] = true
                    nreasons = nreasons + 1
                    if nreasons == 10 then hit("connoisseur", t) end
                end
            end
        end

        local z = MainZone(e.zone)
        if z ~= "" and z ~= "Unknown" then
            if not zones[z] then
                zones[z] = true
                nzones = nzones + 1
                if nzones == 5 then hit("tourist", t) end
                if nzones == 20 then hit("worldtour", t) end
            end
            zoneCount[z] = (zoneCount[z] or 0) + 1
            best("hometurf", zoneCount[z])
            if zoneCount[z] == 25 then hit("hometurf", t) end
        end
        local full = e.zone or ""
        if full:find("Goldshire", 1, true) then hit("goldshire", t) end
        for _, sanct in ipairs(SANCTUARIES) do
            if full:find(sanct, 1, true) then hit("ironic", t) end
        end
        if imported[key] then hit("hivemind", t) end
    end

    d.prog.weekend, d.prog.paperwork = weekend, comments
    d.prog.rounded, d.needCats = ncats, needCats
    d.prog.connoisseur, d.prog.zones = nreasons, nzones

    -- the Nth report you ever made (older ones may be past the 500 cap)
    function d.nth(n)
        if d.lifetime < n then return nil end
        local i = n - (d.lifetime - d.n)
        local e = list[math.max(1, math.min(i, d.n))]
        return e and e.t or time()
    end
    return d
end

---------------------------------------------------------------------------
-- the list. check(d) returns when it was earned (or nil),
-- progress(d) returns current, needed for the progress text
---------------------------------------------------------------------------
local A = {}
local function Def(id, name, desc, icon, pts, check, progress, hidden)
    A[#A + 1] = { id = id, name = name, desc = desc, icon = ICON .. icon, pts = pts,
                  check = check, progress = progress, hidden = hidden }
end
local function Hit(id) return function(d) return d.hit[id] end end
local function Prog(id, need) return function(d) return math.min(d.prog[id] or 0, need), need end end
local function Count(field, need) return function(d) return math.min(d.s[field] or 0, need), need end end

local function Milestone(id, name, n, icon, pts)
    Def(id, name, n == 1 and "Report your first player." or ("Report " .. n .. " players."), icon, pts,
        function(d) return d.nth(n) end,
        function(d) return math.min(d.lifetime, n), n end)
end

-- milestones
Milestone("first", "First Blood", 1, "INV_Misc_Note_01", 10)
Milestone("m10", "Hall Monitor", 10, "INV_Letter_02", 10)
Milestone("m50", "Neighborhood Watch", 50, "INV_Scroll_03", 10)
Milestone("m100", "Internal Affairs", 100, "INV_Misc_Book_09", 20)
Milestone("m250", "The Tribunal", 250, "Spell_Holy_SealOfRighteousness", 25)
Milestone("m500", "Judge, Jury & Announcer", 500, "Ability_Warrior_BattleShout", 50)

-- repeat offenders
Def("meetagain", "We Meet Again", "Report the same player twice.", "INV_Misc_Spyglass_03", 10, Hit("meetagain"), Prog("repeat", 2))
Def("thirdstrike", "Third Strike", "Report the same player 3 times.", "Ability_Hunter_SniperShot", 10, Hit("thirdstrike"), Prog("repeat", 3))
Def("nemesis", "Personal Nemesis", "Report the same player 5 times.", "INV_Misc_Bone_HumanSkull_01", 25, Hit("nemesis"), Prog("repeat", 5))
Def("personal", "It's Personal", "Report one player for 3 different categories.", "Spell_Shadow_ShadowWordPain", 10, Hit("personal"), Prog("personal", 3))

-- long game
Def("coldcase", "Cold Case", "Report a player again at least 6 months after the last time.", "Spell_Frost_FrostNova", 10, Hit("coldcase"))
Def("fullcircle", "Full Circle", "Report a player again a year after you first reported them.", "Spell_Nature_TimeStop", 25, Hit("fullcircle"))
Def("touchgrass", "Touch Grass", "Report someone after a break of 30 days or more.", "Spell_Nature_Regeneration", 10, Hit("touchgrass"))

-- clock
Def("nightshift", "Night Shift", "Report someone between 2 and 5 AM.", "Spell_Nature_Sleep", 10, Hit("nightshift"))
Def("earlybird", "Early Bird", "Report someone between 5 and 7 AM.", "INV_Misc_PocketWatch_01", 10, Hit("earlybird"))
Def("weekend", "Weekend Warrior", "Make 10 reports on weekends.", "Ability_Rogue_Sprint", 10, Hit("weekend"), Prog("weekend", 10))
Def("patrol", "On Patrol", "Report someone on 7 days in a row.", "Spell_Holy_SealOfWisdom", 25, Hit("patrol"), Prog("patrol", 7))
Def("holiday", "Holiday Spirit", "Report someone on Christmas Day or New Year's Day.", "INV_Holiday_Christmas_Present_01", 10, Hit("holiday"))

-- detective
Def("paperwork", "Paperwork", "Write details on 25 reports.", "INV_Feather_01", 10, Hit("paperwork"), Prog("paperwork", 25))
Def("novelist", "Novelist", "Write details of 150 characters or more.", "INV_Misc_Book_11", 10, Hit("novelist"))
Def("micdrop", "Mic Drop", "Write details that are a single word.", "Spell_Holy_Silence", 10, Hit("micdrop"))
Def("speechless", "Speechless", "Make 25 reports in a row without writing details.", "Spell_Shadow_Charm", 10, Hit("speechless"), Prog("speechless", 25))

-- variety
Def("rounded", "Well Rounded", "Use every report category at least once.", "INV_Misc_Gear_01", 10, Hit("rounded"),
    function(d) return math.min(d.prog.rounded or 0, d.needCats), d.needCats end)
Def("connoisseur", "Connoisseur", "Use 10 different report reasons.", "INV_Misc_Bag_10", 10, Hit("connoisseur"), Prog("connoisseur", 10))

-- places
Def("tourist", "Tourist", "Report players in 5 different zones.", "INV_Misc_Map_01", 10, Hit("tourist"), Prog("zones", 5))
Def("worldtour", "World Tour", "Report players in 20 different zones.", "INV_Misc_Rune_01", 25, Hit("worldtour"), Prog("zones", 20))
Def("hometurf", "Home Turf", "Make 25 reports in the same zone.", "Spell_Holy_Heal", 10, Hit("hometurf"), Prog("hometurf", 25))
Def("goldshire", "Tourist Trap", "Report someone in Goldshire.", "INV_Misc_Coin_01", 10, Hit("goldshire"))
Def("ironic", "Ironic", "Report someone in a sanctuary city.", "Spell_Holy_Resurrection", 10, Hit("ironic"))

-- style
Def("polyglot", "Polyglot", "Announce a report with every message preset.", "INV_Scroll_05", 25,
    function(d)
        for _, p in ipairs(ns.MESSAGE_PRESETS) do
            if not d.s.presets[p.key] then return nil end
        end
        return time()
    end,
    function(d)
        local n = 0
        for _, p in ipairs(ns.MESSAGE_PRESETS) do if d.s.presets[p.key] then n = n + 1 end end
        return n, #ns.MESSAGE_PRESETS
    end)
Def("chaos", "Agent of Chaos", "Announce 10 reports in Chaos mode.", "Spell_Nature_Polymorph", 10,
    function(d) return (d.s.chaos or 0) >= 10 and time() or nil end, Count("chaos", 10))
local function OwnMessages(d)
    local n, seen = 0, {}
    for _, list in ipairs({ d.db.messages, d.db.calloutMessages }) do
        for _, text in ipairs(list) do
            if not seen[text] and not ns.PresetKeyOf(text) and ns.ValidateTemplate(text) then
                seen[text] = true
                n = n + 1
            end
        end
    end
    return n
end
Def("wordsmith", "Wordsmith", "Save 5 messages of your own (not from a preset).", "INV_Feather_02", 10,
    function(d) return OwnMessages(d) >= 5 and time() or nil end,
    function(d) return math.min(OwnMessages(d), 5), 5 end)

-- social
Def("remember", "I Remember You", "Have a callout fire for someone you reported.", "Ability_Warrior_Revenge", 10,
    function(d) return (d.s.callouts or 0) > 0 and time() or nil end)
Def("dodged", "Bullet Dodged", "Get warned about a reported player in the group finder.", "Spell_Holy_PowerWordShield", 10,
    function(d) return (d.s.lfgwarn or 0) > 0 and time() or nil end)
Def("spread", "Spread the Word", "Open Export to share your list.", "INV_Letter_15", 10,
    function(d) return (d.s.exports or 0) > 0 and time() or nil end)
Def("penpals", "Pen Pals", "Import a list someone shared with you.", "INV_Letter_03", 10,
    function(d)
        local first
        for _, l in ipairs(d.db.imports) do
            if l.t and (not first or l.t < first) then first = l.t end
        end
        return first
    end)
Def("hivemind", "Hivemind", "Report someone who is already on an imported list.", "Spell_Holy_MindVision", 10, Hit("hivemind"))

-- meta and hidden (Completionist must stay last: it counts the others)
Def("unlucky", "Unlucky Number", "Make your 13th report on a Friday the 13th.", "INV_Misc_QuestionMark", 25, Hit("unlucky"), nil, true)
Def("speedrun", "Speedrun", "Report someone within 2 minutes of joining a group.", "Spell_Nature_Lightning", 25,
    function(d) return d.s.speedrun end, nil, true)
Def("completionist", "Completionist", "Earn 25 achievements.", "INV_Misc_Head_Dragon_01", 50,
    function(d)
        local n = 0
        for _ in pairs(d.s.earned) do n = n + 1 end
        return n >= 25 and time() or nil
    end,
    function(d)
        local n = 0
        for _ in pairs(d.s.earned) do n = n + 1 end
        return math.min(n, 25), 25
    end)

ns.ACHIEVEMENTS = A

-- older clients lack some icons: fall back to the question mark
local function SetIcon(tex, path)
    if tex:SetTexture(path) == false then tex:SetTexture(ICON .. "INV_Misc_QuestionMark") end
end

---------------------------------------------------------------------------
-- popups
---------------------------------------------------------------------------
local toast
local queue = {}

local function BuildToast()
    local f = CreateFrame("Button", "ReportAnnouncerAchToast", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    f:SetSize(320, 70)
    f:SetPoint("TOP", 0, -70)
    f:SetFrameStrata("DIALOG")
    ns.DialogBackdrop(f)

    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetSize(44, 44)
    f.icon:SetPoint("LEFT", 14, 0)
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.title:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 12, 0)
    f.title:SetPoint("RIGHT", -50, 0)
    f.title:SetJustifyH("LEFT")

    f.name = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
    f.name:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -4)
    f.name:SetPoint("RIGHT", -50, 0)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)

    f.desc = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    f.desc:SetPoint("TOPLEFT", f.name, "BOTTOMLEFT", 0, -3)
    f.desc:SetPoint("RIGHT", -50, 0)
    f.desc:SetJustifyH("LEFT")
    f.desc:SetWordWrap(false)

    f.pts = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.pts:SetPoint("RIGHT", -16, 0)

    local ag = f:CreateAnimationGroup()
    local fadeIn = ag:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0); fadeIn:SetToAlpha(1); fadeIn:SetDuration(0.3); fadeIn:SetOrder(1)
    local hold = ag:CreateAnimation("Alpha")
    hold:SetFromAlpha(1); hold:SetToAlpha(1); hold:SetDuration(4); hold:SetOrder(2)
    local fadeOut = ag:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1); fadeOut:SetToAlpha(0); fadeOut:SetDuration(0.8); fadeOut:SetOrder(3)
    f.anim = ag

    f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    f:Hide()
    ns.ApplyTheme()
    return f
end

local function NextToast()
    local item = table.remove(queue, 1)
    if not item then
        if toast then toast:Hide() end
        return
    end
    toast = toast or BuildToast()
    toast.anim:SetScript("OnFinished", function() toast:Hide(); NextToast() end)
    toast:SetScript("OnClick", function(_, button)
        toast.anim:Stop(); toast:Hide()
        if button == "LeftButton" and ns.ShowTab then ns.ShowTab("achievements") end
        NextToast()
    end)
    SetIcon(toast.icon, item.icon)
    toast.title:SetText(item.title)
    toast.name:SetText(item.name)
    toast.desc:SetText(item.desc or "")
    toast.pts:SetText(item.pts and tostring(item.pts) or "")
    toast.anim:Stop()
    toast:SetAlpha(1)
    toast:Show()
    toast.anim:Play()
    pcall(PlaySound, SOUNDKIT and SOUNDKIT.LEVELUP or 888, "Master")
end

local function QueueToast(item)
    queue[#queue + 1] = item
    if not (toast and toast:IsShown()) then NextToast() end
end

function ns.AchTestToast()
    QueueToast({ icon = ICON .. "INV_Misc_Note_01", title = "Achievement earned (test)", name = "First Blood",
                 desc = "Report your first player.", pts = 10 })
end

---------------------------------------------------------------------------
-- checking
---------------------------------------------------------------------------
local function Points(s)
    local earned, pts = 0, 0
    for _, a in ipairs(A) do
        if s.earned[a.id] then earned = earned + 1; pts = pts + a.pts end
    end
    return earned, pts
end

-- retro = unlocked from old history: one summary popup, never posted to chat
local function Check(retro)
    local s, db = State()
    local d = Analyze()
    local new = {}
    for _, a in ipairs(A) do
        if not s.earned[a.id] then
            local ok, t = pcall(a.check, d)
            if ok and t then
                s.earned[a.id] = t
                new[#new + 1] = a
            end
        end
    end
    if #new == 0 then return end
    if ns.RefreshAchievements then pcall(ns.RefreshAchievements) end
    if db.achPopups == false then return end

    if retro or #new > 3 then
        local pts = 0
        for _, a in ipairs(new) do pts = pts + a.pts end
        QueueToast({ icon = new[1].icon, pts = pts,
                     title = retro and "From your report history" or "Achievements earned",
                     name = #new .. " achievement" .. (#new == 1 and "" or "s") .. " unlocked!",
                     desc = "Click to see them all." })
    else
        for _, a in ipairs(new) do
            QueueToast({ icon = a.icon, title = "Achievement earned", name = a.name, desc = a.desc, pts = a.pts })
        end
    end
    if not retro and db.achGuild and IsInGuild and IsInGuild() then
        local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        for _, a in ipairs(new) do
            pcall(send, "earned the Report Announcer achievement [" .. a.name .. "]: " .. a.desc, "GUILD")
        end
    end
end

local pending = false
local function CheckSoon()
    if pending then return end
    pending = true
    C_Timer.After(0.5, function()
        pending = false
        pcall(Check, false)
    end)
end

-- called from the other files when something countable happens
function ns.AchEvent(kind, a, b)
    local s = State()
    if kind == "announce" then
        if a then s.presets[a] = true end
        if b then s.chaos = (s.chaos or 0) + 1 end
    elseif kind == "callout" then
        s.callouts = (s.callouts or 0) + 1
    elseif kind == "lfgwarn" then
        s.lfgwarn = (s.lfgwarn or 0) + 1
    elseif kind == "export" then
        s.exports = (s.exports or 0) + 1
    end
    CheckSoon()
end

-- count every report, even past the 500 history cap
local joinedAt, wasInGroup
local origRecord = ns.Record
ns.Record = function(entry)
    origRecord(entry)
    local s, db = State()
    s.lifetime = math.max((s.lifetime or 0) + 1, #db.history)
    if joinedAt and IsInGroup() and GetTime() - joinedAt <= 120 then
        s.speedrun = s.speedrun or time()
    end
    CheckSoon()
end

---------------------------------------------------------------------------
-- Achievements tab
---------------------------------------------------------------------------
local CARD_W, CARD_H, GAP = 213, 52, 8
local page, cards = nil, {}

local function GetCard(i)
    local c = cards[i]
    if c then return c end
    c = CreateFrame("Frame", nil, page.content, BackdropTemplateMixin and "BackdropTemplate" or nil)
    c:SetSize(CARD_W, CARD_H)
    local col, row = (i - 1) % 2, math.floor((i - 1) / 2)
    c:SetPoint("TOPLEFT", col * (CARD_W + GAP), -row * (CARD_H + 6))
    ns.SkinBox(c)
    c:EnableMouse(true)

    c.icon = c:CreateTexture(nil, "ARTWORK")
    c.icon:SetSize(34, 34)
    c.icon:SetPoint("LEFT", 8, 0)
    c.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    c.name = c:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    c.name:SetPoint("TOPLEFT", c.icon, "TOPRIGHT", 8, 1)
    c.name:SetPoint("RIGHT", -30, 0)
    c.name:SetJustifyH("LEFT")
    c.name:SetWordWrap(false)

    c.pts = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.pts:SetPoint("TOPRIGHT", -8, -6)

    c.desc = c:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    c.desc:SetPoint("TOPLEFT", c.name, "BOTTOMLEFT", 0, -2)
    c.desc:SetPoint("RIGHT", -8, 0)
    c.desc:SetJustifyH("LEFT")
    c.desc:SetWordWrap(false)

    c.status = c:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    c.status:SetPoint("TOPLEFT", c.desc, "BOTTOMLEFT", 0, -2)
    c.status:SetJustifyH("LEFT")

    -- descriptions are cut short on the card, the tooltip has all of it
    c:SetScript("OnEnter", function(self)
        if not self.a then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.shownName, 1, 0.82, 0)
        GameTooltip:AddLine(self.shownDesc, 1, 1, 1, true)
        if self.statusText ~= "" then GameTooltip:AddLine(self.statusText, 0.7, 0.7, 0.7) end
        GameTooltip:Show()
    end)
    c:SetScript("OnLeave", function() GameTooltip:Hide() end)

    cards[i] = c
    return c
end

function ns.RefreshAchievements()
    if not page or not page:IsVisible() then return end
    local s = State()
    local d = Analyze()
    local earned, pts = Points(s)
    page.header:SetText(earned .. " / " .. #A .. " earned   -   " .. pts .. " points")

    for i, a in ipairs(A) do
        local c = GetCard(i)
        local t = s.earned[a.id]
        local secret = a.hidden and not t
        c.a = a
        c.shownName = secret and "???" or a.name
        c.shownDesc = secret and "Hidden achievement. Keep reporting." or a.desc
        SetIcon(c.icon, secret and (ICON .. "INV_Misc_QuestionMark") or a.icon)
        c.icon:SetDesaturated(not t)
        c.name:SetText(c.shownName)
        c.desc:SetText(c.shownDesc)
        c.pts:SetText(tostring(a.pts))
        local status = ""
        if t then
            status = "|cff66dd66Earned " .. date("%Y-%m-%d", t) .. "|r"
        elseif a.progress and not secret then
            local ok, cur, need = pcall(a.progress, d)
            if ok and cur and need then status = cur .. " / " .. need end
        end
        c.statusText = status
        c.status:SetText(status)
        c:SetAlpha(t and 1 or 0.6)
        c:Show()
    end
    page.content:SetHeight(math.ceil(#A / 2) * (CARD_H + 6))
    ns.ApplyTheme()
end

function ns.BuildAchievements(p)
    page = p
    page.header = page:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    page.header:SetPoint("TOPLEFT", 4, -4)

    local note = page:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("TOPRIGHT", -26, -6)
    note:SetText("Old reports count too.")

    local scroll = CreateFrame("ScrollFrame", "ReportAnnouncerScrollachievements", page, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 0, -26)
    scroll:SetPoint("BOTTOMRIGHT", -24, 0)
    page.content = CreateFrame("Frame", nil, scroll)
    page.content:SetSize(CARD_W * 2 + GAP, 1)
    scroll:SetScrollChild(page.content)

    page:SetScript("OnShow", function()
        pcall(Check, false)
        ns.RefreshAchievements()
    end)
end

---------------------------------------------------------------------------
-- startup
---------------------------------------------------------------------------
local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("GROUP_ROSTER_UPDATE")
ev:SetScript("OnEvent", function(_, event)
    if event == "GROUP_ROSTER_UPDATE" then
        local inGroup = IsInGroup() and true or false
        if inGroup and not wasInGroup then joinedAt = GetTime() end
        if not inGroup then joinedAt = nil end
        wasInGroup = inGroup
        return
    end
    wasInGroup = IsInGroup() and true or false -- already grouped at login: join time unknown
    local s, db = State()
    s.lifetime = math.max(s.lifetime or 0, #db.history)
    -- first run with this version: unlock from history in one quiet batch
    C_Timer.After(6, function()
        local first = not s.seeded
        s.seeded = true
        pcall(Check, first)
    end)
end)
