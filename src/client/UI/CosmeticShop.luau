--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Catalog = require(Shared.Config.Cosmetics)
local Palette = require(Shared.Config.Palette)
local Net = require(Shared.Constants.Net)
local Localize = require(Shared.Localization.Localize)
local Appearance = require(Shared.Visuals.CosmeticVisuals)

local Shop = {}

local messages = {
	purchased = { "구매 완료", "Purchased" },
	owned = { "이미 보유 중", "Already owned" },
	noCash = { "게임머니가 부족합니다", "Not enough game cash" },
	offline = { "저장소에 연결되면 구매할 수 있습니다", "Purchases require a data connection" },
	disabled = { "로벅스 판매 준비 중", "Robux sales unavailable" },
	verify = { "구매 확인 중입니다. 잠시 후 다시 열어 주세요", "Verification pending. Reopen the shop shortly." },
	savePending = { "저장 재시도 대기 중", "Waiting to retry save" },
}

local function rounded(object, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = object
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
	if class == "TextButton" then rounded(gui, 8) end
	return gui
end

function Shop.mount(parent, player)
	local function tr(ko, en)
		return player:GetAttribute("Language") == "en" and en or ko
	end

	local remote = Net.get("Cosmetics")
	local shade = Instance.new("Frame")
	shade.Name = "CosmeticShop"
	shade.Size = UDim2.fromScale(1, 1)
	shade.BackgroundColor3 = Palette.ToastBrown
	shade.BackgroundTransparency = 0.35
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
		if not state then return nil, tr("불러오는 중", "Loading…") end
		if state.cash[id] or state.passes[id] then
			if not item.slot then return nil, tr("보유 중", "Owned") end
			if state.equipped[item.slot] == id then return "unequip", tr("해제", "Unequip") end
			return "equip", tr("장착", "Equip")
		end
		if item.cash then
			local price = "₩" .. Localize.money(item.cash)
			return "buy", tr(price .. " 구매", "Buy · " .. price)
		end
		if mockRobux then return "buy", tr("무료 모의 구매", "Simulate purchase") end
		if not passes[id] then return nil, tr("판매 준비 중", "Unavailable") end
		if prompting then return nil, tr("결제 창 확인", "Purchase open") end
		return "buy", tr("Robux 가격 확인", "View Robux price")
	end

	render = function()
		title.Text = tr("꾸미기 상점", "Cosmetic shop")
		cash.Text = tr("게임머니", "Game cash")
		robux.Text = tr("로벅스", "Robux")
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
			or tr("트럭과 매장에 고용 한도 +1", "+1 hiring slot per venue")
		if shown ~= selected then
			shown = selected
			scene:ClearAllChildren()
			if item.slot then
				Appearance.preview(selected).Parent = scene
				refreshPreview()
			end
		end
		local verb, label = currentAction(selected)
		action.Text = label
		action.Interactable = verb ~= nil
		action.BackgroundColor3 = verb and Palette.ButterYellow or Palette.CreamShade
		local message = messages[response]
		status.Text = message and tr(message[1], message[2])
			or tr("보유 게임머니", "Game cash") .. "  ₩" .. Localize.money(player:GetAttribute("Cash") or 0)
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
		if shade.Visible then render() end
	end)
	for _, name in { "Cash", "Language" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if shade.Visible then render() end
		end)
	end

	return function()
		shade.Visible = true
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
