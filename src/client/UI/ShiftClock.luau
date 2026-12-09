--!nonstrict
-- 상단 중앙 영업 시계: "N일차 · 아침 · 03:42" + 상황 버튼(휴식: 영업 시작 / 주문 마무리: 지금 마감).
-- 같은 정보로 시간대별 조명(해의 위치·밝기)을 이 클라이언트에서만 바꾼다. 서버 속성:
--   Day, ShiftPeriod, ShiftPhase("Rest"|"Open"|"Closing"), ShiftEndsAt, ShiftSeconds

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shift = require(Shared.Config.Shift)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local Theme = require(script.Parent.Theme)
local Kit = require(script.Parent.Kit)
local UIImage = require(script.Parent.UIImage)

local player = Players.LocalPlayer
local ShiftClock = {}

local function T(key, args)
	return Localize.get(player:GetAttribute("Language") or "ko", key, args)
end

----------------------------------------------------------------------------- 조명

-- 서버가 정한 낮 조명값을 기준으로 저녁·밤에만 조금 어둡고 따뜻하게 만든다
local base = nil
local function captureBase()
	if base then return end
	base = {
		Brightness = Lighting.Brightness,
		ExposureCompensation = Lighting.ExposureCompensation,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		Ambient = Lighting.Ambient,
	}
end

local function targetClock(now)
	local phase = player:GetAttribute("ShiftPhase") or "Rest"
	local index = Shift.indexOf(player:GetAttribute("ShiftPeriod"))
	local period = Shift.period(index)
	if phase == "Rest" then return period.rest end
	if phase == "Closing" then return index == #Shift.Periods and Shift.NightClock or period.open[2] end
	local endsAt = player:GetAttribute("ShiftEndsAt")
	local total = player:GetAttribute("ShiftSeconds") or Shift.DurationSeconds
	local f = endsAt and math.clamp(1 - (endsAt - now) / total, 0, 1) or 0
	return period.open[1] + (period.open[2] - period.open[1]) * f
end

-- 17시 이후 해 질 녘: 0 → 1 (21시 완전히 밤)
local function dusk(clock)
	return math.clamp((clock - 17) / 4, 0, 1)
end

local lightTween
local function applyLighting(clock, instant)
	captureBase()
	local d = dusk(clock)
	local goal = {
		ClockTime = clock,
		Brightness = base.Brightness * (1 - 0.45 * d),
		ExposureCompensation = base.ExposureCompensation - 0.25 * d,
		OutdoorAmbient = base.OutdoorAmbient:Lerp(Color3.fromRGB(96, 92, 128), d * 0.7),
		Ambient = base.Ambient:Lerp(Color3.fromRGB(104, 86, 92), d * 0.6),
	}
	if lightTween then lightTween:Cancel() end
	if instant then
		for k, v in goal do Lighting[k] = v end
	else
		lightTween = TweenService:Create(Lighting, TweenInfo.new(2.5, Enum.EasingStyle.Sine), goal)
		lightTween:Play()
	end
end

----------------------------------------------------------------------------- 시계

function ShiftClock.mount(parent: GuiObject, mobile: boolean)
	local pill = Instance.new("Frame")
	pill.Name = "ShiftClock"
	pill.LayoutOrder = 0
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.Size = UDim2.fromOffset(0, mobile and 30 or 34)
	pill.BackgroundColor3 = Theme.Color.Surface
	pill.BackgroundTransparency = 0.04
	pill.Visible = false
	pill.Parent = parent
	Kit.corner(pill, Theme.Radius.Pill)
	Kit.stroke(pill, 0.55)
	Kit.pad(pill, 10, 0)
	Kit.list(pill, Enum.FillDirection.Horizontal, 6, Enum.HorizontalAlignment.Center, Enum.VerticalAlignment.Center)

	local icon = UIImage.new(pill, "icon_timer", { size = UDim2.fromOffset(18, 18), order = 1 })
	local text = Kit.label(pill, { size = mobile and 14 or 16, color = Theme.Color.TextStrong, order = 2 })
	local time = Kit.label(pill, { size = mobile and 14 or 16, color = Theme.Color.Text, order = 3 })
	time.Font = Theme.Font.Bold
	local action = Kit.button(pill, { name = "ShiftAction", variant = "primary", order = 4, textSize = 13,
		size = UDim2.fromOffset(mobile and 84 or 96, mobile and 24 or 26), radius = Theme.Radius.Pill })
	action.Visible = false
	if icon then icon.Visible = true end

	local lastPhase, lastPeriod
	local function refresh()
		local phase = player:GetAttribute("ShiftPhase") or "Rest"
		local periodId = player:GetAttribute("ShiftPeriod") or "Morning"
		local inTutorial = player:GetAttribute("TutorialDone") ~= true
		pill.Visible = player:GetAttribute("TruckId") ~= nil and player:GetAttribute("Day") ~= nil and not inTutorial
		text.Text = T("shift.dayLabel", { day = player:GetAttribute("Day") or 1 }) .. " · " .. T("shift.period." .. periodId)
		action.Visible = phase ~= "Open"
		if phase == "Rest" then
			UIImage.setText(action, T("shift.ready"), "lbl_open_shop")
		elseif phase == "Closing" then
			UIImage.setText(action, T("shift.finishNow"), "lbl_close_shop")
		end
		if phase ~= lastPhase or periodId ~= lastPeriod then
			applyLighting(targetClock(workspace:GetServerTimeNow()), lastPhase == nil)
			if lastPhase ~= nil and pill.Visible then Kit.pop(pill, 1.08) end
			lastPhase, lastPeriod = phase, periodId
		end
	end

	action.Activated:Connect(function()
		local phase = player:GetAttribute("ShiftPhase")
		Net.get("Shift"):FireServer(phase == "Closing" and "finish" or "ready")
	end)
	for _, attr in { "Day", "ShiftPeriod", "ShiftPhase", "ShiftEndsAt", "TutorialDone", "TruckId", "Language" } do
		player:GetAttributeChangedSignal(attr):Connect(refresh)
	end
	refresh()

	-- 남은 영업시간과 해의 위치는 0.25초마다 (서버는 끝나는 시각만 보낸다)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then return end
		acc = 0
		local phase = player:GetAttribute("ShiftPhase") or "Rest"
		local endsAt = player:GetAttribute("ShiftEndsAt")
		local now = workspace:GetServerTimeNow()
		if phase == "Rest" then
			time.Text = T("shift.resting")
		elseif endsAt then
			local left = math.max(0, math.ceil(endsAt - now))
			time.Text = (phase == "Closing" and (T("shift.closing") .. " ") or "") .. string.format("%d:%02d", left // 60, left % 60)
			time.TextColor3 = (phase == "Open" and left <= 30) and Theme.Color.DangerText or Theme.Color.Text
		else
			time.Text = T("shift.open")
		end
		if phase == "Open" and endsAt and not (lightTween and lightTween.PlaybackState == Enum.PlaybackState.Playing) then
			applyLighting(targetClock(now), true)
		end
	end)
	return pill
end

return ShiftClock
