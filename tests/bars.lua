-- Run with Lua 5.1.4 from the repository root or extracted ZIP.
local events, timers, spells, measured = {}, {}, {}, {}
local inCombat = false
local captures = 0
local timingReads = 0
local secret = {}
local settings = {
    topStat = "amount", bottomStat = "manaPercent", spellFilter = "heals", visibility = "always",
    topSize = 12, bottomSize = 11, outline = "OUTLINE",
}
local maxMana = 2000
local totals = {
    [774] = {heal = 182.25, cost = 122, seconds = 15, isHeal = true},
    [403] = {damage = 1950, cost = 300, seconds = 2, isHeal = false},
    [100] = {damage = 0, cost = 0, isHeal = false},
}
local ns = {
    SpellData = {[403] = {allMana = true}},
    DirtyTalentRanks = function() end,
    GetSettings = function() return settings end,
    RefreshPlayerStats = function()
        assert(not inCombat, "never replace pre-combat player stats in lockdown")
        captures = captures + 1
    end,
    MaxMana = function() return maxMana end,
    Estimate = function(id, includeTiming)
        measured[id] = (measured[id] or 0) + 1
        if includeTiming then timingReads = timingReads + 1 end
        local spell = totals[id]
        if spell then
            return {heal = spell.heal, damage = spell.damage, isHeal = spell.isHeal, cost = spell.cost,
                seconds = includeTiming and spell.seconds or nil}
        end
    end,
}
function issecretvalue(value) return value == secret end
assert(loadfile("SpellStats/Libs/SomethingNeedDoing/Core.lua"))("SpellStats", ns)
function InCombatLockdown() return inCombat end
function GetActionInfo(slot)
    local info = spells[slot] or {}
    return info[1], info[2], info[3]
end
C_Spell = {GetOverrideSpell = function(id) return id == 775 and 774 or id end}

function ActionButton_UpdateRangeIndicator(button, checksRange)
    if button.HotKey.value == "*" then button.HotKey.shown = checksRange end
end

local function newButton(slot)
    local owner = {labels = {}}
    function owner:GetRect() return 0, 0, 45, 45 end
    function owner:CreateFontString()
        local text = {}
        function text:SetText(t) self.value = t end
        function text:ClearAllPoints() self.at = nil end
        function text:SetPoint(at, _, _, x, y)
            assert(not self.at, "realigning a line must remove its previous anchor")
            self.at, self.x, self.y = at, x, y
        end
        function text:SetJustifyH(side) self.justify = side end
        function text:GetStringWidth() return #self.value * self.size / 2 end
        function text:GetStringHeight() return self.size end
        function text:SetShadowColor() end
        function text:SetShadowOffset() end
        function text:SetTextColor(r, g, b) self.color = {r, g, b} end
        table.insert(self.labels, text)
        return text
    end
    return {action = slot, visible = true, TextOverlayContainer = owner,
        IsVisible = function(self) return self.visible end}
end

local app = {log = {Warn = function(_, message) error(message) end}, fonts = {
    Apply = function(_, text, role, opts)
        assert(role == "body")
        text.size, text.flags = opts.size, opts.flags
        return true
    end,
}}
local scope = {
    After = function(_, _, key, cb) assert(not timers[key]); timers[key] = cb; return true end,
    Event = function(_, event, cb) events[event] = cb; return true end,
    HookScript = function(_, button, event, cb) button[event] = cb; return true end,
    PostHook = function(_, module, name, cb)
        local original = assert(module[name], name)
        module[name] = function(...)
            original(...)
            cb(...)
        end
        return true
    end,
}
local function frame()
    local batch = timers
    timers = {}
    for _, cb in pairs(batch) do cb() end
end

local function caption(value, justification, left, bottom, width, height)
    return {value = value, alpha = 1, shown = true, rectReads = 0,
        GetText = function(self) return self.value end,
        IsShown = function(self) return self.shown end,
        GetAlpha = function(self) return self.alpha end,
        GetRect = function(self)
            self.rectReads = self.rectReads + 1
            return left, bottom, width, height
        end,
        GetJustifyH = function() return justification end,
        GetStringWidth = function(self) return #self.value * 6 end,
    }
