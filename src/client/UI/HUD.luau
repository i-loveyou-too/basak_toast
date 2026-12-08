--!nonstrict
-- 기본 HUD (GDD 18장): 보유 현금, 영업 상태, 주문 목록, 커서 상호작용 안내, 들고 있는 재료
-- 밀크 크림 배경 · 둥근 모서리 · 따뜻한 브라운 텍스트 · 화면을 가리지 않는 작은 크기

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalizationService = game:GetService("LocalizationService")
local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local Equipment = require(Shared.Config.Equipment)
local Channels = require(Shared.Config.OrderChannels)
local Shop = require(Shared.Config.Shop)
local Staff = require(Shared.Config.Staff)
local ShopLayout = require(Shared.Util.ShopLayout)
local Menu = require(Shared.Recipes.Menu)
local ItemVisuals = require(Shared.Visuals.ItemVisuals)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local drawMobileIcon = require(script.Parent.MobileIcons)
local CoachPanel = require(script.Parent.CoachPanel)
local CameraController = require(script.Parent.Parent.Controllers.CameraController)

local player = Players.LocalPlayer
local function locale() return player:GetAttribute("Language") or "ko" end

local HUD = {}
local MOBILE_HIT = 44

local FONT = Enum.Font.FredokaOne
local refs = {}
local orders = {}

local function T(key, args)
	return Localize.get(locale(), key, args)
end

local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius or UDim.new(0, 14)
	c.Parent = parent
	return c
end

local function stroke(parent, transparency)
	local s = Instance.new("UIStroke")
	s.Color = Palette.ToastBrown
	s.Thickness = 1.5
	s.Transparency = transparency or 0.55
	s.Parent = parent
	return s
end

local function pad(parent, x, y)
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, x)
	p.PaddingRight = UDim.new(0, x)
	p.PaddingTop = UDim.new(0, y)
	p.PaddingBottom = UDim.new(0, y)
	p.Parent = parent
end

local function pill(name, parent)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = Palette.CreamLight
	f.BackgroundTransparency = 0.05
	f.AutomaticSize = Enum.AutomaticSize.X
	f.Size = UDim2.fromOffset(0, 40)
	f.Parent = parent
	corner(f, UDim.new(1, 0))
	stroke(f)
	pad(f, 16, 0)
	return f
end

local function label(parent, text, size, color)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = FONT
	l.Text = text or ""
	l.TextSize = size or 20
	l.TextColor3 = color or Palette.ToastBrown
	l.AutomaticSize = Enum.AutomaticSize.XY
	l.Size = UDim2.fromOffset(0, 0)
	l.Parent = parent
	return l
end

