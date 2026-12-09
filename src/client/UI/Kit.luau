--!nonstrict
-- 공통 UI 컴포넌트. Theme 토큰만 써서 HUD·관리 패널·은행·꾸미기·튜토리얼이 같은 모양과 움직임을 갖게 한다.
--   Kit.corner / stroke / pad / list         레이아웃 도우미
--   Kit.label(parent, props)                  글자
--   Kit.button(parent, props) → button, api   버튼 (variant: primary | secondary | ghost | danger | success)
--   Kit.style(button, variant)                기존 버튼에 같은 스타일과 누름 피드백을 입힌다
--   Kit.enhance(screenGui)                    화면의 모든 버튼에 누름 애니메이션·클릭음을 자동으로 붙인다
--   Kit.progress(parent, props) → api         진행 막대 (set(fraction))
--   Kit.open / close(frame)                   패널 열기·닫기 애니메이션
--   Kit.pop / shake(gui)                      성공·실패 피드백

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Theme = require(script.Parent.Theme)
local Audio = require(ReplicatedStorage:WaitForChild("Shared").Config.Audio)

local C = Theme.Color
local hexColor = Color3.fromHex
local Kit = {}

----------------------------------------------------------------------------- 기본

function Kit.tween(object, info, props)
	local tween = TweenService:Create(object, info, props)
	tween:Play()
	return tween
end

function Kit.corner(parent, radius)
	local c = parent:FindFirstChildOfClass("UICorner") or Instance.new("UICorner")
	c.CornerRadius = radius or Theme.Radius.Large
	c.Parent = parent
	return c
end

function Kit.stroke(parent, transparency, color, thickness)
	local s = parent:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke")
	s.Color = color or C.Stroke
	s.Thickness = thickness or Theme.Stroke.Thin
	s.Transparency = transparency or Theme.Stroke.Transparency
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

function Kit.pad(parent, x, y)
	local p = parent:FindFirstChildOfClass("UIPadding") or Instance.new("UIPadding")
	p.PaddingLeft = UDim.new(0, x)
	p.PaddingRight = UDim.new(0, x)
	p.PaddingTop = UDim.new(0, y or x)
	p.PaddingBottom = UDim.new(0, y or x)
	p.Parent = parent
	return p
end

function Kit.list(parent, direction, gap, hAlign, vAlign)
	local l = Instance.new("UIListLayout")
	l.FillDirection = direction or Enum.FillDirection.Vertical
	l.Padding = UDim.new(0, gap or Theme.Space.S)
	l.SortOrder = Enum.SortOrder.LayoutOrder
	if hAlign then l.HorizontalAlignment = hAlign end
	if vAlign then l.VerticalAlignment = vAlign end
	l.Parent = parent
	return l
end

function Kit.scale(gui)
	local s = gui:FindFirstChild("KitScale")
	if not s then
		s = Instance.new("UIScale")
		s.Name = "KitScale"
		s.Parent = gui
	end
	return s
end

function Kit.label(parent, props)
	props = props or {}
	local l = Instance.new("TextLabel")
	l.Name = props.name or "Label"
	l.BackgroundTransparency = 1
	l.Font = props.font or Theme.Font.Display
	l.Text = props.text or ""
	l.TextSize = props.size or Theme.Text.Body
	l.TextColor3 = props.color or C.Text
	l.TextWrapped = props.wrap == true
	l.TextXAlignment = props.alignX or Enum.TextXAlignment.Left
	l.TextYAlignment = props.alignY or Enum.TextYAlignment.Center
	if props.width or props.height then
		l.AutomaticSize = props.height and Enum.AutomaticSize.None or Enum.AutomaticSize.Y
		l.Size = props.width and UDim2.new(props.width, UDim.new(0, props.height or 0)) or UDim2.new(1, 0, 0, props.height or 0)
	else
		l.AutomaticSize = Enum.AutomaticSize.XY
		l.Size = UDim2.fromOffset(0, 0)
	end
	if props.order then l.LayoutOrder = props.order end
	l.Parent = parent
	return l
