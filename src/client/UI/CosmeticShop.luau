--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Config.Cosmetics)
local Palette = require(Shared.Config.Palette)
local Net = require(Shared.Constants.Net)
local Localize = require(Shared.Localization.Localize)
local Appearance = require(Shared.Visuals.CosmeticVisuals)

local Shop = {}

local messages = {
	purchased = "cosmetic.msg.purchased",
	owned = "cosmetic.msg.owned",
	noCash = "cosmetic.msg.noCash",
	offline = "cosmetic.msg.offline",
	disabled = "cosmetic.msg.disabled",
	verify = "cosmetic.msg.verify",
	savePending = "cosmetic.msg.savePending",
}

local Kit = require(script.Parent.Kit)
local UIImage = require(script.Parent.UIImage)
local Theme = require(script.Parent.Theme)

local function rounded(object, radius)
	Kit.corner(object, UDim.new(0, radius + 2))
end

local function control(class, parent, pos, size, textSize)
	local gui = Instance.new(class)
	gui.Position, gui.Size = pos, size
	gui.TextColor3 = Palette.BrownDeep
	gui.Font = Enum.Font.GothamBold
	gui.TextSize = textSize
	gui.TextWrapped = true
	gui.BackgroundTransparency = class == "TextLabel" and 1 or 0
	gui.BackgroundColor3 = Palette.CreamShade
	gui.Parent = parent
	if class == "TextButton" then
		rounded(gui, 10)
		Kit.stroke(gui, 0.72)
		Kit.press(gui)
		gui.AutoButtonColor = false
	end
	return gui
end

