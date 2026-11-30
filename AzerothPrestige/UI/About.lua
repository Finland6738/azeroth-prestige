-- About: the Info page of Settings (ui-style §5.7, SPEC-11 Q14): who made the addon, the family of addons it belongs
-- to, the repository and its issues as read-only copy boxes (the game cannot open a web page), and the licences
-- (ADR 0012; the badges and emblems are reserved artwork, the proposed answer to SPEC-11 Q36). NEBULA is not named
-- (Q14). Lua 5.1. Adapted from Azeroth Accord (UI/About.lua), same owner, GPL-3.0 (ADR 0013).
local _, ns = ...

local About = {}
ns.About, ns.modules = About, ns.modules or {}
ns.modules.About = About

local L, Widgets, Assets = ns.L, ns.Widgets, ns.Assets
local ipairs, max, min = ipairs, math.max, math.min

About.AUTHOR = "Finland"
About.FAMILY = "Azeroth Accord, Azeroth Unspoken, Finland Dragon Credit Points"   -- names only, no logos (Q14)
About.CODE_LICENSE = "GPL-3.0-or-later"
About.DOCS_LICENSE = "CC BY 4.0"
About.ART_TERMS = "LICENSE-CONTENT.md"
About.THIRD_PARTY = "docs/third-party.md"
About.LINKS = {
	{ id = "repo", label = L["ABOUT_LINK_REPO"], url = "https://github.com/Finland6738/azeroth-prestige" },
	{ id = "issues", label = L["ABOUT_LINK_ISSUES"], url = "https://github.com/Finland6738/azeroth-prestige/issues" },
}

local PAD, GAP, WIDTH = 24, 16, 520
local INNER = WIDTH - 2 * PAD
local LOGO = 128
About.WIDTH = WIDTH

local function version()
	local v = ns.addon:Version()
	if v == "dev" then return L["ABOUT_VERSION_DEV"] end
	return v
end

-- The lines of the page as text.
function About.Lines()
	return {
		title = L["ADDON_TITLE"],
		version = L["ABOUT_VERSION"]:format(version()),
		purpose = L["ABOUT_PURPOSE"],
		madeBy = L["ABOUT_MADE_BY"]:format(About.AUTHOR),
		family = L["ABOUT_FAMILY"]:format(About.FAMILY),
		code = L["ABOUT_LICENSE_CODE"]:format(About.CODE_LICENSE),
		docs = L["ABOUT_LICENSE_DOCS"]:format(About.DOCS_LICENSE),
		art = L["ABOUT_LICENSE_ART"]:format(About.ART_TERMS),
		fonts = L["ABOUT_FONTS"],
		icons = L["ABOUT_ICONS"],
		libraries = L["ABOUT_LIBRARIES"],
		third = L["ABOUT_THIRD"]:format(About.THIRD_PARTY),
		disclaimer = L["ABOUT_DISCLAIMER"],
	}
end

