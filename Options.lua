-- CraftProfit :: Options
-- Options > AddOns > CraftProfit, and /cf options as a window of its own.
--
-- The page is CraftProfit's own frame (a canvas category) with its own checkboxes and choice buttons. It used
-- to be built from Blizzard's standard setting rows (a vertical layout category). Those rows are shared by
-- every page of the Options window: after a row had shown a CraftProfit dropdown, the game counted it as
-- written by CraftProfit, and when the same row later showed the Social page's Discord option the game
-- blocked IsUserOAuthed() (0.5.15 report). Nothing here calls into Blizzard's own option rows or menus, and
-- /cf options opens CraftProfit's own window instead of steering the Options window from addon code.

local _, CP = ...
local Options = {}
CP.Options = Options

-- TSM price strings offered in the options; { price string, label }
Options.TSM_SALE = {
	{ "DBMarket", "Market value (DBMarket)" },
	{ "DBMinBuyout", "Lowest buyout (DBMinBuyout)" },
	{ "DBRecent", "Recent value (DBRecent)" },
	{ "DBHistorical", "Historical value (DBHistorical)" },
	{ "DBRegionMarketAvg", "Region market average (DBRegionMarketAvg)" },
	{ "DBRegionSaleAvg", "Region sale average (DBRegionSaleAvg)" },
}
Options.TSM_COST = {
	{ "min(DBMarket, VendorBuy)", "Market value, or vendor price if cheaper" },
	{ "min(DBMinBuyout, VendorBuy)", "Lowest buyout, or vendor price if cheaper" },
	{ "DBMarket", "Market value (DBMarket)" },
	{ "DBMinBuyout", "Lowest buyout (DBMinBuyout)" },
	{ "DBRecent", "Recent value (DBRecent)" },
	{ "DBHistorical", "Historical value (DBHistorical)" },
	{ "DBRegionMarketAvg", "Region market average (DBRegionMarketAvg)" },
}

-- calls a frame method only when the client has it
local function Call(obj, method, ...)
	if obj and type(obj[method]) == "function" then return pcall(obj[method], obj, ...) end
end

function Options:Set(key, value, onSet)
	CP.settings[key] = value
	CP.touched[key] = true
	if onSet then onSet(value) end
	CP:Fire("SETTINGS_CHANGED", key, value)
end

local function UsingTSM()
	local def = CP.Sources:Resolve()
	return def ~= nil and def.key == "tsm"
end

