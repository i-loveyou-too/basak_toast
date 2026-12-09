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
local UIImage = require(script.Parent.UIImage)
local ProgressHUD = require(script.Parent.ProgressHUD)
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
-- 주방 살펴보기: 물건 하나씩 카메라를 돌려 보여 주고 강조한다(이전·다음·건너뛰기).
local truckTour = {
	{ title = "tour.griddle", key = "tour.griddleBody", kinds = { "GriddleSlot" } },
	{ title = "tour.ingredients", key = "tour.ingredientsBody", kinds = { "BreadBin", "ButterDish" } },
	{ title = "tour.holding", key = "tour.holdingBody", kinds = { "HoldingSlot" } },
	{ title = "tour.board", key = "tour.boardBody", kinds = { "Board" } },
	{ title = "tour.wrap", key = "tour.wrapBody", kinds = { "WrapStation" } },
}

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
	{ title = "tour.shopWindow", key = "tutorial.shopTour1", kinds = { "Window" } },
	{ title = "tour.shopPickup", key = "tutorial.shopTour2", kinds = { "ShopPickup", "WrapStation" } },
	{ title = "tour.shopExit", key = "tutorial.shopTour3", kinds = { "ExitKitchen" } },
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
	if tourPage > 0 then return false end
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
				local index = inst:GetAttribute("BoardIndex")
				if (kind ~= "GriddleSlot" or inst:GetAttribute("SlotIndex") == 2) and (index == nil or index == 0) then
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
	if tourPage == 0 and not visible() then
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

local function renderTour()
	local card = refs.tourCard
	local page = tour[tourPage]
	card.Visible = page ~= nil and player:GetAttribute("InKitchen") == true
	if not card.Visible then return end
	refs.tourLabel.Text = T("tour.title")
	refs.tourCount.Text = tourPage .. "/" .. #tour
	refs.tourName.Text = T(page.title)
	refs.tourBody.Text = T(page.key)
	refs.tourPrev.Text = "◀ " .. T("tour.prev")
	refs.tourNext.Text = T(tourPage == #tour and "tour.start" or "tour.next") .. " ▶"
	refs.tourSkip.Text = T("tour.skip")
	Kit.setEnabled(refs.tourPrev, tourPage > 1)
	for i, dot in refs.tourDots do
		dot.Visible = i <= #tour
		dot.BackgroundColor3 = i == tourPage and Palette.ToastBrown or Palette.CreamLight
	end
end

local function render()
	local show = visible()
	refs.panel.Visible = show
	if show then
		refs.text.Text = T(current.key, localizeArgs(current.args))
		-- 시안: 확성기 아이콘 + 짧은 한 줄. 단계 배지·설비 소개 줄은 안내가 겹쳐 보여 쓰지 않는다.
		refs.intro.Visible = false
		refs.badge.Text = "📣"
		refs.panelStroke.Color = current.flags.urgent and URGENT or Palette.ToastBrown
		refs.panelStroke.Thickness = current.flags.urgent and 2.5 or 1.5
		refs.panelStroke.Transparency = current.flags.urgent and 0 or 0.55
	end
	renderTour()
	applyTargets()
end

local function focusTour()
	local first = tourTargets()[1]
	if first then CameraController.focus(first, true) end
end

local function maybeStartTour()
	if #tour == 0 or touredByVenue[venue] or tourPage > 0 or tutorialDone() ~= false then return end
	if player:GetAttribute("InKitchen") ~= true or (refs.welcome and refs.welcome.Visible) then return end
	tourPage = 1
	render()
	focusTour()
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

-- 단계 레터링: 튜토리얼에서 새 단계가 시작될 때 한 번씩 화면 위쪽에 잠깐 띄운다.
local bannerShown = {}
local function bannerFor(key, args)
	if key == "coach.takeOrder" then return "tut_first_customer" end
	if key == "coach.takeButter" or key == "coach.applyButter" or key == "coach.placeOnGriddle" or key == "coach.flip" then return "tut_grill" end
	if key == "coach.parkExtraOnTray" or key == "coach.pickUpPark" or key == "coach.parkOnTray" then return "tut_hold_cooked" end
	if key == "coach.stack" then return (args and args.item == "Bread" and not bannerShown.tut_bread_on_board) and "tut_bread_on_board" or "tut_stack" end
	if key == "coach.wrap" then return "tut_wrap" end
	return nil
end

local function showBanner(id)
	if not id or bannerShown[id] or not refs.banner then return end
	bannerShown[id] = true
	local banner = refs.banner
	if not UIImage.apply(banner, id) then return end
	local size = UIImage.size(id)
	local height = refs.mobile and 38 or 52
	banner.Size = UDim2.fromOffset(math.floor(size.X * height / size.Y), height)
	banner.ImageTransparency = 0
	Kit.pop(banner, 1.25)
	local token = (banner:GetAttribute("Token") or 0) + 1
	banner:SetAttribute("Token", token)
	task.delay(2.2, function()
		if banner:GetAttribute("Token") ~= token then return end
		TweenService:Create(banner, TweenInfo.new(0.35), { ImageTransparency = 1 }):Play()
		task.wait(0.36)
		if banner:GetAttribute("Token") == token then banner.Visible = false end
	end)
end

local function practiceIntro()
	if player:GetAttribute("PracticeMode") == true and tourPage == 0 and player:GetAttribute("InKitchen") == true
		and not (refs.welcome and refs.welcome.Visible) then
		showBanner("tut_practice")
	end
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
		if tutorial and venue ~= "Shop" and tourPage == 0 then showBanner(bannerFor(key, current.args)) end
		if tutorial and not current.flags.passive and typeof(current.targets[1]) == "Instance" then
			CameraController.focus(current.targets[1])
		end
	end
end

----------------------------------------------------------------------------- 환영 화면

-- 첫 창업 흐름: 1) 환영 → 2) 푸드트럭 창업하기(무이자 대출) → 3) 창업 성공 축하 → 주방 살펴보기
-- 대출은 첫 저장 데이터를 만들 때 이미 지급된다. 여기서는 그 사실을 보여 주고 확인만 받는다.
local welcomePage = 1

