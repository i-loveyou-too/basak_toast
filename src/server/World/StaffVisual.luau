--!nonstrict
local ServerStorage = game:GetService("ServerStorage")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Palette = require(Shared.Config.Palette)
local Shapes = require(Shared.Visuals.Shapes)
local Skin = require(Shared.Visuals.AssetSkin)
local Anim = require(script.Parent.Parent.Util.Anim)

local Visual = {}

-- Optional ServerStorage/StaffModels/Staff template. Set the model pivot at its feet.
-- Named Hand, Leg and Foot parts opt into the default walk/reach animation.
function Visual.build(name, uniform, parent, cf)
	local templates = ServerStorage:FindFirstChild("StaffModels")
	local template = templates and templates:FindFirstChild("Staff")
	local model = template and template:IsA("Model") and template:Clone() or Instance.new("Model")
	if not template or not template:IsA("Model") then
		local function ball(part, size, x, y, z, color)
			return Shapes.ball({ name = part, size = size, cf = CFrame.new(x, y, z), color = color, parent = model })
		end
		local skin = Palette.Skin[(uniform - 1) % #Palette.Skin + 1]
		local shirt = Palette.Outfit[(uniform - 1) % #Palette.Outfit + 1]
		ball("Body", Vector3.new(1, 1.22, 0.75), 0, 0.97, 0, shirt)
		ball("Apron", Vector3.new(0.79, 0.87, 0.20), 0, 0.90, -0.33, Palette.ButterYellow)
		ball("Head", Vector3.new(1.17, 1.10, 1.09), 0, 1.86, 0, skin)
		ball("Cap", Vector3.new(1.25, 0.42, 1.11), 0, 2.33, 0, Palette.CreamLight)
		local mascot = ({ "bori", "momo", "dodo" })[(uniform - 1) % 3 + 1]
		for _, sign in { -1, 1 } do
			ball("Eye", Vector3.one * 0.11, sign * 0.20, 1.91, -0.5, Palette.Eye)
			local hand = ball("Hand", Vector3.one * 0.29, sign * 0.56, 0.99, -0.02, skin)
			local leg = ball("Leg", Vector3.new(0.32, 0.66, 0.36), sign * 0.24, 0.32, 0, Palette.BrownDeep)
			local foot = ball("Foot", Vector3.new(0.34, 0.2, 0.45), sign * 0.24, 0.13, -0.09, Palette.WoodDark)
			-- The source mascots face +Z. Match the existing rig's -Z and keep
			-- its per-limb reach and stride transforms.
			local side = sign > 0 and "left" or "right"
			local turn = CFrame.Angles(0, math.pi, 0)
			Skin.attach(model, mascot .. "_" .. side .. "_arm", CFrame.new(sign * 0.65, 0.67, 0) * turn,
				Vector3.new(0.37, 0.61, 0.41), { hand }, { follow = hand, cosmeticSlot = "Uniform" })
			Skin.attach(model, mascot .. "_" .. side .. "_foot", CFrame.new(sign * 0.27, 0, -0.10) * turn,
				Vector3.new(0.47, 0.43, 0.58), { foot, leg }, { follow = foot, cosmeticSlot = "Uniform" })
		end
		Skin.attach(model, mascot .. "_body", CFrame.new(0, 0.30, 0) * CFrame.Angles(0, math.pi, 0),
			Vector3.new(1.39, mascot == "momo" and 2.36 or 2.16, 1.09),
			Skin.named(model, { "Body", "Apron", "Head", "Cap", "Eye" }), { cosmeticSlot = "Uniform" })
		model.WorldPivot = CFrame.identity
	end
	Shapes.forEachPart(model, function(part)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
	end)
	model.Name = name
	model:PivotTo(cf)
	model.Parent = parent
	return model
end

function Visual.reach(model)
	local hand = model:FindFirstChild("Hand")
	if not hand or not hand:IsA("BasePart") then return end
	local base = hand.CFrame
	Anim.tween(hand, 0.16, { CFrame = base * CFrame.new(0, 0.28, -0.30) })
	task.wait(0.18)
	if hand.Parent then Anim.tween(hand, 0.18, { CFrame = base }) end
end

function Visual.addHandoff(refs)
	local shelf = Shapes.part({
		name = "StaffHandoff", size = Vector3.new(2.25, 0.23, 1.25),
		cf = refs.local_(7.38, 4.28, -0.16), color = Palette.SageGreen,
		collide = false, parent = refs.model,
	})
	shelf:SetAttribute("Interact", "StaffHandoff")
	shelf:SetAttribute("TruckId", refs.id)
	Shapes.label(shelf, Enum.NormalId.Top, "직원 · STAFF", Palette.BrownDeep, { ppu = 52 })
	refs.staffHandoff = shelf
	return shelf
end

return Visual
