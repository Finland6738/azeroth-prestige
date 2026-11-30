-- BoostIndicator: the warning of the anti-boost rule (SPEC-08 §14.8, ui-style §5.9). Lua 5.1. The toast follows the
-- on-screen notice of Azeroth Accord (UI/Toast.lua, same owner, GPL-3.0, ADR 0013), much simpler; the rest is new.
--
-- While the player is BOOSTED (Domain/Boost.lua, BOOST_CHANGED) there is a mark on every surface of the interface: the
-- tag of the title bar (BoostIndicator.Tag), the dot of the minimap button and the sign before the broker's text
-- (UI/Minimap.lua). Each is an icon with words or a tooltip, never a colour alone. The tooltip says why and is read
-- again every second while it is open. Joining a group with a member 10 or more levels above shows one notice at the
-- bottom left for TOAST_SECONDS. Only unprotected frames; with the switch "ui" off nothing is made or subscribed
-- (ADR 0017): the rule itself keeps working and the History of M3.6 will list what it voided.
local _, ns = ...

local Indicator = {}
ns.BoostIndicator, ns.modules = Indicator, ns.modules or {}
ns.modules.BoostIndicator = Indicator

local L, Theme, Widgets, Assets, Motion = ns.L, ns.Theme, ns.Widgets, ns.Assets, ns.Motion
local ipairs, pcall, type = ipairs, pcall, type
local max = math.max

Indicator.TOAST_SECONDS = 10   -- longer than Accord's 6: the text is long (ui-style §5.9)
Indicator.TOAST_WIDTH = 360
Indicator.TOAST_X, Indicator.TOAST_Y = 24, 220
local TICK_TAG, TOAST_TAG = "ui.boost.tooltip", "ui.boost.toast"

local state = { started = false, boosted = false, trigger = nil }
local listeners = {}
local reread   -- redraws the open tooltip of an indicator, nil without one

-- Whether the player is BOOSTED as the interface last heard, and the trigger.
function Indicator.State() return state.boosted, state.trigger end

-- fn(boosted, trigger) runs after every change.
function Indicator.OnChange(fn) listeners[#listeners + 1] = fn end

-- The warning icon inside a text, in the notice's colour: the sign before the broker's text.
function Indicator.Sign(size)
	local r, g, b = Theme.Color("toast-accent")
	return Assets.IconText("warning", size or 14, true, r, g, b)
end

---------------------------------------------------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------------------------------------------------
local function levelText(level)
	if level == -1 then return L["BOOST_LEVEL_UNKNOWN"] end
	return tostring(level)
end

-- The reason in one sentence, from Boost:Reason(); "" while not BOOSTED.
function Indicator.ReasonText(reason)
	reason = reason or (ns.Boost and ns.Boost:Reason())
	if not reason then return "" end
	local name = reason.name or L["BOOST_SOMEONE"]
	if reason.trigger == "G" then
		if reason.helper and reason.level then
			return L["BOOST_GROUP"]:format(name, levelText(reason.helper), reason.level)
		end
		return L["BOOST_GROUP_UNKNOWN"]
	end
	if reason.helper then
		return L["BOOST_OUTSIDE"]:format(name, levelText(reason.helper), reason.remaining or 0)
	end
	return L["BOOST_OUTSIDE_UNKNOWN"]:format(reason.remaining or 0)
end

-- The lines of the indicator's tooltip.
function Indicator.TooltipLines()
	local text = Indicator.ReasonText()
	if text == "" then return {} end
	return { L["BOOST_TAG"], { text = text, token = "warn" } }
end

---------------------------------------------------------------------------------------------------------------------
-- A tooltip that is read again every second
---------------------------------------------------------------------------------------------------------------------
-- Shows content() next to `owner` and reads it again each second and at every change of the state, until HideTooltip,
-- the owner is hidden, nothing is left to say or another frame takes the tooltip.
function Indicator.ShowTooltip(owner, content, anchor)
	local Tooltip = Widgets.Tooltip
	Indicator.HideTooltip()
	if not Tooltip.Show(owner, content(), anchor) then return false end
	reread = function()
		if Tooltip.Owner() ~= owner or not Tooltip.IsShown() then
			reread = nil
			ns.Scheduler.CancelTag(TICK_TAG)
		elseif not owner:IsShown() or not Tooltip.Show(owner, content(), anchor) then
			Indicator.HideTooltip()
		end
	end
	ns.Scheduler.Every(1, function() if reread then reread() end end, TICK_TAG)
	return true
end

function Indicator.HideTooltip()
	reread = nil
	ns.Scheduler.CancelTag(TICK_TAG)
	Widgets.Tooltip.Hide()
end

---------------------------------------------------------------------------------------------------------------------
-- The marks
---------------------------------------------------------------------------------------------------------------------
-- The tag of a title bar: 24 high, the warning icon and "Boost active: ...", hidden while not BOOSTED.
function Indicator.Tag(parent)
	local tag = CreateFrame("Frame", nil, parent)
	tag:SetHeight(24)
	tag.fill = Theme.Slice(tag, "rr_fill_12", "toast-accent", "BACKGROUND", 0.16)
	tag.fill:SetAllPoints(tag)
	tag.ring = Theme.Slice(tag, "rr_ring_12", "toast-accent", "BORDER")
	tag.ring:SetAllPoints(tag)
	tag.icon = Widgets.Icon(tag, "warning", 16, "toast-accent", "OVERLAY")
	tag.icon:SetPoint("LEFT", tag, "LEFT", 8, 0)
	tag.label = Theme.NewText(tag, "label-medium", "text-1")
	tag.label:SetPoint("LEFT", tag.icon, "RIGHT", 6, 0)
	tag.label:SetText(L["BOOST_TAG"])
	tag:SetWidth(8 + 16 + 6 + tag.label:GetStringWidth() + 12)
	tag:EnableMouse(true)
	tag:SetScript("OnEnter", function(self) Indicator.ShowTooltip(self, Indicator.TooltipLines) end)
	tag:SetScript("OnLeave", function() Indicator.HideTooltip() end)
	tag:SetShown(state.boosted)
	return tag
end

-- The dot of the minimap button: a circle of 14 with the warning icon, bottom right. Made once per button.
function Indicator.Dot(button)
	if button.azpBoost then return button.azpBoost end
	local dot = CreateFrame("Frame", nil, button)
	dot:SetSize(14, 14)
	dot:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -1, 1)
	dot:SetFrameLevel((button:GetFrameLevel() or 1) + 3)   -- over the button's border
	dot.circle = dot:CreateTexture(nil, "ARTWORK")
	dot.circle:SetTexture(Assets.textures.circle.path)
	dot.circle:SetAllPoints(dot)
	Theme.Tint(dot.circle, "toast-accent")
	dot.icon = Widgets.Icon(dot, "warning", 10, "toast-on-accent", "OVERLAY")
	dot.icon:SetPoint("CENTER", dot, "CENTER", 0, 0)
	dot:SetShown(state.boosted)
	button.azpBoost = dot
	return dot