end
local primary, second = newButton(1), newButton(26)
second.Name = caption("Heal", "CENTER", 3, 2, 39, 10)
MainActionBar = {actionButtons = {primary}}
MultiBar7 = {actionButtons = {second}}
spells[1], spells[26] = {"spell", 775}, {"macro", 774, "spell"}
assert(loadfile("SpellStats/Bars.lua"))("SpellStats", ns)
ns.StartBars(app, scope)
events.PLAYER_ENTERING_WORLD()
frame()
assert(captures == 1, "startup and world entry should coalesce")
local top, bottom = primary.TextOverlayContainer.labels[1], primary.TextOverlayContainer.labels[2]
local macroTop = second.TextOverlayContainer.labels[1]
assert(top.value == "182" and macroTop.value == "182" and bottom.value == "6.1%")
assert(top.at == "TOPLEFT" and bottom.at == "BOTTOMLEFT" and bottom.y == 2)
assert(second.TextOverlayContainer.labels[2].y == 12, "mana label clears the macro name")
assert(top.color[2] > top.color[1] and bottom.color[3] > bottom.color[2])
assert(measured[774] == 1, "duplicate spell and macro should share estimate")
assert(timingReads == 0, "default rows do not request cast timing")
assert(top.size == 12 and bottom.size == 11 and top.flags == "OUTLINE")

-- The same FontStrings move and repaint when settings change. Text on the
-- other side of a stock keybind's wide layout region stays at the top edge.
primary.HotKey = caption("R", "RIGHT", 4, 31, 38, 10)
events.UPDATE_BINDINGS()
frame()
assert(top.y == -2 and top.justify == "LEFT")
settings.topAlign, settings.bottomAlign = "RIGHT", "CENTER"
ns.RefreshBars()
frame()
assert(top.at == "TOPRIGHT" and top.x == -2 and top.y == -14 and top.justify == "RIGHT")
assert(bottom.at == "BOTTOM" and bottom.x == 0 and bottom.y == 2 and bottom.justify == "CENTER")
local overlay = primary.TextOverlayContainer
local normalRect = overlay.GetRect
overlay.GetRect = function() end
events.UPDATE_BINDINGS()
frame()
assert(top.y == -14, "unavailable button geometry preserves the last safe inset")
overlay.GetRect = function() return 0, 0, 45, 50 end
events.UPDATE_BINDINGS()
frame()
assert(top.y == -19, "refresh remeasures the caption inset once geometry returns")
overlay.GetRect = normalRect
events.UPDATE_BINDINGS()
frame()
local preview = {button = newButton(0)}
preview.button.HotKey = primary.HotKey
ns.PaintButtonStats(preview, settings, totals[774], maxMana)
local sample = preview.button.TextOverlayContainer.labels
for i, live in ipairs({top, bottom}) do
    local line = sample[i]
    assert(line.value == live.value and line.at == live.at and line.x == live.x and line.y == live.y)
    assert(line.size == live.size and line.flags == live.flags and line.justify == live.justify)
    for c = 1, 3 do assert(line.color[c] == live.color[c]) end
end
local reads = primary.HotKey.rectReads
events.UPDATE_BINDINGS()
frame()
assert(primary.HotKey.rectReads == reads + 1, "both stat lines share one native caption measurement")

primary.HotKey.value = "*"
ActionButton_UpdateRangeIndicator(primary, false)
assert(top.y == -2, "hiding the range dot releases its corner")
ActionButton_UpdateRangeIndicator(primary, true)
assert(top.y == -14, "showing an unbound key's range dot repositions its stat")
reads = primary.HotKey.rectReads
ActionButton_UpdateRangeIndicator(primary, true)
assert(primary.HotKey.rectReads == reads and not next(timers), "a range color change needs no layout")