-- The page, top to bottom. choice: { value, label } list (a function when it depends on the client);
-- enabled: the control is greyed out while it returns false.
function Options:Spec()
	local spec = {}
	local function Add(t) spec[#spec + 1] = t end

	Add({ kind = "header", label = "Prices" })
	Add({ kind = "choice", key = "source", label = "Price source",
		tooltip = "Where CraftProfit reads auction prices from. Automatic picks the first installed source that has data.",
		choices = function()
			local list = { { "auto", "Automatic (Auctionator, TSM, then own scan)" } }
			for _, def in ipairs(CP.Sources.list) do
				list[#list + 1] = { def.key, def.name .. (def:IsAvailable() and "" or "  (not installed)") }
			end
			return list
		end })
	local tsm = CP.Sources:Get("tsm")
	if tsm and tsm:IsAvailable() then
		local function TSMChoices(fixed, key)
			return function()
				local list, current, listed = {}, CP.settings[key], false
				for _, c in ipairs(fixed) do
					list[#list + 1] = c
					if c[1] == current then listed = true end
				end
				-- a string set by hand in the saved settings stays selectable instead of being dropped
				if type(current) == "string" and current ~= "" and not listed then
					list[#list + 1] = { current, "Custom: " .. current }
				end
				return list
			end
		end
		Add({ kind = "choice", key = "tsmSale", label = "TSM sale price", choices = TSMChoices(Options.TSM_SALE, "tsmSale"), enabled = UsingTSM, indent = true,
			tooltip = "Which TSM price counts as the expected sale price of what you craft. Used only while TradeSkillMaster is the price source. DB prices need TSM auction data for your realm." })
		Add({ kind = "choice", key = "tsmCost", label = "TSM reagent cost", choices = TSMChoices(Options.TSM_COST, "tsmCost"), enabled = UsingTSM, indent = true,
			tooltip = "Which TSM price counts as the cost of each reagent. Used only while TradeSkillMaster is the price source. DB prices need TSM auction data for your realm." })
	end
	Add({ kind = "choice", key = "saleBasis", label = "Sale price basis (own scan)",
		tooltip = "Which price from your own scans counts as the expected sale price.",
		choices = { { "min", "Lowest current buyout" }, { "market", "Market value (depth, else median of recent scans)" } } })
	Add({ kind = "percent", key = "ahCut", label = "Auction House cut", min = 0, max = 15,
		tooltip = "Percentage the Auction House keeps from a sale. Retail uses 5%." })
	Add({ kind = "choice", key = "netBasis", label = "Profit when selling to",
		tooltip = "Which profit the recipe tags, the sort and the details panel lead with. The panel always shows the other one too.",
		choices = { { "ah", "Auction House (after the cut)" }, { "vendor", "Vendor (sell price, no scan needed)" } } })
	Add({ kind = "check", key = "craftIntermediates", label = "Craft reagents I can make",
		tooltip = "Price reagents you have a learned recipe for (e.g. Bolt of Woolen Cloth) at their own craft cost instead of the auction price. Open each profession once per session so its recipes are known." })
	Add({ kind = "check", key = "craftOnlyWhenCheaper", label = "Craft reagents only when cheaper", indent = true,
		tooltip = "With the option above: keep the buy price when buying the reagent is cheaper than crafting it. Turn off to always assume you craft it (skill-ups)." })
	Add({ kind = "check", key = "useVendorWhenCheaper", label = "Use vendor price when cheaper",
		tooltip = "Reagents sold by vendors (thread, vials, dye) cost the vendor price if it is lower than the auction price." })

	Add({ kind = "header", label = "Profession window" })
	Add({ kind = "check", key = "showRowTags", label = "Profit tags in the recipe list", tooltip = "Show a profit tag on every recipe row." })
	Add({ kind = "choice", key = "rowTag", label = "Recipe row tag shows", indent = true,
		tooltip = "Rows are narrow; the compact profit leaves the most room for recipe names. Full numbers are always in the details panel.",
		choices = { { "profit", "Net profit (e.g. +12.4g)" }, { "margin", "Margin (e.g. +27%)" }, { "both", "Profit and margin (less room for names)" } } })
	Add({ kind = "check", key = "sortByProfit", label = "Sort recipes by profit", onSet = function(v) CP.UI:SetSortByProfit(v) end,
		tooltip = "Within each category, list the most profitable recipes first." })
	Add({ kind = "check", key = "profitableOnly", label = "Only show profitable crafts", onSet = function(v) CP.UI:SetProfitableOnly(v) end,
		tooltip = "Show only recipes that make a profit: hides losses, break-even and unknown profit (missing prices)." })
	Add({ kind = "check", key = "showPanel", label = "Profit panel in recipe details",
		tooltip = "Show the profit breakdown (Auction House and vendor) for the selected recipe." })
	Add({ kind = "choice", key = "panelDock", label = "Profit panel when there is no room", indent = true,
		tooltip = "Recipes with a long description and many reagents leave no room for the profit panel inside the recipe details. It then opens in its own small window here. Right suits small screens. If the chosen side would leave the screen, the other one is used.",
		choices = { { "below", "Below the profession window" }, { "right", "Right of the profession window" } } })
	Add({ kind = "check", key = "showReagentPrices", label = "Reagent prices in recipe details", tooltip = "Show unit price and line total under each reagent." })
	Add({ kind = "check", key = "trainerTags", label = "Profit tags at profession trainers",
		tooltip = "Show each recipe's profit in the trainer window, so you can see which recipes are worth learning first. The tooltip adds the breakdown and how many crafts pay back the training cost." })

	Add({ kind = "header", label = "Auction House and tooltips" })
	Add({ kind = "check", key = "scanButton", label = "Scan button in the Auction House", tooltip = "Show the CraftProfit Scan button next to the money display in the Auction House." })
	Add({ kind = "check", key = "depthScan", label = "Depth scan after a full scan",
		tooltip = "After a full scan, read the listings of every reagent and output of your learned recipes, so one cheap listing cannot fake the market price. /cf depth runs it on its own." })
	Add({ kind = "check", key = "tooltip", label = "Price block in item tooltips", tooltip = "Add the auction price, its source and the scan age (or why there is no price) to every item tooltip." })

	Add({ kind = "header", label = "Other" })
	Add({ kind = "check", key = "versionNotice", label = "Tell me when a newer version is out", tooltip = "One chat line per session when a guild or group member runs a newer CraftProfit release." })
	Add({ kind = "check", key = "sendReports", label = "Send error reports to the author",
		tooltip = "When the game blocks an action and names CraftProfit, the record (what /cf blocked shows: time, function, version, what was on screen, the call stack) is kept and handed to the author in game when they are online. Copies of CraftProfit also carry each other's reports to the author. Nothing else is stored or sent. Off: no reports are made, carried or passed on." })
	Add({ kind = "check", key = "debug", label = "Debug output", tooltip = "Print diagnostic messages to chat." })
	return spec
end

local function Choices(item)
	local c = item.choices
	if type(c) == "function" then c = c() end
	return c or {}
end

-- the label of the current choice and its position in the list (1 when the stored value is not listed)
local function Current(item)
	local list, value = Choices(item), CP.settings[item.key]
	for i, c in ipairs(list) do
		if c[1] == value then return c[2], i, list end
	end
	return list[1] and list[1][2] or "", 1, list
end

local function ShowTip(owner, item)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine(item.label)
	if item.kind == "choice" then
		local _, at, list = Current(item)
		for i, c in ipairs(list) do
			if i == at then GameTooltip:AddLine("> " .. c[2], 1, 0.82, 0) else GameTooltip:AddLine("  " .. c[2], 0.8, 0.8, 0.8) end
		end
		GameTooltip:AddLine("Click: next  |  Right-click: previous", 0.5, 0.5, 0.5)
	end
	if item.tooltip then GameTooltip:AddLine(item.tooltip, 1, 1, 1, true) end
	GameTooltip:Show()
end

local ROW_H, LABEL_W, CONTROL_W = 28, 250, 300

-- Builds the controls into parent (a scroll child). Returns a function that brings them up to date.
function Options:Build(parent)
	local controls = {}
	local y = -8
	for _, item in ipairs(self:Spec()) do
		local x = item.indent and 28 or 12
		if item.kind == "header" then
			y = y - 6
			local h = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
			h:SetPoint("TOPLEFT", parent, "TOPLEFT", 12, y)
			h:SetText(item.label)
			y = y - 26
		elseif item.kind == "check" then
			local cb = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
			cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
			local label = cb.Text or cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			if not cb.Text then label:SetPoint("LEFT", cb, "RIGHT", 4, 0) end
			label:SetText(item.label)
			cb:SetScript("OnClick", function(self) Options:Set(item.key, self:GetChecked() and true or false, item.onSet) end)
			cb:SetScript("OnEnter", function(self) ShowTip(self, item) end)
			cb:SetScript("OnLeave", GameTooltip_Hide)
			controls[#controls + 1] = { item = item, frame = cb, Update = function(c)
				c.frame:SetChecked(CP.settings[item.key] and true or false)
			end }
			y = y - ROW_H
		else
			local label = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
			label:SetPoint("TOPLEFT", parent, "TOPLEFT", x + 6, y - 6)
			label:SetWidth(LABEL_W - (x - 12))
			label:SetJustifyH("LEFT")
			label:SetText(item.label)
			if item.kind == "choice" then
				local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
				b:SetSize(CONTROL_W, 22)
				b:SetPoint("TOPLEFT", parent, "TOPLEFT", 12 + LABEL_W + 8, y - 2)
				Call(b, "RegisterForClicks", "LeftButtonUp", "RightButtonUp")
				b:SetScript("OnClick", function(self, button)
					local _, at, list = Current(item)
					if #list == 0 then return end
					local step = button == "RightButton" and -1 or 1
					local nextAt = (at - 1 + step) % #list + 1
					Options:Set(item.key, list[nextAt][1], item.onSet)
					ShowTip(self, item)
				end)
				b:SetScript("OnEnter", function(self) ShowTip(self, item) end)
				b:SetScript("OnLeave", GameTooltip_Hide)
				controls[#controls + 1] = { item = item, frame = b, label = label, Update = function(c)
					c.frame:SetText((Current(item)))
				end }
			else -- percent: stored as a fraction, shown as a whole percent with - and + buttons
				local minus = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
				minus:SetSize(26, 22)
				minus:SetPoint("TOPLEFT", parent, "TOPLEFT", 12 + LABEL_W + 8, y - 2)
				minus:SetText("-")
				local value = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
				value:SetPoint("LEFT", minus, "RIGHT", 8, 0)
				value:SetWidth(40)
				local plus = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
				plus:SetSize(26, 22)
				plus:SetPoint("LEFT", minus, "RIGHT", 56, 0)
				plus:SetText("+")
				local function Percent() return math.floor((CP.settings[item.key] or 0) * 100 + 0.5) end
				local function Step(d)
					local p = math.max(item.min, math.min(item.max, Percent() + d))
					Options:Set(item.key, p / 100)
				end
				minus:SetScript("OnClick", function() Step(-1) end)
				plus:SetScript("OnClick", function() Step(1) end)
				for _, b in ipairs({ minus, plus }) do
					b:SetScript("OnEnter", function(self) ShowTip(self, item) end)
					b:SetScript("OnLeave", GameTooltip_Hide)
				end
				controls[#controls + 1] = { item = item, frame = minus, plus = plus, value = value, Update = function(c)
					c.value:SetText(string.format("%d%%", Percent()))
				end }
			end
			y = y - ROW_H
		end
	end
	parent:SetHeight(-y + 8)
	return function()
		for _, c in ipairs(controls) do
			c:Update()
			local on = not c.item.enabled or c.item.enabled()
			c.frame:SetEnabled(on)
			if c.plus then c.plus:SetEnabled(on) end
			if c.label then c.label:SetTextColor(on and 1 or 0.5, on and 1 or 0.5, on and 1 or 0.5) end
		end
	end
end

-- A frame holding a scrollable copy of the controls. Refreshed whenever it is shown or a setting changes.
function Options:MakePage(frame, top)
	local scroll = CreateFrame("ScrollFrame", nil, frame, "UIPanelScrollFrameTemplate")
	scroll:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, top or -4)
	scroll:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -28, 6)
	local content = CreateFrame("Frame", nil, scroll)
	content:SetSize(12 + LABEL_W + 8 + CONTROL_W + 12, 400)
	Call(scroll, "SetScrollChild", content)
	local refresh = self:Build(content)
	frame:HookScript("OnShow", refresh)
	self.refreshers = self.refreshers or {}
	self.refreshers[#self.refreshers + 1] = function() if frame:IsShown() then refresh() end end
	refresh()
	return frame
end

function Options:Refresh()
	for _, r in ipairs(self.refreshers or {}) do r() end
end

function Options:Setup()
	if self.category then return end
	if not (Settings and Settings.RegisterCanvasLayoutCategory and Settings.RegisterAddOnCategory) then
		CP:Debug("Settings API not available; use /cf options")
		return
	end
	local ok, err = pcall(function()
		local page = CP:HideFromGamepad(CreateFrame("Frame", "CraftProfitOptionsPage"))
		page:Hide()
		local title = page:CreateFontString(nil, "OVERLAY", "GameFontHighlightHuge")
		title:SetPoint("TOPLEFT", page, "TOPLEFT", 12, -10)
		title:SetText("CraftProfit")
		self:MakePage(page, -40)
		page.name = "CraftProfit"
		local category = Settings.RegisterCanvasLayoutCategory(page, "CraftProfit")
		Settings.RegisterAddOnCategory(category)
		self.page, self.category = page, category
	end)
	if not ok then
		self.category = nil
		CP:Debug("options panel failed: %s", tostring(err))
	end
end

-- /cf options: CraftProfit's own window (the same controls as the page in Options > AddOns)
function Options:Open()
	if not self.window then
		local f
		for _, template in ipairs({ "BasicFrameTemplateWithInset", "ButtonFrameTemplate" }) do
			local ok, frame = pcall(CreateFrame, "Frame", "CraftProfitOptionsWindow", UIParent, template)
			if ok and frame then f = frame break end
		end
		f = f or CreateFrame("Frame", "CraftProfitOptionsWindow", UIParent)
		f:Hide() -- a new frame starts shown; the toggle below opens it
		CP:HideFromGamepad(f)
		f:SetSize(12 + LABEL_W + 8 + CONTROL_W + 12 + 36, 560)
		f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
		Call(f, "SetFrameStrata", "DIALOG")
		Call(f, "SetMovable", true)
		Call(f, "SetClampedToScreen", true)
		f:EnableMouse(true)
		Call(f, "RegisterForDrag", "LeftButton")
		f:SetScript("OnDragStart", function(self) Call(self, "StartMoving") end)
		f:SetScript("OnDragStop", function(self) Call(self, "StopMovingOrSizing") end)
		local title = f.TitleText or (f.TitleContainer and f.TitleContainer.TitleText)
		if title then title:SetText("CraftProfit options") end
		if not f.CloseButton then
			f.CloseButton = CreateFrame("Button", nil, f, "UIPanelCloseButton")
			f.CloseButton:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
		end
		self:MakePage(f, -28)
		self.window = f
	end
	self.window:SetShown(not self.window:IsShown())
end

CP:On("SETTINGS_CHANGED", function() Options:Refresh() end)
CP:RegisterEvent("PLAYER_LOGIN", function() Options:Setup() end)
