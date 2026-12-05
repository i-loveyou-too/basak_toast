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

local player = Players.LocalPlayer
local function locale() return player:GetAttribute("Language") or "ko" end

local CoachPanel = {}

local FONT = Enum.Font.FredokaOne
local GUIDE = Color3.fromHex("7BC67E") -- 안내용 초록 (호버용 버터색과 구분)
local URGENT = Palette.TomatoRed

local refs = {}
local current = { key = nil, args = {}, targets = {}, flags = {} }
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
	local tutorial = player:GetAttribute("TutorialDone") ~= true
	if current.key == nil then
		return false
	end
	if refs.welcome and refs.welcome.Visible then
		return false
	end
	return tutorial or player:GetAttribute("CoachEnabled") ~= false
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
	local passive = current.flags.passive == true
	local color = current.flags.urgent and URGENT or GUIDE
	for i, inst in current.targets do
		local h = highlights[i]
		if h and typeof(inst) == "Instance" and inst.Parent then
			h.Adornee = inst
			h.FillColor = color
			h.OutlineColor = color
			h.FillTransparency = passive and 1 or 0.72
			h.OutlineTransparency = passive and 0.45 or 0
		end
	end
	local first = current.targets[1]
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

local function render()
	local show = visible()
	refs.panel.Visible = show
	if show then
		refs.text.Text = T(current.key, localizeArgs(current.args))
		local tutorial = player:GetAttribute("TutorialDone") ~= true
		refs.badge.Visible = tutorial
		refs.badge.Text = tutorial and T("tutorial.badge") or T("ui.nextStep")
		refs.panelStroke.Color = current.flags.urgent and URGENT or GUIDE
		refs.panelStroke.Thickness = current.flags.urgent and 3 or 2
	end
	applyTargets()
end

local function onCoach(key, args, targets, flags)
	local changed = key ~= current.key
	current = { key = key, args = args or {}, targets = targets or {}, flags = flags or {} }
	render()
	if changed and refs.panel.Visible then
		refs.scale.Scale = 0.92
		TweenService:Create(refs.scale, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	end
end

----------------------------------------------------------------------------- 환영 화면

local welcomeShown = false
local function maybeShowWelcome()
	if welcomeShown then
		return
	end
	if player:GetAttribute("TutorialDone") ~= false then
		return -- nil(아직 로드 전) 또는 true(완료)
	end
	welcomeShown = true
	refs.welcome.Visible = true
	render()
end

local function closeWelcome()
	refs.welcome.Visible = false
	render()
end

----------------------------------------------------------------------------- 생성

function CoachPanel.init(gui: ScreenGui)
	-- 안내 패널 (상단 중앙)
	local panel = Instance.new("Frame")
	panel.Name = "CoachPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0)
	panel.Position = UDim2.new(0.5, 0, 0, 58)
	panel.Size = UDim2.fromOffset(0, 0)
	panel.AutomaticSize = Enum.AutomaticSize.XY
	panel.BackgroundColor3 = Palette.CreamLight
	panel.BackgroundTransparency = 0.02
	panel.Visible = false
	panel.Parent = gui
	corner(panel, UDim.new(0, 18))
	refs.panelStroke = stroke(panel, GUIDE, 2, 0)
	local sizeLimit = Instance.new("UISizeConstraint")
	sizeLimit.MaxSize = Vector2.new(720, 200)
	sizeLimit.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local p = Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, 18)
	p.PaddingRight = UDim.new(0, 18)
	p.PaddingTop = UDim.new(0, 8)
	p.PaddingBottom = UDim.new(0, 10)
	p.Parent = panel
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
	text.TextSize = 21
	text.TextColor3 = Palette.ToastBrown
	text.TextWrapped = true
	text.AutomaticSize = Enum.AutomaticSize.XY
	text.Size = UDim2.fromOffset(0, 0)
	text.Parent = panel
	local textLimit = Instance.new("UISizeConstraint")
	textLimit.MaxSize = Vector2.new(680, 120)
	textLimit.Parent = text
	refs.text = text
	refs.panel = panel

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
	title.Text = T("tutorial.welcomeTitle")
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
	body.Text = T("tutorial.welcomeBody")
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
	controls.Text = (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) and T("ui.controlsTouch") or T("ui.controls")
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
	start.Activated:Connect(closeWelcome)
	skip.Activated:Connect(function()
		Net.get("Tutorial"):FireServer("skip")
		closeWelcome()
	end)

	Net.get("Coach").OnClientEvent:Connect(onCoach)
	player:GetAttributeChangedSignal("TutorialDone"):Connect(function()
		maybeShowWelcome()
		render()
	end)
	player:GetAttributeChangedSignal("CoachEnabled"):Connect(render)
	player:GetAttributeChangedSignal("Language"):Connect(render)
	maybeShowWelcome()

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
	welcomeShown = false
	Net.get("Tutorial"):FireServer("restart")
end

function CoachPanel.welcomeOpen(): boolean
	return refs.welcome ~= nil and refs.welcome.Visible
end

return CoachPanel
