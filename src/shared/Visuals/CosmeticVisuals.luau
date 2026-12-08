--!nonstrict
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Catalog = require(script.Parent.Parent.Config.Cosmetics)
local Palette = require(script.Parent.Parent.Config.Palette)
local Shapes = require(script.Parent.Shapes)
local Items = require(script.Parent.ItemVisuals)
local Visual = {}
local fallback

local function asset(id, variant)
	local folder = ReplicatedStorage:FindFirstChild("CosmeticAssets")
	local product = folder and id and folder:FindFirstChild(id)
	local template = product and product:FindFirstChild(variant)
	if not template or not template:IsA("Model") then return end
	local model = template:Clone()
	Shapes.forEachPart(model, function(part)
		part.Anchored = true
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		part.Massless = true
	end)
	return model
end

local function tint(part, color)
	local original = part:GetAttribute("CosmeticBaseColor")
	if not original then
		original = part.Color
		part:SetAttribute("CosmeticBaseColor", original)
	end
	part.Color = color or original
end

local function display(parent, cf, model)
	local previous = parent:FindFirstChild("CosmeticAppearance")
	if previous then previous:Destroy() end
	if model then
		model.Name = "CosmeticAppearance"
		model:PivotTo(cf)
		model.Parent = parent
	end
end

local function preferCosmetic(model, slot, id)
	for _, part in model:GetDescendants() do
		if part:GetAttribute("CosmeticSlot") == slot then
			part:SetAttribute("UseOriginal", id ~= nil)
		end
	end
end

function Visual.truck(model, origin, id)
	preferCosmetic(model, "Truck", id)
	local shell = asset(id, "World")
	display(model, origin, shell)
	local color = id and Catalog.items[id].color
	for _, element in model.Body:GetChildren() do
		if element.Name == "Corner" or string.sub(element.Name, 1, 4) == "Wall" then
			Shapes.forEachPart(element, function(part) tint(part, color) end)
		end
	end
end

function Visual.apron(character, id)
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not torso then return end
	local model = id and (asset(id, "World") or fallback(id))
	local cf = torso.CFrame * CFrame.new(0, -torso.Size.Y * 0.30, -torso.Size.Z / 2 - 0.07)
	display(character, cf, model)
	if model then
		Shapes.forEachPart(model, function(part)
			part.Anchored = false
			local weld = Instance.new("WeldConstraint")
			weld.Part0, weld.Part1 = torso, part
			weld.Parent = part
		end)
	end
end

function Visual.uniform(model, id)
	preferCosmetic(model, "Uniform", id)
	local body = model:FindFirstChild("Body")
	if not body or not body:IsA("BasePart") then return end
	tint(body, id and Catalog.items[id].color)
	display(model, body.CFrame, asset(id, "World"))
end

function Visual.furniture(model, theme, id)
	preferCosmetic(model, "Furniture", id)
	local color = id and Catalog.items[id].color
	display(model, theme.cf, asset(id, theme.kind))
	for _, part in theme.parts do
		tint(part, color)
	end
end

function Visual.wrap(height, id)
	local custom = asset(id, "World")
	if custom then return custom end
	local wrap = Items.buildWrap(height)
	if id then
		Shapes.forEachPart(wrap.Paper, function(part) tint(part, Catalog.items[id].color) end)
	end
	return wrap
end

fallback = function(id)
	local item = Catalog.items[id]
	if item.slot == "Wrap" then return Visual.wrap(1, id) end
	local model = Instance.new("Model")
	local function block(size, position, color)
		Shapes.part({ size = size, cf = CFrame.new(position), color = color, collide = false, parent = model })
	end

	if item.slot == "Truck" then
		block(Vector3.new(4.6, 2.35, 2.25), Vector3.new(0, 1.45, 0), item.color)
		block(Vector3.new(2.4, 0.95, 0.08), Vector3.new(-0.55, 1.86, -1.14), Palette.BrownDeep)
		block(Vector3.new(2.7, 0.15, 0.7), Vector3.new(-0.55, 1.35, -1.2), Palette.ButterYellow)
		for _, x in { -1.35, 1.45 } do
			for _, z in { -1.06, 1.06 } do
				Shapes.cylinderZ({ length = 0.36, diameter = 0.9, cf = CFrame.new(x, 0.48, z),
					color = Palette.Tire, parent = model })
			end
		end
	elseif item.slot == "Furniture" then
		block(Vector3.new(2.5, 0.24, 2), Vector3.new(0, 1.5, 0), item.color)
		block(Vector3.new(0.38, 1.4, 0.38), Vector3.new(0, 0.74, 0), Palette.Wood)
		block(Vector3.new(1.3, 0.15, 1.25), Vector3.new(0, 0.09, 0), Palette.WoodDark)
	elseif item.slot == "Apron" then
		block(Vector3.new(0.82, 0.94, 0.12), Vector3.zero, item.color)
		block(Vector3.new(1.10, 0.12, 0.11), Vector3.new(0, 0.14, 0), item.color)
		block(Vector3.new(0.33, 0.26, 0.12), Vector3.new(0, -0.20, -0.05), Palette.CreamLight)
	elseif item.slot == "Uniform" then
		block(Vector3.new(1.25, 1.35, 0.74), Vector3.zero, item.color)
		block(Vector3.new(0.8, 0.82, 0.12), Vector3.new(0, -0.07, -0.4), Palette.ButterYellow)
		block(Vector3.new(1.65, 0.37, 0.68), Vector3.new(0, 0.35, 0), item.color)
	end
	model.WorldPivot = CFrame.identity
	return model
end

function Visual.preview(id)
	return asset(id, "Preview") or fallback(id)
end

return Visual