local function mountProgression(safe, book, settingsPanel)
	local function button(parent, name, color)
		local b = Instance.new("TextButton")
		b.Name = name
		b.Size = UDim2.fromOffset(132, 44)
		b.BackgroundColor3 = color
		b.TextColor3 = Palette.ToastBrown
		b.TextSize = 15
		b.Font = FONT
		b.Parent = parent
		corner(b)
		stroke(b, 0.7)
		return b
	end

	local shop = button(safe, "EquipmentShop", Palette.CreamLight)
	shop.AnchorPoint = Vector2.new(1, 0)
	shop.Visible = false
	local venue = button(safe, "VenueManagement", Palette.CreamLight)
	venue.AnchorPoint = Vector2.new(1, 0)
	venue.Visible = false
	refs.shopButton, refs.venueButton = shop, venue
	local shopRemote = Net.get("Shop")
	local staffRemote = Net.get("Staff")

	local shade = Instance.new("Frame")
	shade.Name = "Progression"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Palette.ToastBrown
	shade.BackgroundTransparency = 0.4
	shade.Active = true
	shade.Visible = false
	shade.ZIndex = 25
	shade.Parent = refs.gui
	refs.progression = shade

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.new(1, -28, 1, -36)
	panel.BackgroundColor3 = Palette.CreamLight
	panel.Parent = shade
	corner(panel)
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(470, 502)
	bounds.Parent = panel

	local title = label(panel, "", 24)
	title.Position = UDim2.fromOffset(18, 16)
	local balance = label(panel, "", 15, Palette.BrownSoft)
	balance.Position = UDim2.fromOffset(18, 48)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Size = UDim2.new(1, -36, 1, -150)
	scroll.Position = UDim2.fromOffset(18, 78)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = scroll

	local footer = Instance.new("Frame")
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.new(0, 18, 1, -13)
	footer.Size = UDim2.new(1, -36, 0, 52)
	footer.BackgroundTransparency = 1
	footer.Parent = panel
	local close = button(footer, "Close", Palette.CreamShade)
	close.AnchorPoint = Vector2.new(1, 1)
	close.Position = UDim2.fromScale(1, 1)
	close.Size = UDim2.fromOffset(88, 44)
	local nextButton = button(footer, "ShopFromReceipt", Palette.ButterYellow)
	nextButton.AnchorPoint = Vector2.new(0, 1)
	nextButton.Position = UDim2.fromScale(0, 1)
	local status = label(footer, "", 13)
	status.AutomaticSize = Enum.AutomaticSize.None
	status.Size = UDim2.new(1, -98, 1, 0)
	status.TextWrapped = true
	status.TextXAlignment = Enum.TextXAlignment.Left

	local rows = {}
	local function row(name, height, color)
		local r = Instance.new("Frame")
		r.Name = name
		r.Size = UDim2.new(1, -6, 0, height)
		r.BackgroundColor3 = color
		r.LayoutOrder = #rows
		r.Parent = scroll
		corner(r)
		table.insert(rows, r)
		return r
	end

	local view, summary, result, shopResult, staffResult
	local staffRoster, staffCapacity
	local level, furniture, seats, selected = 0, {}, 0, nil
	local show, render
	local function shopRow(key, text, actionText, action)
		local r = row(key, 52, Palette.CreamShade)
		local name = label(r, text, 14)
		name.AutomaticSize = Enum.AutomaticSize.None
		name.Size = UDim2.new(1, -132, 1, 0)
		name.Position = UDim2.fromOffset(10, 0)
		name.TextWrapped = true
		name.TextXAlignment = Enum.TextXAlignment.Left
		if actionText then
			local b = button(r, key .. "Action", action and Palette.ButterYellow or Palette.CreamLight)
			b.AnchorPoint = Vector2.new(1, 0.5)
			b.Position = UDim2.new(1, -6, 0.5, 0)
			b.Size = UDim2.fromOffset(109, 42)
			b.TextSize = 13
			b.TextWrapped = true
			b.Text = actionText
			b.Interactable = action ~= nil
			if action then b.Activated:Connect(action) end
		end
		return r
	end

	local function renderStaff()
		local help = shopRow("StaffBack", T("staff.help"), T("shop.back"), function() show("venue") end)
		help.Size = UDim2.new(1, -6, 0, 72)
		if not staffRoster then return end
		local open = player:GetAttribute("StoreOpen") == true
		local slots = T("staff.slots", { count = #staffRoster, capacity = staffCapacity, wage = Localize.money(Staff.ShiftWage) })
		shopRow("Hire", slots, T("staff.hire", { price = Localize.money(Staff.HireCost) }),
			not open and #staffRoster < staffCapacity and function() staffRemote:FireServer("hire") end or nil)
		local unpaid = false
		for _, employee in staffRoster do
			if not employee.paid then unpaid = true end
		end
		if open and unpaid then
			shopRow("Pay", T("staff.unpaid"), T("staff.pay"), function() staffRemote:FireServer("pay") end)
		end
		for _, employee in staffRoster do
			local name = Staff.Names[(employee.id - 1) % #Staff.Names + 1] .. " #" .. employee.id
			local statusKey = employee.task or (employee.paid and "idle" or "off")
			shopRow("Employee" .. employee.id, name .. " · " .. T("staff." .. statusKey), T("staff.fire"),
				not open and function() staffRemote:FireServer("fire", employee.id) end or nil)
			for _, role in Staff.Roles do
				local xp = employee.xp[role] or 0
				local skill = T("staff.skill", { role = T("staff." .. role), level = Staff.level(xp), xp = xp })
				local enabled = employee.roles[role] == true
				shopRow(role .. employee.id, skill, T(enabled and "staff.enabled" or "staff.disabled"), function()
					staffRemote:FireServer("role", employee.id, role, not enabled)
				end)
			end
		end
	end

	local function renderVenue()
		local active = player:GetAttribute("VenueType")
		shopRow("Staff", T("staff.title"), T("staff.manage"), function() show("staff") end)
		shopRow("Truck", T("shop.truck"), T(active == "Truck" and "shop.active" or "shop.select"),
			active ~= "Truck" and function() shopRemote:FireServer("select", "Truck") end or nil)
		if level == 0 then
			shopRow("Shop", T("shop.vacant"), T("shop.cost", { price = Localize.money(Shop.Price) }),
				function() shopRemote:FireServer("purchase") end)
			return
		end
		shopRow("Shop", T("shop.level", { level = level, seats = seats }), T(active == "Shop" and "shop.active" or "shop.select"),
			active ~= "Shop" and function() shopRemote:FireServer("select", "Shop") end or nil)
		shopRow("Furniture", T("shop.furniture"), T("shop.edit"), function() show("layout") end)
		local upgrade = Shop.Levels[level + 1]
		if upgrade then
			shopRow("Expansion", T("shop.expand", { rows = upgrade.rows }), T("shop.cost", { price = Localize.money(upgrade.price) }),
				function() shopRemote:FireServer("expand") end)
		end
	end

	local function renderLayout()
		local plan = ShopLayout.plan(level, furniture)
		if not plan then return end
		local help = shopRow("LayoutHelp", T("shop.layoutHelp"), T("shop.back"), function() show("venue") end)
		help.Size = UDim2.new(1, -6, 0, 72)
		local grid = row("FloorPlan", 38 * plan.rows + 8, Palette.CreamShade)
		local arrows = { "↑", "←", "↓", "→" }
		local entryX, entryZ = Shop.entry(level)
		for z = 1, plan.rows do
			for x = 1, Shop.Columns do
				local itemId = plan.occupied[ShopLayout.key(x, z)]
				local item = furniture[itemId]
				local reserved = Shop.reserved(level, x, z)
				local cell = button(grid, "Cell" .. x .. "_" .. z, itemId and itemId == selected and Palette.ButterYellow
					or item and Palette.SageGreen or reserved and Palette.Path or Palette.CreamLight)
				cell.Position = UDim2.new((x - 1) / Shop.Columns, 4, 0, 5 + (z - 1) * 38)
				cell.Size = UDim2.new(1 / Shop.Columns, -8, 0, 34)
				cell.TextSize = 13
				cell.Text = item and (item.x == x and item.z == z and Shop.Items[item.kind].mark .. arrows[item.rotation + 1] or "·")
					or (x == entryX and z == entryZ and "⇧" or "")
				cell.Interactable = not reserved
				cell.Activated:Connect(function()
					if itemId then
						selected = itemId
						render()
					elseif selected and not reserved then
						shopRemote:FireServer("place", selected, x, z)
					end
				end)
			end
		end
		local item = furniture[selected]
		if item then
			shopRow("Rotate", T("shop." .. item.kind) .. " #" .. selected, T("shop.rotate"),
				function() shopRemote:FireServer("rotate", selected) end)
			if item.x then
				if Channels.Devices[item.kind] then
						local active = item.active ~= false
					shopRow("ToggleDevice", T(active and "equipment.active" or "equipment.inactive"),
						T(active and "equipment.deactivate" or "equipment.activate"),
						function() shopRemote:FireServer("toggleDevice", selected) end)
				end
				shopRow("Remove", T("shop.storage"), T("shop.remove"),
					function() shopRemote:FireServer("remove", selected) end)
			end
		end
		for id, owned in furniture do
			if owned.x then continue end
			shopRow("Stored" .. id, T("shop." .. owned.kind) .. " #" .. id,
				T(id == selected and "shop.chosen" or "shop.place"), function()
					selected = id
					render()
					scroll.CanvasPosition = Vector2.zero
				end)
		end
		for _, id in Shop.Order do
			local itemSpec = Shop.Items[id]
			shopRow("Buy" .. id, T("shop." .. id), T("shop.cost", { price = Localize.money(itemSpec.price) }),
				function() shopRemote:FireServer("buy", id) end)
		end
	end

	render = function()
		shop.Visible = player:GetAttribute("TruckId") ~= nil and player:GetAttribute("StoreOpen") ~= true
			and not player:GetAttribute("CameraSettingsOpen") and not player:GetAttribute("RecipeBookOpen")
		venue.Visible = player:GetAttribute("TruckId") ~= nil
			and not player:GetAttribute("CameraSettingsOpen") and not player:GetAttribute("RecipeBookOpen")
		if not refs.mobile then
			shop.Position = UDim2.new(1, 0, 0, player:GetAttribute("InKitchen") and 134 or 92)
			shop.Text = T("equipment.title")
			venue.Position = shop.Position + UDim2.fromOffset(0, shop.Visible and 48 or 0)
			venue.Text = T("shop.title")
		end
		if not view then return end
		for _, r in rows do r:Destroy() end
		table.clear(rows)

		local inShop = view == "shop"
		local cash = player:GetAttribute("Cash") or 0
		local manage = view == "venue" or view == "layout"
		title.Text = T(view == "staff" and "staff.title" or manage and "shop.title" or inShop and "equipment.title" or "ui.shiftTitle")
		balance.Text = T("equipment.balance", { cash = Localize.money(cash) })
		close.Text = T("ui.progressionClose")
		nextButton.Text = T("equipment.title")
		nextButton.Visible = view == "receipt"
		status.Visible = inShop or manage or view == "staff"
		status.Text = view == "staff" and (staffResult and T("staff." .. staffResult) or "") or manage and (shopResult and T("shop." .. shopResult) or "") or (result and T("equipment." .. result) or "")
		status.TextColor3 = Palette.BrownDeep

		if view == "staff" then
			renderStaff()
		elseif view == "venue" then
			renderVenue()
		elseif view == "layout" then
			renderLayout()
		elseif inShop then
			for _, id in Equipment.Order do
				local item = Equipment.Items[id]
				local owned = player:GetAttribute("Equipment" .. id)
				local r = row(id, 84, Palette.CreamShade)
				label(r, T("equipment." .. id), 17).Position = UDim2.fromOffset(11, 10)
				local effect = label(r, T("equipment." .. id .. "Effect", { from = item.starter, to = item.capacity }), 13)
				effect.Position = UDim2.fromOffset(11, 39)
				effect.AutomaticSize = Enum.AutomaticSize.None
				effect.Size = UDim2.new(1, -134, 0, 34)
				effect.TextWrapped = true
				effect.TextXAlignment = Enum.TextXAlignment.Left
				local canBuy = not owned and cash >= item.price and player:GetAttribute("StoreOpen") ~= true
				local buy = button(r, "Buy" .. id, canBuy and Palette.ButterYellow or Palette.CreamLight)
				buy.AnchorPoint = Vector2.new(1, 0.5)
				buy.Position = UDim2.new(1, -8, 0, 55)
				buy.Size = UDim2.fromOffset(106, 44)
				buy.TextSize = 13
				buy.Text = T(owned and "equipment.owned" or canBuy and "equipment.buy" or "equipment.needCash", {
					price = Localize.money(item.price),
				})
				buy.Interactable = canBuy
				if canBuy then
					buy.Activated:Connect(function() Net.get("BuyEquipment"):FireServer(id) end)
				end
			end
			local shopSelected = player:GetAttribute("VenueType") == "Shop"
			local closed = player:GetAttribute("StoreOpen") ~= true
			for _, id in Channels.DeviceOrder do
				local owned
				for index, item in furniture do
					if item.kind == id then owned = index break end
				end
				local spec = Channels.Devices[id]
				local key = not shopSelected and "equipment.shopOnly" or not closed and "equipment.storeOpen"
					or owned and "equipment.install" or cash >= spec.price and "equipment.buy" or "equipment.needCash"
				local action
				if shopSelected and closed then
					if owned then
						action = function()
							selected = owned
							show("layout")
						end
					elseif cash >= spec.price then
						action = function() Net.get("BuyEquipment"):FireServer(id) end
					end
				end
				shopRow(id, T("shop." .. id) .. " · " .. T("equipment." .. id .. "Effect"),
					T(key, { price = Localize.money(spec.price) }), action).Size = UDim2.new(1, -6, 0, 68)
			end
		else
			for _, metric in { "Net", "Revenue", "Ingredients", "Refunds", "Wages", "Fees", "Tips", "Served", "Wasted" } do
				local value = summary[string.lower(metric)] or 0
				if (metric == "Refunds" or metric == "Wages" or metric == "Fees") and value == 0 then continue end
				local isCount = metric == "Served" or metric == "Wasted"
				local isNet = metric == "Net"
				local r = row(metric, isNet and 50 or 35, isNet and Palette.ButterYellow or Palette.CreamShade)
				local name = label(r, T("ui.shift" .. metric), isNet and 19 or 15)
				name.AnchorPoint = Vector2.new(0, 0.5)
				name.Position = UDim2.new(0, 11, 0.5, 0)
				local formatted = Localize.money(value)
				if not isCount then formatted = (value < 0 and "−₩" or "₩") .. Localize.money(math.abs(value)) end
				local amount = label(r, formatted, isNet and 23 or 16, isNet and Palette.BrownDeep or Palette.ToastBrown)
				amount.AnchorPoint = Vector2.new(1, 0.5)
				amount.Position = UDim2.new(1, -11, 0.5, 0)
			end
		end
	end

	show = function(nextView)
		if view == "staff" and nextView ~= "staff" then staffRemote:FireServer("hide") end
		view, result, shopResult, staffResult = nextView, nil, nil, nil
		if nextView == "staff" then
			staffRoster = nil
			staffRemote:FireServer("view")
		end
		shade.Visible = view ~= nil
		player:SetAttribute("ProgressionOpen", shade.Visible)
		if view then
			book.Visible = false
			settingsPanel.Visible = false
			player:SetAttribute("RecipeBookOpen", false)
			player:SetAttribute("CameraSettingsOpen", false)
			scroll.CanvasPosition = Vector2.zero
		end
		render()
	end

	close.Activated:Connect(function() show(nil) end)
	local function showEquipment()
		show("shop")
		shopRemote:FireServer("view")
	end
	nextButton.Activated:Connect(showEquipment)
	shop.Activated:Connect(showEquipment)
	venue.Activated:Connect(function()
		show("venue")
		shopRemote:FireServer("view")
	end)
	shopRemote.OnClientEvent:Connect(function(nextLevel, nextFurniture, nextSeats, message)
		local boughtFurniture = #nextFurniture > #furniture
		if boughtFurniture then selected = #nextFurniture end
		level, furniture, seats, shopResult = nextLevel, nextFurniture, nextSeats, message
		render()
		if boughtFurniture and view == "layout" then scroll.CanvasPosition = Vector2.zero end
	end)
	staffRemote.OnClientEvent:Connect(function(venueId, nextRoster, capacity, message)
		if view ~= "staff" or venueId ~= player:GetAttribute("TruckId") then return end
		staffRoster, staffCapacity = nextRoster, capacity
		if message then staffResult = message end
		render()
	end)
	Net.get("ShiftSummary").OnClientEvent:Connect(function(receipt)
		summary = receipt
		show("receipt")
	end)
	Net.get("BuyEquipment").OnClientEvent:Connect(function(message)
		result = message
		render()
	end)
	for _, attr in { "TruckId", "VenueType", "InKitchen", "StoreOpen", "Cash", "Language", "CameraSettingsOpen", "RecipeBookOpen" } do
		player:GetAttributeChangedSignal(attr):Connect(render)
	end
	for _, id in Equipment.Order do
		player:GetAttributeChangedSignal("Equipment" .. id):Connect(render)
	end
	render()
	return function() show(nil) end
end

----------------------------------------------------------------------------- 생성

local function mountMobile(safe, cash, status)
	local guide = Instance.new("Frame")
	guide.Name = "TopGuide"
	guide.BackgroundTransparency = 1
	guide.AnchorPoint = Vector2.new(0.5, 0)
	guide.Position = UDim2.fromScale(0.5, 0)
	guide.AutomaticSize = Enum.AutomaticSize.Y
	guide.Parent = safe
	local guideLayout = Instance.new("UIListLayout")
	guideLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	guideLayout.Padding = UDim.new(0, 4)
	guideLayout.Parent = guide
	local hint = refs.hint
	hint.LayoutOrder = 2
	hint.Parent = guide
	hint.AutomaticSize = Enum.AutomaticSize.None
	hint.Size = UDim2.new(1, 0, 0, 32)
	local hintPadding = hint:FindFirstChildOfClass("UIPadding")
	hintPadding.PaddingLeft, hintPadding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	refs.hintText.AutomaticSize = Enum.AutomaticSize.None
	refs.hintText.Size = UDim2.fromScale(1, 1)
	refs.hintText.TextSize = 14
	refs.hintText.TextWrapped = true

	local buttons = { refs.recipeButton, refs.settingsButton, refs.shopButton, refs.venueButton, refs.help, refs.exit }
	for _, button in buttons do
		button.AnchorPoint = Vector2.new(1, 0)
		button.AutomaticSize = Enum.AutomaticSize.None
		button.Size = UDim2.fromOffset(MOBILE_HIT, MOBILE_HIT)
		button.BackgroundTransparency = 1
		button.Text = ""
		for _, child in button:GetChildren() do
			if child:IsA("UICorner") or child:IsA("UIStroke") or child:IsA("UIPadding") then child:Destroy() end
		end
		local face = Instance.new("Frame")
		face.Name = "Face"
		face.AnchorPoint = Vector2.new(0.5, 0.5)
		face.Position = UDim2.fromScale(0.5, 0.5)
		face.Size = UDim2.fromOffset(34, 34)
		face.BackgroundColor3 = Palette.CreamLight
		face.Parent = button
		corner(face, UDim.new(0, 10))
		stroke(face, 0.72)
		drawMobileIcon(button)
		button:GetPropertyChangedSignal("GuiState"):Connect(function()
			face.BackgroundColor3 = button.GuiState == Enum.GuiState.Press and Palette.ButterYellow or Palette.CreamLight
		end)
	end

	for _, meter in { cash, status } do
		meter.Size = UDim2.fromOffset(0, 28)
		local padding = meter:FindFirstChildOfClass("UIPadding")
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	end
	refs.cashText.TextSize, refs.statusText.TextSize = 14, 14
	cash.Coin.Size = UDim2.fromOffset(16, 16)
	cash.Coin.Position = UDim2.new(0, 0, 0.5, -8)
	refs.cashText.Position = UDim2.new(0, 22, 0.5, 0)
	refs.statusText.Position = UDim2.new(0, 18, 0.5, 0)
	refs.toasts.Position = UDim2.new(0.5, 0, 1, -44)
	refs.toasts.Size = UDim2.new(1, 0, 0, 36)
	local toastBounds = Instance.new("UISizeConstraint")
	toastBounds.MaxSize = Vector2.new(456, 36)
	toastBounds.Parent = refs.toasts
	refs.settingsPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	refs.settingsPanel.Position = UDim2.fromScale(0.5, 0.5)
	refs.settingsPanel.ZIndex = 20

	local list = refs.orderList
	if list then list.AnchorPoint = Vector2.zero end
	local settingsScale = Instance.new("UIScale")
	settingsScale.Parent = refs.settingsPanel
	local function resize()
		local width, height = safe.AbsoluteSize.X, safe.AbsoluteSize.Y
		if width <= 0 or height <= 0 then return end
		local stacked = width < 540
		guide.Size = UDim2.fromOffset(math.min(360, width - (stacked and 0 or 240)), 0)
		local guideBottom = guide.AbsoluteSize.Y
		local meterY = stacked and guideBottom + 4 or 0
		cash.Position = UDim2.fromOffset(0, meterY)
		status.Position = UDim2.new(1, 0, 0, meterY)
		local railY = meterY + 32
		local rows = math.min(#buttons, math.max(1, math.floor((height - railY) / MOBILE_HIT)))
		-- Six buttons fit in one column on tall displays. Short displays wrap toward the kitchen.
		local columns = math.ceil(#buttons / rows)
		for i, button in buttons do
			local row = (i - 1) % rows
			local column = math.floor((i - 1) / rows)
			button.Position = UDim2.new(1, -column * MOBILE_HIT, 0, railY + row * MOBILE_HIT)
		end

		local orderY = math.max(railY, guideBottom + 4)
		local orderHeight = 128
		local orderBottom = list and list.Visible and orderY + orderHeight or 0
		local railBottom = railY + rows * MOBILE_HIT
		local arrowY = math.min(math.max(height * 0.56, orderBottom + 24), height - 22)
		local orderX = arrowY - 22 < orderBottom and MOBILE_HIT + 4 or 0
		local rightInset = arrowY - 22 < railBottom and columns * MOBILE_HIT or 0
		if list then
			local availableWidth = width - orderX - columns * MOBILE_HIT - (rightInset > 0 and MOBILE_HIT or 0) - 4
			local orderWidth = math.min(278, availableWidth, height > width and width or width * 0.45)
			list.Position = UDim2.fromOffset(orderX, orderY)
			list.Size = UDim2.fromOffset(math.max(0, orderWidth), orderHeight)
		end
		refs.panLeft.Position = UDim2.fromOffset(0, arrowY)
		refs.panRight.Position = UDim2.new(1, -rightInset, 0, arrowY)
		settingsScale.Scale = math.min(1, height / 290)
	end
	guide:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	if list then list:GetPropertyChangedSignal("Visible"):Connect(resize) end
	safe:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
	return guide
end

function HUD.init()
	local mobile = UserInputService.TouchEnabled and (not UserInputService.KeyboardEnabled
		or UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	refs.mobile = mobile
	local gui = Instance.new("ScreenGui")
	gui.Name = "BasakHUD"
	gui.ResetOnSpawn = false
	if mobile then
		gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	else
		gui.IgnoreGuiInset = true
	end
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	refs.gui = gui

	local safe = Instance.new("Frame")
	safe.Name = "Safe"
	safe.BackgroundTransparency = 1
	local margin = mobile and 8 or 16
	safe.Size = UDim2.new(1, -2 * margin, 1, -2 * margin)
	safe.Position = UDim2.fromOffset(margin, margin)
	safe.Parent = gui
	local unlockBanner = Instance.new("Frame")
	unlockBanner.Name = "UnlockBanner"
	unlockBanner.AnchorPoint = Vector2.new(0.5, 0)
	unlockBanner.Position = UDim2.new(0.5, 0, 0, 94)
	unlockBanner.Size = UDim2.new(0.9, 0, 0, 82)
	local unlockSize = Instance.new("UISizeConstraint")
	unlockSize.MaxSize = Vector2.new(430, 82)
	unlockSize.Parent = unlockBanner
	unlockBanner.BackgroundColor3 = Palette.ButterYellow
	unlockBanner.Visible = false
	unlockBanner.ZIndex = 20
	unlockBanner.Parent = safe
	corner(unlockBanner, UDim.new(0, 20))
	stroke(unlockBanner, 0.15)
	local unlockText = Instance.new("TextLabel")
	unlockText.Name = "Text"
	unlockText.BackgroundTransparency = 1
	unlockText.Size = UDim2.new(1, -24, 1, 0)
	unlockText.Position = UDim2.fromOffset(12, 0)
	unlockText.Font = FONT
	unlockText.TextSize = 24
	unlockText.TextWrapped = true
	unlockText.TextColor3 = Palette.ToastBrown
	unlockText.ZIndex = 21
	unlockText.Parent = unlockBanner
	refs.unlockBanner, refs.unlockText = unlockBanner, unlockText

	-- 현금 (좌상단, 로블록스 메뉴 버튼 아래)
	local cash = pill("Cash", safe)
	cash.Position = UDim2.fromOffset(0, 48)
	local coin = Instance.new("Frame")
	coin.Name = "Coin"
	coin.Size = UDim2.fromOffset(22, 22)
	coin.Position = UDim2.new(0, 0, 0.5, -11)
	coin.BackgroundColor3 = Palette.ButterYellow
	coin.Parent = cash
	corner(coin, UDim.new(1, 0))
	stroke(coin, 0.3)
	local cashText = label(cash, "0", 22)
	cashText.Position = UDim2.new(0, 30, 0.5, 0)
	cashText.AnchorPoint = Vector2.new(0, 0.5)
	refs.cashText = cashText

	-- 영업 상태 (우상단)
	local status = pill("Status", safe)
	status.AnchorPoint = Vector2.new(1, 0)
	status.Position = UDim2.new(1, 0, 0, 0)
	local dot = Instance.new("Frame")
	dot.Size = UDim2.fromOffset(12, 12)
	dot.Position = UDim2.new(0, 0, 0.5, -6)
	dot.BackgroundColor3 = Palette.TomatoRed
	dot.Parent = status
	corner(dot, UDim.new(1, 0))
	refs.statusDot = dot
	local statusText = label(status, T("ui.closed"), 18)
	statusText.Position = UDim2.new(0, 20, 0.5, 0)
	statusText.AnchorPoint = Vector2.new(0, 0.5)
	refs.statusText = statusText

	-- 주문은 화면 위쪽에 가로로 두어 조리 시야를 확보한다.
	local list = Instance.new("ScrollingFrame")
	list.Name = "Orders"
	list.BackgroundTransparency = 1
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.Position = UDim2.new(0.5, 0, 0, 8)
	list.Size = UDim2.new(1, -16, 0, 130)
	list.CanvasSize = UDim2.fromScale(0, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.X
	list.ScrollBarThickness = 4
	list.ScrollingDirection = Enum.ScrollingDirection.X
	list.ScrollBarImageColor3 = Palette.ToastBrown
	list.ClipsDescendants = true
	list.BackgroundTransparency = 1
	list.Parent = safe
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	refs.orderList = list

	-- 커서 조작에서는 중앙 조준점이 실제 클릭 위치를 오해하게 만들므로 숨긴다.
	local cross = Instance.new("Frame")
	cross.Name = "Crosshair"
	cross.AnchorPoint = Vector2.new(0.5, 0.5)
	cross.Position = UDim2.fromScale(0.5, 0.5)
	cross.Size = UDim2.fromOffset(8, 8)
	cross.BackgroundColor3 = Palette.CreamLight
	cross.Visible = false
	cross.Parent = gui
	corner(cross, UDim.new(1, 0))
	local cs = stroke(cross, 0.2)
	cs.Thickness = 1.5
	refs.crosshair = cross

	-- 하단: 상호작용 안내 + 손 상태
	local bottom = Instance.new("Frame")
	bottom.Name = "Bottom"
	bottom.BackgroundTransparency = 1
	bottom.AnchorPoint = Vector2.new(0.5, 1)
	bottom.Position = UDim2.new(0.5, 0, 1, -8)
	bottom.Size = UDim2.fromOffset(600, 110)
	bottom.Parent = safe
	local bl = Instance.new("UIListLayout")
	bl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	bl.VerticalAlignment = Enum.VerticalAlignment.Bottom
	bl.Padding = UDim.new(0, 6)
	bl.SortOrder = Enum.SortOrder.LayoutOrder
	bl.Parent = bottom

	local hint = pill("Hint", bottom)
	hint.LayoutOrder = 1
	hint.Size = UDim2.fromOffset(0, 38)
	hint.BackgroundColor3 = Palette.ButterYellow
	hint.Visible = false
	local hintText = label(hint, "", 19)
	hintText.Position = UDim2.fromScale(0, 0.5)
	hintText.AnchorPoint = Vector2.new(0, 0.5)
	refs.hint, refs.hintText = hint, hintText

	local held = pill("Held", bottom)
	held.LayoutOrder = 2
	held.Size = UDim2.fromOffset(0, 32)
	held.Visible = false
	local heldText = label(held, "", 16, Palette.BrownSoft)
	heldText.Position = UDim2.fromScale(0, 0.5)
	heldText.AnchorPoint = Vector2.new(0, 0.5)
	refs.held, refs.heldText = held, heldText

	-- 알림 (화면 상단 중앙)
	local toasts = Instance.new("Frame")
	toasts.Name = "Toasts"
	toasts.BackgroundTransparency = 1
	toasts.AnchorPoint = Vector2.new(0.5, 1)
	toasts.Position = UDim2.new(0.5, 0, 1, -128)
	toasts.Size = UDim2.fromOffset(620, 170)
	toasts.Parent = safe
	local tl = Instance.new("UIListLayout")
	tl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tl.VerticalAlignment = Enum.VerticalAlignment.Bottom
	tl.Padding = UDim.new(0, 6)
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Parent = toasts
	refs.toasts = toasts


	-- 레시피는 계산대 수첩처럼 언제든 꺼내 보는 보조 화면이다.
	local recipeButton = Instance.new("TextButton")
	recipeButton.Name = "RecipeBookButton"
	recipeButton.AnchorPoint = Vector2.new(1, 0)
	recipeButton.Position = UDim2.new(1, 0, 0, 48)
	recipeButton.Size = UDim2.fromOffset(150, 38)
	recipeButton.BackgroundColor3 = Palette.CreamLight
	recipeButton.Font = FONT
	recipeButton.TextSize = 16
	recipeButton.TextColor3 = Palette.ToastBrown
	recipeButton.Text = T("ui.recipeBook") .. "  [B]"
	recipeButton.Parent = safe
	corner(recipeButton, UDim.new(1, 0))
	stroke(recipeButton)
	pad(recipeButton, 12, 0)
	refs.recipeButton = recipeButton

	local settingsButton = Instance.new("TextButton")
	settingsButton.Name = "CameraSettingsButton"
	settingsButton.AnchorPoint = Vector2.new(1, 0)
	settingsButton.Position = UDim2.new(1, 0, 0, 92)
	settingsButton.Size = UDim2.fromOffset(150, 36)
	settingsButton.BackgroundColor3 = Palette.CreamLight
	settingsButton.Font = FONT
	settingsButton.TextSize = 15
	settingsButton.TextColor3 = Palette.ToastBrown
	settingsButton.Text = T("ui.cameraSettings")
	settingsButton.Parent = safe
	corner(settingsButton, UDim.new(1, 0))
	stroke(settingsButton)
	refs.settingsButton = settingsButton

	local settingsPanel = Instance.new("Frame")
	settingsPanel.Name = "CameraSettings"
	settingsPanel.AnchorPoint = Vector2.new(1, 0)
	settingsPanel.Position = UDim2.new(1, 0, 0, 134)
	settingsPanel.Size = UDim2.fromOffset(230, 242)
	settingsPanel.BackgroundColor3 = Palette.MilkCream
	settingsPanel.Visible = false
	settingsPanel.Parent = safe
	corner(settingsPanel, UDim.new(0, 16))
	stroke(settingsPanel)
	refs.settingsPanel = settingsPanel
	local function settingRow(name, y)
		local button = Instance.new("TextButton")
		button.Name = name
		button.Position = UDim2.fromOffset(10, y)
		button.Size = UDim2.new(1, -20, 0, 38)
		button.BackgroundColor3 = Palette.CreamLight
		button.Font = FONT
		button.TextSize = 15
		button.TextColor3 = Palette.ToastBrown
		button.Parent = settingsPanel
		corner(button, UDim.new(0, 10))
		return button
	end
	local sensitivityButton = settingRow("Sensitivity", 8)
	local invertXButton = settingRow("InvertX", 55)
	local invertYButton = settingRow("InvertY", 102)
	local restartButton = settingRow("RestartTutorial", 149)
	local languageButton = settingRow("Language", 196)
	restartButton.Text = T("ui.restartTutorial")
	restartButton.Activated:Connect(function()
		CoachPanel.restartTutorial()
		settingsPanel.Visible = false
		player:SetAttribute("CameraSettingsOpen", false)
	end)
	if mobile then
		settingsPanel.Size = UDim2.fromOffset(230, 290)
		local closeSettings = settingRow("Close", 243)
		closeSettings.Size = UDim2.new(1, -20, 0, 44)
		closeSettings.Text = T("ui.progressionClose")
		closeSettings.Activated:Connect(function()
			settingsPanel.Visible = false
			player:SetAttribute("CameraSettingsOpen", false)
		end)
		player:GetAttributeChangedSignal("Language"):Connect(function()
			closeSettings.Text = T("ui.progressionClose")
		end)
	end
	local levels = { 0.5, 0.75, 1, 1.25, 1.5, 2 }
	local function refreshSettings()
		languageButton.Text = T("ui.language") .. "  " .. (locale() == "ko" and "한국어" or "English")
		sensitivityButton.Text = T("ui.cameraSensitivity", { value = tostring(player:GetAttribute("CameraSensitivity") or 1) })
		invertXButton.Text = T("ui.cameraInvertX") .. "  " .. T(player:GetAttribute("CameraInvertX") and "ui.on" or "ui.off")
		invertYButton.Text = T("ui.cameraInvertY") .. "  " .. T(player:GetAttribute("CameraInvertY") and "ui.on" or "ui.off")
	end
	languageButton.Activated:Connect(function()
		Net.get("Language"):FireServer(locale() == "ko" and "en" or "ko")
	end)
	player:GetAttributeChangedSignal("Language"):Connect(function()
		refreshSettings()
		if not mobile then
			refs.recipeButton.Text = T("ui.recipeBook") .. "  [B]"
			settingsButton.Text = T("ui.cameraSettings")
			if refs.exit then refs.exit.Text = T("ui.exit") end
			if refs.help then refs.help.Text = T("ui.help") end
			refs.controls.Text = T("ui.controls")
		end
		restartButton.Text = T("ui.restartTutorial")
		if refs.enter then refs.enter.Text = T("ui.goKitchen") end
		if refs.closeBook then refs.closeBook.Text = T("ui.recipeClose") end
		if refs.recipeTitle then refs.recipeTitle.Text = T("ui.recipeTitle") end
		if refs.recipeIngredientsTitle then refs.recipeIngredientsTitle.Text = T("ui.recipeIngredients") end
		if refs.recipeStepsTitle then refs.recipeStepsTitle.Text = T("ui.recipeSteps") end
		HUD.refreshHeld()
		HUD.refreshStatus()
		HUD.refreshKitchen()
		HUD.setOrders(orders)
	end)
	sensitivityButton.Activated:Connect(function()
		local current = player:GetAttribute("CameraSensitivity") or 1
		for i, value in levels do
			if value == current then player:SetAttribute("CameraSensitivity", levels[i % #levels + 1]) break end
		end
		refreshSettings()
	end)
	invertXButton.Activated:Connect(function()
		player:SetAttribute("CameraInvertX", not player:GetAttribute("CameraInvertX"))
		refreshSettings()
	end)
	invertYButton.Activated:Connect(function()
		player:SetAttribute("CameraInvertY", not player:GetAttribute("CameraInvertY"))
		refreshSettings()
	end)
	settingsButton.Activated:Connect(function()
		settingsPanel.Visible = not settingsPanel.Visible
		player:SetAttribute("CameraSettingsOpen", settingsPanel.Visible)
		refreshSettings()
	end)
	refreshSettings()

	local book = Instance.new("Frame")
	book.Name = "RecipeBook"
	book.AnchorPoint = Vector2.new(0.5, 0.5)
	book.Position = UDim2.fromScale(0.5, 0.52)
	book.Size = UDim2.new(0.84, 0, 0.72, 0)
	book.BackgroundColor3 = Palette.MilkCream
	book.Visible = false
	book.Parent = gui
	corner(book, UDim.new(0, 22))
	stroke(book, 0.3)
	local bookSize = Instance.new("UISizeConstraint")
	bookSize.MinSize = Vector2.new(480, 390)
	bookSize.MaxSize = Vector2.new(900, 620)
	bookSize.Parent = book
	refs.recipeBook = book

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 62)
	header.BackgroundColor3 = Palette.ButterYellow
	header.Parent = book
	corner(header, UDim.new(0, 22))
	local title = label(header, T("ui.recipeTitle"), 24)
	refs.recipeTitle = title
	title.Position = UDim2.fromOffset(22, 16)
	local closeBook = Instance.new("TextButton")
	closeBook.Name = "Close"
	closeBook.AnchorPoint = Vector2.new(1, 0.5)
	closeBook.Position = UDim2.new(1, -14, 0.5, 0)
	closeBook.Size = UDim2.fromOffset(76, 34)
	closeBook.BackgroundColor3 = Palette.CreamLight
	closeBook.Text = T("ui.recipeClose")
	closeBook.Font = FONT
	closeBook.TextSize = 15
	closeBook.TextColor3 = Palette.ToastBrown
	closeBook.Parent = header
	corner(closeBook, UDim.new(1, 0))
	refs.closeBook = closeBook

	local tabs = Instance.new("ScrollingFrame")
	tabs.Name = "MenuTabs"
	tabs.Position = UDim2.fromOffset(16, 78)
	tabs.Size = UDim2.new(0, 190, 1, -96)
	tabs.BackgroundColor3 = Palette.CreamLight
	tabs.BorderSizePixel = 0
	tabs.ScrollBarThickness = 5
	tabs.CanvasSize = UDim2.new()
	tabs.AutomaticCanvasSize = Enum.AutomaticSize.Y
	tabs.Parent = book
	corner(tabs, UDim.new(0, 14))
	local tabsLayout = Instance.new("UIListLayout")
	tabsLayout.Padding = UDim.new(0, 8)
	tabsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabsLayout.Parent = tabs
	local tabsPad = Instance.new("UIPadding")
	tabsPad.PaddingTop = UDim.new(0, 10)
	tabsPad.PaddingLeft = UDim.new(0, 10)
	tabsPad.PaddingRight = UDim.new(0, 10)
	tabsPad.PaddingBottom = UDim.new(0, 10)
	tabsPad.Parent = tabs
	refs.recipeTabs = tabs

	local detail = Instance.new("Frame")
	detail.Name = "RecipeDetail"
	detail.Position = UDim2.new(0, 220, 0, 78)
	detail.Size = UDim2.new(1, -236, 1, -96)
	detail.BackgroundColor3 = Palette.CreamLight
	detail.Parent = book
	corner(detail, UDim.new(0, 16))
	refs.recipeDetail = detail

	local recipeName = label(detail, "", 24)
	recipeName.Position = UDim2.fromOffset(18, 14)
	recipeName.Size = UDim2.new(1, -136, 0, 34)
	recipeName.AutomaticSize = Enum.AutomaticSize.None
	recipeName.TextWrapped = true
	refs.recipeName = recipeName
	local recipePrice = label(detail, "", 16, Palette.BrownSoft)
	recipePrice.Position = UDim2.fromOffset(18, 48)
	recipePrice.Size = UDim2.new(1, -136, 0, 22)
	recipePrice.AutomaticSize = Enum.AutomaticSize.None
	refs.recipePrice = recipePrice
	local recipeUnlock = label(detail, "", 15, Palette.TomatoRed)
	recipeUnlock.Position = UDim2.fromOffset(18, 72)
	recipeUnlock.Size = UDim2.new(1, -136, 0, 38)
	recipeUnlock.AutomaticSize = Enum.AutomaticSize.None
	recipeUnlock.TextWrapped = true
	refs.recipeUnlock = recipeUnlock

	local toastIcon = Instance.new("Frame")
	toastIcon.Name = "ToastIllustration"
	toastIcon.AnchorPoint = Vector2.new(1, 0)
	toastIcon.Position = UDim2.new(1, -18, 0, 12)
	toastIcon.Size = UDim2.fromOffset(104, 94)
	toastIcon.BackgroundColor3 = Palette.ButterYellow
	toastIcon.Parent = detail
	corner(toastIcon, UDim.new(0, 18))
	local plate = Instance.new("Frame")
	plate.AnchorPoint = Vector2.new(0.5, 0.5)
	plate.Position = UDim2.fromScale(0.5, 0.56)
	plate.Size = UDim2.fromOffset(74, 58)
	plate.BackgroundColor3 = Palette.CreamLight
	plate.Parent = toastIcon
	corner(plate, UDim.new(0, 18))
	for i, color in { Palette.ToastBrown, Palette.ButterYellow, Palette.TomatoRed, Palette.SageGreen, Palette.ToastBrown } do
		local layer = Instance.new("Frame")
		layer.Size = UDim2.new(0, 50 - (i % 2) * 4, 0, 7)
		layer.Position = UDim2.new(0.5, 0, 0, 8 + (i - 1) * 8)
		layer.AnchorPoint = Vector2.new(0.5, 0)
		layer.BackgroundColor3 = color
		layer.Parent = plate
		corner(layer, UDim.new(1, 0))
	end

	local ingredientsTitle = label(detail, T("ui.recipeIngredients"), 17)
	refs.recipeIngredientsTitle = ingredientsTitle
	ingredientsTitle.Position = UDim2.fromOffset(18, 120)
	local ingredientsText = label(detail, "", 16, Palette.BrownDeep)
	ingredientsText.Position = UDim2.fromOffset(22, 150)
	ingredientsText.Size = UDim2.new(1, -38, 0, 72)
	ingredientsText.AutomaticSize = Enum.AutomaticSize.None
	ingredientsText.TextXAlignment = Enum.TextXAlignment.Left
	ingredientsText.TextYAlignment = Enum.TextYAlignment.Top
	refs.recipeIngredients = ingredientsText

	local stepsTitle = label(detail, T("ui.recipeSteps"), 17)
	refs.recipeStepsTitle = stepsTitle
	stepsTitle.Position = UDim2.fromOffset(18, 236)
	local stepsScroll = Instance.new("ScrollingFrame")
	stepsScroll.Name = "RecipeStepsScroll"
	stepsScroll.Position = UDim2.fromOffset(22, 265)
	stepsScroll.Size = UDim2.new(1, -38, 1, -279)
	stepsScroll.CanvasSize = UDim2.fromOffset(0, 170)
	stepsScroll.ScrollBarThickness = 5
	stepsScroll.BackgroundTransparency = 1
	stepsScroll.BorderSizePixel = 0
	stepsScroll.Parent = detail
	local stepsText = label(stepsScroll, "", 15, Palette.BrownDeep)
	stepsText.Position = UDim2.fromOffset(0, 0)
	stepsText.Size = UDim2.new(1, -8, 0, 170)
	stepsText.AutomaticSize = Enum.AutomaticSize.None
	stepsText.TextWrapped = true
	stepsText.TextXAlignment = Enum.TextXAlignment.Left
	stepsText.TextYAlignment = Enum.TextYAlignment.Top
	refs.recipeSteps = stepsText

	local practice = Instance.new("TextButton")
	practice.Name = "Practice"
	practice.AnchorPoint = Vector2.new(1, 1)
	practice.Position = UDim2.new(1, -16, 1, -14)
	practice.Size = UDim2.fromOffset(210, 42)
	practice.BackgroundColor3 = Palette.ButterYellow
	practice.Text = ""
	practice.Visible = false
	practice.Font = FONT
	practice.TextSize = 16
	practice.TextColor3 = Palette.ToastBrown
	practice.Parent = detail
	corner(practice, UDim.new(1, 0))
	stroke(practice)
	refs.recipePractice = practice
	if mobile then
		book.Position = UDim2.fromScale(0.5, 0.5)
		bookSize.MinSize = Vector2.zero
		bookSize.MaxSize = Vector2.new(900, 900)
		local bookScale = Instance.new("UIScale")
		bookScale.Parent = book
		local function fitBook()
			local size = safe.AbsoluteSize
			if size.X <= 0 or size.Y <= 0 then return end
			local scale = math.min(1, size.X / 320, size.Y / 430)
			book.Size = UDim2.fromOffset(size.X / scale, size.Y / scale)
			bookScale.Scale = scale
		end
		safe:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBook)
		fitBook()
		tabs.Size = UDim2.new(0, 108, 1, -96)
		detail.Position = UDim2.new(0, 126, 0, 78)
		detail.Size = UDim2.new(1, -140, 1, -96)
		toastIcon.Size = UDim2.fromOffset(76, 72)
		recipeName.Size = UDim2.new(1, -100, 0, 34)
		recipeName.AutomaticSize = Enum.AutomaticSize.None
		recipeName.TextSize = 19
		recipeName.TextWrapped = true
		recipePrice.Size = UDim2.new(1, -100, 0, 22)
		recipePrice.AutomaticSize = Enum.AutomaticSize.None
		recipeUnlock.Size = UDim2.new(1, -100, 0, 38)
		recipeUnlock.AutomaticSize = Enum.AutomaticSize.None
		recipeUnlock.TextWrapped = true
		ingredientsText.TextSize = 13
		stepsText.TextSize = 13
		practice.Size = UDim2.fromOffset(176, 42)
		practice.TextSize = 14
	end

	local selectedRecipe = "BasakEgg"
	local function unlockedMenuIds()
		local result = {}
		for id in string.gmatch(player:GetAttribute("UnlockedMenus") or "BasakEgg,BasakHamCheese", "[^,]+") do
			result[id] = true
		end
		return result
	end
	local function renderRecipe(menuId: string)
		selectedRecipe = menuId
		local recipe = Menu.Items[menuId]
		if not recipe then return end
		refs.recipeName.Text = T(recipe.nameKey)
		refs.recipePrice.Text = Localize.money(recipe.price)
		local unlocked = unlockedMenuIds()[menuId] == true
		if unlocked then
			refs.recipeUnlock.Text = T("ui.recipeUnlocked")
			refs.recipeUnlock.TextColor3 = Palette.SageGreen
		else
			refs.recipeUnlock.Text = T("ui.recipeLocked") .. "  ·  " .. T("ui.recipeUnlockAt", { count = recipe.unlockServed or 0 })
			refs.recipeUnlock.TextColor3 = Palette.TomatoRed
		end
		local counts = {}
		for _, layer in recipe.layers do counts[layer] = (counts[layer] or 0) + 1 end
		local ingredientLines = {}
		for _, ingredient in { "Bread", "Egg", "Ham", "Bacon", "Cheese", "Sauce" } do
			if counts[ingredient] then
				table.insert(ingredientLines, "• " .. T("item." .. ingredient) .. "  × " .. tostring(counts[ingredient]))
			end
		end
		refs.recipeIngredients.Text = table.concat(ingredientLines, "     ")
		local lines = {}
		for i = 1, 6 do table.insert(lines, tostring(i) .. ". " .. T("ui.recipeStep" .. i)) end
		refs.recipeSteps.Text = table.concat(lines, "\n")
		refs.recipePractice.Visible = false
		for _, tab in tabs:GetChildren() do
			if tab:IsA("TextButton") then
				tab.BackgroundColor3 = tab:GetAttribute("MenuId") == menuId and Palette.ButterYellow or Palette.CreamLight
			end
		end
	end
	for order, menuId in Menu.DisplayOrder do
		local recipe = Menu.Items[menuId]
		local tab = Instance.new("TextButton")
		tab.Name = menuId
		tab.LayoutOrder = order
		tab.Size = UDim2.new(1, 0, 0, 52)
		tab.BackgroundColor3 = Palette.CreamLight
		tab.Text = T(recipe.nameKey)
		tab.Font = FONT
		tab.TextSize = 15
		tab.TextColor3 = Palette.ToastBrown
		tab.TextWrapped = true
		tab.Parent = tabs
		tab:SetAttribute("MenuId", menuId)
		corner(tab, UDim.new(0, 12))
		tab.Activated:Connect(function() renderRecipe(menuId) end)
	end
	refs.recipeButton.Activated:Connect(function()
		book.Visible = not book.Visible
		player:SetAttribute("RecipeBookOpen", book.Visible)
	end)
	closeBook.Activated:Connect(function()
		book.Visible = false
		player:SetAttribute("RecipeBookOpen", false)
	end)
	player:GetAttributeChangedSignal("UnlockedMenus"):Connect(function()
		renderRecipe(selectedRecipe)
	end)
	renderRecipe(selectedRecipe)
	player:GetAttributeChangedSignal("Language"):Connect(function()
		for _, tab in tabs:GetChildren() do
			local item = Menu.Items[tab.Name]
			if item and tab:IsA("TextButton") then tab.Text = T(item.nameKey) end
		end
		renderRecipe(selectedRecipe)
	end)
	local closeProgression = mountProgression(safe, book, refs.settingsPanel)
	UserInputService.InputBegan:Connect(function(input, processed)
		if refs.progression.Visible then
			if input.KeyCode == Enum.KeyCode.Escape then closeProgression() end
			return
		end
		if processed then return end
		if input.KeyCode == Enum.KeyCode.B then
			book.Visible = not book.Visible
			player:SetAttribute("RecipeBookOpen", book.Visible)
		elseif input.KeyCode == Enum.KeyCode.Escape and book.Visible then
			book.Visible = false
			player:SetAttribute("RecipeBookOpen", false)
		end
	end)

	-- 주방 나가기 버튼 (모바일에서도 누를 수 있게)
	local exit = Instance.new("TextButton")
	exit.Name = "Exit"
	exit.AnchorPoint = Vector2.new(1, 1)
	exit.Position = UDim2.new(1, 0, 1, -8)
	exit.Size = UDim2.fromOffset(0, 40)
	exit.AutomaticSize = Enum.AutomaticSize.X
	exit.BackgroundColor3 = Palette.CreamLight
	exit.Font = FONT
	exit.TextSize = 18
	exit.TextColor3 = Palette.ToastBrown
	exit.Text = T("ui.exit")
	exit.Visible = false
	exit.Parent = safe
	corner(exit, UDim.new(1, 0))
	stroke(exit)
	pad(exit, 16, 0)
	exit.Activated:Connect(function()
		Net.get("Kitchen"):FireServer("exit")
	end)
	refs.exit = exit

	-- 밖에 있을 때: 내 트럭 주방으로 바로 들어가기 (마을을 헤매지 않게)
	local enter = Instance.new("TextButton")
	enter.Name = "EnterKitchen"
	enter.AnchorPoint = Vector2.new(0.5, 1)
	enter.Position = UDim2.new(0.5, 0, 1, -14)
	enter.Size = UDim2.fromOffset(240, 54)
	enter.BackgroundColor3 = Palette.ButterYellow
	enter.Font = FONT
	enter.TextSize = 22
	enter.TextColor3 = Palette.ToastBrown
	enter.Text = T("ui.goKitchen")
	enter.Visible = false
	enter.Parent = safe
	corner(enter, UDim.new(1, 0))
	stroke(enter, 0.2)
	enter.Activated:Connect(function()
		Net.get("Kitchen"):FireServer("enter")
	end)
	refs.enter = enter

	-- 주방 조작 안내 (좌하단)
	local controls = label(safe, T("ui.controls"), 14, Palette.BrownSoft)
	controls.Name = "Controls"
	controls.AnchorPoint = Vector2.new(0, 1)
	controls.Position = UDim2.new(0, 0, 1, -8)
	controls.BackgroundColor3 = Palette.CreamLight
	controls.BackgroundTransparency = 0.2
	controls.Visible = false
	corner(controls, UDim.new(0, 10))
	pad(controls, 10, 6)
	refs.controls = controls

	local heldInput
	UserInputService.InputEnded:Connect(function(input)
		if input == heldInput then
			heldInput = nil
			CameraController.setButtonDirection(0)
		end
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		heldInput = nil
		CameraController.setButtonDirection(0)
	end)

	-- 시점 돌리기 버튼 (모바일은 크게, PC는 보조용으로 작게)
	local function panButton(name, text, anchorX, dir)
		local b = Instance.new("TextButton")
		b.Name = name
		b.AnchorPoint = Vector2.new(anchorX, 0.5)
		b.Position = UDim2.new(anchorX, 0, 0.55, 0)
		b.Size = mobile and UDim2.fromOffset(MOBILE_HIT, MOBILE_HIT) or UDim2.fromOffset(40, 40)
		b.BackgroundColor3 = Palette.CreamLight
		b.BackgroundTransparency = 0.25
		b.Font = Enum.Font.GothamBlack
		b.TextSize = mobile and 20 or 18
		b.TextColor3 = Palette.ToastBrown
		b.Text = text
		b.Visible = false
		b.Parent = safe
		corner(b, UDim.new(1, 0))
		stroke(b)
		b.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1 then
				heldInput = input
				CameraController.setButtonDirection(dir)
			end
		end)
		b.MouseLeave:Connect(function()
			if heldInput and heldInput.UserInputType == Enum.UserInputType.MouseButton1 then
				heldInput = nil
				CameraController.setButtonDirection(0)
			end
		end)
		return b
	end
	refs.panLeft = panButton("LookLeft", "◀", 0, -1)
	refs.panRight = panButton("LookRight", "▶", 1, 1)

	-- 도움말(지금 할 일) 켜기/끄기
	local help = Instance.new("TextButton")
	help.Name = "HelpButton"
	help.AnchorPoint = Vector2.new(1, 0)
	help.Position = UDim2.new(1, -158, 0, 48)
	help.Size = UDim2.fromOffset(120, 38)
	help.BackgroundColor3 = Palette.CreamLight
	help.Font = FONT
	help.TextSize = 15
	help.TextColor3 = Palette.ToastBrown
	help.Text = T("ui.help")
	help.Parent = safe
	corner(help, UDim.new(1, 0))
	stroke(help)
	help.Activated:Connect(CoachPanel.toggleHelp)
	refs.help = help

	local guide = mobile and mountMobile(safe, cash, status) or nil
	CoachPanel.init(gui, guide)
	player:GetAttributeChangedSignal("TruckId"):Connect(HUD.refreshKitchen)
	player:GetAttributeChangedSignal("StaffOnDuty"):Connect(function() HUD.setOrders(orders) end)

	-- 속성 연결
	player:GetAttributeChangedSignal("Cash"):Connect(HUD.refreshCash)
	player:GetAttributeChangedSignal("Held"):Connect(HUD.refreshHeld)
	player:GetAttributeChangedSignal("InKitchen"):Connect(HUD.refreshKitchen)
	player:GetAttributeChangedSignal("StoreOpen"):Connect(HUD.refreshStatus)
	HUD.refreshCash()
	HUD.refreshHeld()
	HUD.refreshKitchen()
	HUD.refreshStatus()

	Net.get("Orders").OnClientEvent:Connect(HUD.setOrders)
	Net.get("Notify").OnClientEvent:Connect(function(key, args, tone)
		HUD.notify(T(key, args), tone)
		if key == "notify.menuUnlocked" then HUD.showUnlock(T(key, args)) end
	end)

	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.2 then
			acc = 0
			HUD.updateTimers()
		end
	end)
end

----------------------------------------------------------------------------- 갱신

local lastCash = nil
function HUD.refreshCash()
	local cash = player:GetAttribute("Cash") or 0
	refs.cashText.Text = Localize.money(cash)
	if lastCash and cash > lastCash then
		refs.cashText.TextColor3 = Palette.SageGreen
		TweenService:Create(refs.cashText, TweenInfo.new(0.8), { TextColor3 = Palette.ToastBrown }):Play()
	end
	lastCash = cash
end

function HUD.refreshHeld()
	local kind = player:GetAttribute("Held")
	local inKitchen = player:GetAttribute("InKitchen") == true
	refs.held.Visible = inKitchen
	if kind and kind ~= "" then
		refs.heldText.Text = T("ui.holding", { item = T("item." .. kind) })
	else
		refs.heldText.Text = T("ui.empty")
	end
end

function HUD.refreshKitchen()
	local inKitchen = player:GetAttribute("InKitchen") == true
	refs.crosshair.Visible = false
	refs.settingsButton.Visible = inKitchen
	if not inKitchen then
		refs.settingsPanel.Visible = false
		player:SetAttribute("CameraSettingsOpen", false)
	end
	refs.exit.Visible = inKitchen
	for _, card in refs.orderList:GetChildren() do
		local pickup = card:FindFirstChild("Pickup")
		if pickup then pickup.Interactable = inKitchen end
		local handoff = card:FindFirstChild("StaffHandoff")
		if handoff then handoff.Interactable = inKitchen end
	end
	refs.orderList.Visible = #orders > 0 or (inKitchen and not refs.mobile)
	refs.enter.Visible = not inKitchen and player:GetAttribute("TruckId") ~= nil
	refs.controls.Visible = inKitchen and not refs.mobile
	refs.panLeft.Visible = inKitchen
	refs.panRight.Visible = inKitchen
	if not inKitchen then
		HUD.setHint(nil)
	end
	HUD.refreshHeld()
end

function HUD.refreshStatus()
	local open = player:GetAttribute("StoreOpen") == true
	refs.statusText.Text = open and T("ui.open") or T("ui.closed")
	refs.statusDot.BackgroundColor3 = open and Palette.SageGreen or Palette.TomatoRed
end

local currentHint = nil
local function containsPoint(gui, point)
	local pos, size = gui.AbsolutePosition, gui.AbsoluteSize
	return point.X >= pos.X and point.Y >= pos.Y and point.X < pos.X + size.X and point.Y < pos.Y + size.Y
end

function HUD.isMobile(): boolean
	return refs.mobile
end

function HUD.pointerOverUI(point: Vector2, fromMouse: boolean?): boolean
	if fromMouse then point -= GuiService:GetGuiInset() end
	if refs.progression.Visible or refs.recipeBook.Visible or refs.settingsPanel.Visible or CoachPanel.welcomeOpen() then return true end
	if refs.mobile then
		for _, gui in refs.gui.Parent:GetGuiObjectsAtPosition(point.X, point.Y) do
			if gui:IsDescendantOf(refs.gui) and (gui:IsA("GuiButton") or gui == refs.orderList) then
				return true
			end
		end
		return false
	end
	for _, gui in refs.gui:GetDescendants() do
		if gui:IsA("GuiButton") and gui.Visible and containsPoint(gui, point) then
			local ancestor = gui.Parent
			local visible = true
			while ancestor and ancestor ~= refs.gui do
				if ancestor:IsA("GuiObject") and not ancestor.Visible then visible = false break end
				ancestor = ancestor.Parent
			end
			if visible then return true end
		end
	end
	return false
end

function HUD.setHint(text: string?)
	if text == currentHint then
		return
	end
	currentHint = text
	refs.hint.Visible = text ~= nil and text ~= ""
	refs.hintText.Text = text or ""
end

local toastCounter = 0
local unlockCounter = 0
function HUD.showUnlock(text: string)
	unlockCounter += 1
	local token = unlockCounter
	refs.unlockText.Text = "★  " .. text
	refs.unlockBanner.Visible = true
	local scale = refs.unlockBanner:FindFirstChildOfClass("UIScale")
	if not scale then
		scale = Instance.new("UIScale")
		scale.Parent = refs.unlockBanner
	end
	scale.Scale = 0.7
	TweenService:Create(scale, TweenInfo.new(0.28, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	task.delay(4, function()
		if token == unlockCounter then refs.unlockBanner.Visible = false end
	end)
end

function HUD.notify(text: string, tone: string?)
	local f = pill("Toast", refs.toasts)
	f.Size = UDim2.fromOffset(0, refs.mobile and 30 or 36)
	toastCounter += 1
	f.LayoutOrder = -toastCounter -- 최신 알림이 위로
	if tone == "good" then
		f.BackgroundColor3 = Palette.ButterYellow
	elseif tone == "bad" then
		f.BackgroundColor3 = Color3.fromHex("F3D2C8")
	end
	local l = label(f, text, refs.mobile and 14 or 18)
	if refs.mobile then
		f.AutomaticSize = Enum.AutomaticSize.None
		f.Size = UDim2.new(1, -96, 0, 32)
		l.AutomaticSize = Enum.AutomaticSize.None
		l.Size = UDim2.fromScale(1, 1)
		l.TextWrapped = true
	end
	l.Position = UDim2.fromScale(0, 0.5)
	l.AnchorPoint = Vector2.new(0, 0.5)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.8
	scale.Parent = f
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	local limit = refs.mobile and 1 or 4
	local items = {}
	for _, c in refs.toasts:GetChildren() do
		if c:IsA("Frame") then
			table.insert(items, c)
		end
	end
	if #items > limit then
		table.sort(items, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for i = limit + 1, #items do
			items[i]:Destroy()
		end
	end
	task.delay(2.6, function()
		if f.Parent then
			TweenService:Create(f, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
			TweenService:Create(l, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			task.wait(0.32)
			f:Destroy()
		end
	end)
end

----------------------------------------------------------------------------- 주문 카드

local STATUS_COLOR = {
	Waiting = Palette.CreamShade,
	Accepted = Palette.ButterYellow,
	Cooking = Color3.fromHex("F0C9A0"),
	Ready = Palette.SageGreen,
	AwaitingPickup = Palette.ButterYellow,
	Rejected = Color3.fromHex("E8B8AC"),
	Served = Palette.SageGreen,
	Cancelled = Color3.fromHex("E8B8AC"),
}

local function explodedPreview(parent: Instance, layers: { any })
	local view = Instance.new("ViewportFrame")
	view.Name = "ExplodedView"
	view.Position = UDim2.fromOffset(8, 34)
	view.Size = UDim2.fromOffset(100, 84)
	view.BackgroundColor3 = Palette.CreamShade
	view.BackgroundTransparency = 0.35
	view.Ambient = Color3.fromRGB(255, 245, 224)
	view.LightColor = Color3.fromRGB(255, 250, 236)
	view.LightDirection = Vector3.new(-1, -2, -1)
	view.Parent = parent
	corner(view, UDim.new(0, 6))
	local world = Instance.new("WorldModel")
	world.Parent = view
	local gap = 0.34
	local total = #layers * gap
	for i, layer in layers do
		local kind = type(layer) == "table" and layer.kind or layer
		local food = ItemVisuals.build(kind)
		food.Parent = world
		food:PivotTo(CFrame.new(0, (i - 1) * gap - total / 2, 0))
	end
	local camera = Instance.new("Camera")
	camera.CFrame = CFrame.lookAt(Vector3.new(3.5, 3.0, 4.8), Vector3.zero)
	camera.FieldOfView = 42
	camera.Parent = view
	view.CurrentCamera = camera
end

local function makeCard(t)
	local card = Instance.new("Frame")
	card.Name = "Order" .. t.id
	card.BackgroundColor3 = Palette.CreamLight
	card.BackgroundTransparency = 0.05
	local menu = Menu.Items[t.menuId]
	card.Size = UDim2.fromOffset(270, 122)
	card:SetAttribute("Language", locale())
	card.Parent = refs.orderList
	corner(card, UDim.new(0, 14))
	stroke(card)

	local title = label(card, "", 18)
	title.Name = "Title"
	title.Position = UDim2.fromOffset(114, 7)
	title.Size = UDim2.new(1, -122, 0, 26)
	title.TextSize = 16
	title.TextTruncate = Enum.TextTruncate.AtEnd
	local chip = Instance.new("TextLabel")
	chip.Name = "Chip"
	chip.Position = UDim2.fromOffset(114, 33)
	chip.Size = UDim2.fromOffset(0, 19)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Font = FONT
	chip.TextSize = 11
	chip.TextColor3 = Palette.ToastBrown
	chip.Parent = card
	corner(chip, UDim.new(1, 0))
	pad(chip, 8, 0)
	if menu then explodedPreview(card, menu.layers) end

	local fulfilment = label(card, "", 12, Palette.BrownDeep)
	fulfilment.Name = "Fulfilment"
	fulfilment.Position = UDim2.fromOffset(114, 55)
	fulfilment.Size = UDim2.new(1, -122, 0, 18)
	fulfilment.TextTruncate = Enum.TextTruncate.AtEnd
	if t.channel == "Delivery" then
		local function decision(action, x, color)
			local b = Instance.new("TextButton")
			b.Name = action
			b.BackgroundColor3 = color
			b.TextColor3 = Palette.BrownDeep
			b.Font = FONT
			b.Size = UDim2.fromOffset(66, 22)
			b.Position = UDim2.fromOffset(x, 94)
			b.TextSize = 12
			b.Text = T("delivery." .. action)
			b.Parent = card
			corner(b)
			b.Activated:Connect(function() Net.get("Orders"):FireServer(action, t.id) end)
		end
		decision("accept", 114, Palette.SageGreen)
		decision("reject", 187, Palette.CreamShade)
	end
	if player:GetAttribute("VenueType") == "Shop" then
		local pickup = Instance.new("TextButton")
		pickup.Name = "Pickup"
		pickup.Size = UDim2.fromOffset(68, 20)
		pickup.AnchorPoint = Vector2.new(1, 0)
		pickup.Position = UDim2.new(1, -8, 1, -27)
		pickup.BackgroundColor3 = Palette.SageGreen
		pickup.TextColor3 = Palette.BrownDeep
		pickup.Font = FONT
		pickup.TextSize = 11
		pickup.Text = T(t.channel == "Delivery" and "delivery.stage" or "shop.serve")
		pickup.Interactable = player:GetAttribute("InKitchen") == true
		pickup.Parent = card
		corner(pickup)
		pickup.Activated:Connect(function()
			if not player:GetAttribute("InKitchen") or player:GetAttribute("ProgressionOpen")
				or player:GetAttribute("RecipeBookOpen") or player:GetAttribute("CameraSettingsOpen") then return end
			local trucks = workspace:FindFirstChild("Trucks")
			local venueId = player:GetAttribute("TruckId")
			local shop = trucks and venueId and trucks:FindFirstChild("Shop_" .. venueId)
			local shelf = shop and shop:FindFirstChild("ServicePickup")
			if shelf then Net.get("Interact"):FireServer(shelf, nil, t.id) end
		end)
	end

	local handoff = Instance.new("TextButton")
	handoff.Name = "StaffHandoff"
	handoff.Size = t.channel == "Delivery" and UDim2.fromOffset(77, 20) or UDim2.new(1, -122, 0, 20)
	handoff.Position = UDim2.new(0, 114, 1, -27)
	handoff.BackgroundColor3 = Palette.ButterYellow
	handoff.TextColor3 = Palette.BrownDeep
	handoff.Font = FONT
	handoff.TextSize = 13
	handoff.Text = T("staff.handoff")
	handoff.Interactable = player:GetAttribute("InKitchen") == true
	handoff.Visible = false
	handoff.Parent = card
	corner(handoff)
	handoff.Activated:Connect(function()
		if not player:GetAttribute("InKitchen") or player:GetAttribute("ProgressionOpen")
			or player:GetAttribute("RecipeBookOpen") or player:GetAttribute("CameraSettingsOpen") then return end
		local trucks = workspace:FindFirstChild("Trucks")
		local id = player:GetAttribute("TruckId")
		local venueModel = trucks and id and (trucks:FindFirstChild("FoodTruck_" .. id) or trucks:FindFirstChild("Shop_" .. id))
		local shelf = venueModel and venueModel:FindFirstChild("StaffHandoff")
		if shelf then Net.get("Interact"):FireServer(shelf, nil, t.id) end
	end)

	local timer = label(card, "", 12, Palette.ToastBrown)
	timer.Name = "Timer"
	timer.Position = UDim2.fromOffset(114, 77)
	timer.Size = UDim2.new(1, -122, 0, 17)
	timer.TextXAlignment = Enum.TextXAlignment.Left
	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.BackgroundColor3 = Palette.CreamShade
	barBack.Position = UDim2.new(0, 114, 1, -7)
	barBack.Size = UDim2.new(1, -122, 0, 4)
	barBack.Parent = card
	corner(barBack, UDim.new(1, 0))
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BackgroundColor3 = Palette.SageGreen
	bar.Size = UDim2.fromScale(1, 1)
	bar.Parent = barBack
	corner(bar, UDim.new(1, 0))

	local s = Instance.new("UIScale")
	s.Scale = 0.85
	s.Parent = card
	TweenService:Create(s, TweenInfo.new(0.2, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	return card
end

function HUD.setOrders(list)
	orders = list or {}
	local alive = {}
	for i, t in orders do
		local name = "Order" .. t.id
		alive[name] = true
		local card = refs.orderList:FindFirstChild(name)
		if card and (card:GetAttribute("Language") ~= locale() or card:GetAttribute("MenuId") ~= t.menuId) then
			card:Destroy()
			card = nil
		end
		card = card or makeCard(t)
		card:SetAttribute("MenuId", t.menuId)
		card.LayoutOrder = i
		local menu = Menu.Items[t.menuId]
		card.Title.Text = string.format("#%d  %s ×%d", t.number, menu and T(menu.nameKey) or t.menuId, t.quantity or 1)
		card.Chip.Text = T("status." .. t.status)
		card.Chip.BackgroundColor3 = STATUS_COLOR[t.status] or Palette.CreamShade
		card:SetAttribute("Deadline", t.deadline)
		card:SetAttribute("Total", t.patienceTotal)
		card:SetAttribute("Status", t.status)
		local actionable = t.status == "Accepted" or t.status == "Cooking" or t.status == "Ready"
		local pickup = card:FindFirstChild("Pickup")
		local handoff = actionable and player:GetAttribute("StaffOnDuty") == true
		local delivery = t.channel == "Delivery"
		if pickup then pickup.Visible = actionable and (delivery or not handoff) end
		if delivery then
			card.accept.Visible = t.status == "Waiting"
			card.reject.Visible = t.status == "Waiting"
		end
		card.StaffHandoff.Visible = handoff
		card.Size = UDim2.fromOffset(270, 122)
		local channel = T("channel." .. (t.channel or "Verbal"))
		local detail
		if t.staffAssigned then
			detail = T("staff.badge")
		elseif t.prepaid then
			detail = T("channel.prepaid")
		elseif not delivery then
			detail = T("shop." .. (t.fulfilment or "Takeout"))
		end
		card.Fulfilment.Text = detail and (channel .. " · " .. detail) or channel
	end
	for _, c in refs.orderList:GetChildren() do
		if c:IsA("Frame") and not alive[c.Name] then
			c:Destroy()
		end
	end
	refs.orderList.Visible = #orders > 0 or (player:GetAttribute("InKitchen") == true and not refs.mobile)
	HUD.updateTimers()
end

function HUD.updateTimers()
	local now = workspace:GetServerTimeNow()
	for _, card in refs.orderList:GetChildren() do
		if card:IsA("Frame") then
			local deadline = card:GetAttribute("Deadline")
			local total = card:GetAttribute("Total")
			local status = card:GetAttribute("Status")
			local bar = card.BarBack.Bar
			if deadline and total and status ~= "Served" and status ~= "Cancelled" and status ~= "Rejected" then
				local f = math.clamp((deadline - now) / total, 0, 1)
				card.Timer.Text = string.format("%02d:%02d", math.floor(math.max(deadline - now, 0) / 60), math.floor(math.max(deadline - now, 0) % 60))
				card.Timer.TextColor3 = f > 0.35 and Palette.ToastBrown or Palette.TomatoRed
				bar.Size = UDim2.fromScale(f, 1)
				bar.BackgroundColor3 = f > 0.35 and Palette.SageGreen or Palette.TomatoRed
			elseif status ~= "Cancelled" and status ~= "Rejected" then
				card.Timer.Text = ""
				-- 시간 제한 없는 주문(튜토리얼)과 완료 주문은 가득 찬 막대
				bar.Size = UDim2.fromScale(1, 1)
				bar.BackgroundColor3 = Palette.SageGreen
			else
				card.Timer.Text = ""
				bar.Size = UDim2.fromScale(0, 1)
			end
		end
	end
end

return HUD
