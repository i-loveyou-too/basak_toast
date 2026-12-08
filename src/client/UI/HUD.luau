--!nonstrict
-- 기본 HUD (GDD 18장): 보유 현금, 영업 상태, 주문 목록, 커서 상호작용 안내, 들고 있는 재료
-- 밀크 크림 배경 · 둥근 모서리 · 따뜻한 브라운 텍스트 · 화면을 가리지 않는 작은 크기

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalizationService = game:GetService("LocalizationService")
local GuiService = game:GetService("GuiService")
local TextService = game:GetService("TextService")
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
local Cooking = require(Shared.Config.Cooking)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local drawIcon = require(script.Parent.MobileIcons)
local StudioDevPanel = require(script.Parent.StudioDevPanel)
local BankPanel = require(script.Parent.BankPanel)
local CosmeticShop = require(script.Parent.CosmeticShop)
local CoachPanel = require(script.Parent.CoachPanel)
local CameraController = require(script.Parent.Parent.Controllers.CameraController)

local player = Players.LocalPlayer
local function locale() return player:GetAttribute("Language") or "ko" end

local HUD = {}
local ICON_HIT = 44
local METER_HEIGHT = 28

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

local function venueName(venueType)
	return T(venueType == "Shop" and "shop.store" or "shop.truck")
end

