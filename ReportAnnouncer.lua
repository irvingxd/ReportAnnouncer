-- when you press Report in Blizzard's report dialog this announces it in chat,
-- saves it to your history and shows it in the player's tooltip.
-- sent on the button's PreClick so the click still counts (otherwise /say is blocked).
-- commands are in the README and the slash handler at the bottom.

local ADDON, ns = ...
ns.WHATS_NEW_ID = 1 -- bump when the What's New popup has new content
local MAX_LEN = 250
local MAX_HISTORY = 500

local function Print(msg)
    print("|cff33ff99ReportAnnouncer:|r " .. msg)
end
ns.Print = Print

---------------------------------------------------------------------------
-- message variables: {name} {category} {reasons} {details} {zone} {date}
-- [ ... ] is left out when a variable inside it is empty
---------------------------------------------------------------------------
ns.DEFAULT_TEMPLATE = "{name} was reported[ for {category}][, the reason: {reasons}].[ Details: {details}]"
ns.DEFAULT_MESSAGE = "{name} was reported for {category}, the reason: {reason}. Details: {details}"
ns.DEFAULT_CALLOUTS = {
    "Heads up: {name} was previously reported by me for {category}, the reason: {reason}. Details: {details}",
    "FYI, I reported {name} before for {category}, the reason: {reason}. Details: {details}",
}
-- ready-made message sets for the Messages tab. [ ... ] parts drop out when
-- their variable is empty.
ns.MESSAGE_PRESETS = {
    {
        key = "default", label = "Default",
        report = { ns.DEFAULT_MESSAGE },
        callout = ns.DEFAULT_CALLOUTS,
    },
    {
        key = "owo", label = "OwO",
        report = {
            "OwO what's this? {name} got wepowted fow {category}[... {reason} is vewy nawty] >w<[ Detaiws: {details}]",
            "*notices {name} doing a {category}* UwU I has towd the GMs![ Weason: {reason}.][ Detaiws: {details}]",
            "hewwo {name}!! you got wepowted fow {category} x3[ ({reason})] pwease be nice next time![ Detaiws: {details}]",
            "*nuzzles the wepowt button* {name} was wepowted fow {category}[, the weason: {reason}]. sowwy not sowwy :3[ Detaiws: {details}]",
        },
        callout = {
            "uh oh >w< {name} is in ouw gwoup... I wepowted them befowe fow {category}[, the weason: {reason}]![ Detaiws: {details}]",
            "hewwo fwiends! smol heads up: I wepowted {name} fow {category} befowe[ ({reason})] UwU[ Detaiws: {details}]",
        },
    },
    {
        key = "genalpha", label = "Gen Alpha",
        report = {
            "{name} got reported for {category}, no cap.[ Caught doing {reason} in 4K.] Negative aura, straight to Ohio.[ Details: {details}]",
            "Chat is this real? {name} reported for {category} fr fr.[ It's giving {reason}.][ Details: {details}]",
            "{name} lost all aura points for {category}[ ({reason})]. Not very sigma. Reported, gg go next.[ Details: {details}]",
            "Bro {name} is cooked. Reported for {category}[, the reason: {reason}]. Skill issue tbh.[ Details: {details}]",
        },
        callout = {
            "Chat, {name} is in the group and I reported them before for {category}[ ({reason})]. Vibes are cooked.[ Details: {details}]",
            "Not {name} in my party... I reported them for {category}[, the reason: {reason}]. Lowkey sus, stay woke.[ Details: {details}]",
        },
    },
    {
        key = "caveman", label = "Caveman",
        report = {
            "{name} BAD. {name} DO {category}. ME REPORT. UGH.[ {reason} NOT GOOD.][ ME SAY: {details}]",
            "ME PRESS BUTTON. {name} GET REPORT FOR {category}[ ({reason})]. FIRE GOOD. {name} NOT.[ ME SAY: {details}]",
            "UGH! {name} MAKE {category}. ME BONK REPORT ROCK.[ WHY? {reason}.][ CAVE WALL SAY: {details}]",
            "{name} NO FRIEND. {category}[, {reason}]. ME TELL BIG SKY CHIEF. UGH.[ ME SAY: {details}]",
        },
        callout = {
            "UGH. {name} HERE. ME REMEMBER. {category}[ ({reason})]. ME WATCH.[ ME SAY: {details}]",
            "OOGA. {name} IN TRIBE. ME REPORT BEFORE FOR {category}[ ({reason})]. NO SHARE MAMMOTH.[ ME SAY: {details}]",
        },
    },
    {
        key = "discordmod", label = "Discord Mod",
        report = {
            "{name} has been reported for {category}.[ Rule 7: no {reason}.] Read #rules next time.[ Mod note: {details}]",
            "*adjusts fedora* {name}, your {category}[ ({reason})] has been noted. I am the law here.[ Mod note: {details}]",
            "{name} has received a warning for {category}.[ Reason: {reason}.] 3 warnings = ban.[ Logged: {details}]",
            "Pinging @everyone: {name} reported for {category}[ ({reason})]. This is why we can't have nice things.[ Mod note: {details}]",
        },
        callout = {
            "{rt8} {name} detected. Prior {category} report on file[ ({reason})]. Mods are watching.[ Mod note: {details}]",
            "Hey {name}, welcome back. Your {category} report[ ({reason})] is still pinned. Behave.[ Mod note: {details}]",
        },
    },
    {
        key = "sigma", label = "Sigma",
        report = {
            "4AM. Cold shower. Reported {name} for {category}.[ {reason} is for betas.] Stay hard.[ Journal: {details}]",
            "While you slept, {name} got reported for {category}[ ({reason})]. Discipline > motivation.[ Journal: {details}]",
            "Day 1 of reporting {name} for {category} until they hit the grind.[ {reason}? Weak mindset.][ Journal: {details}]",
            "{name} chose {category}[ ({reason})]. I chose the report button. We are not the same.[ Journal: {details}]",
        },
        callout = {
            "{name} joined. Weak energy. I reported them for {category}[ ({reason})]. Locked in.[ Journal: {details}]",
            "Grindset check: {name} is here. Reported them for {category}[ ({reason})]. Eyes on the prize.[ Journal: {details}]",
        },
    },
}