-- A gamepad binding replaces the old hotkey. The macro name intersects the
-- starting position, moving the top row down into the new binding underneath.
primary.HotKey = caption("K", "RIGHT", 4, 25, 38, 5)
primary.Name = caption("M", "RIGHT", 4, 34, 38, 8)
events.GAME_PAD_ACTIVE_CHANGED(true)
frame()
assert(top.y == -20, "clear both stacked captions regardless of measurement order")
primary.Name = nil
primary.HotKey.alpha = 0
events.UPDATE_BINDINGS()
frame()
assert(top.y == -2, "a hidden Ellesmere keybind reserves no space")
primary.HotKey.alpha, primary.HotKey.value = 1, secret
events.UPDATE_BINDINGS()
frame()
assert(top.y == -2, "unreadable hotkey text must not be measured")
primary.HotKey = nil
primary.Count = caption("3", "RIGHT", 25, 3, 18, 11)
settings.topAlign, settings.bottomAlign = "CENTER", "RIGHT"
ns.RefreshBars()
frame()
assert(top.at == "TOP" and top.x == 0 and top.justify == "CENTER")
assert(bottom.at == "BOTTOMRIGHT" and bottom.x == -2 and bottom.y == 14 and bottom.justify == "RIGHT")
primary.HotKey = caption("R", "RIGHT", 4, 31, 38, 10)
settings.topAlign = "RIGHT"
ns.RefreshBars()
frame()
assert(45 + top.y - top.size >= bottom.y + bottom.size, "two right-aligned stats stay readable between native captions")
primary.HotKey = nil
settings.topSize, settings.bottomSize, settings.outline = 20, 8, "THICKOUTLINE"
settings.topStat, settings.bottomStat = "perMana", "none"
ns.PaintButtonStats(preview, settings, totals[774], maxMana)
assert(sample[1].value == "1.49" and sample[1].size == 20 and sample[1].flags == "THICKOUTLINE")
assert(sample[2].value == "" and #sample == 2)
settings.topAlign, settings.bottomAlign = "LEFT", "LEFT"
settings.topSize, settings.bottomSize, settings.outline = 12, 11, "OUTLINE"
settings.topStat, settings.bottomStat = "perSecond", "perMana"
primary.Count = nil
ns.RefreshBars()
frame()
assert(timingReads == 1 and top.value == "12.15" and bottom.value == "1.49",
    "selecting a timed row updates an already cached heal once")
ns.PaintButtonStats(preview, settings, totals[774], maxMana)
for i, live in ipairs({top, bottom}) do
    assert(sample[i].value == live.value and sample[i].color[2] == live.color[2])
end

primary.action = 13
spells[13] = {"spell", 403}
events.ACTIONBAR_PAGE_CHANGED()
frame()
assert(top.value == "" and bottom.value == "", "heals-only removes old page text")
settings.spellFilter, settings.topStat, settings.bottomStat = "all", "amount", "perMana"
settings.topSize, settings.outline = 16, ""
ns.RefreshBars()
frame()
assert(top.value == "1950" and bottom.value == "6.5")
assert(top.size == 16 and top.flags == "" and macroTop.value == "182")

settings.topStat, settings.bottomStat = "perMana", "perSecond"
ns.RefreshBars()
frame()
assert(top.value == "6.5" and bottom.value == "975")
assert(macroTop.value == "1.49" and second.TextOverlayContainer.labels[2].value == "12.15")
assert(top.color[1] > top.color[2] and bottom.color[1] > bottom.color[2] and macroTop.color[2] > macroTop.color[1])
totals[403].seconds = 1.5
events.UNIT_SPELL_HASTE("target")
assert(next(timers) == nil)
events.UNIT_SPELL_HASTE("player")
frame()
assert(bottom.value == "1300", "refresh the rate when the player's cast time changes")
settings.topStat, settings.bottomStat = "perSecond", "amount"
ns.RefreshBars()
frame()
assert(top.value == "1300" and bottom.value == "1950")

local hybrid = {heal = 20, damage = 400, cost = 4, seconds = 2}
ns.PaintButtonStats(preview, settings, hybrid, maxMana)
assert(sample[1].value == "10" and sample[2].value == "20")
settings.topStat, settings.bottomStat = "perMana", "perSecond"
ns.PaintButtonStats(preview, settings, hybrid, maxMana)
assert(sample[1].value == "5" and sample[2].value == "10" and sample[1].color[2] > sample[1].color[1])
hybrid.heal = 0
ns.PaintButtonStats(preview, settings, hybrid, maxMana)
assert(sample[1].value == "0" and sample[2].value == "0", "a zero heal still takes precedence on hybrids")
hybrid.cost, hybrid.seconds = nil, nil
ns.PaintButtonStats(preview, settings, hybrid, maxMana)
assert(sample[1].value == "" and sample[2].value == "")
for _, invalid in ipairs({0, -1, math.huge, 0/0, secret}) do
    hybrid.cost, hybrid.seconds = invalid, invalid
    ns.PaintButtonStats(preview, settings, hybrid, maxMana)
    assert(sample[1].value == "" and sample[2].value == "")
end
settings.topStat, settings.bottomStat = "amount", "perMana"
settings.visibility = "combat"
ns.RefreshBars()
frame()
assert(top.value == "")
inCombat = true
events.PLAYER_REGEN_DISABLED()
frame()
assert(top.value == "1950")
spells[26] = {"macro", 403, "spell"}
events.MODIFIER_STATE_CHANGED()
frame()
assert(macroTop.value == "1950")
spells[26] = {"macro", 403, "item"}
events.PLAYER_TARGET_CHANGED()
frame()
assert(macroTop.value == "", "numeric macro item ID is not a spell")

settings.topStat, settings.bottomStat = "perMana", "manaPercent"
spells[13] = {"spell", 774}
events.ACTIONBAR_SLOT_CHANGED(13)
frame()
assert(top.value == "1.49" and bottom.value == "6.1%")
maxMana = 1000
events.UNIT_MAXPOWER("player")
events.UNIT_AURA("player")
frame()
assert(bottom.value == "12.2%")
spells[13] = {"spell", 100}
settings.topStat = "perMana"
events.ACTIONBAR_SLOT_CHANGED(13)
frame()
assert(top.value == "" and bottom.value == "0%", "free cast must hide efficiency")

spells[13] = {"spell", 403}
totals[403].cost = 100
events.SPELL_TEXT_UPDATE(403)
events.ACTIONBAR_UPDATE_STATE()
frame()
assert(top.value == "19.5")
local previousHeals = measured[774]
totals[403].cost = 200
events.UNIT_POWER_UPDATE("target", "MANA")
assert(next(timers) == nil)
events.UNIT_POWER_UPDATE("player", "MANA")
frame()
assert(top.value == "9.75" and measured[774] == previousHeals)
totals[403].cost = 100
totals[403].damage = nil
events.ENCOUNTER_START()
frame()
assert(top.value == "")
totals[403].damage = 123
events.ENCOUNTER_END()
frame()
assert(top.value == "1.23", "after encounter, retry unavailable values")
settings.visibility, settings.topStat, settings.bottomStat = "peace", "amount", "none"
ns.RefreshBars()
frame()
assert(top.value == "")
inCombat = false
events.PLAYER_REGEN_ENABLED()
frame()
assert(top.value == "123" and bottom.value == "")
settings.topStat = "none"
ns.RefreshBars()
frame()
assert(top.value == "" and bottom.value == "")
settings.topStat = "manaCost"
primary.visible = false
ns.RefreshBars()
frame()
primary.visible = true
primary:OnShow()
frame()
assert(top.value == "100")
spells[13] = {"spell", secret}
events.ACTIONBAR_SLOT_CHANGED(13)
frame()
assert(top.value == "", "restricted spell ID clears old text")
assert(#primary.TextOverlayContainer.labels == 2 and #second.TextOverlayContainer.labels == 2)
assert(next(timers) == nil, "idle bars have no scheduled work")

-- EllesmereUIActionBars creates its own named buttons and retires the stock
-- bars. The suffix identifies the original slot. Its secure paging driver
-- writes the currently displayed slot into the button's "action" attribute.
local function ellesmereButton(currentSlot)
    local button = newButton(26) -- stale Blizzard mixin state after a page change
    button.currentSlot = currentSlot
    function button:GetAttribute(key)
        if key == "action" then return self.currentSlot end
    end
    return button
end
primary.visible, second.visible = false, false
settings.topStat, settings.bottomStat = "amount", "manaPercent"
settings.spellFilter, settings.visibility = "heals", "always"
maxMana = 2000
spells[1], spells[109] = {"spell", 403}, {"spell", 774}
EABButton1 = ellesmereButton(109)
EABButton109 = ellesmereButton(109)
local eabModule = {
    BuildBarButtons = function()
        EABButton180 = ellesmereButton(109)
    end,
}
EllesmereUI = {_ModuleNS = {EllesmereUIActionBars = eabModule}}
events.ADDON_LOADED("EllesmereUIActionBars")
frame()
local eabLines = EABButton1.TextOverlayContainer.labels
local customLines = EABButton109.TextOverlayContainer.labels
assert(eabLines[1] and eabLines[1].value == "182" and eabLines[2].value == "6.1%",
    "default heal and mana rows must appear on the visible Ellesmere button")
assert(customLines[1] and customLines[1].value == "182", "custom Ellesmere Bar10 also gets labels")
events.PLAYER_ENTERING_WORLD()
frame()

-- A custom modifier page can change the secure attribute in combat without
-- a native ACTIONBAR_PAGE_CHANGED. The original static bar remains on 109.
inCombat = true
EABButton1.currentSlot = 1
EABButton1:OnAttributeChanged("action", 1)
frame()
assert(eabLines[1].value == "" and eabLines[2].value == "",
    "heals-only clears both rows after Ellesmere pages to a damaging spell")
assert(customLines[1].value == "182")
EABButton1.currentSlot = 109
EABButton1:OnAttributeChanged("action", 109)
frame()
assert(eabLines[1].value == "182" and eabLines[2].value == "6.1%")
inCombat = false
eabModule.BuildBarButtons()
frame() -- coalesced provider discovery
frame() -- paint the discovered buttons
local lateLines = EABButton180.TextOverlayContainer.labels
assert(lateLines[1] and lateLines[1].value == "182" and lateLines[2].value == "6.1%",
    "opening a previously unbuilt Ellesmere bar after login must discover its buttons")
local override
C_Spell.GetOverrideSpell = function() return override end
events.ACTIONBAR_SLOT_CHANGED(109)
frame()
assert(eabLines[1].value == "182", "a missing override must preserve the original spell ID")
override = 0
events.ACTIONBAR_SLOT_CHANGED(109)
frame()
assert(eabLines[1].value == "182", "zero is not a usable override spell ID")
override = secret
events.ACTIONBAR_SLOT_CHANGED(109)
frame()
assert(eabLines[1].value == "" and eabLines[2].value == "",
    "clear restricted override results instead of displaying a possibly unrelated spell")

-- Some macro slots expose the macro index and omit the subtype. Resolve the
-- index only when its name matches the slot's label and it is a spell macro.
C_Spell.GetOverrideSpell = function(id) return id end
local macroName, actionName, macroItem = "Quick heal", "Quick heal", nil
C_ActionBar = {GetActionText = function(slot) if slot == 109 then return actionName end end}
function GetMacroInfo(index) if index == 7 then return macroName end end
function GetMacroSpell(index) if index == 7 then return 774 end end
function GetMacroItem(index) if index == 7 then return macroItem end end
spells[109] = {"macro", 7}
events.ACTIONBAR_SLOT_CHANGED(109)
frame()
assert(eabLines[1].value == "182", "resolve the active spell of a matching index-only macro")
macroItem = "Healing Potion"
events.UPDATE_MACROS()
frame()
assert(eabLines[1].value == "", "an item macro cannot be interpreted as a heal")
macroItem, actionName = nil, "Different macro"
events.UPDATE_MACROS()
frame()
assert(eabLines[1].value == "", "a macro index from a different slot cannot supply this spell")
actionName = secret
events.UPDATE_MACROS()
frame()
assert(eabLines[1].value == "", "restricted macro identity leaves the rows empty")
assert(#eabLines == 2 and #customLines == 2, "repeated displays must reuse the two labels")
assert(next(timers) == nil, "Ellesmere bars should also be idle after rendering")

-- Exercise the real rank model for a priest whose action bars only display
-- SpellStats in combat. Renew first appears on a different page mid-pull.
assert(loadfile("SpellStats/SpellData.lua"))("SpellStats", ns)
Enum = {PowerType = {Mana = 0}}
local healing, charge = 100, 200
function UnitLevel() return inCombat and secret or 20 end
function GetSpellBonusHealing() return inCombat and secret or healing end
function GetSpellBonusDamage() return 0 end
function UnitAttackPower() return 0, 0, 0 end
function UnitRangedAttackPower() return 0, 0, 0 end
function UnitStat() return 40, 40 end
function UnitHealthMax() return 800 end
function UnitPowerMax() return 1000 end
C_SpellBook = {IsSpellKnown = function() return false end}
C_Spell.GetSpellPowerCost = function() return {{type = 0, cost = charge}} end
assert(loadfile("SpellStats/Model.lua"))("SpellStats", ns)
local captureStats = ns.RefreshPlayerStats
ns.RefreshPlayerStats = function()
    assert(not inCombat)
    captures = captures + 1
    captureStats()
end
settings.visibility = "combat"
spells[109], spells[119] = {"spell", 2061}, {"spell", 139}
events.PLAYER_ENTERING_WORLD()
frame()
local before = captures
healing = 250
events.UNIT_AURA("player")
events.PLAYER_EQUIPMENT_CHANGED()
frame()
assert(captures == before + 1 and eabLines[1].value == "", "capture changed gear even while rows are hidden")
inCombat = true
events.PLAYER_REGEN_DISABLED()
events.PLAYER_TARGET_CHANGED()
frame()
assert(eabLines[1].value == "301" and eabLines[2].value == "20%", "Flash Heal uses the pre-pull bonus")
EABButton1.currentSlot, charge = 119, 50
EABButton1:OnAttributeChanged("action", 119)
events.UNIT_AURA("player")
frame()
assert(eabLines[1].value == "295" and eabLines[2].value == "5%", "unseen Renew uses pre-pull power and its current mana cost")
assert(captures == before + 1)
inCombat, healing, settings.visibility = false, 0, "always"
events.PLAYER_REGEN_ENABLED()
frame()
assert(captures == before + 2 and eabLines[1].value == "45", "combat exit refreshes player stats, including zero")

-- At level 20, Power Word: Shield rank 1 absorbs 48 before bonuses, costs
-- 45 mana, and is applied on the 1.5-second global cooldown.
local activeConfig, shieldRank = 1, 0
C_ClassTalents = {GetActiveConfigID = function() return activeConfig end}
C_Traits = {
    ConfigHasStagedChanges = function() return false end,
    GetNodeInfo = function(config, node)
        assert(config == activeConfig)
        if node ~= 105846 then return end
        return {activeRank = shieldRank, activeEntry = {entryID = 130575}}
    end,
    GetEntryInfo = function(config, entry)
        assert(config == activeConfig and entry == 130575)
        return {definitionID = 135376}
    end,
}
primary.action, primary.visible = 119, true
spells[119], charge = {"spell", 17}, 45
events.ACTIONBAR_SLOT_CHANGED(119)
frame()
for _, lines in ipairs({primary.TextOverlayContainer.labels, eabLines}) do
    assert(lines[1].value == "48" and lines[2].value == "4.5%", "the default heals filter includes shields on either bar")
    assert(lines[1].color[2] > lines[1].color[1] and lines[2].color[3] > lines[2].color[2])
end
shieldRank = 3
events.TRAIT_CONFIG_UPDATED(activeConfig)
frame()
assert(eabLines[1].value == "58" and top.value == "58" and bottom.value == "4.5%",
    "committing Improved Power Word: Shield updates the already visible spell")
for _, event in ipairs({"ACTIVE_COMBAT_CONFIG_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED"}) do
    local previous = activeConfig
    inCombat, activeConfig = true, secret
    events.PLAYER_REGEN_DISABLED()
    frame()
    assert(top.value == "58", "the same loadout keeps its last committed shield bonus in combat")
    events[event](secret)
    frame()
    assert(top.value == "48", "an unreadable new loadout cannot borrow its predecessor's shield bonus")
    inCombat, activeConfig = false, previous + 1
    events.PLAYER_REGEN_ENABLED()
    frame()
    assert(top.value == "58", "readable committed ranks repopulate the new loadout")
end
activeConfig, shieldRank = 2, 0
events.ACTIVE_COMBAT_CONFIG_CHANGED(activeConfig)
frame()
assert(eabLines[1].value == "48" and top.value == "48", "switching to an untalented loadout restores the base shield")
settings.spellFilter, settings.topStat, settings.bottomStat = "all", "perSecond", "perMana"
ns.RefreshBars()
frame()
assert(eabLines[1].value == "32" and eabLines[2].value == "1.07", "shield rates use applied capacity")
settings.spellFilter, settings.topStat, settings.bottomStat = "heals", "perMana", "perSecond"
inCombat = true
events.PLAYER_REGEN_DISABLED()
frame()
assert(eabLines[1].value == "1.07" and eabLines[2].value == "32", "either row can show shield efficiency in combat")
assert(eabLines[1].color[2] > eabLines[1].color[1] and eabLines[2].color[2] > eabLines[2].color[1])

-- Mana Shield charges extra mana as it absorbs damage. The cast cost is
-- known, even though its final efficiency cannot be shown in advance.
spells[119], charge = {"spell", 1463}, 40
events.ACTIONBAR_SLOT_CHANGED(119)
frame()
assert(eabLines[1].value == "" and eabLines[2].value == "80", "conditional mana only suppresses the per-mana row")
settings.topStat, settings.bottomStat = "manaPercent", "amount"
ns.RefreshBars()
frame()
assert(eabLines[1].value == "4%" and eabLines[2].value == "120")
settings.topStat, settings.bottomStat = "manaCost", "perMana"
ns.RefreshBars()
frame()
assert(eabLines[1].value == "40" and eabLines[2].value == "")

-- Page the native and replacement bars together. Prayer of Mending heals
-- once per trigger, with no predictable duration for a per-second figure.
settings.spellFilter, settings.topStat, settings.bottomStat = "heals", "amount", "perSecond"
spells[120] = {"spell", 401859}
primary.action, EABButton1.currentSlot = 120, 120
events.ACTIONBAR_PAGE_CHANGED()
EABButton1:OnAttributeChanged("action", 120)
frame()
for _, lines in ipairs({primary.TextOverlayContainer.labels, eabLines}) do
    assert(lines[1].value == "172" and lines[2].value == "", "one Prayer of Mending activation appears in Heals only")
end

-- A restricted UNIT_AURA can hide the unit token too. Re-read the active
-- proc so a lost Missile Barrage never leaves a doubled rate on either bar.
local missileBarrage = {spellId = 400589}
C_Secrets = {ShouldSpellAuraBeSecret = function() return false end}
C_UnitAuras = {GetPlayerAuraBySpellID = function(id) assert(id == 400589); return missileBarrage end}
settings.spellFilter = "all"
spells[119] = {"spell", 5143}
primary.action, EABButton1.currentSlot = 119, 119
events.ACTIONBAR_PAGE_CHANGED()
EABButton1:OnAttributeChanged("action", 119)
frame()
assert(bottom.value == "49.6" and eabLines[2].value == "49.6")
missileBarrage = nil
events.UNIT_AURA("party1")
assert(not next(timers), "a readable unrelated aura needs no bar update")
events.UNIT_AURA(secret)
frame()
assert(bottom.value == "24.8" and eabLines[2].value == "24.8")

-- The reported X slot really holds SW:Death rank 2, not an old rank. Model
-- a 420 unmodified median at level 43; 5/5 Darkness, active Shadowform and
-- 1/5 Twin Disciplines bring it to 513 (the reported 499-527 midpoint).
inCombat = false
local priestLevel, shadowPower = 43, (420 - 370 - 3 * 1.9) / .429
function UnitLevel() return priestLevel end
function GetSpellBonusDamage() return shadowPower end
local darkness, twin, shadowform, stagedTalents = 5, 1, true, false
local auraRestricted, auraReads = false, 0
C_Secrets.ShouldSpellAuraBeSecret = function(id) assert(id == 15473); return auraRestricted end
C_UnitAuras.GetPlayerAuraBySpellID = function(id)
    assert(id == 15473 and not auraRestricted, "never query a restricted Shadowform aura")
    auraReads = auraReads + 1
    return shadowform and {spellId = 15473} or nil
end
C_Traits.ConfigHasStagedChanges = function() return stagedTalents end
C_Traits.GetNodeInfo = function(_, node)
    local rank = node == 105818 and darkness or node == 105849 and twin or 0
    return {activeRank = rank, activeEntry = {entryID = node}}
end
C_Traits.GetEntryInfo = function(_, entry)
    return {definitionID = entry == 105849 and 135379 or 987654}
end
C_Traits.GetDefinitionInfo = function(id)
    assert(id == 987654)
    return {spellID = 15259}
end
C_Spell.GetSpellInfo = function() return {castTime = 0} end
charge = 102
settings.topStat, settings.bottomStat = "amount", "perMana"
spells[119], spells[120] = {"spell", 1309633, "spell"}, {"spell", 1309595, "spell"}
primary.action, EABButton1.currentSlot, EABButton109.currentSlot = 119, 119, 120
events.SPELLS_CHANGED()
frame()
assert(top.value == "513" and bottom.value == "5.03" and eabLines[1].value == "513" and eabLines[2].value == "5.03",
    "rank 2 amount and DPM include Darkness, active Shadowform and Twin Disciplines")
assert(customLines[1].value == "424", "an explicit rank 1 slot keeps its own lower magnitude")

-- Only committed talent changes affect the visible numbers. Each legacy
-- and modern event must invalidate the old magnitude, not just repaint it.
stagedTalents, twin = true, 5
events.TRAIT_CONFIG_UPDATED(activeConfig)
frame()
assert(top.value == "513", "staged talent edits preserve committed ranks")
stagedTalents = false
for _, event in ipairs({"PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED"}) do
    twin = twin == 5 and 0 or 5
    events[event](activeConfig)
    frame()
    assert(top.value == (twin == 5 and "534" or "508"), event .. " refreshes instant damage talents")
end
darkness, twin = 0, 0
events.PLAYER_TALENT_UPDATE()
frame()
assert(top.value == "462", "removing Darkness does not retain its cached bonus")
shadowform = false
events.UPDATE_SHAPESHIFT_FORM()
frame()
assert(top.value == "420" and bottom.value == "4.12", "leaving Shadowform removes its multiplier")
shadowform = true
events.UNIT_AURA("player")
frame()
assert(top.value == "462")
local readableAuraReads = auraReads
auraRestricted = true
events.UNIT_AURA(secret)
frame()
assert(top.value == "" and bottom.value == "" and auraReads == readableAuraReads,
    "unreadable aura state clears damage instead of keeping the previous form")
auraRestricted, shadowform = false, false
events.UNIT_AURA("player")
frame()
assert(top.value == "420", "readable aura state recovers without a reload")

-- Learning a new rank leaves an intentional lower-rank slot alone. The
-- native action ID is the authority; SpellStats must never promote by name.
priestLevel = 48
spells[119] = {"spell", 1309635, "spell"}
events.LEARNED_SPELL_IN_SKILL_LINE(1309635, 1, false)
frame()
assert(top.value == "447" and eabLines[1].value == "447" and customLines[1].value == "347",
    "learning rank 3 refreshes the action and preserves rank 1 on another slot")
spells[119] = {"spell", 1309633, "spell"}
events.ACTIONBAR_SLOT_CHANGED(119)
frame()
assert(top.value == "424", "replacing the slot with rank 2 restores its exact ID")
charge = 51
events.ACTIONBAR_SLOT_CHANGED(0)
frame()
assert(bottom.value == "8.31", "rebinding the same rank re-reads its cost instead of reusing a stale estimate")
charge = 102
spells[119] = {"macro", 1309633, "spell"}
events.UPDATE_MACROS()
frame()
assert(top.value == "424" and bottom.value == "4.15", "resolved macros use the same rank and refreshed cost")
spells[119] = {"item", 1309633}
events.ACTIONBAR_SLOT_CHANGED(119)
frame()
assert(top.value == "" and bottom.value == "", "a replacement item cannot retain spell stats")

-- Metadata may finish loading for an override that was not in the estimate
-- cache when the event fired. Queue resolution even for an uncached ID.
local available = false
spells[119] = {"spell", 1309633}
C_Spell.GetOverrideSpell = function(id) if id == 1309633 and not available then return secret end; return id end
events.ACTIONBAR_SLOT_CHANGED(119)
frame()
assert(top.value == "")
available = true
events.SPELL_DATA_LOAD_RESULT(1309633, true)
frame()
assert(top.value == "424", "an uncached action recovers on data readiness")
assert(#primary.TextOverlayContainer.labels == 2 and not next(timers), "rank changes reuse labels and leave no idle work")
print("Action button overlay checks passed.")
