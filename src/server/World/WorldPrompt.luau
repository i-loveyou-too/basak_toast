--!nonstrict
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Localize = require(Shared.Localization.Localize)
local WorldPrompt = {}

function WorldPrompt.add(part, actionKey, objectKey, keyboardKey)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "WorldPrompt"
	prompt:SetAttribute("ActionKey", actionKey)
	prompt:SetAttribute("ObjectKey", objectKey)
	prompt.ActionText = Localize.get("en", actionKey)
	prompt.ObjectText = Localize.get("en", objectKey)
	prompt.KeyboardKeyCode = keyboardKey or Enum.KeyCode.E
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = part
	return prompt
end

function WorldPrompt.near(root, part)
	return root ~= nil and (root.Position - part.Position).Magnitude <= 11
end

return WorldPrompt
