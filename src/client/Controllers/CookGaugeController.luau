--!nonstrict
-- 조리 게이지: 철판 위 재료 바로 위에 굽기 진행 막대와 상태 문구를 띄운다(내 주방 재료만).
--   크림(생) → 연노랑(덜 익음) → 초록(적정) → 주황(타기 직전) → 빨강(탐) 구간 위로 표시점이 움직인다.
--   "뒤집어요!" · "완성!" · "곧 타요!" · "탔어요" · "굳는 중" · "틀 빼기!"처럼 지금 할 일을 짧게 알려 준다.
--   완벽해요·타버렸어요 알림도 따로 띄우지 않고 이 게이지 문구가 그 순간 크게 튀어 오르는 것으로 통합한다.
-- 서버는 면이 바뀔 때만 (CookBase, CookSince)를 보내고, 여기서 시간을 보간한다(네트워크 부담 최소화).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cooking = require(Shared.Config.Cooking)
local Doneness = require(Shared.Util.Doneness)
local Localize = require(Shared.Localization.Localize)
local Theme = require(script.Parent.Parent.UI.Theme)
local UIImage = require(script.Parent.Parent.UI.UIImage)

local player = Players.LocalPlayer
local CookGauge = {}

local WIDTH, BAR_H, HEIGHT = 54, 7, 28
local POP_TIME = 0.45 -- 완성·탐으로 바뀌는 순간 게이지가 커졌다 돌아오는 시간
local EGG_NOTE_TIME = 1.4 -- 계란 틀을 뺀 직후 "깔끔해요"/"퍼졌어요"를 보여 주는 시간
local COLORS = {
	Raw = Color3.fromHex("F4E9D6"),
	Undercooked = Color3.fromHex("F2DFA0"),
	Perfect = Color3.fromHex("8FC47F"),
	Overcooked = Color3.fromHex("F0A85A"),
	Burnt = Color3.fromHex("D4644A"),
}
local ORDER = { "Raw", "Undercooked", "Perfect", "Overcooked", "Burnt" }

local gauges = {} -- [model] = { gui, marker, text, segments }

local function T(key)
	return Localize.get(player:GetAttribute("Language") or "ko", key)
end

local function anchorOf(model)
	if model:IsA("BasePart") then return model end
	return model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
end

local function myItemsFolder()
	local truckId = player:GetAttribute("TruckId")
	local trucks = workspace:FindFirstChild("Trucks")
	if not truckId or not trucks then return nil end
	local venue = trucks:FindFirstChild("FoodTruck_" .. truckId) or trucks:FindFirstChild("Shop_" .. truckId)
	return venue and venue:FindFirstChild("Items")
end

local function build(model)
	local anchor = anchorOf(model)
	if not anchor then return nil end
	local gui = Instance.new("BillboardGui")
	gui.Name = "BasakCookGauge"
	gui.Size = UDim2.fromOffset(WIDTH + 8, HEIGHT)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 0.6, 0)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.MaxDistance = 40
	gui.ResetOnSpawn = false
	gui.Adornee = anchor
	gui.Parent = player:WaitForChild("PlayerGui")

	local text = Instance.new("TextLabel")
	text.Name = "State"
	text.BackgroundColor3 = Theme.Color.Surface
	text.BackgroundTransparency = 0.05
	text.AnchorPoint = Vector2.new(0.5, 0)
	text.Position = UDim2.fromScale(0.5, 0)
	text.Size = UDim2.fromOffset(0, 14)
	text.AutomaticSize = Enum.AutomaticSize.X
	text.Font = Theme.Font.Display
	text.TextSize = 11
	text.TextColor3 = Theme.Color.Text
	text.Parent = gui
	local tc = Instance.new("UICorner")
	tc.CornerRadius = UDim.new(1, 0)
	tc.Parent = text
	local tp = Instance.new("UIPadding")
	tp.PaddingLeft, tp.PaddingRight = UDim.new(0, 6), UDim.new(0, 6)
	tp.Parent = text

	local bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -2)
	bar.Size = UDim2.fromOffset(WIDTH, BAR_H)
	bar.BackgroundColor3 = Theme.Color.Surface
	bar.ClipsDescendants = true
	bar.Parent = gui
	local bc = Instance.new("UICorner")
	bc.CornerRadius = UDim.new(1, 0)
	bc.Parent = bar
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Color.Stroke
	stroke.Transparency = 0.35
	stroke.Thickness = 1.5
	stroke.Parent = bar

	local segments = {}
	for _, state in ORDER do
		local seg = Instance.new("Frame")
		seg.Name = state
		seg.BorderSizePixel = 0
		seg.BackgroundColor3 = COLORS[state]
		seg.Parent = bar
		segments[state] = seg
	end
	local marker = Instance.new("Frame")
	marker.Name = "Marker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Position = UDim2.fromScale(0, 0.5)
	marker.Size = UDim2.fromOffset(4, BAR_H + 4)
	marker.BackgroundColor3 = Theme.Color.TextStrong
	marker.BorderSizePixel = 0
	marker.ZIndex = 2
	marker.Parent = bar

	return { gui = gui, text = text, bar = bar, marker = marker, segments = segments, layout = nil, state = nil, popAt = 0 }
end