end

----------------------------------------------------------------------------- 소리

local clickSound
local function click()
	local id = Audio.Sfx.UIClick
	if not id or id == "" then return end
	if not clickSound then
		clickSound = Instance.new("Sound")
		clickSound.Name = "BasakUIClick"
		clickSound.SoundId = id
		clickSound.Volume = 0.35
		clickSound.Parent = SoundService
	end
	clickSound.PlaybackSpeed = 0.97 + math.random() * 0.06
	clickSound:Play()
end
Kit.click = click

----------------------------------------------------------------------------- 버튼

local VARIANTS = {
	primary = { bg = C.Primary, hover = C.PrimaryDeep, text = C.Text, stroke = 0.45 },
	secondary = { bg = C.Sunken, hover = C.SurfaceAlt, text = C.Text, stroke = 0.7 },
	ghost = { bg = C.Surface, hover = C.SurfaceAlt, text = C.Text, stroke = 0.72 },
	danger = { bg = C.DangerSoft, hover = Color3.fromHex("F1C6B8"), text = C.DangerText, stroke = 0.6 },
	success = { bg = C.Success, hover = Color3.fromHex("97AE88"), text = C.TextStrong, stroke = 0.6 },
}
Kit.Variants = VARIANTS

-- 누름 피드백: 눌렀을 때 살짝 작아지고 놓으면 통통 돌아온다. 한 버튼에 한 번만 연결한다.
function Kit.press(button)
	if button:GetAttribute("KitPress") then return end
	button:SetAttribute("KitPress", true)
	local scale = Kit.scale(button)
	button.InputBegan:Connect(function(input)
		if not button.Interactable or button:GetAttribute("KitDisabled") then return end
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			Kit.tween(scale, Theme.Motion.Press, { Scale = 0.94 })
		end
	end)
	button.InputEnded:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			Kit.tween(scale, Theme.Motion.Release, { Scale = 1 })
		end
	end)
	button.Activated:Connect(function()
		if button.Interactable and not button:GetAttribute("KitDisabled") and not button:GetAttribute("KitSilent") then click() end
	end)
end

-- 기존 TextButton에 공통 스타일을 입힌다. disabled 상태는 Kit.setEnabled로 바꾼다.
function Kit.style(button, variant)
	local v = VARIANTS[variant or "secondary"] or VARIANTS.secondary
	button:SetAttribute("KitVariant", variant or "secondary")
	button.AutoButtonColor = false
	button.BackgroundColor3 = v.bg
	button.TextColor3 = v.text
	if button:IsA("TextButton") then
		button.Font = Theme.Font.Display
	end
	if not button:FindFirstChildOfClass("UICorner") then Kit.corner(button, Theme.Radius.Medium) end
	Kit.stroke(button, v.stroke)
	if not button:GetAttribute("KitHover") then
		button:SetAttribute("KitHover", true)
		button:GetPropertyChangedSignal("GuiState"):Connect(function()
			if button:GetAttribute("KitDisabled") then return end
			local current = VARIANTS[button:GetAttribute("KitVariant")] or VARIANTS.secondary
			button.BackgroundColor3 = button.GuiState == Enum.GuiState.Hover and current.hover or current.bg
		end)
	end
	Kit.press(button)
	return button
end

function Kit.setVariant(button, variant)
	button:SetAttribute("KitVariant", variant)
	if not button:GetAttribute("KitDisabled") then
		local v = VARIANTS[variant] or VARIANTS.secondary
		button.BackgroundColor3 = v.bg
		button.TextColor3 = v.text
	end
end

