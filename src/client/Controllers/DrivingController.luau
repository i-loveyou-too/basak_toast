--!nonstrict
local CAS = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Prompts = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Localize = require(Shared.Localization.Localize)
local Net = require(Shared.Constants.Net)
local Palette = require(Shared.Config.Palette)
local player = Players.LocalPlayer
local DrivingController = {}

local bindings = {
	{ "Forward", Enum.KeyCode.W, Enum.KeyCode.Up, "↑", 0.42, 0.20 },
	{ "Reverse", Enum.KeyCode.S, Enum.KeyCode.Down, "↓", 0.42, 0.62 },
	{ "Left", Enum.KeyCode.A, Enum.KeyCode.Left, "←", 0.14, 0.62 },
	{ "Right", Enum.KeyCode.D, Enum.KeyCode.Right, "→", 0.70, 0.62 },
	{ "Park", Enum.KeyCode.P, Enum.KeyCode.ButtonX, "world.park", -0.19, 0.20 },
	{ "Exit", Enum.KeyCode.X, Enum.KeyCode.ButtonB, "world.exit", -0.19, 0.62 },
}

function DrivingController.init()
	local remote = Net.get("Drive")
	local pressed = {}
	local elapsed = 0
	local active = false
	local gui = Instance.new("ScreenGui")
	gui.Name = "BasakDriving"
	gui.ResetOnSpawn = false
	gui.Enabled = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.fromScale(0.5, 0.13)
	hint.Size = UDim2.new(0.86, 0, 0, 32)
	hint.BackgroundColor3 = Palette.MilkCream
	hint.TextColor3 = Palette.ToastBrown
	hint.TextScaled = true
	hint.Text = Localize.get(player.LocaleId, "world.driverHint")
	hint.Font = Enum.Font.GothamMedium
	hint.Parent = gui
	local size = Instance.new("UISizeConstraint")
	size.MaxSize = Vector2.new(380, 32)
	size.Parent = hint
	local textSize = Instance.new("UITextSizeConstraint")
	textSize.MaxTextSize = 14
	textSize.Parent = hint
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = hint
	local function update()
		local driving = player:GetAttribute("Driving") == true
		if active == driving then return end
		active = driving
		gui.Enabled = driving
		table.clear(pressed)
		elapsed = 0
		for _, row in bindings do
			local action = row[1]
			local binding = "BasakDrive" .. action
			if driving then
				CAS:BindActionAtPriority(binding, function(_, state, input)
					if action == "Park" or action == "Exit" then
						if state == Enum.UserInputState.Begin then remote:FireServer(string.lower(action)) end
					else
						-- Keep separate keys/touches so releasing one synonym does not release the other.
						local key = if input.KeyCode == Enum.KeyCode.Unknown then input else input.KeyCode
						pressed[action] = pressed[action] or {}
						pressed[action][key] = if state == Enum.UserInputState.Begin then true else nil
					end
					return Enum.ContextActionResult.Sink
				end, true, Enum.ContextActionPriority.High.Value, row[2], row[3])
				local label = if action == "Park" or action == "Exit" then Localize.get(player.LocaleId, row[4]) else row[4]
				CAS:SetTitle(binding, label)
				CAS:SetPosition(binding, UDim2.fromScale(row[5], row[6]))
				local button = CAS:GetButton(binding)
				if button then button.Size = UDim2.fromOffset(48, 48) end
			else
				CAS:UnbindAction(binding)
			end
		end
	end
	local function axis(name)
		return if pressed[name] and next(pressed[name]) then 1 else 0
	end
	RunService.Heartbeat:Connect(function(dt)
		if not active then return end
		elapsed += dt
		if elapsed < 0.075 then return end
		elapsed = 0
		remote:FireServer("move", axis("Forward") - axis("Reverse"), axis("Right") - axis("Left"))
	end)
	UserInputService.WindowFocusReleased:Connect(function()
		table.clear(pressed)
	end)
	Prompts.PromptShown:Connect(function(prompt)
		local action, object = prompt:GetAttribute("ActionKey"), prompt:GetAttribute("ObjectKey")
		if action and object then
			prompt.ActionText = Localize.get(player.LocaleId, action)
			prompt.ObjectText = Localize.get(player.LocaleId, object)
		end
	end)
	player:GetAttributeChangedSignal("Driving"):Connect(update)
	update()
end

return DrivingController