-- 구간 폭을 굽기 프로필에 맞춘다 (같은 프로필이면 다시 계산하지 않음)
local function layoutSegments(g, profile, span)
	local key = tostring(profile) .. span
	if g.layout == key then return end
	g.layout = key
	local edges = { 0, profile.rawUntil, profile.perfectStart, profile.perfectEnd, profile.burntAt, span }
	for i, state in ORDER do
		local seg = g.segments[state]
		local a, b = edges[i] / span, math.min(edges[i + 1], span) / span
		seg.Position = UDim2.fromScale(a, 0)
		seg.Size = UDim2.fromScale(math.max(0, b - a), 1)
		seg.Visible = true
	end
end

local function layoutSetting(g)
	if g.layout == "setting" then return end
	g.layout = "setting"
	for _, state in ORDER do g.segments[state].Visible = false end
	local seg = g.segments.Undercooked
	seg.Visible = true
	seg.Position = UDim2.fromScale(0, 0)
	seg.Size = UDim2.fromScale(1, 1)
end

local function update(model, g, now)
	local kind = model:GetAttribute("Kind")
	local side = model:GetAttribute("CookSide") or "a"
	local base = model:GetAttribute("CookBase") or 0
	local since = model:GetAttribute("CookSince")
	local flips = model:GetAttribute("CookFlips") or 0
	if not kind or not since then return false end
	local profile = Doneness.profile(kind, side)
	if not profile then return false end
	local t = base + math.max(0, now - since)
	if player:GetAttribute("PracticeMode") == true and player:GetAttribute("VenueType") ~= "Shop" then
		t = math.min(t, math.max(base, profile.perfectEnd))
	end
	local pulse = 1

	if kind == "Egg" and model:GetAttribute("InMold") then
		layoutSetting(g)
		local set = t >= Cooking.EggSetTime
		g.marker.Position = UDim2.fromScale(math.clamp(t / Cooking.EggSetTime, 0, 1), 0.5)
		UIImage.setText(g.text, T(set and "gauge.lift" or "gauge.setting"))
		g.text.BackgroundColor3 = set and Theme.Color.Primary or Theme.Color.Surface
		pulse = set and 1 + 0.08 * math.abs(math.sin(now * 6)) or 1
		g.gui.Size = UDim2.fromOffset((WIDTH + 8) * pulse, HEIGHT * pulse)
		return true
	end

	local span = profile.burntAt * 1.12
	layoutSegments(g, profile, span)
	g.marker.Position = UDim2.fromScale(math.clamp(t / span, 0, 1), 0.5)
	local state = Doneness.state(t, profile)
	local key, bg = "gauge.raw", Theme.Color.Surface
	if state == "Perfect" then
		key, bg = flips == 0 and "gauge.flip" or "gauge.done", COLORS.Perfect
	elseif state == "Overcooked" then
		key, bg = "gauge.hurry", COLORS.Overcooked
	elseif state == "Burnt" then
		key, bg = "gauge.burnt", COLORS.Burnt
	end
	-- 완벽·탐으로 바뀌는 순간: 별도 팝업 대신 게이지 자체를 잠깐 크게
	if state ~= g.state then
		if g.state ~= nil and (state == "Perfect" or state == "Burnt") then g.popAt = now end
		g.state = state
	end
	-- 계란 틀을 뺀 직후 잠깐 모양 결과를 같은 자리에 보여 준다
	local lifted = kind == "Egg" and model:GetAttribute("EggLiftedAt")
	if lifted and now - lifted < EGG_NOTE_TIME and state ~= "Burnt" then
		local early = model:GetAttribute("EggLiftedEarly") == true
		key, bg = early and "gauge.eggRunny" or "gauge.eggNice", early and COLORS.Overcooked or COLORS.Perfect
	end
	local art = key == "gauge.done" and "fx_golden" or key == "gauge.burnt" and "fx_burned" or nil
	UIImage.setText(g.text, T(key), art)
	g.text.BackgroundColor3 = bg
	g.text.TextColor3 = state == "Burnt" and Theme.Color.TextOnDark or Theme.Color.Text
	if state == "Perfect" or state == "Overcooked" then
		pulse = 1 + (state == "Overcooked" and 0.12 or 0.07) * math.abs(math.sin(now * (state == "Overcooked" and 9 or 5)))
	end
	local pop = now - g.popAt
	if pop < POP_TIME then pulse = math.max(pulse, 1 + 0.35 * math.sin(math.pi * pop / POP_TIME)) end
	g.gui.Size = UDim2.fromOffset((WIDTH + 8) * pulse, HEIGHT * pulse)
	return true
end

local function scan()
	local folder = myItemsFolder()
	local alive = {}
	if folder then
		for _, model in folder:GetChildren() do
			if model:GetAttribute("CookSince") ~= nil and model:GetAttribute("Kind") then
				alive[model] = true
				if not gauges[model] then gauges[model] = build(model) end
			end
		end
	end
	for model, g in gauges do
		if not alive[model] or not model.Parent then
			if g then g.gui:Destroy() end
			gauges[model] = nil
		end
	end
end

function CookGauge.init()
	local scanAcc, drawAcc = 0, 0
	RunService.RenderStepped:Connect(function(dt)
		scanAcc += dt
		drawAcc += dt
		if scanAcc >= 0.2 then
			scanAcc = 0
			scan()
		end
		if drawAcc < 1 / 20 then return end
		drawAcc = 0
		local now = workspace:GetServerTimeNow()
		for model, g in gauges do
			if g and not update(model, g, now) then g.gui.Enabled = false elseif g then g.gui.Enabled = true end
		end
	end)
end

return CookGauge