-- 비활성: 누를 수 없고 색이 빠진다. 이유 문구를 버튼 글자로 보여 준다(예: "Lv.5 필요").
function Kit.setEnabled(button, enabled: boolean, text: string?)
	button:SetAttribute("KitDisabled", not enabled)
	button.Interactable = enabled
	local v = VARIANTS[button:GetAttribute("KitVariant") or "secondary"] or VARIANTS.secondary
	button.BackgroundColor3 = enabled and v.bg or C.Disabled
	button.TextColor3 = enabled and v.text or C.DisabledText
	if text and button:IsA("TextButton") then button.Text = text end
end

function Kit.button(parent, props)
	props = props or {}
	local b = Instance.new("TextButton")
	b.Name = props.name or "Button"
	b.Text = props.text or ""
	b.TextSize = props.textSize or Theme.Text.Body
	b.TextWrapped = true
	b.Size = props.size or UDim2.fromOffset(120, Theme.Touch.Min)
	if props.position then b.Position = props.position end
	if props.anchor then b.AnchorPoint = props.anchor end
	if props.order then b.LayoutOrder = props.order end
	b.Parent = parent
	Kit.style(b, props.variant or "secondary")
	if props.radius then Kit.corner(b, props.radius) end
	if props.onClick then b.Activated:Connect(props.onClick) end
	return b
end

----------------------------------------------------------------------------- 자동 적용

-- 화면의 모든 버튼에 누름 피드백을 붙인다. 스타일은 바꾸지 않는다(각 화면이 Kit.style로 정한다).
-- 통통한 한글: 둥근 제목 글꼴(FredokaOne)에 굵은 두께를 주면 한글 대체 글꼴도 굵게 그려진다.
local ROUND_FAMILY = "rbxasset://fonts/families/FredokaOne.json"
local ROUND_BOLD = Font.new(ROUND_FAMILY, Enum.FontWeight.Bold)
function Kit.cute(text)
	if (text:IsA("TextLabel") or text:IsA("TextButton") or text:IsA("TextBox")) and text.FontFace.Family == ROUND_FAMILY
		and text.FontFace.Weight ~= Enum.FontWeight.Bold then
		text.FontFace = ROUND_BOLD
	end
end

function Kit.enhance(root)
	local function hook(d)
		if d:IsA("GuiButton") then Kit.press(d) end
		Kit.cute(d)
	end
	for _, d in root:GetDescendants() do hook(d) end
	root.DescendantAdded:Connect(hook)
end

----------------------------------------------------------------------------- 진행 막대

function Kit.progress(parent, props)
	props = props or {}
	local track = Instance.new("Frame")
	track.Name = props.name or "Progress"
	track.Size = props.size or UDim2.new(1, 0, 0, 8)
	if props.position then track.Position = props.position end
	if props.order then track.LayoutOrder = props.order end
	track.BackgroundColor3 = props.track or C.Sunken
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = parent
	Kit.corner(track, Theme.Radius.Pill)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = props.color or C.Success
	fill.BorderSizePixel = 0
	fill.Parent = track
	Kit.corner(fill, Theme.Radius.Pill)
	local api = { frame = track, fill = fill }
	function api.set(fraction, instant)
		local goal = UDim2.fromScale(math.clamp(fraction or 0, 0, 1), 1)
		if instant then fill.Size = goal else Kit.tween(fill, Theme.Motion.Fill, { Size = goal }) end
	end
	function api.color(color) fill.BackgroundColor3 = color end
	return api
end

----------------------------------------------------------------------------- 움직임

-- 패널 열기: 살짝 작게 시작해서 통통 커진다. 같은 프레임을 여러 번 열어도 안전하다.
function Kit.open(frame, card)
	frame.Visible = true
	local target = card or frame
	local scale = Kit.scale(target)
	scale.Scale = 0.92
	Kit.tween(scale, Theme.Motion.Open, { Scale = 1 })
end

