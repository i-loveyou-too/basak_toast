--!nonstrict
-- "지금 할 일" 안내 패널 + 대상 강조 + 첫 접속 환영 화면.
-- 서버 CoachService가 보낸 (문구 키, 인자, 대상 Instance, 플래그)를 그대로 보여 준다.
-- 판단은 전부 서버에서 하므로, 클라이언트는 표시만 담당한다.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local LocalizationService = game:GetService("LocalizationService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local Menu = require(Shared.Recipes.Menu)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local Theme = require(script.Parent.Theme)
local Kit = require(script.Parent.Kit)
local CameraController = require(script.Parent.Parent.Controllers.CameraController)

local player = Players.LocalPlayer
local function locale() return player:GetAttribute("Language") or "ko" end

local CoachPanel = {}

local FONT = Enum.Font.FredokaOne
local GUIDE = Color3.fromHex("7BC67E") -- 안내용 초록 (호버용 버터색과 구분)
local URGENT = Palette.TomatoRed

local refs = {}
local current = { key = nil, args = {}, targets = {}, flags = {} }
local tourPage = 0
local shownByVenue, touredByVenue = {}, {}
local venue
-- 푸드트럭은 설명 페이지를 넘기는 둘러보기 대신, 설비를 처음 쓸 때 그 자리에서 소개한다(행동 중심).
local truckTour = {}

-- 튜토리얼 단계: 코치 문구 키를 5개 묶음으로 나눠 진행도를 보여 준다(한 번 오른 단계는 내려가지 않음).
local PHASES = {
	{ name = "phase.open", keys = { "coach.enterTruck", "coach.openWindow", "coach.waitCustomers", "coach.takeOrder" } },
	{ name = "phase.bread", keys = { "coach.takeButter", "coach.applyButter", "coach.take", "coach.placeOnGriddle", "coach.flip", "coach.flipBurnt" } },
	{ name = "phase.egg", keys = { "coach.takeMold", "coach.placeMold", "coach.takePitcher", "coach.pour", "coach.liftMold" } },
	{ name = "phase.build", keys = { "coach.pickUp", "coach.stack", "coach.sauce", "coach.sauceHere", "coach.takeFromTray", "coach.fixBoard", "coach.takeToast" } },
	{ name = "phase.serve", keys = { "coach.wrap", "coach.takeWrapped", "coach.serve", "shop.coachPickup", "shop.coachDine" } },
}
local phaseOf = {}
for index, phase in PHASES do
	for _, key in phase.keys do phaseOf[key] = index end
end
local phaseReached = 0
-- 설비 소개: 코치가 처음 가리키는 설비에 한 줄 설명을 덧붙이고 카메라를 돌려 보여 준다.
local INTRO_KINDS = {
	Window = true, Customer = true, BreadBin = true, ButterDish = true, GriddleSlot = true, MoldRack = true,
	PitcherHome = true, HamTray = true, BaconTray = true, CheeseTray = true, Board = true, SauceBottle = true,
	HoldingSlot = true, WrapStation = true, Trash = true, ShopPickup = true,
}
local introKind = nil -- 지금 소개 중인 설비
local introSeenLocal = {}
local shopTour = {
	{ key = "tutorial.shopTour1", kinds = { "Window" } },
	{ key = "tutorial.shopTour2", kinds = { "ShopPickup", "WrapStation" } },
	{ key = "tutorial.shopTour3", kinds = { "ExitKitchen" } },
}
local tour = truckTour

local function tutorialDone()
	if not venue then return nil end
	return player:GetAttribute(venue == "Shop" and "ShopTutorialDone" or "TutorialDone")
end

local highlights = {}
local arrow: BillboardGui
local arrowAnchor: Instance? = nil

local function T(key, args)
	return Localize.get(locale(), key, args)
end

local function localizeArgs(args)
	local out = {}
	for k, v in args or {} do
		if (k == "item" or k == "next") and type(v) == "string" then
			out[k] = T("item." .. v)
		elseif k == "menu" and type(v) == "string" and Menu.Items[v] then
			out[k] = T(Menu.Items[v].nameKey)
		else
			out[k] = v
		end
	end
	return out
end

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = r or UDim.new(0, 16)
	c.Parent = parent
	return c
end

local function stroke(parent, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color or Palette.ToastBrown
	s.Thickness = thickness or 1.5
	s.Transparency = transparency or 0.5
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function button(parent, text, color)
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = color or Palette.ButterYellow
	b.Font = FONT
	b.TextSize = 20
	b.TextColor3 = Palette.ToastBrown
	b.Text = text
	b.Size = UDim2.fromOffset(200, 48)
	b.Parent = parent
	corner(b, UDim.new(1, 0))
	stroke(b)
	return b
end

----------------------------------------------------------------------------- 표시

local function visible(): boolean
	local tutorial = tutorialDone() == false
	if tourPage > 0 then return player:GetAttribute("InKitchen") == true end
	if current.key == nil or current.flags.venue ~= player:GetAttribute("TruckId") then
		return false
	end
	if refs.welcome and refs.welcome.Visible then
		return false
	end
	return tutorial or player:GetAttribute("CoachEnabled") == true
end

local function tourTargets()
	local page = tour[tourPage]
	if not page then return {} end
	local targets = {}
	local truckId = player:GetAttribute("TruckId")
	for _, kind in page.kinds do
		for _, inst in workspace:GetDescendants() do
			if inst:GetAttribute("TruckId") == truckId and inst:GetAttribute("Interact") == kind then
				if kind ~= "GriddleSlot" or inst:GetAttribute("SlotIndex") == 2 then
					table.insert(targets, inst)
					break
				end
			end
		end
	end
	return targets
end

local function clearHighlights()
	for _, h in highlights do
		h.Adornee = nil
	end
	arrowAnchor = nil
	arrow.Adornee = nil
	arrow.Enabled = false
end

local function applyTargets()
	clearHighlights()
	if not visible() then
		return
	end
	local passive = tourPage == 0 and current.flags.passive == true
	local color = tourPage == 0 and current.flags.urgent and URGENT or GUIDE
	local targets = tourPage > 0 and tourTargets() or current.targets
	for i, inst in targets do
		local h = highlights[i]
		if h and typeof(inst) == "Instance" and inst.Parent then
			h.Adornee = inst
			h.FillColor = color
			h.OutlineColor = color
			h.FillTransparency = passive and 1 or 0.72
			h.OutlineTransparency = passive and 0.45 or 0
		end
	end
	local first = targets[1]
	if not passive and typeof(first) == "Instance" and first.Parent then
		arrowAnchor = first
		local anchorPart = first
		if first:IsA("Model") then
			anchorPart = first:FindFirstChild("Head") or first.PrimaryPart or first:FindFirstChildWhichIsA("BasePart", true)
		end
		arrow.Adornee = anchorPart
		arrow.Enabled = true
		arrow.Arrow.TextColor3 = color
	end
end

local function introSeen(kind)
	if introSeenLocal[kind] then return true end
	for id in string.gmatch(player:GetAttribute("TipsSeen") or "", "[^,]+") do
		if id == "intro." .. kind then return true end
	end
	return false
end

local function targetKind(inst)
	if typeof(inst) ~= "Instance" then return nil end
	local kind = inst:GetAttribute("Interact")
	if kind == "Item" then
		local itemKind = inst:GetAttribute("Kind")
		return itemKind == "EggMold" and "GriddleSlot" or nil
	end
	return kind
end

-- 튜토리얼 중 새 설비가 대상이 되면 소개 문구를 고른다. 이전 소개는 플레이어가 행동해 문구가 바뀌면 본 것으로 저장.
local function updateIntro(previousKey)
	if introKind and current.key ~= previousKey then
		introSeenLocal[introKind] = true
		Net.get("Tutorial"):FireServer("seen", "intro." .. introKind)
		introKind = nil
	end
	if tutorialDone() ~= false or current.flags.passive then return end
	local kind = targetKind(current.targets[1])
	if kind and INTRO_KINDS[kind] and not introSeen(kind) then
		introKind = kind
	end
end

local function render()
	local show = visible()
	refs.panel.Visible = show
	if show then
		refs.text.Text = tourPage > 0 and T(tour[tourPage].key) or T(current.key, localizeArgs(current.args))
		local tutorial = tutorialDone() == false
		refs.intro.Visible = tourPage == 0 and introKind ~= nil
		if introKind then refs.intro.Text = "✨ " .. T("intro." .. introKind) end
		refs.badge.Visible = tutorial and (not refs.mobile or tourPage > 0 or venue ~= "Shop")
		local phaseText
		if tutorial and venue ~= "Shop" and phaseReached > 0 then
			phaseText = T("tutorial.badge", { step = phaseReached, total = #PHASES }) .. " · " .. T(PHASES[phaseReached].name)
		end
		refs.badge.Text = tourPage > 0 and T("tutorial.tourProgress", { current = tourPage, total = #tour })
			or phaseText or (tutorial and T("tutorial.shopBadge") or T("ui.nextStep"))
		refs.panelStroke.Color = tourPage == 0 and current.flags.urgent and URGENT or GUIDE
		refs.panelStroke.Thickness = tourPage == 0 and current.flags.urgent and 3 or 2
	end
	if refs.tourActions then refs.tourActions.Visible = tourPage > 0 end
	refs.tourNext.Visible = tourPage > 0
	refs.tourSkip.Visible = tourPage > 0
	refs.tourNext.Text = T(tourPage == #tour and "tutorial.tourDone" or "tutorial.tourNext")
	refs.tourSkip.Text = T("tutorial.tourSkip")
	applyTargets()
end

local function maybeStartTour()
	if #tour == 0 or touredByVenue[venue] or tourPage > 0 or tutorialDone() ~= false then return end
	if player:GetAttribute("InKitchen") ~= true or (refs.welcome and refs.welcome.Visible) then return end
	tourPage = 1
	render()
end

local function celebrateStep()
	local done = refs.stepDone
	done.Text = "✓ " .. T("tutorial.stepDone")
	done.Visible = true
	done.TextTransparency = 0
	done.BackgroundTransparency = 0
	Kit.pop(done, 1.25)
	local token = (done:GetAttribute("Token") or 0) + 1
	done:SetAttribute("Token", token)
	task.delay(1.1, function()
		if done:GetAttribute("Token") ~= token then return end
		TweenService:Create(done, TweenInfo.new(0.25), { TextTransparency = 1, BackgroundTransparency = 1 }):Play()
		task.wait(0.26)
		if done:GetAttribute("Token") == token then done.Visible = false end
	end)
end

local function onCoach(key, args, targets, flags)
	local previousKey = current.key
	local wasPassive = current.flags and current.flags.passive
	local changed = key ~= current.key
	current = { key = key, args = args or {}, targets = targets or {}, flags = flags or {} }
	local tutorial = tutorialDone() == false
	if tutorial and phaseOf[key] then phaseReached = math.max(phaseReached, phaseOf[key]) end
	updateIntro(previousKey)
	render()
	if changed and refs.panel.Visible then
		refs.scale.Scale = 0.92
		TweenService:Create(refs.scale, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		-- 튜토리얼: 행동이 성공해 다음 단계로 넘어가면 짧게 칭찬하고, 새 대상이 화면 밖이면 시점을 돌려 보여 준다.
		if tutorial and previousKey and not wasPassive and previousKey ~= "coach.waitCustomers" then celebrateStep() end
		if tutorial and not current.flags.passive and typeof(current.targets[1]) == "Instance" then
			CameraController.focus(current.targets[1])
		end
	end
end

----------------------------------------------------------------------------- 환영 화면

local function refreshWelcomeText()
	local shop = venue == "Shop"
	local principal = player:GetAttribute("LoanPrincipal") or 0
	refs.welcomeTitle.Text = T(shop and "tutorial.shopTitle" or "tutorial.welcomeTitle")
	refs.welcomeBody.Text = shop and T("tutorial.shopBody")
		or (principal > 0 and T("tutorial.welcomeLoan", { amount = Localize.money(principal) }) .. "\n\n" or "")
			.. T("tutorial.welcomeBody")
end

local function maybeShowWelcome()
	if tutorialDone() ~= false or shownByVenue[venue] then return end
	shownByVenue[venue] = true
	refreshWelcomeText()
	refs.welcome.Visible = true
	render()
end

local function closeWelcome()
	refs.welcome.Visible = false
	render()
	maybeStartTour()
end

----------------------------------------------------------------------------- 생성

function CoachPanel.init(gui: ScreenGui, guide: Frame, mobile: boolean)
	refs.mobile = mobile
	-- 안내바 (화면 맨 위 Safe Area, 얇은 한 줄). 조리대·손님 시야를 가리지 않도록 높이를 고정한다.
	local BAR_H = mobile and 26 or 30
	local panel = Instance.new("Frame")
	panel.Name = "CoachPanel"
	panel.LayoutOrder = 1
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Size = UDim2.new(1, 0, 0, BAR_H)
	panel.BackgroundColor3 = Palette.CreamLight
	panel.BackgroundTransparency = 0.08
	panel.Visible = false
	panel.Parent = guide
	corner(panel, UDim.new(1, 0))
	refs.panelStroke = stroke(panel, GUIDE, 2, 0)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(720, BAR_H)
	sizeLimit.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, 6)
	p.PaddingRight = UDim.new(0, 12)
	p.Parent = panel
	if mobile then
		panel.BackgroundTransparency = 0.05
		p.PaddingLeft, p.PaddingRight = UDim.new(0, 4), UDim.new(0, 8)
	end
	local scale = Instance.new("UIScale")
	scale.Parent = panel
	refs.scale = scale

	local badge = Instance.new("TextLabel")
	badge.Name = "Badge"
	badge.LayoutOrder = 1
	badge.BackgroundColor3 = GUIDE
	badge.TextColor3 = Palette.CreamLight
	badge.Font = FONT
	badge.TextSize = 14
	badge.AutomaticSize = Enum.AutomaticSize.XY
	badge.Size = UDim2.fromOffset(0, 0)
	badge.Parent = panel
	corner(badge, UDim.new(1, 0))
	local bp = Instance.new("UIPadding")
	bp.PaddingLeft = UDim.new(0, 10)
	bp.PaddingRight = UDim.new(0, 10)
	bp.PaddingTop = UDim.new(0, 3)
	bp.PaddingBottom = UDim.new(0, 3)
	bp.Parent = badge
	refs.badge = badge

	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.LayoutOrder = 2
	text.BackgroundTransparency = 1
	text.Font = FONT
	text.TextSize = 17
	text.TextColor3 = Palette.ToastBrown
	text.TextWrapped = false
	text.TextTruncate = Enum.TextTruncate.AtEnd
	text.AutomaticSize = Enum.AutomaticSize.X
	text.Size = UDim2.new(0, 0, 1, 0)
	text.Parent = panel
	-- 한 줄에 다 안 들어가면 문구만 줄이고(말줄임) 배지·소개는 그대로 둔다.
	local textFlex = Instance.new("UIFlexItem")
	textFlex.FlexMode = Enum.UIFlexMode.Shrink
	textFlex.Parent = text
	local textLimit = Instance.new("UISizeConstraint")
	textLimit.MaxSize = Vector2.new(mobile and 300 or 520, BAR_H)
	textLimit.Parent = text
	refs.text = text
	refs.panel = panel
	-- 설비 소개 한 줄 (지금 할 일 위)
	local intro = Instance.new("TextLabel")
	intro.Name = "Intro"
	intro.LayoutOrder = 2
	intro.BackgroundColor3 = Theme.Color.SuccessSoft
	intro.Font = Theme.Font.Body
	intro.TextSize = mobile and 11 or 13
	intro.TextColor3 = Theme.Color.SuccessText
	intro.TextWrapped = false
	intro.TextTruncate = Enum.TextTruncate.AtEnd
	intro.AutomaticSize = Enum.AutomaticSize.X
	intro.Size = UDim2.new(0, 0, 0, mobile and 18 or 22)
	local introFlex = Instance.new("UIFlexItem")
	introFlex.FlexMode = Enum.UIFlexMode.Shrink
	introFlex.ShrinkRatio = 2
	introFlex.Parent = intro
	intro.Visible = false
	intro.Parent = panel
	Kit.corner(intro, Theme.Radius.Medium)
	Kit.pad(intro, 10, 4)
	refs.intro = intro
	text.LayoutOrder = 3
	-- 단계 성공 표시 (패널 오른쪽 위에 잠깐)
	local stepDone = Instance.new("TextLabel")
	stepDone.Name = "StepDone"
	stepDone.AnchorPoint = Vector2.new(1, 1)
	stepDone.Position = UDim2.new(1, 4, 0, -2)
	stepDone.AutomaticSize = Enum.AutomaticSize.XY
	stepDone.Size = UDim2.fromOffset(0, 0)
	stepDone.BackgroundColor3 = Theme.Color.Guide
	stepDone.TextColor3 = Theme.Color.TextOnDark
	stepDone.Font = Theme.Font.Display
	stepDone.TextSize = mobile and 13 or 16
	stepDone.Visible = false
	stepDone.ZIndex = 3
	stepDone.Parent = text -- 패널의 목록 배치에 끼지 않도록 문구 라벨 위에 겹쳐 둔다
	Kit.corner(stepDone, Theme.Radius.Pill)
	Kit.pad(stepDone, 10, 3)
	refs.stepDone = stepDone

	local tourParent = panel
	if mobile then
		text.TextSize = 13
		badge.TextSize = 11
		local actions = Instance.new("Frame")
		actions.Name = "TourActions"
		actions.Size = UDim2.fromOffset(150, 22)
		actions.LayoutOrder = 4
		actions.BackgroundTransparency = 1
		actions.Visible = false
		actions.Parent = panel
		refs.tourActions = actions
		tourParent = actions
	end
	local tourNext = button(tourParent, "", Palette.ButterYellow)
	tourNext.Name = "TourNext"
	tourNext.LayoutOrder = 4
	tourNext.Size = UDim2.fromOffset(86, 22)
	tourNext.TextSize = 13
	tourNext.Visible = false
	refs.tourNext = tourNext
	local tourSkip = button(tourParent, "", Palette.CreamShade)
	tourSkip.Name = "TourSkip"
	tourSkip.LayoutOrder = 5
	tourSkip.Size = UDim2.fromOffset(70, 22)
	tourSkip.TextSize = 12
	tourSkip.Visible = false
	refs.tourSkip = tourSkip
	if mobile then
		for i, action in { tourNext, tourSkip } do
			action.Position = UDim2.new((i - 1) / 2, i == 1 and 0 or 2, 0, 0)
			action.Size = UDim2.new(0.5, -2, 1, 0)
			action.TextSize = 11
			action.TextWrapped = false
		end
	end
	tourNext.Activated:Connect(function()
		if tourPage == 0 then return end
		if tourPage < #tour then tourPage += 1 else tourPage = 0; touredByVenue[venue] = true end
		render()
	end)
	tourSkip.Activated:Connect(function()
		tourPage = 0
		touredByVenue[venue] = true
		render()
	end)

	-- 강조 (대상 최대 3개)
	for i = 1, 3 do
		local h = Instance.new("Highlight")
		h.Name = "BasakGuide" .. i
		h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		h.FillColor = GUIDE
		h.OutlineColor = GUIDE
		h.Parent = workspace.CurrentCamera
		highlights[i] = h
	end

	-- 대상 위에서 통통 튀는 화살표
	arrow = Instance.new("BillboardGui")
	arrow.Name = "BasakGuideArrow"
	arrow.AlwaysOnTop = true
	arrow.LightInfluence = 0
	arrow.Size = UDim2.fromOffset(48, 48)
	arrow.StudsOffset = Vector3.new(0, 1.4, 0)
	arrow.Enabled = false
	arrow.Parent = player:WaitForChild("PlayerGui")
	local arrowText = Instance.new("TextLabel")
	arrowText.Name = "Arrow"
	arrowText.BackgroundTransparency = 1
	arrowText.Size = UDim2.fromScale(1, 1)
	arrowText.Font = Enum.Font.GothamBlack
	arrowText.Text = "▼"
	arrowText.TextScaled = true
	arrowText.TextColor3 = GUIDE
	arrowText.TextStrokeColor3 = Palette.CreamLight
	arrowText.TextStrokeTransparency = 0
	arrowText.Parent = arrow

	local t = 0
	RunService.RenderStepped:Connect(function(dt)
		t += dt
		if arrow.Enabled then
			arrow.StudsOffset = Vector3.new(0, 1.3 + math.abs(math.sin(t * 4)) * 0.45, 0)
		end
		-- 카메라가 바뀌면(리스폰 등) 강조 객체를 새 카메라로 옮긴다
		local cam = workspace.CurrentCamera
		for _, h in highlights do
			if h.Parent ~= cam then
				h.Parent = cam
			end
		end
		if arrowAnchor and not arrowAnchor.Parent then
			clearHighlights()
		end
	end)

	-- 환영 화면
	local welcome = Instance.new("Frame")
	welcome.Name = "Welcome"
	welcome.Size = UDim2.fromScale(1, 1)
	welcome.BackgroundColor3 = Color3.fromRGB(60, 45, 35)
	welcome.BackgroundTransparency = 0.45
	welcome.Visible = false
	welcome.ZIndex = 20
	welcome.Parent = gui
	refs.welcome = welcome
	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(560, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = Palette.MilkCream
	card.ZIndex = 21
	card.Parent = welcome
	corner(card, UDim.new(0, 26))
	stroke(card, Palette.ToastBrown, 2, 0.3)
	local cardLimit = Instance.new("UISizeConstraint")
	cardLimit.MaxSize = Vector2.new(560, 560)
	cardLimit.Parent = card
	local cl = Instance.new("UIListLayout")
	cl.HorizontalAlignment = Enum.HorizontalAlignment.Center
	cl.Padding = UDim.new(0, 14)
	cl.SortOrder = Enum.SortOrder.LayoutOrder
	cl.Parent = card
	local cp = Instance.new("UIPadding")
	cp.PaddingLeft = UDim.new(0, 28)
	cp.PaddingRight = UDim.new(0, 28)
	cp.PaddingTop = UDim.new(0, 24)
	cp.PaddingBottom = UDim.new(0, 24)
	cp.Parent = card

	if mobile then
		card.Size = UDim2.new(1, -16, 0, 0)
		cl.Padding = UDim.new(0, 4)
		cp.PaddingLeft, cp.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
		cp.PaddingTop, cp.PaddingBottom = UDim.new(0, 8), UDim.new(0, 8)
	end
	local logo = Instance.new("TextLabel")
	logo.LayoutOrder = 1
	logo.BackgroundColor3 = Palette.ButterYellow
	logo.Size = UDim2.fromOffset(220, 54)
	logo.Font = FONT
	logo.Text = "BASAK TOAST"
	logo.TextSize = 30
	logo.TextColor3 = Palette.ToastBrown
	logo.ZIndex = 22
	logo.Parent = card
	corner(logo, UDim.new(1, 0))
	local title = Instance.new("TextLabel")
	title.LayoutOrder = 2
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 34)
	title.Font = FONT
	refs.welcomeTitle = title
	title.TextSize = 26
	title.TextColor3 = Palette.ToastBrown
	title.ZIndex = 22
	title.Parent = card
	local body = Instance.new("TextLabel")
	body.LayoutOrder = 3
	body.BackgroundTransparency = 1
	body.Size = UDim2.new(1, 0, 0, 0)
	body.AutomaticSize = Enum.AutomaticSize.Y
	body.Font = Enum.Font.GothamMedium
	refs.welcomeBody = body
	body.TextSize = 17
	body.TextWrapped = true
	body.LineHeight = 1.15
	body.TextColor3 = Palette.BrownDeep
	body.ZIndex = 22
	body.Parent = card
	local controls = Instance.new("TextLabel")
	controls.LayoutOrder = 4
	controls.BackgroundColor3 = Palette.CreamLight
	controls.Size = UDim2.new(1, 0, 0, 0)
	controls.AutomaticSize = Enum.AutomaticSize.Y
	controls.Font = Enum.Font.GothamMedium
	controls.Text = mobile and T("ui.controlsTouch") or T("ui.controls")
	controls.TextSize = 15
	controls.TextWrapped = true
	controls.TextColor3 = Palette.BrownSoft
	controls.ZIndex = 22
	controls.Parent = card
	corner(controls, UDim.new(0, 12))
	local ctp = Instance.new("UIPadding")
	ctp.PaddingTop = UDim.new(0, 8)
	ctp.PaddingBottom = UDim.new(0, 8)
	ctp.PaddingLeft = UDim.new(0, 10)
	ctp.PaddingRight = UDim.new(0, 10)
	ctp.Parent = controls
	local start = button(card, T("tutorial.start"))
	start.LayoutOrder = 5
	start.ZIndex = 22
	local skip = Instance.new("TextButton")
	skip.LayoutOrder = 6
	skip.BackgroundTransparency = 1
	skip.Size = UDim2.fromOffset(200, 24)
	skip.Font = Enum.Font.GothamMedium
	skip.TextSize = 14
	skip.TextColor3 = Palette.BrownSoft
	skip.Text = T("tutorial.skip")
	skip.ZIndex = 22
	skip.Parent = card
	if mobile then
		logo.Visible = false
		title.TextSize = 20
		body.TextSize = 13
		controls.TextSize = 12
		start.Size = UDim2.fromOffset(220, 44)
		skip.Size = UDim2.fromOffset(200, 44)
	end
	start.Activated:Connect(closeWelcome)
	skip.Activated:Connect(function()
		touredByVenue[venue] = true
		tourPage = 0
		Net.get("Tutorial"):FireServer("skip")
		closeWelcome()
	end)

	Net.get("Coach").OnClientEvent:Connect(onCoach)
	local function refreshTutorial()
		if tutorialDone() == true then
			tourPage = 0
			welcome.Visible = false
		end
		maybeShowWelcome()
		maybeStartTour()
		render()
	end
	local function refreshVenue()
		venue = player:GetAttribute("VenueType")
		tour = venue == "Shop" and shopTour or truckTour
		tourPage = 0
		welcome.Visible = false
		refreshTutorial()
	end
	for _, attr in { "TutorialDone", "ShopTutorialDone" } do
		player:GetAttributeChangedSignal(attr):Connect(refreshTutorial)
	end
	player:GetAttributeChangedSignal("VenueType"):Connect(refreshVenue)
	player:GetAttributeChangedSignal("TruckId"):Connect(render)
	player:GetAttributeChangedSignal("InKitchen"):Connect(function()
		maybeStartTour()
		render()
	end)
	player:GetAttributeChangedSignal("CoachEnabled"):Connect(render)
	player:GetAttributeChangedSignal("Language"):Connect(function()
		refreshWelcomeText()
		render()
	end)
	refreshVenue()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.H then
			CoachPanel.toggleHelp()
		end
	end)
end

function CoachPanel.toggleHelp()
	Net.get("Tutorial"):FireServer("help")
end

function CoachPanel.restartTutorial()
	if not venue then return end
	shownByVenue[venue] = nil
	touredByVenue[venue] = nil
	tourPage = 0
	phaseReached = 0
	introKind = nil
	table.clear(introSeenLocal)
	Net.get("Tutorial"):FireServer("restart")
	maybeShowWelcome()
end

function CoachPanel.welcomeOpen(): boolean
	return refs.welcome ~= nil and refs.welcome.Visible
end

return CoachPanel
