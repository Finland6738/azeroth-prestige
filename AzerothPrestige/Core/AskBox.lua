-- AskBox: a plain window in which the player writes or pastes a text, or answers a question (SPEC-04 §10.9.10). Lua 5.1.
-- New in Azeroth Prestige.
--
--   AskBox.Open(view) -> true | false   shows it; false when the client has no such window. view =
--       title, note     the two lines above the text
--       text            what is in it, "" when nil
--       fixed           true: the text is to be read, and what the player types is undone
--       buttons         { { text, run }, ... }, two at most, from the left; run() at the click
--       lost            called once, when it is closed or taken by somebody else; not for who opens it again with the same one
--   AskBox.Say(note [, busy])           another note; busy: the first button waits
--   AskBox.Text()                       the text that is in it
--   AskBox.Close()
--   AskBox.Box()                        the frame, nil before the first one
--
-- It is the window of the copy box (Core/Diagnostics.lua), as plain as that one: the pages with the kit come with E.4. A text may be
-- very long, so nothing is done while it is pasted: it is read once, when somebody asks for it. What is in it is not saved.
local _, ns = ...
local AskBox = {}
ns.AskBox, ns.modules = AskBox, ns.modules or {}
ns.modules.AskBox = AskBox

local ipairs, pcall = ipairs, pcall

local BOTTOM, BUTTON_WIDTH, BUTTON_HEIGHT = 44, 130, 24
local box, view             -- view: what is shown, nil while it is closed

local function release()
	local fn = view and view.lost
	view = nil
	if fn then fn() end
end

local function newButton(frame, index)
	local UI = ns.Compat.UI
	local button = assert(UI.CreateFrame("Button", frame, "UIPanelButtonTemplate") or UI.CreateFrame("Button", frame))
	button:SetSize(BUTTON_WIDTH, BUTTON_HEIGHT)
	button:SetPoint("BOTTOMLEFT", 12 + (index - 1) * (BUTTON_WIDTH + 8), 12)
	button:SetScript("OnClick", function()
		local chosen = view and view.buttons[index]
		if chosen then chosen.run() end
	end)
	return button
end

local function build()
	local frame = ns.Diagnostics.PlainBox(BOTTOM)
	frame.buttons = { newButton(frame, 1), newButton(frame, 2) }
	frame.edit:SetScript("OnTextChanged", function(self, userInput)
		if userInput and view and view.fixed then self:SetText(view.text or "") end
	end)
	-- hidden with the whole interface (Alt+Z) it is still there, and so is its text
	frame:SetScript("OnHide", function(self)
		if self:IsShown() then return end
		release()
		self.edit:SetText("")
	end)
	return frame
end

local function open(new)
	box = box or build()
	if view and view.lost ~= new.lost then release() end
	view = new
	box.title:SetText(new.title)
	box.edit:SetText(new.text or "")
	for i, button in ipairs(box.buttons) do
		local chosen = new.buttons[i]
		button:SetShown(chosen ~= nil)
		if chosen then button:SetText(chosen.text) end
	end
	AskBox.Say(new.note)
	box:Show()
	box.edit:SetCursorPosition(0)
	box.edit:SetFocus()
end

function AskBox.Box() return box end

function AskBox.Open(new)
	local ok, why = pcall(open, new)
	if not ok then ns.Log.Warn("AskBox", "the window failed: %s", ns.Report:Clean(why)) end
	return ok
end

function AskBox.Say(note, busy)
	if not box then return end
	ns.Diagnostics.SetNote(box, note)
	box.buttons[1]:SetEnabled(not busy)
end

function AskBox.Text() return box and box.edit:GetText() or "" end

function AskBox.Close() if box then box:Hide() end end
