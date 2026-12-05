--!nonstrict
-- 기본 HUD (GDD 18장): 보유 현금, 영업 상태, 주문 목록, 상호작용 안내, 들고 있는 재료, 조준점
-- 밀크 크림 배경 · 둥근 모서리 · 따뜻한 브라운 텍스트 · 화면을 가리지 않는 작은 크기

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalizationService = game:GetService("LocalizationService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local Menu = require(Shared.Recipes.Menu)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)

local player = Players.LocalPlayer
local locale = LocalizationService.RobloxLocaleId

local HUD = {}

local FONT = Enum.Font.FredokaOne
local refs = {}
local orders = {}

local function T(key, args)
	return Localize.get(locale, key, args)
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

----------------------------------------------------------------------------- 생성

function HUD.init()
	local gui = Instance.new("ScreenGui")
	gui.Name = "BasakHUD"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = player:WaitForChild("PlayerGui")
	refs.gui = gui

	local safe = Instance.new("Frame")
	safe.Name = "Safe"
	safe.BackgroundTransparency = 1
	safe.Size = UDim2.new(1, -32, 1, -32)
	safe.Position = UDim2.fromOffset(16, 16)
	safe.Parent = gui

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

	-- 주문 목록 (좌측)
	local list = Instance.new("Frame")
	list.Name = "Orders"
	list.BackgroundTransparency = 1
	list.Position = UDim2.fromOffset(0, 100)
	list.Size = UDim2.new(0, 230, 1, -260)
	list.Parent = safe
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	refs.orderList = list

	-- 조준점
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
	toasts.AnchorPoint = Vector2.new(0.5, 0)
	toasts.Position = UDim2.new(0.5, 0, 0, 56)
	toasts.Size = UDim2.fromOffset(520, 200)
	toasts.Parent = safe
	local tl = Instance.new("UIListLayout")
	tl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tl.Padding = UDim.new(0, 6)
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Parent = toasts
	refs.toasts = toasts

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
	exit.Text = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and T("ui.exitTouch") or T("ui.exit")
	exit.Visible = false
	exit.Parent = safe
	corner(exit, UDim.new(1, 0))
	stroke(exit)
	pad(exit, 16, 0)
	exit.Activated:Connect(function()
		Net.get("Kitchen"):FireServer("exit")
	end)
	refs.exit = exit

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
	refs.crosshair.Visible = inKitchen
	refs.exit.Visible = inKitchen
	refs.orderList.Visible = inKitchen or #orders > 0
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
function HUD.setHint(text: string?)
	if text == currentHint then
		return
	end
	currentHint = text
	refs.hint.Visible = text ~= nil and text ~= ""
	refs.hintText.Text = text or ""
end

local toastCounter = 0
function HUD.notify(text: string, tone: string?)
	local f = pill("Toast", refs.toasts)
	f.Size = UDim2.fromOffset(0, 36)
	toastCounter += 1
	f.LayoutOrder = -toastCounter -- 최신 알림이 위로
	if tone == "good" then
		f.BackgroundColor3 = Palette.ButterYellow
	elseif tone == "bad" then
		f.BackgroundColor3 = Color3.fromHex("F3D2C8")
	end
	local l = label(f, text, 18)
	l.Position = UDim2.fromScale(0, 0.5)
	l.AnchorPoint = Vector2.new(0, 0.5)
	local scale = Instance.new("UIScale")
	scale.Scale = 0.8
	scale.Parent = f
	TweenService:Create(scale, TweenInfo.new(0.18, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	-- 최대 4개
	local items = {}
	for _, c in refs.toasts:GetChildren() do
		if c:IsA("Frame") then
			table.insert(items, c)
		end
	end
	if #items > 4 then
		table.sort(items, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		for i = 5, #items do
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
	Served = Palette.SageGreen,
	Cancelled = Color3.fromHex("E8B8AC"),
}

local function makeCard(t)
	local card = Instance.new("Frame")
	card.Name = "Order" .. t.id
	card.BackgroundColor3 = Palette.CreamLight
	card.BackgroundTransparency = 0.05
	card.Size = UDim2.new(1, 0, 0, 64)
	card.Parent = refs.orderList
	corner(card, UDim.new(0, 14))
	stroke(card)

	local title = label(card, "", 18)
	title.Name = "Title"
	title.Position = UDim2.fromOffset(12, 8)
	local chip = Instance.new("TextLabel")
	chip.Name = "Chip"
	chip.AnchorPoint = Vector2.new(1, 0)
	chip.Position = UDim2.new(1, -10, 0, 9)
	chip.Size = UDim2.fromOffset(0, 22)
	chip.AutomaticSize = Enum.AutomaticSize.X
	chip.Font = FONT
	chip.TextSize = 14
	chip.TextColor3 = Palette.ToastBrown
	chip.Parent = card
	corner(chip, UDim.new(1, 0))
	pad(chip, 8, 0)

	local barBack = Instance.new("Frame")
	barBack.Name = "BarBack"
	barBack.BackgroundColor3 = Palette.CreamShade
	barBack.Position = UDim2.new(0, 12, 1, -16)
	barBack.Size = UDim2.new(1, -24, 0, 6)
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
		local card = refs.orderList:FindFirstChild(name) or makeCard(t)
		card.LayoutOrder = i
		local menu = Menu.Items[t.menuId]
		card.Title.Text = string.format("#%d  %s", t.number, menu and T(menu.nameKey) or t.menuId)
		card.Chip.Text = T("status." .. t.status)
		card.Chip.BackgroundColor3 = STATUS_COLOR[t.status] or Palette.CreamShade
		card:SetAttribute("Deadline", t.deadline)
		card:SetAttribute("Total", t.patienceTotal)
		card:SetAttribute("Status", t.status)
	end
	for _, c in refs.orderList:GetChildren() do
		if c:IsA("Frame") and not alive[c.Name] then
			c:Destroy()
		end
	end
	refs.orderList.Visible = (player:GetAttribute("InKitchen") == true) or #orders > 0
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
			if deadline and total and status ~= "Served" and status ~= "Cancelled" then
				local f = math.clamp((deadline - now) / total, 0, 1)
				bar.Size = UDim2.fromScale(f, 1)
				bar.BackgroundColor3 = f > 0.35 and Palette.SageGreen or Palette.TomatoRed
			else
				bar.Size = UDim2.fromScale(status == "Served" and 1 or 0, 1)
			end
		end
	end
end

return HUD