-- A card whose items stack from the top.
local function stackCard(page)
	local c = Widgets.Card(page, { width = WIDTH, height = 100 })
	c.items = {}
	function c:Add(region, gap)
		self.items[#self.items + 1] = { region = region, gap = gap or 8 }
		return region
	end
	function c:Layout()
		local y = PAD - 4
		for i, it in ipairs(self.items) do
			local r = it.region
			if i > 1 then y = y + it.gap end
			r:ClearAllPoints()
			r:SetPoint("TOPLEFT", self, "TOPLEFT", PAD, -y)
			local h
			if r.GetObjectType and r:GetObjectType() == "FontString" then h = r:GetStringHeight() else h = r:GetHeight() end
			y = y + (h or 0)
		end
		self:SetHeight(y + PAD - 4)
		return self:GetHeight()
	end
	return c
end

local function text(parent, font, token, str)
	local fs = Widgets.Text(parent, font, token, "LEFT")
	fs:SetWidth(INNER)
	fs:SetWordWrap(true)
	fs:SetText(str or "")
	return fs
end

-- A copy box: shows `url`, selects it on focus, and puts it back when the player types in it.
local function copyBox(parent, url)
	local box = Widgets.EditBox(parent, { width = INNER })
	box:SetText(url)
	box.edit:HookScript("OnTextChanged", function(self, user)
		if user and self:GetText() ~= url then self:SetText(url) self:HighlightText() end
	end)
	box.edit:HookScript("OnEditFocusGained", function(self) self:HighlightText() end)
	return box
end

-- Draws the page into `holder`; the parts are fields of holder.info.
function About.Build(holder)
	local t = About.Lines()
	local scroll = CreateFrame("ScrollFrame", nil, holder)
	scroll:SetPoint("TOP", holder, "TOP", 0, 0)
	scroll:SetPoint("BOTTOM", holder, "BOTTOM", 0, 0)
	scroll:SetWidth(WIDTH)
	local page = CreateFrame("Frame", nil, scroll)
	page:SetSize(WIDTH, 100)
	scroll:SetScrollChild(page)
	scroll:EnableMouseWheel(true)
	local info = { scroll = scroll, page = page, links = {}, labels = {}, cards = {} }
	holder.info = info
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local range = max(0, (info.height or 0) - (self:GetHeight() or 0))
		self:SetVerticalScroll(min(range, max(0, (self:GetVerticalScroll() or 0) - delta * 40)))
	end)

	-- 1. the addon: logo, name, version, what it does
	local c1 = stackCard(page)
	local head = CreateFrame("Frame", nil, c1)
	head:SetSize(INNER, LOGO)
	head.logo = head:CreateTexture(nil, "ARTWORK")
	head.logo:SetSize(LOGO, LOGO)
	head.logo:SetPoint("TOPLEFT", head, "TOPLEFT", 0, 0)
	head.logo:SetTexture(Assets.logos.logo_256.path)
	head.title = Widgets.Text(head, "DisplaySmall", "accent-text", "LEFT")
	head.title:SetPoint("TOPLEFT", head.logo, "TOPRIGHT", 16, -40)
	head.title:SetText(t.title)
	head.version = Widgets.Text(head, "body-small", "text-3", "LEFT")
	head.version:SetPoint("TOPLEFT", head.title, "BOTTOMLEFT", 0, -8)
	head.version:SetText(t.version)
	c1:Add(head, 0)
	info.logo, info.title, info.version = head.logo, head.title, head.version
	info.purpose = c1:Add(text(c1, "body-medium", "text-2", t.purpose), 16)

	-- 2. who made it
	local c2 = stackCard(page)
	info.creditsTitle = c2:Add(text(c2, "title-small", "text-1", L["ABOUT_CREDITS"]), 0)
	info.madeBy = c2:Add(text(c2, "body-medium", "text-1", t.madeBy), 12)
	info.family = c2:Add(text(c2, "body-medium", "text-2", t.family), 8)

	-- 3. the links, in copy boxes
	local c3 = stackCard(page)
	info.linksTitle = c3:Add(text(c3, "title-small", "text-1", L["ABOUT_LINKS"]), 0)
	info.linksHint = c3:Add(text(c3, "body-small", "text-3", L["ABOUT_LINKS_HINT"]), 4)
	for _, link in ipairs(About.LINKS) do
		info.labels[link.id] = c3:Add(text(c3, "body-small", "text-2", link.label), 14)
		info.links[link.id] = c3:Add(copyBox(c3, link.url), 4)
	end

	-- 4. the licences and the notices
	local c4 = stackCard(page)
	info.legalTitle = c4:Add(text(c4, "title-small", "text-1", L["ABOUT_LEGAL"]), 0)
	for _, key in ipairs({ "code", "docs", "art", "fonts", "icons", "libraries", "third" }) do
		info[key] = c4:Add(text(c4, "body-medium", "text-2", t[key]), 8)
	end
	info.disclaimer = c4:Add(text(c4, "body-small", "text-3", t.disclaimer), 12)

	local y = 0
	for i, c in ipairs({ c1, c2, c3, c4 }) do
		c:Layout()
		c:SetPoint("TOPLEFT", page, "TOPLEFT", 0, -y)
		y = y + c:GetHeight() + GAP
		info.cards[i] = c
	end
	info.height = y - GAP
	page:SetHeight(info.height)
	return info
end

ns.MainFrame.AddPage("settings", "about", { label = L["UI_PAGE_ABOUT"], order = 90, build = About.Build })