local function iconButton(parent, name)
	local button = Instance.new("TextButton")
	button.Name = name
	button.AnchorPoint = Vector2.new(1, 0)
	button.Size = UDim2.fromOffset(ICON_HIT, ICON_HIT)
	button.BackgroundTransparency = 1
	button.Text = ""
	button.AutoButtonColor = false
	button.Parent = parent

	local face = Instance.new("Frame")
	face.Name = "Face"
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.5)
	face.Size = UDim2.fromOffset(34, 34)
	face.BackgroundColor3 = Palette.CreamLight
	face.Parent = button
	corner(face, UDim.new(0, 10))
	stroke(face, 0.72)
	drawIcon(button)
	button:GetPropertyChangedSignal("GuiState"):Connect(function()
		local state = button.GuiState
		face.BackgroundColor3 = state == Enum.GuiState.Press and Palette.ButterYellow
			or state == Enum.GuiState.Hover and Palette.MilkCream or Palette.CreamLight
	end)
	return button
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

	local shop = iconButton(safe, "EquipmentShop")
	shop.Visible = false
	local venue = iconButton(safe, "VenueManagement")
	venue.Visible = false
	refs.shopButton, refs.venueButton = shop, venue
	local dev
	if StudioDevPanel.enabled() then
		dev = iconButton(safe, "StudioDevToggle")
		refs.devButton = dev
	end
	local previews = ReplicatedStorage:WaitForChild("VenuePreviews")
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
	local openCosmetics, closeCosmetics = CosmeticShop.mount(refs.gui, player)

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

	local choice = button(footer, "ConfirmMove", Palette.ButterYellow)
	choice.AnchorPoint = Vector2.new(0, 1)
	choice.Position = UDim2.fromScale(0, 1)
	choice.Size = UDim2.new(1, -98, 0, 44)

	local view, summary, result, shopResult, staffResult
	local staffRoster, staffCapacity
	local level, furniture, seats, selected = nil, {}, 0, nil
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
		shopRow("StaffBack", T("staff.title"), T("shop.back"), function() show("venue") end)
		if not staffRoster then
			shopRow("Loading", T("shop.loading"))
			return
		end
		local open = player:GetAttribute("StoreOpen") == true
		local slots = T("staff.slots", { count = #staffRoster, capacity = staffCapacity, wage = Localize.money(Staff.ShiftWage) })
		shopRow("Hire", slots, T("staff.hire", { price = Localize.money(Staff.HireCost) }),
			not open and #staffRoster < staffCapacity and function() staffRemote:FireServer("hire") end or nil)
		if open then
			for _, employee in staffRoster do
				if employee.paid then continue end
				shopRow("Pay", T("staff.unpaid"), T("staff.pay"), function() staffRemote:FireServer("pay") end)
				break
			end
		end
		for _, employee in staffRoster do
			local name = Staff.Names[(employee.id - 1) % #Staff.Names + 1] .. " #" .. employee.id
			local card = row("Employee" .. employee.id, 202, Palette.MilkCream)
			label(card, name, 18, Palette.BrownDeep).Position = UDim2.fromOffset(12, 8)
			local wage = T("staff.wage", { wage = Localize.money(Staff.ShiftWage) })
			label(card, wage, 12).Position = UDim2.fromOffset(12, 31)
			if not open then
				local dismiss = button(card, "Dismiss", Palette.CreamShade)
				dismiss.AnchorPoint = Vector2.new(1, 0)
				dismiss.Position = UDim2.new(1, -9, 0, 6)
				dismiss.Size = UDim2.fromOffset(68, 44)
				dismiss.Text = T("staff.fire")
				dismiss.TextSize = 13
				dismiss.Activated:Connect(function() staffRemote:FireServer("fire", employee.id) end)
			end

			local action = employee.task and T("staff.working", { role = T("staff." .. employee.task) })
				or T("staff.reason." .. employee.reason)
			local activity = label(card, action, 13, Palette.BrownDeep)
			activity.Name = "Activity"
			activity.AutomaticSize = Enum.AutomaticSize.None
			activity.Position = UDim2.fromOffset(8, 53)
			activity.Size = UDim2.new(1, -16, 0, 37)
			activity.TextWrapped = true
			activity.BackgroundTransparency = 0
			activity.BackgroundColor3 = employee.task and Palette.SageGreen or Palette.CreamShade
			corner(activity, UDim.new(0, 8))

			for index, role in Staff.Roles do
				local enabled = employee.roles[role] == true
				local chip = button(card, role, enabled and Palette.ButterYellow or Palette.CreamLight)
				chip.Position = UDim2.new((index - 1) % 3 / 3, 8, 0, 98 + math.floor((index - 1) / 3) * 48)
				chip.Size = UDim2.new(1 / 3, -12, 0, 44)
				chip.TextSize = 12
				chip.TextWrapped = true
				local level = Staff.level(employee.xp[role])
				chip.Text = (enabled and "✓ " or "") .. T("staff." .. role) .. "\nLv. " .. level
				chip.Activated:Connect(function() staffRemote:FireServer("role", employee.id, role, not enabled) end)
			end
		end
	end

	local function moveTo(destination)
		if player:GetAttribute("StoreOpen") then
			show("closeBeforeMove")
			return
		end
		shopRemote:FireServer("select", destination)
	end

	local function venueCard(venueType, owned, active)
		local r = row(venueType, 116, active and Palette.MilkCream or Palette.CreamShade)
		local image = Instance.new("ViewportFrame")
		image.Name = "VenueImage"
		image.Position = UDim2.fromOffset(6, 6)
		image.Size = UDim2.fromOffset(80, 104)
		image.BackgroundColor3 = Palette.CreamLight
		image.Ambient = Color3.fromRGB(150, 142, 134)
		image.LightColor = Color3.fromRGB(185, 178, 168)
		image.LightDirection = Vector3.new(-1, -2, -1)
		image.Parent = r
		corner(image, UDim.new(0, 8))
		local model = previews[venueType]:Clone()
		model.Parent = image
		local center, size = model:GetBoundingBox()
		local camera = Instance.new("Camera")
		camera.FieldOfView = 35
		camera.CFrame = CFrame.lookAt(center.Position + Vector3.new(0.65, 0.45, 1).Unit * size.Magnitude * 1.45, center.Position)
		camera.Parent = image
		image.CurrentCamera = camera

		local info = label(r, owned and venueName(venueType) or T("shop.vacant"), 17, Palette.BrownDeep)
		info.Position = UDim2.fromOffset(94, 9)
		local detail = owned and T("shop.stage", { level = venueType == "Shop" and level or 1 }) or T("shop.unowned")
		if owned and venueType == "Shop" then detail ..= " · " .. T("shop.seats", { seats = seats }) end
		label(r, detail, 13).Position = UDim2.fromOffset(94, 31)
		if owned then
			local state = active and T(player:GetAttribute("StoreOpen") and "ui.open" or "ui.closed") or T("shop.standby")
			label(r, state, 13).Position = UDim2.fromOffset(94, 49)
		end

		local action = button(r, venueType .. "Action", active and Palette.CreamLight or Palette.ButterYellow)
		action.AnchorPoint = Vector2.new(1, 1)
		action.Position = UDim2.new(1, -6, 1, -6)
		action.Size = UDim2.fromOffset(96, 44)
		action.TextSize = 13
		action.TextWrapped = true
		action.Text = T(active and "shop.active" or owned and "shop.select" or "shop.cost", { price = Localize.money(Shop.Price) })
		action.Interactable = not active
		if not active then
			action.Activated:Connect(function()
				if owned then moveTo(venueType) else shopRemote:FireServer("purchase") end
			end)
		end
	end

	local function renderVenue()
		local active = player:GetAttribute("VenueType")
		venueCard("Truck", true, active == "Truck")
		if level == nil then
			shopRow("Loading", T("shop.loading"))
			return
		end
		venueCard("Shop", level > 0, active == "Shop")
		shopRow("Staff", T("staff.title"), T("staff.manage"), function() show("staff") end)
		if level == 0 then return end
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
		if dev then
			dev.Visible = not view and not player:GetAttribute("CameraSettingsOpen") and not player:GetAttribute("RecipeBookOpen")
		end

		if not view then return end
		for _, r in rows do r:Destroy() end
		table.clear(rows)

		local inShop = view == "shop"
		local cash = player:GetAttribute("Cash") or 0
		local manage = view == "venue" or view == "layout"
		local purchased = view == "venuePurchased"
		local notice = view == "closeBeforeMove"
		local prompt = purchased or notice
		local devView = view == "dev"
		bounds.MaxSize = Vector2.new(470, prompt and 260 or 502)
		title.Text = T(prompt and ("shop." .. view) or devView and "dev.title" or view == "staff" and "staff.title"
			or manage and "shop.title" or inShop and "equipment.title" or "ui.shiftTitle")
		balance.Text = T("equipment.balance", { cash = Localize.money(cash) })
		balance.Visible = not prompt and not devView
		close.Text = T(purchased and "shop.later" or "ui.progressionClose")
		choice.Visible = purchased
		choice.Text = T("shop.select")
		nextButton.Text = T("equipment.title")
		nextButton.Visible = view == "receipt"
		status.Visible = inShop or manage or view == "staff"
		status.Text = view == "staff" and (staffResult and T("staff." .. staffResult) or "") or manage and (shopResult and T("shop." .. shopResult) or "") or (result and T("equipment." .. result) or "")
		status.TextColor3 = Palette.BrownDeep

		if prompt then
			local message = label(row("Message", 76, Palette.CreamShade), T("shop." .. view .. "Help"), 15)
			message.AutomaticSize = Enum.AutomaticSize.None
			message.Position = UDim2.fromOffset(12, 0)
			message.Size = UDim2.new(1, -24, 1, 0)
			message.TextWrapped = true
			message.TextXAlignment = Enum.TextXAlignment.Left
		elseif devView then
			for _, args in StudioDevPanel.actions do
				local action, amount = args[1], args[2]
				local run = button(row(action, 44, Palette.CreamShade), "Dev" .. action, Palette.CreamShade)
				run.Size = UDim2.fromScale(1, 1)
				run.Text = T("dev." .. action .. (amount or ""))
				run.Activated:Connect(function() Net.get("StudioDev"):FireServer(action, amount) end)
			end
		elseif view == "staff" then
			renderStaff()
		elseif view == "venue" then
			renderVenue()
		elseif view == "layout" then
			renderLayout()
		elseif inShop then
			local korean = locale() == "ko"
			shopRow("Cosmetics", korean and "꾸미기 상점" or "Cosmetic shop", korean and "둘러보기" or "Browse", function()
				show(nil)
				openCosmetics()
			end)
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
		if nextView then closeCosmetics() end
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
	choice.Activated:Connect(function()
		show("venue")
		moveTo("Shop")
	end)
	if dev then dev.Activated:Connect(function() show("dev") end) end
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
	shopRemote.OnClientEvent:Connect(function(nextLevel, nextFurniture, nextSeats, message, action)
		local boughtFurniture = #nextFurniture > #furniture
		if boughtFurniture then selected = #nextFurniture end
		level, furniture, seats, shopResult = nextLevel, nextFurniture, nextSeats, message
		if action == "purchase" and message == "saved" then
			show("venuePurchased")
		elseif action == "select" and message == "closeFirst" then
			show("closeBeforeMove")
		elseif action == "select" and message == "selected" then
			if view == "venue" then show(nil) end
		else
			render()
		end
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

local function mountIconTooltips(safe, guide, buttons)
	local tooltip = label(safe, "", 14, Palette.BrownDeep)
	tooltip.Name = "IconTooltip"
	tooltip.BackgroundColor3 = Palette.CreamLight
	tooltip.BackgroundTransparency = 0
	tooltip.AutomaticSize = Enum.AutomaticSize.None
	tooltip.TextTruncate = Enum.TextTruncate.AtEnd
	tooltip.ZIndex = 10
	tooltip.Visible = false
	corner(tooltip, UDim.new(0, 8))
	stroke(tooltip, 0.72)
	pad(tooltip, 8, 0)

	local hovered
	local function update()
		tooltip.Visible = hovered ~= nil and hovered[1].Visible
		if not tooltip.Visible then return end

		local button, key, shortcut = table.unpack(hovered)
		tooltip.Text = T(key) .. (shortcut or "")
		local origin, size = safe.AbsolutePosition, safe.AbsoluteSize
		local width = math.min(size.X, TextService:GetTextSize(tooltip.Text, tooltip.TextSize, tooltip.Font, Vector2.new(size.X, 64)).X + 16)
		local height = 28
		local pos = button.AbsolutePosition - origin
		local x = math.max(0, pos.X - width - 4)
		local y = math.clamp(pos.Y + (ICON_HIT - height) / 2, 0, math.max(0, size.Y - height))
		for _, blocker in { guide, refs.orderList } do
			if blocker and blocker.Visible then
				local start, extent = blocker.AbsolutePosition - origin, blocker.AbsoluteSize
				if x < start.X + extent.X and x + width > start.X and y < start.Y + extent.Y and y + height > start.Y then
					local below = start.Y + extent.Y + 4
					y = below + height <= size.Y and below or math.max(0, start.Y - height - 4)
				end
			end
		end
		tooltip.Position = UDim2.fromOffset(x, y)
		tooltip.Size = UDim2.fromOffset(width, height)
	end

	for _, entry in buttons do
		local button = entry[1]
		button.MouseEnter:Connect(function()
			hovered = entry
			update()
		end)
		local function hide()
			if hovered == entry then
				hovered = nil
				update()
			end
		end
		button.MouseLeave:Connect(hide)
		button.Activated:Connect(hide)
		button:GetPropertyChangedSignal("Visible"):Connect(hide)
		button:GetPropertyChangedSignal("AbsolutePosition"):Connect(update)
	end
	player:GetAttributeChangedSignal("Language"):Connect(update)
	for _, object in { safe, guide, refs.orderList } do
		for _, property in { "AbsolutePosition", "AbsoluteSize", "Visible" } do
			object:GetPropertyChangedSignal(property):Connect(update)
		end
	end
end

local function mountTopHUD(safe, cash, status, mobile)
	local guide = Instance.new("Frame")
	guide.Name = "TopGuide"
	guide.BackgroundTransparency = 1
	guide.AnchorPoint = Vector2.new(0.5, 0)
	guide.Position = UDim2.fromScale(0.5, 0)
	guide.AutomaticSize = Enum.AutomaticSize.Y
	guide.Parent = safe
	local guideLayout = Instance.new("UIListLayout")
	guideLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	guideLayout.SortOrder = Enum.SortOrder.LayoutOrder
	guideLayout.Padding = UDim.new(0, 4)
	guideLayout.Parent = guide
	if mobile then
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
	end

	local buttons = { refs.recipeButton, refs.settingsButton, refs.shopButton, refs.venueButton, refs.help, refs.exit }
	if refs.devButton then table.insert(buttons, refs.devButton) end

	for _, meter in { cash, status } do
		local padding = meter:FindFirstChildOfClass("UIPadding")
		padding.PaddingLeft, padding.PaddingRight = UDim.new(0, 8), UDim.new(0, 8)
	end
	refs.cashText.TextSize, refs.statusText.TextSize = 14, 14
	cash.Coin.Size = UDim2.fromOffset(16, 16)
	cash.Coin.Position = UDim2.new(0, 0, 0.5, -8)
	refs.cashText.Position = UDim2.new(0, 22, 0.5, 0)
	refs.statusText.Position = UDim2.new(0, 18, 0.5, 0)
	if mobile then
		refs.toasts.Position = UDim2.new(0.5, 0, 1, -44)
		refs.toasts.Size = UDim2.new(1, 0, 0, 36)
		local toastBounds = Instance.new("UISizeConstraint")
		toastBounds.MaxSize = Vector2.new(456, 36)
		toastBounds.Parent = refs.toasts
	end
	refs.settingsPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	refs.settingsPanel.Position = UDim2.fromScale(0.5, 0.5)
	refs.settingsPanel.ZIndex = 20

	local meters = {
		{ cash, refs.cashText, 22 },
		{ status, refs.statusText, 18 },
	}
	for _, entry in meters do
		local meter, text = table.unpack(entry)
		meter.AutomaticSize = Enum.AutomaticSize.None
		text.AutomaticSize = Enum.AutomaticSize.None
		text.TextTruncate = Enum.TextTruncate.AtEnd
		text.TextXAlignment = Enum.TextXAlignment.Left
	end

	local settingsScale = Instance.new("UIScale")
	settingsScale.Parent = refs.settingsPanel
	local function resize()
		local width, height = safe.AbsoluteSize.X, safe.AbsoluteSize.Y
		if width <= 0 or height <= 0 then return end
		local meterWidth = 0
		for _, entry in meters do
			local meter, text, inset = table.unpack(entry)
			local measured = TextService:GetTextSize(text.Text, text.TextSize, text.Font, Vector2.new(width, 64)).X
			local textWidth = math.min(measured + 2, math.max(0, math.floor((width - 8) / 2) - inset - 16))
			text.Size = UDim2.fromOffset(textWidth, METER_HEIGHT)
			local meterSize = textWidth + inset + 16
			meter.Size = UDim2.fromOffset(meterSize, METER_HEIGHT)
			meterWidth = math.max(meterWidth, meterSize)
		end
		local centerWidth = width - 2 * (meterWidth + 8)
		local stacked = width < 540 or centerWidth < 240
		guide.Size = UDim2.fromOffset(math.min(mobile and 360 or 560, stacked and width or centerWidth), 0)
		local meterY = stacked and guide.AbsoluteSize.Y + 4 or 0
		cash.Position = UDim2.fromOffset(0, meterY)
		status.Position = UDim2.new(1, 0, 0, meterY)
		local railY = meterY + METER_HEIGHT + 4
		local rows = math.min(#buttons, math.max(1, math.floor((height - railY) / ICON_HIT)))
		for i, button in buttons do
			local row = (i - 1) % rows
			local column = math.floor((i - 1) / rows)
			button.Position = UDim2.new(1, -column * ICON_HIT, 0, railY + row * ICON_HIT)
		end

		if mobile then
			local arrowY = math.min(math.max(math.floor(height * 0.56), railY + ICON_HIT / 2), height - ICON_HIT / 2)
			local railBottom = railY + rows * ICON_HIT
			local rightInset = arrowY - ICON_HIT / 2 < railBottom and math.ceil(#buttons / rows) * ICON_HIT or 0
			refs.panLeft.Position = UDim2.fromOffset(0, arrowY)
			refs.panRight.Position = UDim2.new(1, -rightInset, 0, arrowY)
		end
		settingsScale.Scale = math.min(1, height / 290)
	end
	for _, entry in meters do
		entry[2]:GetPropertyChangedSignal("Text"):Connect(resize)
	end
	guide:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	safe:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
	resize()
	return guide
end

-- 주문 카드 규격 (PC 기준 고정 크기). 모바일/작은 화면은 목록 전체에 UIScale을 걸어 비율을 유지한 채 줄인다.
local CARD_W, CARD_H = 110, 150
local ACTION_H, ACTION_GAP = 24, 4
local ORDER_GAP = 10
local LIST_PAD = 3
local MIN_ORDER_SCALE = 0.7

-- 조상까지 모두 보이는 GUI인지 확인 (숨겨진 버튼은 배치 계산에서 뺀다)
local function shownOnScreen(object)
	if not object or not object.Parent then return false end
	local node = object
	while node and node:IsA("GuiObject") do
		if not node.Visible then return false end
		node = node.Parent
	end
	return node ~= nil and (not node:IsA("ScreenGui") or node.Enabled)
end

local function orderSideControls(cash, status)
	return {
		cash, status, refs.recipeButton, refs.settingsButton, refs.help, refs.shopButton,
		refs.venueButton, refs.exit, refs.devButton, refs.panLeft, refs.panRight,
	}
end

local function mountOrders(gui, guide, cash, status)
	local layer = Instance.new("ScreenGui")
	layer.Name = "BasakOrders"
	layer.ResetOnSpawn = false
	-- CoreUISafeInsets: 로블록스 기본 메뉴(상단 바)와 노치 영역을 자동으로 피한다.
	layer.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	layer.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
	layer.DisplayOrder = -1
	layer.Parent = gui.Parent

	local area = Instance.new("Frame")
	area.Size = UDim2.fromScale(1, 1)
	area.BackgroundTransparency = 1
	area.Parent = layer

	local list = Instance.new("ScrollingFrame")
	list.Name = "Orders"
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.AutomaticCanvasSize = Enum.AutomaticSize.X
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = Palette.BrownSoft
	list.ScrollingDirection = Enum.ScrollingDirection.X
	list.ElasticBehavior = Enum.ElasticBehavior.WhenScrollable
	list.Visible = false
	list.Parent = area
	local listPadding = Instance.new("UIPadding")
	for _, side in { "PaddingLeft", "PaddingRight", "PaddingTop", "PaddingBottom" } do
		listPadding[side] = UDim.new(0, LIST_PAD)
	end
	listPadding.Parent = list
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Top
	layout.Padding = UDim.new(0, ORDER_GAP)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	local listScale = Instance.new("UIScale")
	listScale.Parent = list
	refs.orderList = list

	local blockers = orderSideControls(cash, status)

	local function resize()
		local width, height = area.AbsoluteSize.X, area.AbsoluteSize.Y
		if width <= 0 or height <= 0 then return end
		local origin = area.AbsolutePosition
		local count, hasActions = 0, false
		for _, slot in list:GetChildren() do
			if slot:IsA("Frame") then
				count += 1
				hasActions = hasActions or slot.Actions.Visible
			end
		end
		local slotHeight = CARD_H + (hasActions and ACTION_GAP + ACTION_H or 0)
		for _, slot in list:GetChildren() do
			if slot:IsA("Frame") then slot.Size = UDim2.fromOffset(CARD_W, slotHeight) end
		end
		local designHeight = slotHeight + LIST_PAD * 2
		-- 카드 줄이 화면 높이의 30%를 넘지 않게 해 조리 시야를 지킨다.
		local scale = math.clamp(height * 0.3 / designHeight, MIN_ORDER_SCALE, 1)

		-- 주문 카드가 화면 맨 위 중앙을 차지하고, 튜토리얼 안내(guide)는 카드 바로 아래로 내린다.
		-- 좁은 화면에서 보유금/상태가 안내 아래로 쌓인 경우에만 기존처럼 그 아래에 카드를 둔다.
		local stacked = cash.Position.Y.Offset > 0
		local y = 8
		if stacked then
			y = math.max(8, cash.AbsolutePosition.Y + cash.AbsoluteSize.Y - origin.Y + 6)
		end

		local edge = refs.mobile and 4 or 12
		local available = width - edge * 2
		for _ = 1, 4 do
			local top, bottom = origin.Y + y, origin.Y + y + designHeight * scale
			local left, right, lowest = edge, edge, nil
			for _, blocker in blockers do
				if shownOnScreen(blocker) then
					local p, s = blocker.AbsolutePosition, blocker.AbsoluteSize
					if s.X > 0 and s.Y > 0 and p.Y < bottom and p.Y + s.Y > top then
						if p.X + s.X / 2 < origin.X + width / 2 then
							left = math.max(left, p.X + s.X - origin.X + 8)
						else
							right = math.max(right, origin.X + width - p.X + 8)
						end
						lowest = math.max(lowest or 0, p.Y + s.Y - origin.Y + 6)
					end
				end
			end
			-- 화면 상단 중앙 정렬을 유지하기 위해 좌우 여백은 큰 쪽에 맞춘다.
			available = width - 2 * math.max(left, right)
			if refs.mobile then
				-- 모바일: 카드 3장이 한 화면에 들어오도록 비율을 유지하며 축소
				local three = 3 * CARD_W + 2 * ORDER_GAP + 2 * LIST_PAD
				scale = math.clamp(math.min(scale, available / three), MIN_ORDER_SCALE, 1)
			end
			if available >= (CARD_W + 2 * LIST_PAD) * scale or not lowest then break end
			-- 양옆 요소 때문에 카드 한 장도 못 들어가면 그 요소들 아래로 내린다.
			y = lowest
		end

		local contentWidth = count * CARD_W + math.max(0, count - 1) * ORDER_GAP + 2 * LIST_PAD
		local maxWidth = math.max(CARD_W + 2 * LIST_PAD, available / scale)
		local overflow = contentWidth > maxWidth
		listScale.Scale = scale
		list.Position = UDim2.new(0.5, 0, 0, y)
		-- 넘치면 가로 스크롤 (스크롤바 자리를 카드 아래에 따로 둔다)
		list.Size = UDim2.fromOffset(math.min(contentWidth, maxWidth), designHeight + (overflow and 6 or 0))
		list.Visible = count > 0

		local guideY = 0
		if not stacked and count > 0 then
			local listBottom = origin.Y + y + (designHeight + (overflow and 6 or 0)) * scale
			local parentTop = guide.AbsolutePosition.Y - guide.Position.Y.Offset
			guideY = math.max(0, math.floor(listBottom + 8 - parentTop))
		end
		if guide.Position.Y.Offset ~= guideY then guide.Position = UDim2.new(0.5, 0, 0, guideY) end
	end

	local queued = false
	local function schedule()
		if queued then return end
		queued = true
		task.defer(function()
			queued = false
			resize()
		end)
	end
	local watched = { area, guide }
	cash:GetPropertyChangedSignal("Position"):Connect(schedule)
	for _, blocker in blockers do table.insert(watched, blocker) end
	for _, object in watched do
		if object then
			object:GetPropertyChangedSignal("AbsoluteSize"):Connect(schedule)
			object:GetPropertyChangedSignal("AbsolutePosition"):Connect(schedule)
			object:GetPropertyChangedSignal("Visible"):Connect(schedule)
		end
	end
	refs.layoutOrders = resize
end

function HUD.init()
	local mobile = UserInputService.TouchEnabled and (not UserInputService.KeyboardEnabled
		or UserInputService.PreferredInput == Enum.PreferredInput.Touch)
	refs.mobile = mobile
	local gui = Instance.new("ScreenGui")
	gui.Name = "BasakHUD"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.SafeAreaCompatibility = Enum.SafeAreaCompatibility.None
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
	refs.bankPanel = BankPanel.mount(safe)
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
	local recipeButton = iconButton(safe, "RecipeBookButton")
	refs.recipeButton = recipeButton
	local settingsButton = iconButton(safe, "CameraSettingsButton")
	refs.settingsButton = settingsButton

	local settingsPanel = Instance.new("Frame")
	settingsPanel.Name = "CameraSettings"
	settingsPanel.Size = UDim2.fromOffset(230, 290)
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
		refs.controls.Text = T("ui.controls")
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
	local exit = iconButton(safe, "Exit")
	exit.Visible = false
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

	if mobile then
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

		-- 모바일 시점 돌리기 버튼
		local function panButton(name, text, anchorX, dir)
			local b = Instance.new("TextButton")
			b.Name = name
			b.AnchorPoint = Vector2.new(anchorX, 0.5)
			b.Position = UDim2.new(anchorX, 0, 0.55, 0)
			b.Size = UDim2.fromOffset(ICON_HIT, ICON_HIT)
			b.BackgroundColor3 = Palette.CreamLight
			b.BackgroundTransparency = 0.25
			b.Font = Enum.Font.GothamBlack
			b.TextSize = 20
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
	end

	-- 도움말(지금 할 일) 켜기/끄기
	local help = iconButton(safe, "HelpButton")
	help.Activated:Connect(CoachPanel.toggleHelp)
	refs.help = help

	local guide = mountTopHUD(safe, cash, status, mobile)
	CoachPanel.init(gui, guide, mobile)
	mountOrders(gui, guide, cash, status)
	if not mobile then
		local entries = {
			{ recipeButton, "ui.recipeBook", "  [B]" },
			{ settingsButton, "ui.cameraSettings" },
			{ refs.shopButton, "equipment.title" },
			{ refs.venueButton, "shop.title" },
			{ help, "ui.help" },
			{ exit, "ui.exit" },
		}
		if refs.devButton then table.insert(entries, { refs.devButton, "dev.title" }) end
		mountIconTooltips(safe, guide, entries)
	end
	player:GetAttributeChangedSignal("TruckId"):Connect(HUD.refreshKitchen)
	player:GetAttributeChangedSignal("VenueType"):Connect(HUD.refreshKitchen)
	player:GetAttributeChangedSignal("StaffOnDuty"):Connect(function() HUD.setOrders(orders) end)

	-- 속성 연결
	player:GetAttributeChangedSignal("Cash"):Connect(HUD.refreshCash)
	player:GetAttributeChangedSignal("Held"):Connect(HUD.refreshHeld)
	player:GetAttributeChangedSignal("InKitchen"):Connect(HUD.refreshKitchen)
	for _, attr in { "StoreOpen", "VenueType", "Language" } do
		player:GetAttributeChangedSignal(attr):Connect(HUD.refreshStatus)
	end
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
	for _, slot in refs.orderList:GetChildren() do
		if slot:IsA("Frame") then
			local pickup = slot.Actions:FindFirstChild("Pickup")
			if pickup then pickup.Interactable = inKitchen end
			slot.Actions.StaffHandoff.Interactable = inKitchen
		end
	end
	refs.enter.Visible = not inKitchen and player:GetAttribute("TruckId") ~= nil and player:GetAttribute("VenueType") ~= "Shop"
	refs.controls.Visible = inKitchen and not refs.mobile
	if refs.mobile then
		refs.panLeft.Visible = inKitchen
		refs.panRight.Visible = inKitchen
	end
	if not inKitchen then
		HUD.setHint(nil)
	end
	HUD.refreshHeld()
end

function HUD.refreshStatus()
	local open = player:GetAttribute("StoreOpen") == true
	local state = T(open and "ui.open" or "ui.closed")
	local venue = player:GetAttribute("VenueType")
	refs.statusText.Text = venue and (venueName(venue) .. " · " .. state) or state
	refs.statusDot.BackgroundColor3 = open and Palette.SageGreen or Palette.TomatoRed
end

local currentHint = nil
function HUD.isMobile(): boolean
	return refs.mobile
end

function HUD.pointerOverUI(point: Vector2, fromMouse: boolean?): boolean
	if fromMouse then point -= GuiService:GetGuiInset() end
	if refs.bankPanel.Visible then return true end
	if player:GetAttribute("CosmeticShopOpen") then return true end
	if refs.progression.Visible or refs.recipeBook.Visible or refs.settingsPanel.Visible or CoachPanel.welcomeOpen() then return true end
	for _, gui in refs.gui.Parent:GetGuiObjectsAtPosition(point.X, point.Y) do
		if gui == refs.orderList or (gui:IsA("GuiButton") and gui:IsDescendantOf(refs.gui)) then
			return true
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
-- 세로형 미니 카드 110×150 (PC 기준). 모든 요소는 고정 오프셋으로 배치해 글자가 영역을 벗어나지 않게 한다.
--  상단 4~22   : 주문번호 · (키오스크 표시) · 식사/포장 배지
--  중앙 26~104 : 3D 토스트 분해도
--  하단 106~146: 메뉴명 / 수량 · 남은 시간 / 시간 게이지

local CARD_PAD = 7
local VIEW_TOP, VIEW_H = 26, 78
local VIEW_W = CARD_W - 12
local VIEW_FOV = 30
local VIEW_FILL = 0.94 -- 분해도가 미리보기 칸을 채우는 비율
local VIEW_DIR = Vector3.new(0.42, 0.62, 1).Unit -- 앞쪽 위에서 비스듬히 내려다보는 시점
local LAYER_GAP = 0.34 -- 재료 사이 간격 (층 구분이 확실히 보이도록)
local LAYER_YAW = math.rad(28)
local URGENT_SECONDS = 30

local TIME_OK_BG, TIME_OK_TEXT = Color3.fromHex("E3EAD9"), Color3.fromHex("5F7A52")
local TIME_URGENT_BG, TIME_URGENT_TEXT = Color3.fromHex("F7DCD2"), Color3.fromHex("B5523A")
local VIEW_BG = Color3.fromHex("F1E6D5")

-- 모델 BoundingBox의 8개 꼭짓점이 모두 화면 안에 들어오는 최소 거리로 카메라를 둔다.
local function fitCamera(camera: Camera, bounds: CFrame, size: Vector3, aspect: number)
	local look = CFrame.lookAt(VIEW_DIR, Vector3.zero)
	local right, up, forward = look.RightVector, look.UpVector, look.LookVector
	local tanV = math.tan(math.rad(camera.FieldOfView / 2)) * VIEW_FILL
	local tanH = tanV * aspect
	local half = size / 2
	local distance = 0
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for _, sz in { -1, 1 } do
				local corner = bounds:VectorToWorldSpace(Vector3.new(sx * half.X, sy * half.Y, sz * half.Z))
				local depth = corner:Dot(forward)
				distance = math.max(distance,
					math.abs(corner:Dot(up)) / tanV - depth,
					math.abs(corner:Dot(right)) / tanH - depth)
			end
		end
	end
	camera.CFrame = CFrame.lookAt(bounds.Position + VIEW_DIR * distance, bounds.Position)
end

local function explodedPreview(parent: Instance, layers: { any })
	local view = Instance.new("ViewportFrame")
	view.Name = "ExplodedView"
	view.Position = UDim2.fromOffset((CARD_W - VIEW_W) / 2, VIEW_TOP)
	view.Size = UDim2.fromOffset(VIEW_W, VIEW_H)
	view.BorderSizePixel = 0
	view.BackgroundColor3 = VIEW_BG
	-- 이전 값(Ambient 133 + Light 187)은 윗면이 하얗게 날아갔다. 합이 255 근처가 되도록 낮추고
	-- 빛을 카메라 쪽 위에서 비춰 윗면/옆면 명암 차이로 층이 구분되게 한다.
	view.Ambient = Color3.fromRGB(110, 102, 96)
	view.LightColor = Color3.fromRGB(196, 188, 178)
	view.LightDirection = Vector3.new(-0.5, -1, -0.7)
	view.Parent = parent
	corner(view, UDim.new(0, 8))

	local world = Instance.new("WorldModel")
	world.Parent = view
	local stack = Instance.new("Model")
	stack.Parent = world
	local y = 0
	for _, layer in layers do
		local kind = type(layer) == "table" and layer.kind or layer
		local food = ItemVisuals.build(kind)
		food.Parent = stack
		food:PivotTo(CFrame.new(0, y, 0) * CFrame.Angles(0, LAYER_YAW, 0))
		y += (Cooking.LayerHeight[kind] or 0.12) + LAYER_GAP
		local cooked = Cooking.Colors[kind]
		for _, part in food:GetDescendants() do
			if part:IsA("BasePart") then
				part.CastShadow = false
				if cooked and not part:GetAttribute("KeepColor") and part.Transparency < 1 then
					part.Color = cooked.perfect
				end
			end
		end
	end

	local camera = Instance.new("Camera")
	camera.FieldOfView = VIEW_FOV
	local bounds, size = stack:GetBoundingBox()
	fitCamera(camera, bounds, size, VIEW_W / VIEW_H)
	camera.Parent = view
	view.CurrentCamera = camera
end

local function cardText(parent, name, size, x, y, width, height, alignment, color)
	local text = Instance.new("TextLabel")
	text.Name = name
	text.BackgroundTransparency = 1
	text.Font = FONT
	text.Text = ""
	text.TextColor3 = color or Palette.BrownDeep
	text.Position = UDim2.fromOffset(x, y)
	text.Size = UDim2.fromOffset(width, height)
	text.TextXAlignment = alignment or Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Center
	-- 한 줄 고정: 칸보다 길면 글자 크기를 줄여 맞춘다 (칸 밖으로 넘치지 않음)
	text.TextWrapped = false
	text.TextScaled = true
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = size
	limit.MinTextSize = 8
	limit.Parent = text
	text.Parent = parent
	return text
end

local function makeCard(t)
	local slot = Instance.new("Frame")
	slot.Name = "Order" .. t.id
	slot.BackgroundTransparency = 1
	slot.Size = UDim2.fromOffset(CARD_W, CARD_H)
	slot:SetAttribute("Language", locale())
	slot.Parent = refs.orderList

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.Size = UDim2.fromOffset(CARD_W, CARD_H)
	card.BackgroundColor3 = Palette.CreamLight
	card.ClipsDescendants = true
	card.Parent = slot
	corner(card, UDim.new(0, 12))
	local edge = stroke(card, 0.45)
	edge.Name = "Edge"
	edge.Thickness = 1.5
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

	-- 상단: 주문번호 (+ 키오스크 표시)
	local head = Instance.new("Frame")
	head.Name = "Head"
	head.BackgroundTransparency = 1
	head.Position = UDim2.fromOffset(CARD_PAD, 4)
	head.Size = UDim2.fromOffset(44, 18)
	head.Parent = card
	local headLayout = Instance.new("UIListLayout")
	headLayout.FillDirection = Enum.FillDirection.Horizontal
	headLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headLayout.Padding = UDim.new(0, 3)
	headLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headLayout.Parent = head
	local number = label(head, "#" .. t.number, 15, Palette.BrownDeep)
	number.Name = "Number"
	number.LayoutOrder = 1
	if t.channel == "Kiosk" then
		local mark = label(head, Channels.Devices.Kiosk.mark, 10, Palette.CreamLight)
		mark.Name = "ChannelMark"
		mark.LayoutOrder = 2
		mark.AutomaticSize = Enum.AutomaticSize.None
		mark.Size = UDim2.fromOffset(13, 13)
		mark.BackgroundTransparency = 0
		mark.BackgroundColor3 = Palette.BrownSoft
		corner(mark, UDim.new(0, 4))
	end

	-- 상단 오른쪽: 식사/포장/배달 배지 (아이콘 + 짧은 글자)
	local badge = Instance.new("Frame")
	badge.Name = "FulfilmentBadge"
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = UDim2.new(1, -6, 0, 5)
	badge.Size = UDim2.fromOffset(52, 17)
	badge.BackgroundColor3 = Palette.MilkCream
	badge.Parent = card
	corner(badge, UDim.new(1, 0))
	cardText(badge, "Fulfilment", 11, 3, 0, 46, 17, Enum.TextXAlignment.Center)

	local menu = Menu.Items[t.menuId]
	if menu then explodedPreview(card, menu.layers) end

	-- 하단: 메뉴명 / 수량 · 남은 시간 / 게이지
	local inner = CARD_W - CARD_PAD * 2
	cardText(card, "Title", 14, CARD_PAD, 106, inner, 16)
	cardText(card, "Quantity", 14, CARD_PAD, 124, 34, 15)
	local timePill = Instance.new("Frame")
	timePill.Name = "TimePill"
	timePill.AnchorPoint = Vector2.new(1, 0)
	timePill.Position = UDim2.new(1, -CARD_PAD + 1, 0, 123)
	timePill.Size = UDim2.fromOffset(52, 17)
	timePill.BackgroundColor3 = TIME_OK_BG
	timePill.Parent = card
	corner(timePill, UDim.new(1, 0))
	cardText(timePill, "Time", 12, 3, 0, 46, 17, Enum.TextXAlignment.Center, TIME_OK_TEXT)

	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.BackgroundColor3 = Palette.CreamShade
	barBack.Position = UDim2.fromOffset(CARD_PAD, CARD_H - 8)
	barBack.Size = UDim2.fromOffset(inner, 4)
	barBack.Parent = card
	corner(barBack, UDim.new(1, 0))
	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = Palette.SageGreen
	bar.Size = UDim2.fromScale(1, 1)
	bar.Parent = barBack
	corner(bar, UDim.new(1, 0))

	-- 주문 버튼은 카드 아래 별도 줄에 두어 모든 카드의 미리보기 크기를 같게 유지한다.
	local actions = Instance.new("Frame")
	actions.Name = "Actions"
	actions.BackgroundTransparency = 1
	actions.Position = UDim2.fromOffset(0, CARD_H + ACTION_GAP)
	actions.Size = UDim2.fromOffset(CARD_W, ACTION_H)
	actions.Visible = false
	actions.Parent = slot
	local actionLayout = Instance.new("UIListLayout")
	actionLayout.FillDirection = Enum.FillDirection.Horizontal
	actionLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	actionLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actionLayout.Padding = UDim.new(0, 4)
	actionLayout.Parent = actions
	local function actionButton(name, caption, color)
		local button = Instance.new("TextButton")
		button.Name = name
		button.LayoutOrder = #actions:GetChildren()
		button.Size = UDim2.new(1, 0, 1, 0)
		button.BackgroundColor3 = color
		button.TextColor3 = Palette.BrownDeep
		button.Font = FONT
		button.Text = caption
		button.TextScaled = true
		button.TextWrapped = false
		button.AutoButtonColor = true
		button.Parent = actions
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 12
		limit.MinTextSize = 8
		limit.Parent = button
		pad(button, 4, 0)
		corner(button, UDim.new(0, 7))
		stroke(button, 0.75).Thickness = 1
		return button
	end

	if t.channel == "Delivery" then
		local function decision(action, color)
			local button = actionButton(action, T("delivery." .. action), color)
			button.Activated:Connect(function() Net.get("Orders"):FireServer(action, t.id) end)
		end
		decision("accept", Palette.SageGreen)
		decision("reject", Palette.CreamShade)
	end
	if player:GetAttribute("VenueType") == "Shop" then
		local pickup = actionButton("Pickup", T(t.channel == "Delivery" and "delivery.stage" or "shop.serve"), Palette.SageGreen)
		pickup.Interactable = player:GetAttribute("InKitchen") == true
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

	local handoff = actionButton("StaffHandoff", T("staff.handoff"), Palette.ButterYellow)
	handoff.Interactable = player:GetAttribute("InKitchen") == true
	handoff.Activated:Connect(function()
		if not player:GetAttribute("InKitchen") or player:GetAttribute("ProgressionOpen")
			or player:GetAttribute("RecipeBookOpen") or player:GetAttribute("CameraSettingsOpen") then return end
		local trucks = workspace:FindFirstChild("Trucks")
		local id = player:GetAttribute("TruckId")
		local venueModel = trucks and id and (trucks:FindFirstChild("FoodTruck_" .. id) or trucks:FindFirstChild("Shop_" .. id))
		local shelf = venueModel and venueModel:FindFirstChild("StaffHandoff")
		if shelf then Net.get("Interact"):FireServer(shelf, nil, t.id) end
	end)

	-- 새 주문이 들어오면 살짝 튀어나오며 눈에 띄게 한다.
	local pop = Instance.new("UIScale")
	pop.Scale = 0.85
	pop.Parent = card
	TweenService:Create(pop, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()

	return slot
end

local function shortMenuName(menuId)
	local key = "menu.short." .. menuId
	local short = T(key)
	if short ~= key then return short end
	local menu = Menu.Items[menuId]
	return menu and T(menu.nameKey) or menuId
end

function HUD.setOrders(list)
	orders = list or {}
	local alive = {}
	for i, t in orders do
		local name = "Order" .. t.id
		alive[name] = true
		local slot = refs.orderList:FindFirstChild(name)
		if slot and (slot:GetAttribute("Language") ~= locale() or slot:GetAttribute("MenuId") ~= t.menuId) then
			slot:Destroy()
			slot = nil
		end
		slot = slot or makeCard(t)
		slot:SetAttribute("MenuId", t.menuId)
		slot.LayoutOrder = i

		local card = slot.Card
		local delivery = t.channel == "Delivery"
		local dineIn = t.fulfilment == "DineIn"
		card.Title.Text = shortMenuName(t.menuId)
		card.Quantity.Text = "×" .. (t.quantity or 1)
		local badge = card.FulfilmentBadge
		if delivery then
			badge.Fulfilment.Text = "🛵 " .. T("order.delivery")
			badge.BackgroundColor3 = Palette.ButterYellow
		elseif dineIn then
			badge.Fulfilment.Text = "🍴 " .. T("order.dine")
			badge.BackgroundColor3 = Palette.MilkCream
		else
			badge.Fulfilment.Text = "🛍 " .. T("order.takeout")
			badge.BackgroundColor3 = Palette.MilkCream
		end
		card:SetAttribute("Deadline", t.deadline)
		card:SetAttribute("Total", t.patienceTotal)
		card:SetAttribute("Status", t.status)

		local actions = slot.Actions
		local actionable = t.status == "Accepted" or t.status == "Cooking" or t.status == "Ready"
		local handoff = actionable and player:GetAttribute("StaffOnDuty") == true
		local pickup = actions:FindFirstChild("Pickup")
		local showPickup = pickup ~= nil and actionable and (delivery or not handoff)
		local decide = delivery and t.status == "Waiting"
		if pickup then pickup.Visible = showPickup end
		if delivery then
			actions.accept.Visible = decide
			actions.reject.Visible = decide
		end
		actions.StaffHandoff.Visible = handoff
		actions.Visible = showPickup or handoff or decide
		local split = decide or (showPickup and handoff)
		for _, button in actions:GetChildren() do
			if button:IsA("TextButton") then
				button.Size = split and UDim2.new(0.5, -2, 1, 0) or UDim2.fromScale(1, 1)
			end
		end
	end
	for _, slot in refs.orderList:GetChildren() do
		if slot:IsA("Frame") and not alive[slot.Name] then
			slot:Destroy()
		end
	end
	refs.layoutOrders()
	HUD.updateTimers()
end

function HUD.updateTimers()
	local now = workspace:GetServerTimeNow()
	for _, slot in refs.orderList:GetChildren() do
		if slot:IsA("Frame") then
			local card = slot.Card
			local deadline = card:GetAttribute("Deadline")
			local total = card:GetAttribute("Total")
			local status = card:GetAttribute("Status")
			local bar = card.BarBack.Bar
			local pill = card.TimePill
			local edge = card.Edge
			local timed = deadline and total and status ~= "Served" and status ~= "Cancelled" and status ~= "Rejected"
			local left = timed and math.max(0, math.ceil(deadline - now)) or 0
			local urgent = timed and left <= URGENT_SECONDS
			if timed and status ~= "AwaitingPickup" then
				pill.Time.Text = string.format("%02d:%02d", math.floor(left / 60), left % 60)
			else
				-- 시간 제한이 없는 주문(튜토리얼)·기사 대기 등은 상태를 보여 준다.
				pill.Time.Text = status and T("status." .. status) or ""
			end
			pill.BackgroundColor3 = urgent and TIME_URGENT_BG or TIME_OK_BG
			pill.Time.TextColor3 = urgent and TIME_URGENT_TEXT or TIME_OK_TEXT

			if timed then
				local f = math.clamp((deadline - now) / total, 0, 1)
				bar.Size = UDim2.fromScale(f, 1)
				bar.BackgroundColor3 = urgent and Palette.TomatoRed or (f > 0.35 and Palette.SageGreen or Palette.ButterDeep)
			elseif status ~= "Cancelled" and status ~= "Rejected" then
				-- 시간 제한 없는 주문(튜토리얼)과 완료 주문은 가득 찬 막대
				bar.Size = UDim2.fromScale(1, 1)
				bar.BackgroundColor3 = Palette.SageGreen
			else
				bar.Size = UDim2.fromScale(0, 1)
			end

			-- 30초 이하: 빨간 테두리 / 완성: 초록 테두리
			if urgent then
				edge.Color, edge.Thickness, edge.Transparency = Palette.TomatoRed, 2.5, 0
			elseif status == "Ready" then
				edge.Color, edge.Thickness, edge.Transparency = Palette.SageGreen, 2.5, 0
			else
				edge.Color, edge.Thickness, edge.Transparency = Palette.ToastBrown, 1.5, 0.45
			end
		end
	end
end

return HUD
