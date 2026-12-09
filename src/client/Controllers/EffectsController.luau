--!nonstrict
-- 가벼운 화면 피드백: 완벽한 굽기/탐 표시를 재료 위에 띄운다. 과한 입자 효과는 쓰지 않는다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local LocalizationService = game:GetService("LocalizationService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local UIImage = require(script.Parent.Parent.UI.UIImage)
local player = Players.LocalPlayer

local function locale() return player:GetAttribute("Language") or "ko" end

local EffectsController = {}

local POPUPS = {
	Ding = { key = "notify.perfect", art = "fx_perfect", color = Palette.ButterYellow },
	Burnt = { key = "notify.burnt", art = "fx_burned", color = Color3.fromHex("E8B8AC") },
}

local function popup(text: string, color: Color3, position: Vector3, id: string)
	local anchor = Instance.new("Part")
	anchor.Name = "BasakPopup"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.1
	anchor.CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0))
	anchor.Parent = workspace.CurrentCamera

	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 34)
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = color
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.TextColor3 = Palette.ToastBrown
	label.Parent = gui
	local shown = UIImage.setText(label, text, id)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = label
	local p = Instance.new("UIPadding")
	p.PaddingTop = UDim.new(0, 4)
	p.PaddingBottom = UDim.new(0, 4)
	p.Parent = label

	TweenService:Create(anchor, TweenInfo.new(0.9, Enum.EasingStyle.Quad), { CFrame = anchor.CFrame + Vector3.new(0, 0.9, 0) }):Play()
	task.delay(0.6, function()
		TweenService:Create(label, TweenInfo.new(0.3), { BackgroundTransparency = 1, TextTransparency = 1 }):Play()
		if shown then
			TweenService:Create(label.Lettering, TweenInfo.new(0.3), { ImageTransparency = 1 }):Play()
		end
	end)
	task.delay(1.0, function()
		anchor:Destroy()
	end)
end

function EffectsController.init()
	Net.get("Fx").OnClientEvent:Connect(function(name, position)
		local def = POPUPS[name]
		if def and typeof(position) == "Vector3" then
			popup(Localize.get(locale(), def.key), def.color, position, def.art)
		end
	end)
end

return EffectsController