end

---------------------------------------------------------------------------------------------------------------------
-- The notice on joining a group
---------------------------------------------------------------------------------------------------------------------
local toast

local function buildToast()
	local f = CreateFrame("Button", "AzerothPrestigeBoostToast", UIParent)
	f:SetFrameStrata("HIGH")
	f:SetClampedToScreen(true)
	f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", Indicator.TOAST_X, Indicator.TOAST_Y)
	f:SetWidth(Indicator.TOAST_WIDTH)
	f.parts = Theme.Panel(f, { radius = "large", fill = "toast-surface", border = "toast-accent", shadow = true })
	f.circle = f:CreateTexture(nil, "ARTWORK")
	f.circle:SetTexture(Assets.textures.circle.path)
	f.circle:SetSize(32, 32)
	f.circle:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -16)
	Theme.Tint(f.circle, "toast-accent")
	f.icon = Widgets.Icon(f, "warning", 20, "toast-on-accent", "OVERLAY")
	f.icon:SetPoint("CENTER", f.circle, "CENTER", 0, 0)
	local width = Indicator.TOAST_WIDTH - 16 - 32 - 12 - 16
	local function line(token, font)
		local fs = Theme.NewText(f, font, token)
		fs:SetWidth(width)
		fs:SetWordWrap(true)
		fs:SetJustifyH("LEFT")
		return fs
	end
	f.title = line("toast-accent", "title-small")
	f.title:SetPoint("TOPLEFT", f, "TOPLEFT", 60, -16)
	f.title:SetText(L["BOOST_TAG"])
	f.reason = line("toast-text", "body-medium")
	f.reason:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 0, -8)
	f.advice = line("toast-text", "body-small")
	f.advice:SetPoint("TOPLEFT", f.reason, "BOTTOMLEFT", 0, -8)
	f.advice:SetText(L["BOOST_ADVICE"])
	f:RegisterForClicks("anyUp")
	f:SetScript("OnClick", function() Indicator.HideToast() end)
	f:Hide()
	return f
end

function Indicator.Toast() return toast end

function Indicator.HideToast()
	ns.Scheduler.CancelTag(TOAST_TAG)
	if toast then toast:Hide() end
end

-- Shows the notice with the reason of now; false while not BOOSTED by the group.
function Indicator.ShowToast()
	local reason = ns.Boost and ns.Boost:Reason()
	if not reason or reason.trigger ~= "G" then return false end
	toast = toast or buildToast()
	toast.reason:SetText(Indicator.ReasonText(reason))
	local height = 16 + toast.title:GetStringHeight() + 8 + toast.reason:GetStringHeight() + 8
		+ toast.advice:GetStringHeight() + 16
	toast:SetHeight(max(64, height))
	Motion.FadeIn(toast, Motion.SLOW)
	ns.Scheduler.Debounce(TOAST_TAG, Indicator.TOAST_SECONDS, function() Indicator.HideToast() end)
	return true
end

---------------------------------------------------------------------------------------------------------------------
-- The state
---------------------------------------------------------------------------------------------------------------------
local function update(boosted, trigger)
	boosted = boosted == true
	local joined = boosted and trigger == "G" and state.trigger ~= "G"
	state.boosted, state.trigger = boosted, boosted and trigger or nil
	if joined then Indicator.ShowToast()
	elseif state.trigger ~= "G" then Indicator.HideToast() end
	for _, fn in ipairs(listeners) do
		local ok, err = pcall(fn, state.boosted, state.trigger)
		if not ok and ns.Log then ns.Log.Error("BoostIndicator", "listener failed: %s", tostring(err):sub(1, 160)) end
	end
	if reread then reread() end   -- after the listeners: they hide the marks that ended
end

-- PLAYER_LOGIN, after Domain/Boost.lua: takes the state of now (its BOOST_CHANGED of the login is already gone).
function Indicator.Start()
	if state.started or not ns.Features.On("ui") then return false end
	state.started = true
	ns.Bus:On("BOOST_CHANGED", update)
	local boosted, trigger = ns.Boost:Now()
	if type(boosted) == "boolean" and boosted then update(boosted, trigger) end
	return true
end

ns.OnEnable(Indicator.Start)