ns.TEMPLATE_VARS = { name = true, category = true, reason = true, reasons = true, details = true, zone = true, date = true }
local MAX_TEMPLATE = 220

-- fills in {vars}. second result is true if one was empty
local function Fill(text, vars)
    local empty = false
    local out = text:gsub("{(%a+)}", function(key)
        local value = vars[key]
        if key == "reason" then value = vars.reasons end
        if value == nil then return nil end
        if value == "" then empty = true end
        return value
    end)
    return out, empty
end

function ns.RenderTemplate(tpl, vars)
    local out, pos = {}, 1
    while true do
        local s, e, inner = tpl:find("%[([^%[%]]*)%]", pos)
        if not s then
            out[#out + 1] = (Fill(tpl:sub(pos), vars))
            break
        end
        out[#out + 1] = (Fill(tpl:sub(pos, s - 1), vars))
        local text, empty = Fill(inner, vars)
        if not empty then out[#out + 1] = text end
        pos = e + 1
    end
    return strtrim(table.concat(out))
end

function ns.SAMPLE_VARS()
    return {
        name = "Test Player", category = "Gameplay Sabotage", reasons = "AFK/Non-Participation",
        details = "test", zone = "Silverpine Forest", date = date("%Y-%m-%d"),
    }
end

-- true, or false + why not
function ns.ValidateTemplate(tpl)
    if type(tpl) ~= "string" or strtrim(tpl) == "" then return false, "The message can't be empty." end
    if #tpl > MAX_TEMPLATE then return false, "Too long (max " .. MAX_TEMPLATE .. " characters)." end
    local hasName = false
    for key in tpl:gmatch("{(%a+)}") do
        if not ns.TEMPLATE_VARS[key] then return false, "Unknown variable {" .. key .. "}." end
        if key == "name" then hasName = true end
    end
    if not hasName then return false, "{name} is required, so everyone knows who was reported." end
    local rest = tpl:gsub("%[[^%[%]]*%]", "")
    if rest:find("[%[%]]") then return false, "Unbalanced or nested [ ] optional block." end
    return true
end

-- turns a plain sentence into a template. if a variable is empty, the words
-- before it go too. if the text already has [ ] it's used as is.
function ns.CompileMessage(text)
    if text:find("[%[%]]") then return text end
    local vars = {}
    local pos = 1
    while true do
        local s, e, key = text:find("{(%a+)}", pos)
        if not s then break end
        vars[#vars + 1] = { s = s, e = e, key = key }
        pos = e + 1
    end

    local out, last = {}, 1
    for i, v in ipairs(vars) do
        if v.key ~= "name" then
            local prevEnd = i > 1 and vars[i - 1].e or 0
            local bstart
            for p = v.s - 1, prevEnd + 1, -1 do
                local c = text:sub(p, p)
                if c == "," or c == ";" then bstart = p; break end
                if c == "." or c == "!" or c == "?" then bstart = p + 1; break end
            end
            if not bstart then
                bstart = prevEnd + 1
                if i > 1 and vars[i - 1].key == "name" then
                    local between = text:sub(prevEnd + 1, v.s - 1):gsub("%s+$", "")
                    local sp = between:match("^.*()%s%S+$")
                    if sp then bstart = prevEnd + sp end
                end
            end
            if bstart < last then bstart = last end
            out[#out + 1] = text:sub(last, bstart - 1)
            out[#out + 1] = "[" .. text:sub(bstart, v.e) .. "]"
            last = v.e + 1
        end
    end
    out[#out + 1] = text:sub(last)
    return table.concat(out)
end

---------------------------------------------------------------------------
-- saved data
---------------------------------------------------------------------------
local function InitDB()
    ReportAnnouncerDB = ReportAnnouncerDB or {}
    local db = ReportAnnouncerDB
    -- brand-new installs (no settings yet) skip the What's New popup
    if db.whatsNew == nil then db.whatsNew = db.announce and 0 or ns.WHATS_NEW_ID end
    db.chaos = db.chaos or {}
    db.history = db.history or {}
    db.peers = db.peers or {}
    db.imports = db.imports or {} -- lists from other people
    if db.tooltip == nil then db.tooltip = true end
    if db.callout == nil then db.callout = false end
    if not db.messages then -- keep an old custom message
        local old = db.message or db.template
        if old and old ~= ns.DEFAULT_TEMPLATE and ns.ValidateTemplate(old) then
            db.messages = { old }
        end
    end
    db.messages = db.messages or { ns.DEFAULT_MESSAGE }
    db.calloutMessages = db.calloutMessages or { ns.DEFAULT_CALLOUTS[1], ns.DEFAULT_CALLOUTS[2] }
    db.message, db.template, db.simple, db.advanced = nil, nil, nil, nil
    db.minimap = db.minimap or { angle = 215 }
    db.announce = db.announce or { say = true, party = true, raid = true }
    if db.disabled then -- old on/off switch
        db.announce.say, db.announce.party, db.announce.raid = false, false, false
        db.disabled = nil
    end
    return db
end
ns.InitDB = InitDB

-- chaos mode: a random preset (not Default), never the same one twice in a row
local lastChaos = {}
local function ChaosLine(kind)
    local pool = {}
    for _, p in ipairs(ns.MESSAGE_PRESETS) do
        if p.key ~= "default" and p.key ~= lastChaos[kind] then pool[#pool + 1] = p end
    end
    if #pool == 0 then return end
    local p = pool[math.random(#pool)]
    lastChaos[kind] = p.key
    local lines = (kind == "callout") and p.callout or p.report
    return lines[math.random(#lines)], p.key
end

-- which preset a message text came from (nil for your own text)
local presetOf
function ns.PresetKeyOf(text)
    if not presetOf then
        presetOf = {}
        for _, p in ipairs(ns.MESSAGE_PRESETS) do
            for _, t in ipairs(p.report) do presetOf[t] = p.key end
            for _, t in ipairs(p.callout) do presetOf[t] = p.key end
        end
    end
    return presetOf[text]
end

function ns.IsChaos(kind)
    local c = InitDB().chaos
    return c[(kind == "callout") and "callout" or "report"] and true or false
end

function ns.SetChaos(kind, on)
    InitDB().chaos[(kind == "callout") and "callout" or "report"] = on and true or nil
end

-- picks a random saved message ("report" or "callout") and fills it in.
-- also returns the preset it came from (or nil) and whether chaos picked it
function ns.RenderMessage(kind, vars)
    local db = InitDB()
    if ns.IsChaos(kind) then
        local line, key = ChaosLine(kind)
        if line then return ns.RenderTemplate(line, vars), key, true end
    end
    local list = (kind == "callout") and db.calloutMessages or db.messages
    local valid = {}
    for _, text in ipairs(list) do
        if ns.ValidateTemplate(text) then valid[#valid + 1] = text end
    end
    if #valid == 0 then
        valid[1] = (kind == "callout") and ns.DEFAULT_CALLOUTS[1] or ns.DEFAULT_MESSAGE
    end
    local text = valid[math.random(#valid)]
    return ns.RenderTemplate(ns.CompileMessage(text), vars), ns.PresetKeyOf(text), false
end

-- is announcing on in this channel? (instance chat follows party)
local function ChannelAllowed(channel)
    local a = InitDB().announce
    if channel == "RAID" then return a.raid end
    if channel == "PARTY" or channel == "INSTANCE_CHAT" then return a.party end
    return a.say
end

local function ShortName(n)
    return n and n:match("^([^%-]+)") or n
end

local function IsSecret(v)
    return issecretvalue and issecretvalue(v)
end

-- the report dialog and unit APIs can give different names ("Pepe Peepo" / "Pepe"),
-- so ignore the realm and let a name match one that starts with it + a space
local function NamesMatch(a, b)
    a, b = ShortName(a), ShortName(b)
    if not a or not b or a == "" or b == "" then return false end
    if a == b then return true end
    return a:sub(1, #b + 1) == b .. " " or b:sub(1, #a + 1) == a .. " "
end

local function ZoneText()
    local zone = GetRealZoneText and GetRealZoneText() or ""
    local sub = GetSubZoneText and GetSubZoneText() or ""
    if sub ~= "" and sub ~= zone then
        return zone ~= "" and (sub .. ", " .. zone) or sub
    end
    return zone ~= "" and zone or "Unknown"
end

function ns.ReasonText(e)
    local text = e.category or "Report"
    if e.reasons and e.reasons ~= "" then text = text .. ": " .. e.reasons end
    return text
end

function ns.DateText(e)
    return date("%Y-%m-%d %H:%M", e.t or 0)
end

-- all entries for one player (GUID if both have one, else name)
function ns.FindReports(guid, name)
    local found = {}
    for _, e in ipairs(InitDB().history) do
        local match
        if guid and e.guid then
            match = (e.guid == guid) -- both have an ID: only the ID counts
        else
            match = NamesMatch(name, e.name) -- old entry, no ID: match by name
        end
        if match then found[#found + 1] = e end
    end
    return found
end

-- finds a GUID by name among units we can see
function ns.FindGuidByName(name)
    local units = { "target", "mouseover", "focus", "targettarget", "focustarget" }
    for i = 1, 4 do units[#units + 1] = "party" .. i end
    for i = 1, 40 do units[#units + 1] = "raid" .. i end
    for i = 1, 40 do units[#units + 1] = "nameplate" .. i end
    for _, u in ipairs(units) do
        if UnitExists(u) and UnitIsPlayer(u) then
            local n = UnitName(u)
            if n and not IsSecret(n) and NamesMatch(n, name) then
                local g = UnitGUID(u)
                if g and not IsSecret(g) then return g end
            end
        end
    end
end

-- saves a new GUID on entries that had none
function ns.LearnGuid(entries, guid)
    for _, e in ipairs(entries) do
        if not e.guid then e.guid = guid end
    end
end

function ns.SetPersonTip(entry, value)
    for _, e in ipairs(ns.FindReports(entry.guid, entry.name)) do
        e.tip = value and true or false
    end
    entry.tip = value and true or false
end

function ns.Record(entry)
    local db = InitDB()
    entry.t = time()
    entry.zone = ZoneText()
    local previous = ns.FindReports(entry.guid, entry.name)[1]
    entry.tip = not (previous and previous.tip == false)
    table.insert(db.history, 1, entry)
    while #db.history > MAX_HISTORY do table.remove(db.history) end
    if ns.RefreshHistory then ns.RefreshHistory() end
end

---------------------------------------------------------------------------
-- Chat
---------------------------------------------------------------------------
local function PickChannel()
    local home = LE_PARTY_CATEGORY_HOME or 1
    local instance = LE_PARTY_CATEGORY_INSTANCE or 2
    if IsInRaid and IsInRaid(home) then return "RAID" end
    if IsInGroup and IsInGroup(home) then return "PARTY" end
    if IsInGroup and IsInGroup(instance) then return "INSTANCE_CHAT" end
    return "SAY"
end

-- is this player in my party/raid?
local function IsInMyGroup(guid, name)
    local units = {}
    if IsInRaid and IsInRaid() then
        for i = 1, (GetNumGroupMembers and GetNumGroupMembers() or 0) do units[#units + 1] = "raid" .. i end
    elseif IsInGroup and IsInGroup() then
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, unit in ipairs(units) do
        if UnitExists(unit) then
            local ug = UnitGUID(unit)
            if guid and ug and not IsSecret(ug) then
                if ug == guid then return true end
            else
                local un = UnitName(unit)
                if un and not IsSecret(un) and NamesMatch(name, un) then return true end
            end
        end
    end
    return false
end

local function Send(text, channel)
    local send = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
    while #text > MAX_LEN do
        local cut = text:sub(1, MAX_LEN):match("^.*()%s") or MAX_LEN
        send(text:sub(1, cut - 1), channel)
        text = text:sub(cut + 1)
    end
    if #text > 0 then send(text, channel) end
end

---------------------------------------------------------------------------
-- reading the report dialog
---------------------------------------------------------------------------
local function MajorName(major)
    if not major or not (C_ReportSystem and C_ReportSystem.GetMajorCategoryString) then return nil end
    local key = C_ReportSystem.GetMajorCategoryString(major)
    return key and _G[key] or nil
end

local function MinorNames(flags)
    local list = {}
    if not flags or flags == 0 or not Enum or not Enum.ReportMinorCategory
        or not (C_ReportSystem and C_ReportSystem.GetMinorCategoryString) then
        return list
    end
    for _, value in pairs(Enum.ReportMinorCategory) do
        if type(value) == "number" and value > 0 and bit.band(flags, value) ~= 0 then
            local key = C_ReportSystem.GetMinorCategoryString(value)
            local name = key and _G[key]
            if name then list[#list + 1] = { value = value, name = name } end
        end
    end
    table.sort(list, function(a, b) return a.value < b.value end)
    for i, entry in ipairs(list) do list[i] = entry.name end
    return list
end

local function Announce()
    local f = ReportFrame
    if not f then return end

    local name = f.playerName
    if (not name or name == "") and f.reportPlayerLocation and C_PlayerInfo and C_PlayerInfo.GetName then
        name = C_PlayerInfo.GetName(f.reportPlayerLocation)
    end
    if not name or name == "" then
        Print("couldn't find the reported player's name.")
        return
    end

    local flags = f.minorCategoryFlags and f.minorCategoryFlags.GetFlags and f.minorCategoryFlags:GetFlags()
    local comment = f.Comment and f.Comment.EditBox and f.Comment.EditBox:GetText()
    if comment then comment = strtrim(comment) end

    local category = MajorName(f.selectedMajorType)
    local reasons = MinorNames(flags)

    -- always saved, even with chat off
    local okGuid, guid = pcall(function()
        local loc = f.reportPlayerLocation
        return loc and loc.GetGUID and loc:GetGUID() or nil
    end)
    if not okGuid then guid = nil end
    if not guid then -- no ID from the dialog, look for the player
        local okFind, found = pcall(ns.FindGuidByName, name)
        if okFind then guid = found end
    end
    okGuid = guid ~= nil
    pcall(ns.Record, {
        name = name,
        guid = okGuid and guid or nil,
        category = category,
        reasons = table.concat(reasons, ", "),
        comment = (comment and comment ~= "") and comment or nil,
    })

    -- group chat only for people in the group, everyone else goes to /say
    local channel = PickChannel()
    if channel ~= "SAY" then
        local okIn, inGroup = pcall(IsInMyGroup, okGuid and guid or nil, name)
        if okIn and not inGroup then channel = "SAY" end
    end
    if not ChannelAllowed(channel) then return end

    local msg, presetKey, fromChaos = ns.RenderMessage("report", {
        name = name,
        category = category or "",
        reasons = table.concat(reasons, ", "),
        details = comment or "",
        zone = ZoneText(),
        date = date("%Y-%m-%d"),
    })

    local ok, err = pcall(Send, msg, channel)
    if not ok then
        Print("couldn't send to chat (" .. tostring(err) .. "): " .. msg)
    elseif ns.AchEvent then
        pcall(ns.AchEvent, "announce", presetKey, fromChaos)
    end
end

local hooked = false
local function TryHook()
    if hooked then return true end
    if ReportFrame and ReportFrame.ReportButton then
        ReportFrame.ReportButton:HookScript("PreClick", function(btn)
            if btn:IsEnabled() then Announce() end
        end)
        hooked = true
    end
    return hooked
end

---------------------------------------------------------------------------
-- tooltip
---------------------------------------------------------------------------
local function AddReportLines(tt, guid, name)
    if not InitDB().tooltip then return end

    local shown = ns.FindReports(guid, name)
    if #shown == 0 then return end
    if guid then ns.LearnGuid(shown, guid) end

    tt:AddLine(" ")
    tt:AddLine("|cffff5555Reported by you|r" .. (#shown > 1 and (" (" .. #shown .. "x)") or ""))
    for i = 1, math.min(#shown, 3) do
        local e = shown[i]
        tt:AddLine("|cffffd100" .. ns.ReasonText(e) .. "|r", 1, 1, 1, true)
        tt:AddLine("|cff999999" .. (e.zone or "?") .. " - " .. ns.DateText(e) .. "|r", 1, 1, 1, true)
    end
    if #shown > 3 then
        tt:AddLine("|cff999999+" .. (#shown - 3) .. " older (see history)|r")
    end
    tt:Show()
end

local function OnUnitTooltip(tt, dataGuid)
    if tt ~= GameTooltip then return end
    local ok, name, unit = pcall(tt.GetUnit, tt)
    if not ok then name, unit = nil, nil end

    local guid = dataGuid
    if not guid and unit then guid = UnitGUID(unit) end
    if type(guid) ~= "string" or IsSecret(guid) then return end
    if not guid:find("^Player%-") then return end
    if IsSecret(name) then name = nil end

    AddReportLines(tt, guid, name)

    -- a player who also has the addon: show how many reports they have
    if InitDB().tooltip and ns.PeerReportCount and name then
        local n, top = ns.PeerReportCount(name, unit and UnitIsUnit(unit, "player"))
        if n then
            tt:AddLine("|cff66ccffPeople reported:|r " .. n)
            if top and #top > 0 then
                local parts = {}
                for _, item in ipairs(top) do parts[#parts + 1] = item.label .. " (" .. item.n .. ")" end
                tt:AddLine("|cff66ccffMost common:|r " .. table.concat(parts, ", "))
            end
            tt:Show()
        end
    end
end

local function HookTooltips()
    if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall
        and Enum and Enum.TooltipDataType and Enum.TooltipDataType.Unit then
        TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tt, data)
            OnUnitTooltip(tt, data and data.guid)
        end)
    else
        GameTooltip:HookScript("OnTooltipSetUnit", function(tt) OnUnitTooltip(tt, nil) end)
    end
end

---------------------------------------------------------------------------
-- call out reported players in your group (opt-in)
---------------------------------------------------------------------------
local calledOut = {}      -- already announced this group
local checkPending = false

local function BuildCallout(name, e, channel)
    return ns.RenderMessage("callout", {
        name = name,
        category = e.category or "misconduct",
        reasons = e.reasons or "",
        details = e.comment or "",
        zone = e.zone or "",
        date = date("%Y-%m-%d", e.t or 0),
    })
end

local function CheckGroup(verbose)
    checkPending = false
    verbose = (verbose == true)
    local function say(text) if verbose then Print("check: " .. text) end end

    local db = InitDB()
    if not IsInGroup() then
        wipe(calledOut)
        say("you are not in a group.")
        return
    end
    if not db.callout then
        say("the callout checkbox is off.")
        return
    end

    local channel = PickChannel()
    if channel == "SAY" or not ChannelAllowed(channel) then
        say("channel " .. channel .. " is switched off (or not a group channel).")
        return
    end

    local units = {}
    if IsInRaid() then
        for i = 1, GetNumGroupMembers() do units[#units + 1] = "raid" .. i end
    else
        for i = 1, GetNumSubgroupMembers() do units[#units + 1] = "party" .. i end
    end
    say("channel " .. channel .. ", looking at " .. #units .. " other member(s).")

    for _, unit in ipairs(units) do
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local guid, name = UnitGUID(unit), UnitName(unit)
            if not guid or not name or IsSecret(guid) or IsSecret(name) then
                say(unit .. ": no name/GUID available yet.")
            elseif calledOut[guid] then
                say(name .. ": already called out in this group.")
            else
                local reports = ns.FindReports(guid, name)
                say(name .. ": " .. #reports .. " matching report(s) in history.")
                if #reports > 0 then
                    calledOut[guid] = true
                    ns.LearnGuid(reports, guid)
                    local shownName = reports[1].name or name
                    local ok, err = pcall(Send, BuildCallout(shownName, reports[1], channel), channel)
                    if not ok then
                        Print("couldn't send callout (" .. tostring(err) .. ")")
                    elseif ns.AchEvent then
                        pcall(ns.AchEvent, "callout")
                    end
                end
            end
        else
            say(unit .. ": doesn't exist.")
        end
    end
end

local function ScheduleGroupCheck()
    if checkPending then return end
    checkPending = true
    C_Timer.After(1.5, function() CheckGroup(false) end) -- wait for the roster
end

-- /reportannouncer check: run the group check now
function ns.CheckGroupNow()
    wipe(calledOut)
    CheckGroup(true)
end

---------------------------------------------------------------------------
-- startup + slash commands
---------------------------------------------------------------------------
local tooltipHooked = false

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
frame:SetScript("OnEvent", function(_, event, addon)
    if event == "GROUP_ROSTER_UPDATE" then
        ScheduleGroupCheck()
        return
    end
    if event == "ADDON_LOADED" and addon ~= ADDON then
        TryHook()
        return
    end
    InitDB()
    local ok = TryHook()
    if not tooltipHooked then
        tooltipHooked = true
        local hookOk, err = pcall(HookTooltips)
        if not hookOk then Print("tooltip hook failed: " .. tostring(err)) end
    end
    if event == "PLAYER_LOGIN" then
        if ns.CreateMinimapButton then ns.CreateMinimapButton() end
        Print(ok and "loaded. Click the minimap button for your report history (/reportannouncer for options)."
                  or "loaded, but could not find the report dialog to hook.")
    end
end)

SLASH_REPORTANNOUNCER1 = "/reportannouncer"
SLASH_REPORTANNOUNCER2 = "/reportannounce"
SlashCmdList["REPORTANNOUNCER"] = function(arg)
    local db = InitDB()
    arg = strlower(strtrim(arg or ""))
    if arg == "test" then
        local ch = PickChannel()
        Print("sending a test message to " .. ch .. ".")
        Send(ns.RenderMessage("report", ns.SAMPLE_VARS()), ch)
    elseif arg == "options" or arg == "config" or arg == "template" then
        if ns.OpenOptions then ns.OpenOptions() end
    elseif arg == "history" or arg == "show" or arg == "list" then
        if ns.ToggleHistory then ns.ToggleHistory() end
    elseif arg == "stats" or arg == "statistics" then
        if ns.ShowTab then ns.ShowTab("stats") end
    elseif arg:match("^channel") then
        if ns.SetShareChannel then ns.SetShareChannel(arg:match("^channel%s*(.-)$")) end
    elseif arg == "export" or arg == "share" then
        if ns.ShowExport then ns.ShowExport() end
    elseif arg == "import" then
        if ns.ShowImport then ns.ShowImport() end
    elseif arg == "check" then
        ns.CheckGroupNow()
    elseif arg == "achievements" or arg == "ach" then
        if ns.ShowTab then ns.ShowTab("achievements") end
    elseif arg == "ach test" then
        if ns.AchTestToast then ns.AchTestToast() end
    elseif arg == "new" or arg == "whatsnew" then
        if ns.ShowWhatsNew then ns.ShowWhatsNew() end
    elseif arg == "chaos" then
        ns.SetChaos("report", not ns.IsChaos("report"))
        Print("chaos mode " .. (ns.IsChaos("report") and "on: every report uses a random preset." or "off."))
        if ns.RefreshMessages then ns.RefreshMessages() end
    elseif arg == "lfg" then
        if ns.LFGDebug then ns.LFGDebug() end
    elseif arg:match("^hello") then
        if ns.SayHello then ns.SayHello(arg:match("^hello%s*(.-)$")) end
    elseif arg == "show debug" then
        if ns.DebugCommand then ns.DebugCommand("copy") end
    elseif arg:match("^debug") then
        if ns.DebugCommand then ns.DebugCommand(arg:match("^debug%s*(.-)$")) end
    elseif arg == "minimap" then
        db.minimap.hide = not db.minimap.hide
        if ns.UpdateMinimapButton then ns.UpdateMinimapButton() end
        Print("minimap button " .. (db.minimap.hide and "hidden." or "shown."))
    else
        local a = db.announce
        local on = not (a.say or a.party or a.raid) -- all off: turn on, else turn off
        a.say, a.party, a.raid = on, on, on
        if ns.RefreshHistory then ns.RefreshHistory() end
        Print("chat announcing " .. (on and "enabled." or "disabled (history is still recorded)."))
    end
end