local function loanAmount()
	return player:GetAttribute("LoanPrincipal") or 0
end

local function refreshWelcomeText()
	local shop = venue == "Shop"
	local page = shop and 0 or welcomePage
	refs.welcomeAmount.Visible = page == 2
	local art = page == 1 and "tut_welcome" or page == 2 and "tut_start_truck" or page == 3 and "tut_startup_success" or nil
	local hasArt = art ~= nil and UIImage.apply(refs.welcomeArt, art)
	refs.welcomeTitle.Visible = not hasArt
	refs.welcomeControls.Visible = page <= 1
	refs.welcomeSkip.Visible = page <= 1
	if shop then
		refs.welcomeLogo.Text = "🏪"
		refs.welcomeTitle.Text = T("tutorial.shopTitle")
		refs.welcomeBody.Text = T("tutorial.shopBody")
		refs.welcomeStart.Text = T("tutorial.start")
	elseif page == 1 then
		refs.welcomeLogo.Text = "🚚✨"
		refs.welcomeTitle.Text = T("welcome.p1Title")
		refs.welcomeBody.Text = T("welcome.p1Body")
		refs.welcomeStart.Text = T("welcome.next")
	elseif page == 2 then
		refs.welcomeLogo.Text = "📋"
		refs.welcomeTitle.Text = T("welcome.p2Title")
		refs.welcomeAmount.Text = T("welcome.loanLabel") .. "\n" .. T("welcome.amount", { amount = Localize.money(loanAmount()) })
		refs.welcomeBody.Text = T("welcome.p2Body")
		refs.welcomeStart.Text = T("welcome.found")
	else
		refs.welcomeLogo.Text = "🎉🚚🎉"
		refs.welcomeTitle.Text = T("welcome.p3Title")
		refs.welcomeBody.Text = T("welcome.p3Body")
		refs.welcomeStart.Text = T("welcome.tour")
	end
end

local function maybeShowWelcome()
	if tutorialDone() ~= false or shownByVenue[venue] then return end
	shownByVenue[venue] = true
	welcomePage = 1
	refreshWelcomeText()
	refs.welcome.Visible = true
	render()