function Kit.close(frame, card, after)
	local target = card or frame
	local scale = Kit.scale(target)
	local token = (frame:GetAttribute("KitCloseToken") or 0) + 1
	frame:SetAttribute("KitCloseToken", token)
	Kit.tween(scale, Theme.Motion.Close, { Scale = 0.94 })
	task.delay(Theme.Motion.Close.Time, function()
		if frame:GetAttribute("KitCloseToken") ~= token then return end
		frame.Visible = false
		scale.Scale = 1
		if after then after() end
	end)
end

function Kit.pop(gui, amount)
	local scale = Kit.scale(gui)
	scale.Scale = amount or 1.12
	Kit.tween(scale, Theme.Motion.Pop, { Scale = 1 })
end

-- 축하 꽃가루: parent(화면 전체 크기 프레임 또는 ScreenGui) 위에서 색종이가 터져 떨어진다.
local CONFETTI = { C.Primary, C.PrimaryDeep, C.Success, hexColor("F4A3A8"), hexColor("8FC8EB"), C.Surface }
function Kit.confetti(parent, count)
	if not parent then return end
	local layer = Instance.new("Frame")
	layer.Name = "Confetti"
	layer.BackgroundTransparency = 1
	layer.Size = UDim2.fromScale(1, 1)
	layer.ZIndex = Theme.Z.Celebration + 5
	layer.Parent = parent
	local rng = Random.new()
	for i = 1, count or 36 do
		local bit = Instance.new("Frame")
		bit.BorderSizePixel = 0
		bit.AnchorPoint = Vector2.new(0.5, 0.5)
		bit.Size = UDim2.fromOffset(rng:NextInteger(7, 12), rng:NextInteger(10, 16))
		bit.BackgroundColor3 = CONFETTI[(i % #CONFETTI) + 1]
		bit.Position = UDim2.fromScale(0.5 + rng:NextNumber(-0.08, 0.08), 0.42)
		bit.Rotation = rng:NextNumber(0, 360)
		bit.ZIndex = layer.ZIndex
		bit.Parent = layer
		Kit.corner(bit, UDim.new(0, 3))
		local x = 0.5 + rng:NextNumber(-0.45, 0.45)
		local burst = TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		local fall = TweenInfo.new(rng:NextNumber(1.1, 1.8), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local up = TweenService:Create(bit, burst, { Position = UDim2.fromScale((x + 0.5) / 2, rng:NextNumber(0.12, 0.3)) })
		up.Completed:Connect(function()
			TweenService:Create(bit, fall, { Position = UDim2.fromScale(x, 1.08), Rotation = bit.Rotation + rng:NextNumber(-360, 360),
				BackgroundTransparency = 0.3 }):Play()
		end)
		up:Play()
	end
	task.delay(2.6, function() layer:Destroy() end)
end

-- 실패 피드백: 좌우로 짧게 흔들고 제자리로
function Kit.shake(gui)
	if gui:GetAttribute("KitShaking") then return end
	gui:SetAttribute("KitShaking", true)
	local origin = gui.Position
	task.spawn(function()
		for _, dx in { -6, 6, -4, 4, 0 } do
			gui.Position = origin + UDim2.fromOffset(dx, 0)
			task.wait(0.035)
		end
		gui.Position = origin
		gui:SetAttribute("KitShaking", nil)
	end)
end

-- 아이콘 칩: 작은 원형 배지 (역할·상태 표시)
function Kit.badge(parent, text, color, textColor)
	local b = Instance.new("TextLabel")
	b.Name = "Badge"
	b.BackgroundColor3 = color or C.Primary
	b.TextColor3 = textColor or C.Text
	b.Font = Theme.Font.Display
	b.TextSize = Theme.Text.Caption
	b.Text = text or ""
	b.AutomaticSize = Enum.AutomaticSize.XY
	b.Size = UDim2.fromOffset(0, 0)
	b.Parent = parent
	Kit.corner(b, Theme.Radius.Pill)
	local p = Kit.pad(b, 8, 2)
	p.PaddingTop, p.PaddingBottom = UDim.new(0, 2), UDim.new(0, 2)
	return b
end

return Kit