function Shop.mount(parent, player)
	local function tr(ko, en)
		return player:GetAttribute("Language") == "en" and en or ko
	end
	local function T(key, args)
		return Localize.get(player:GetAttribute("Language") or "ko", key, args)
	end

	local remote = Net.get("Cosmetics")
	local shade = Instance.new("Frame")
	shade.Name = "CosmeticShop"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Theme.Color.Overlay
	shade.BackgroundTransparency = 0.45
	shade.ZIndex = 30
	shade.Active = true
	shade.Visible = false
	shade.Parent = parent

	local panel = Instance.new("Frame")
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.new(1, -24, 1, -24)
	panel.BackgroundColor3 = Palette.CreamLight
	panel.Parent = shade
	rounded(panel, 16)
	local bounds = Instance.new("UISizeConstraint")
	bounds.MaxSize = Vector2.new(560, 440)
	bounds.Parent = panel

	local title = control("TextLabel", panel, UDim2.fromOffset(12, 4), UDim2.new(1, -68, 0, 40), 22)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local close = control("TextButton", panel, UDim2.new(1, -48, 0, 4), UDim2.fromOffset(40, 40), 22)
	close.Text = "×"
	local cash = control("TextButton", panel, UDim2.fromOffset(12, 48), UDim2.new(0.5, -16, 0, 40), 14)
	local robux = control("TextButton", panel, UDim2.new(0.5, 4, 0, 48), UDim2.new(0.5, -16, 0, 40), 14)

	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(12, 96)
	list.Size = UDim2.new(0.45, -16, 1, -138)
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.fromOffset(0, 0)
	list.ScrollBarThickness = 4
	list.BackgroundTransparency = 1
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 4)
	layout.Parent = list

	local detail = Instance.new("Frame")
	detail.Position = UDim2.new(0.45, 4, 0, 96)
	detail.Size = UDim2.new(0.55, -16, 1, -138)
	detail.BackgroundColor3 = Palette.MilkCream
	detail.Parent = panel
	rounded(detail, 12)

	local preview = Instance.new("ViewportFrame")
	preview.Size = UDim2.new(1, 0, 1, -96)
	preview.BackgroundTransparency = 1
	preview.Ambient = Palette.CreamLight
	preview.Parent = detail
	local camera = Instance.new("Camera")
	camera.FieldOfView = 32
	camera.Parent = preview
	preview.CurrentCamera = camera
	local scene = Instance.new("WorldModel")
	scene.Parent = preview
	local caption = control("TextLabel", detail, UDim2.new(0, 4, 1, -96), UDim2.new(1, -8, 0, 46), 14)
	local action = control("TextButton", detail, UDim2.new(0, 4, 1, -48), UDim2.new(1, -8, 0, 44), 14)
	local status = control("TextLabel", panel, UDim2.new(0, 12, 1, -40), UDim2.new(1, -24, 0, 40), 13)

	local state, passes, prompting, response, mockRobux
	local selected, shown, useCash = nil, nil, true
	local buttons = {}
	local render
	for i, id in Catalog.order do
		local button = control("TextButton", list, UDim2.fromOffset(0, 0), UDim2.new(1, -6, 0, 44), 14)
		button.LayoutOrder = i
		buttons[id] = button
		button.Activated:Connect(function()
			selected, response = id, nil
			render()
		end)
	end

	local function refreshPreview()
		local model = scene:FindFirstChildOfClass("Model")
		if not model or preview.AbsoluteSize.Y == 0 then return end
		local cf, size = model:GetBoundingBox()
		local aspect = preview.AbsoluteSize.X / preview.AbsoluteSize.Y
		local distance = math.max(size.Magnitude, 0.1) * 2.2 / math.max(0.25, math.min(1, aspect))
		camera.CFrame = CFrame.lookAt(cf.Position + Vector3.new(0.45, 0.32, -1).Unit * distance, cf.Position)
	end
	preview:GetPropertyChangedSignal("AbsoluteSize"):Connect(refreshPreview)

	local function currentAction(id)
		local item = Catalog.items[id]
		if not state then return nil, T("cosmetic.loading") end
		if state.cash[id] or state.passes[id] then
			if not item.slot then return nil, T("cosmetic.owned") end
			if state.equipped[item.slot] == id then return "unequip", T("cosmetic.unequip") end
			return "equip", T("cosmetic.equip")
		end
		if item.cash then
			local price = Localize.money(item.cash)
			return "buy", T("cosmetic.buy", { price = price })
		end
		if mockRobux then return "buy", T("cosmetic.simulate") end
		if not passes[id] then return nil, T("cosmetic.unavailable") end
		if prompting then return nil, T("cosmetic.purchaseOpen") end
		return "buy", T("cosmetic.viewRobux")
	end

	render = function()
		UIImage.setText(title, T("cosmetic.shopRow"), "lbl_cosmetics_shop")
		cash.Text = T("cosmetic.cash")
		robux.Text = T("cosmetic.robux")
		cash.BackgroundColor3 = useCash and Palette.ButterYellow or Palette.CreamShade
		robux.BackgroundColor3 = useCash and Palette.CreamShade or Palette.ButterYellow
		for _, id in Catalog.order do
			local item = Catalog.items[id]
			local button = buttons[id]
			button.Visible = (item.cash ~= nil) == useCash
			if button.Visible and not selected then selected = id end
			button.Text = tr(item.ko, item.en)
			button.BackgroundColor3 = id == selected and Palette.ButterYellow or Palette.CreamShade
		end
		local item = Catalog.items[selected]
		caption.Text = item.slot and tr(item.ko, item.en)
			or T("cosmetic.staffSlot")
		if shown ~= selected then
			shown = selected
			scene:ClearAllChildren()
			if item.slot then
				Appearance.preview(selected).Parent = scene
				refreshPreview()
			end
		end
		local verb, label = currentAction(selected)
		local price = verb == "buy" and item.cash
		if price then
			UIImage.priceButton(action, label, "lbl_buy", "₩" .. Localize.money(price))
		else
			UIImage.priceButton(action, label, verb == "equip" and "lbl_apply" or nil)
		end
		action.Interactable = verb ~= nil
		action.BackgroundColor3 = verb and Palette.ButterYellow or Palette.CreamShade
		local message = messages[response]
		status.Text = message and T(message)
			or T("cosmetic.balance") .. "  ₩" .. Localize.money(player:GetAttribute("Cash") or 0)
	end

	local function selectCurrency(isCash)
		useCash, selected, response = isCash, nil, nil
		list.CanvasPosition = Vector2.zero
		render()
	end
	cash.Activated:Connect(function() selectCurrency(true) end)
	robux.Activated:Connect(function() selectCurrency(false) end)
	local function closeShop()
		shade.Visible = false
		player:SetAttribute("CosmeticShopOpen", false)
		player:SetAttribute("ProgressionOpen", false)
	end
	close.Activated:Connect(closeShop)
	action.Activated:Connect(function()
		local verb = currentAction(selected)
		if verb then remote:FireServer(verb, selected) end
	end)
	remote.OnClientEvent:Connect(function(data, ids, promptOpen, result, simulation)
		state, passes, prompting, response, mockRobux = data, ids, promptOpen, result, simulation
		if shade.Visible then
			render()
			if result == "purchased" then Kit.pop(detail, 1.05) elseif result == "noCash" then Kit.shake(panel) end
		end
	end)
	for _, name in { "Cash", "Language" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if shade.Visible then render() end
		end)
	end

	return function()
		if not shade.Visible then Kit.open(shade, panel) end
		player:SetAttribute("CosmeticShopOpen", true)
		player:SetAttribute("ProgressionOpen", true)
		response = nil
		render()
		remote:FireServer("view")
	end, function()
		if shade.Visible then closeShop() end
	end
end

return Shop