end

local function closeWelcome()
	refs.welcome.Visible = false
	render()
	maybeStartTour()
end

local function advanceWelcome()
	if venue == "Shop" or welcomePage >= 3 then
		closeWelcome()
		return
	end
	welcomePage += 1
	if welcomePage == 2 and loanAmount() <= 0 then welcomePage = 3 end -- 대출을 이미 갚았으면(다시 하기) 건너뛴다
	refreshWelcomeText()
	Kit.pop(refs.welcomeCard, 1.06)
	if welcomePage == 3 then Kit.confetti(refs.welcome) end
end

----------------------------------------------------------------------------- 생성

function CoachPanel.init(gui: ScreenGui, guide: Frame, mobile: boolean)
	refs.mobile = mobile
	-- 안내바 (화면 맨 위 Safe Area, 얇은 한 줄). 조리대·손님 시야를 가리지 않도록 높이를 고정한다.
	local BAR_H = mobile and 28 or 36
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
	refs.panelStroke = stroke(panel, Palette.ToastBrown, 1.5, 0.55)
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
	badge.BackgroundTransparency = 1
	badge.TextColor3 = Palette.ToastBrown
	badge.Font = FONT
	badge.TextSize = 16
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
	text.TextSize = 19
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

	if mobile then
		text.TextSize = 13
		badge.TextSize = 12
	end

	-- 주방 살펴보기 카드 (화면 아래 가운데, 조리대 위를 가리지 않게 작게)
	local tourCard = Instance.new("Frame")
	tourCard.Name = "KitchenTour"
	tourCard.AnchorPoint = Vector2.new(0.5, 1)
	tourCard.Position = UDim2.new(0.5, 0, 1, mobile and -8 or -16)
	tourCard.Size = UDim2.new(1, -16, 0, 0)
	tourCard.AutomaticSize = Enum.AutomaticSize.Y
	tourCard.BackgroundColor3 = Palette.MilkCream
	tourCard.Visible = false
	tourCard.ZIndex = Theme.Z.Floating
	tourCard.Parent = gui
	corner(tourCard, UDim.new(0, 22))
	stroke(tourCard, Palette.ToastBrown, 2, 0.45)
	local tourLimit = Instance.new("UISizeConstraint")
	tourLimit.MaxSize = Vector2.new(mobile and 420 or 470, math.huge)
	tourLimit.Parent = tourCard
	Kit.pad(tourCard, mobile and 12 or 16, mobile and 8 or 12)
	Kit.list(tourCard, Enum.FillDirection.Vertical, mobile and 4 or 8, Enum.HorizontalAlignment.Center)
	refs.tourCard = tourCard

	local tourTop = Instance.new("Frame")
	tourTop.Name = "Top"
	tourTop.LayoutOrder = 1
	tourTop.BackgroundTransparency = 1
	tourTop.Size = UDim2.new(1, 0, 0, 24)
	tourTop.Parent = tourCard
	local tourLabel = Kit.label(tourTop, { text = "", size = 14, color = Palette.CreamLight })
	tourLabel.BackgroundTransparency = 0
	tourLabel.BackgroundColor3 = Palette.ToastBrown
	tourLabel.Size = UDim2.fromOffset(0, 24)
	tourLabel.AutomaticSize = Enum.AutomaticSize.X
	Kit.corner(tourLabel, Theme.Radius.Pill)
	Kit.pad(tourLabel, 12, 0)
	refs.tourLabel = tourLabel
	local tourArt = UIImage.new(tourTop, "tut_kitchen_tour", { name = "LabelArt", size = UDim2.fromOffset(112, 28),
		position = UDim2.fromOffset(0, -2) })
	if tourArt then
		tourArt.ScaleType = Enum.ScaleType.Fit
		tourLabel.Visible = false
	end
	local tourCount = Kit.label(tourTop, { text = "", size = 15, color = Palette.ToastBrown })
	tourCount.AnchorPoint = Vector2.new(1, 0)
	tourCount.Position = UDim2.fromScale(1, 0)
	tourCount.Size = UDim2.fromOffset(0, 24)
	tourCount.AutomaticSize = Enum.AutomaticSize.X
	refs.tourCount = tourCount

	local tourName = Kit.label(tourCard, { text = "", size = mobile and 17 or 20, color = Palette.ToastBrown, order = 2 })
	tourName.BackgroundTransparency = 0
	tourName.BackgroundColor3 = Palette.ButterYellow
	tourName.Size = UDim2.fromOffset(0, mobile and 28 or 34)
	tourName.AutomaticSize = Enum.AutomaticSize.X
	Kit.corner(tourName, Theme.Radius.Pill)
	Kit.pad(tourName, 18, 0)
	refs.tourName = tourName
	local tourBody = Kit.label(tourCard, { text = "", font = Theme.Font.Bold, size = mobile and 13 or 15, wrap = true,
		width = UDim.new(1, 0), order = 3, color = Palette.BrownDeep, alignX = Enum.TextXAlignment.Center })
	refs.tourBody = tourBody

	local tourBottom = Instance.new("Frame")
	tourBottom.Name = "Bottom"
	tourBottom.LayoutOrder = 4
	tourBottom.BackgroundTransparency = 1
	tourBottom.Size = UDim2.new(1, 0, 0, mobile and 32 or 36)
	tourBottom.Parent = tourCard
	local buttonH = mobile and 32 or 36
	local tourPrev = Kit.button(tourBottom, { text = "", variant = "secondary", size = UDim2.fromOffset(mobile and 72 or 86, buttonH), textSize = 14, radius = Theme.Radius.Pill })
	refs.tourPrev = tourPrev
	local dots = Instance.new("Frame")
	dots.Name = "Dots"
	dots.BackgroundTransparency = 1
	dots.AnchorPoint = Vector2.new(0.5, 0.5)
	dots.Position = UDim2.fromScale(mobile and 0.38 or 0.4, 0.5)
	dots.Size = UDim2.fromOffset(90, 12)
	dots.Parent = tourBottom
	Kit.list(dots, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)
	refs.tourDots = {}
	for i = 1, 6 do
		local dot = Instance.new("Frame")
		dot.Name = "Dot" .. i
		dot.LayoutOrder = i
		dot.Size = UDim2.fromOffset(10, 10)
		dot.Parent = dots
		Kit.corner(dot, Theme.Radius.Pill)
		Kit.stroke(dot, 0.3, Palette.ToastBrown, 1.5)
		refs.tourDots[i] = dot
	end
	local tourNext = Kit.button(tourBottom, { text = "", variant = "primary", size = UDim2.fromOffset(mobile and 82 or 96, buttonH), textSize = 15, radius = Theme.Radius.Pill })
	tourNext.AnchorPoint = Vector2.new(1, 0)
	tourNext.Position = UDim2.new(1, -(mobile and 76 or 90), 0, 0)
	refs.tourNext = tourNext
	local tourSkip = Kit.button(tourBottom, { text = "", variant = "ghost", size = UDim2.fromOffset(mobile and 70 or 84, buttonH), textSize = 13, radius = Theme.Radius.Pill })
	tourSkip.AnchorPoint = Vector2.new(1, 0)
	tourSkip.Position = UDim2.fromScale(1, 0)
	refs.tourSkip = tourSkip
	for _, object in tourCard:GetDescendants() do
		if object:IsA("GuiObject") then object.ZIndex = Theme.Z.Floating end
	end

	tourPrev.Activated:Connect(function()
		if tourPage <= 1 then return end
		tourPage -= 1
		render()
		focusTour()
	end)
	tourNext.Activated:Connect(function()
		if tourPage == 0 then return end
		if tourPage < #tour then
			tourPage += 1
			render()
			focusTour()
		else
			tourPage = 0
			touredByVenue[venue] = true
			render()
			practiceIntro()
		end
	end)
	tourSkip.Activated:Connect(function()
		tourPage = 0
		touredByVenue[venue] = true
		render()
		practiceIntro()
	end)

	-- 단계 레터링 (안내 바 아래 가운데, 잠깐만)
	local banner = Instance.new("ImageLabel")
	banner.Name = "StepBanner"
	banner.BackgroundTransparency = 1
	banner.ScaleType = Enum.ScaleType.Fit
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0, mobile and 72 or 56)
	banner.Visible = false
	banner.ZIndex = Theme.Z.Floating
	banner.Parent = gui
	refs.banner = banner

	-- 연습 모드: 손님 없이 토스트 하나 → 끝나면 축하하고 영업을 시작하게 한다
	local wasPractice = player:GetAttribute("PracticeMode") == true
	player:GetAttributeChangedSignal("PracticeMode"):Connect(function()
		local practice = player:GetAttribute("PracticeMode") == true
		if practice and not wasPractice then
			bannerShown.tut_practice = nil
		elseif wasPractice and not practice and tutorialDone() == false then
			ProgressHUD.celebrate({
				party = true,
				art = "tut_first_customer",
				title = T("practice.doneTitle"),
				body = T("practice.doneBody"),
				button = T("practice.doneButton"),
			})
		end
		wasPractice = practice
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
	refs.welcomeCard = card
	local logo = Instance.new("TextLabel")
	logo.LayoutOrder = 1
	logo.BackgroundTransparency = 1
	logo.Size = UDim2.fromOffset(240, mobile and 44 or 72)
	logo.Font = FONT
	logo.Text = ""
	logo.TextSize = mobile and 36 or 58
	logo.TextColor3 = Palette.ToastBrown
	logo.ZIndex = 22
	logo.Parent = card
	refs.welcomeLogo = logo
	local title = Instance.new("TextLabel")
	title.LayoutOrder = 2
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(1, 0, 0, 40)
	title.Font = FONT
	refs.welcomeTitle = title
	title.TextSize = 32
	title.TextColor3 = Palette.ToastBrown
	title.ZIndex = 22
	title.Parent = card
	-- 한글 레터링 제목 (첨부 에셋). 그림을 못 쓰면 위 글자 제목을 쓴다.
	local titleArt = Instance.new("ImageLabel")
	titleArt.Name = "TitleArt"
	titleArt.LayoutOrder = 2
	titleArt.BackgroundTransparency = 1
	titleArt.ScaleType = Enum.ScaleType.Fit
	titleArt.Size = UDim2.new(1, 0, 0, mobile and 40 or 58)
	titleArt.Visible = false
	titleArt.ZIndex = 22
	titleArt.Parent = card
	refs.welcomeArt = titleArt
	-- 창업 대출 금액 (2쪽에서만)
	local amount = Instance.new("TextLabel")
	amount.Name = "Amount"
	amount.LayoutOrder = 3
	amount.BackgroundColor3 = Palette.CreamLight
	amount.Size = UDim2.new(1, 0, 0, mobile and 64 or 96)
	amount.Font = FONT
	amount.TextSize = mobile and 22 or 34
	amount.LineHeight = 1.1
	amount.TextColor3 = Palette.ToastBrown
	amount.Visible = false
	amount.ZIndex = 22
	amount.Parent = card
	corner(amount, UDim.new(0, 18))
	refs.welcomeAmount = amount
	local body = Instance.new("TextLabel")
	body.LayoutOrder = 4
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
	controls.LayoutOrder = 5
	refs.welcomeControls = controls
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
	start.LayoutOrder = 6
	start.Size = UDim2.fromOffset(240, 52)
	start.BackgroundColor3 = Palette.SageGreen
	start.TextColor3 = Palette.CreamLight
	refs.welcomeStart = start
	start.ZIndex = 22
	local skip = Instance.new("TextButton")
	skip.LayoutOrder = 7
	refs.welcomeSkip = skip
	skip.BackgroundTransparency = 1
	skip.Size = UDim2.fromOffset(200, 24)
	skip.Font = Enum.Font.GothamMedium
	skip.TextSize = 14
	skip.TextColor3 = Palette.BrownSoft
	skip.Text = T("tutorial.skip")
	skip.ZIndex = 22
	skip.Parent = card
	if mobile then
		title.TextSize = 22
		body.TextSize = 13
		controls.TextSize = 12
		start.Size = UDim2.fromOffset(220, 44)
		skip.Size = UDim2.fromOffset(200, 44)
	end
	start.Activated:Connect(advanceWelcome)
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
		practiceIntro()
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
