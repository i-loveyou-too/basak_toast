--!nonstrict
-- 음식/도구 모델 생성기. 서버(실제 아이템)와 클라이언트(손에 든 모습)가 같은 형태를 쓴다.
-- 모든 아이템 Model은 바닥 중앙에 투명한 Root 파트를 두고 PrimaryPart로 지정한다.
-- 굽는 재료는 "Down"(철판에 닿는 면) / "Up"(위를 보는 면) 그룹을 가지며 각각 굽기 색상을 받는다.

local Shapes = require(script.Parent.Shapes)
local Skin = require(script.Parent.AssetSkin)
local Palette = require(script.Parent.Parent.Config.Palette)
local Cooking = require(script.Parent.Parent.Config.Cooking)

local ItemVisuals = {}

local ITEM = { collide = false, shadow = true }

local function spec(t)
	local s = table.clone(ITEM)
	for k, v in t do
		s[k] = v
	end
	return s
end

local function newModel(kind: string)
	local model = Instance.new("Model")
	model.Name = kind
	local root = Shapes.part({
		name = "Root",
		size = Vector3.new(0.2, 0.2, 0.2),
		cf = CFrame.identity,
		color = Palette.MilkCream,
		alpha = 1,
		collide = false,
		query = false,
		shadow = false,
		parent = model,
	})
	root:SetAttribute("AlwaysHidden", true)
	model.PrimaryPart = root
	model:SetAttribute("Kind", kind)
	return model
end

local function group(model: Model, name: string)
	local g = Instance.new("Model")
	g.Name = name
	g.Parent = model
	return g
end

-- 굽는 재료 공통: 같은 크기의 Down/Up 두 판을 겹친다 (뒤집기 = 색 교환)
local function twoSidedSlab(kind, size: Vector3, radius: number)
	local model = newModel(kind)
	local colors = Cooking.Colors[kind]
	local half = size.Y / 2
	local down = group(model, "Down")
	local up = group(model, "Up")
	Shapes.roundedSlab(spec({
		name = "Slab",
		size = Vector3.new(size.X, half, size.Z),
		radius = radius,
		cf = CFrame.new(0, half / 2, 0),
		color = colors.raw,
		parent = down,
	}))
	Shapes.roundedSlab(spec({
		name = "Slab",
		size = Vector3.new(size.X, half, size.Z),
		radius = radius,
		cf = CFrame.new(0, half * 1.5, 0),
		color = colors.raw,
		parent = up,
	}))
	return model
end

local builders = {}

builders.Bread = function()
	local model = twoSidedSlab("Bread", Vector3.new(1.5, Cooking.LayerHeight.Bread, 1.5), 0.28)
	return model
end

builders.Egg = function()
	local model = twoSidedSlab("Egg", Vector3.new(1.36, Cooking.LayerHeight.Egg, 1.36), 0.16)
	local top = model:FindFirstChild("Up")
	if top then
		-- 옥수수 토핑은 익는 색이 변하는 계란 표면과 분리해 낱알 형태를 유지한다.
		for _, position in {
			Vector3.new(-0.38, 0, -0.35), Vector3.new(0.02, 0, -0.39), Vector3.new(0.36, 0, -0.27),
			Vector3.new(-0.18, 0, -0.03), Vector3.new(0.28, 0, 0.06), Vector3.new(-0.38, 0, 0.28),
			Vector3.new(0.02, 0, 0.32), Vector3.new(0.37, 0, 0.35), Vector3.new(-0.03, 0, -0.02),
		} do
			local kernel = Shapes.ball(spec({
				name = "CornKernel",
				size = Vector3.new(0.16, 0.09, 0.13),
				cf = CFrame.new(position.X, Cooking.LayerHeight.Egg + 0.015, position.Z),
				color = Palette.ButterDeep,
				collide = false,
				query = false,
				shadow = false,
				parent = top,
			}))
			kernel:SetAttribute("KeepColor", true)
		end
	end
	return model
end

builders.Ham = function()
	local model = newModel("Ham")
	local h = Cooking.LayerHeight.Ham / 2
	local colors = Cooking.Colors.Ham
	Shapes.cylinderY(spec({
		name = "Disk",
		height = h,
		diameter = 1.42,
		cf = CFrame.new(0, h / 2, 0),
		color = colors.raw,
		parent = group(model, "Down"),
	}))
	Shapes.cylinderY(spec({
		name = "Disk",
		height = h,
		diameter = 1.42,
		cf = CFrame.new(0, h * 1.5, 0),
		color = colors.raw,
		parent = group(model, "Up"),
	}))
	return model
end

builders.Bacon = function()
	local model = newModel("Bacon")
	local h = Cooking.LayerHeight.Bacon / 2
	local colors = Cooking.Colors.Bacon
	for i, side in { "Down", "Up" } do
		local g = group(model, side)
		for _, z in { -0.26, 0.26 } do
			Shapes.roundedSlab(spec({
				name = "Strip",
				size = Vector3.new(1.55, h, 0.42),
				radius = 0.12,
				cf = CFrame.new(0, h * (i - 0.5), z) * CFrame.Angles(0, z * 0.25, 0),
				color = colors.raw,
				parent = g,
			}))
		end
	end
	return model
end

builders.Cheese = function()
	local model = newModel("Cheese")
	Shapes.roundedSlab(spec({
		name = "Slice",
		size = Vector3.new(1.38, Cooking.LayerHeight.Cheese, 1.38),
		radius = 0.08,
		cf = CFrame.new(0, Cooking.LayerHeight.Cheese / 2, 0) * CFrame.Angles(0, math.rad(45), 0),
		color = Color3.fromHex("F5C653"),
		parent = model,
	}))
	return model
end

builders.Sauce = function()
	local model = newModel("Sauce")
	local h = Cooking.LayerHeight.Sauce
	local sauce = Color3.fromHex("C9553F")
	for i, z in { -0.38, 0, 0.38 } do
		Shapes.roundedSlab(spec({
			name = "Line",
			size = Vector3.new(1.15, h, 0.1),
			radius = 0.04,
			cf = CFrame.new(0, h / 2, z) * CFrame.Angles(0, (i % 2 == 0) and 0.22 or -0.22, 0),
			color = sauce,
			parent = model,
		}))
	end
	return model
end

builders.Butter = function()
	local model = newModel("Butter")
	Shapes.roundedSlab(spec({
		name = "Paper",
		size = Vector3.new(0.75, 0.03, 0.6),
		radius = 0.05,
		cf = CFrame.new(0, 0.015, 0),
		color = Palette.CreamLight,
		parent = model,
	}))
	Shapes.roundedSlab(spec({
		name = "Pat",
		size = Vector3.new(0.55, 0.28, 0.42),
		radius = 0.09,
		cf = CFrame.new(0, 0.17, 0),
		color = Palette.ButterYellow,
		parent = model,
	}))
	return model
end

builders.EggMold = function()
	local model = newModel("EggMold")
	local steel = Palette.Steel
	local h = 0.34
	for _, z in { -0.74, 0.74 } do
		Shapes.part(spec({ name = "Wall", size = Vector3.new(1.58, h, 0.1), cf = CFrame.new(0, h / 2, z), color = steel, reflect = 0.12, parent = model }))
	end
	for _, x in { -0.74, 0.74 } do
		Shapes.part(spec({ name = "Wall", size = Vector3.new(0.1, h, 1.58), cf = CFrame.new(x, h / 2, 0), color = steel, reflect = 0.12, parent = model }))
	end
	-- 손잡이
	Shapes.part(spec({ name = "Arm", size = Vector3.new(0.5, 0.06, 0.12), cf = CFrame.new(1.0, h - 0.03, 0), color = steel, parent = model }))
	Shapes.cylinderX(spec({
		name = "Grip",
		length = 0.55,
		diameter = 0.2,
		cf = CFrame.new(1.45, h - 0.03, 0),
		color = Palette.ToastBrown,
		parent = model,
	}))
	return model
end

builders.EggPitcher = function()
	local model = newModel("EggPitcher")
	Shapes.cylinderY(spec({
		name = "Body",
		height = 1.0,
		diameter = 0.9,
		cf = CFrame.new(0, 0.5, 0),
		color = Palette.CreamLight,
		alpha = 0.15,
		reflect = 0.05,
		parent = model,
	}))
	Shapes.cylinderY(spec({
		name = "Batter",
		height = 0.62,
		diameter = 0.82,
		cf = CFrame.new(0, 0.34, 0),
		color = Cooking.Colors.Egg.liquid,
		parent = model,
	}))
	Shapes.part(spec({
		name = "Spout",
		shape = "Wedge",
		size = Vector3.new(0.3, 0.22, 0.3),
		cf = CFrame.new(0, 0.92, -0.5) * CFrame.Angles(0, math.pi, 0),
		color = Palette.CreamLight,
		parent = model,
	}))
	-- 손잡이 (블록 3개로 만든 고리)
	for _, def in {
		{ Vector3.new(0.12, 0.12, 0.35), CFrame.new(0, 0.82, 0.6) },
		{ Vector3.new(0.12, 0.6, 0.12), CFrame.new(0, 0.55, 0.74) },
		{ Vector3.new(0.12, 0.12, 0.35), CFrame.new(0, 0.28, 0.6) },
	} do
		Shapes.part(spec({ name = "Handle", size = def[1], cf = def[2], color = Palette.ButterYellow, parent = model }))
	end
	return model
end

local foodSizes = {
	Bread = { "bread_raw", 1.5, 1.5 },
	Egg = { "egg", 1.36, 1.36 },
	Ham = { "ham", 1.42, 1.42 },
	Bacon = { "bacon", 1.55, 0.94 },
	Cheese = { "cheese", 1.45, 1.45 },
}

local tools = {
	Butter = { "butter", Vector3.new(0.75, 0.31, 0.6) },
	EggMold = { "mold", Vector3.new(2.05, 0.36, 1.58) },
	EggPitcher = { "egg_pitcher", Vector3.new(1.14, 1.04, 1.45) },
}

function ItemVisuals.build(kind: string): Model
	local fn = builders[kind]
	assert(fn, "ItemVisuals: unknown kind " .. tostring(kind))
	local model = fn()
	local food = foodSizes[kind]
	local tool = tools[kind]
	if food then
		local size = Vector3.new(food[2], Cooking.LayerHeight[kind], food[3])
		if ItemVisuals.isTwoSided(kind) then
			for _, face in { "Down", "Up" } do
				local side = model[face]
				local suffix = string.lower(face)
				local original = side:GetChildren()
				Skin.attach(side, food[1] .. "_" .. suffix, CFrame.identity, size, original, {
					name = "IngredientSkin",
					states = kind == "Bread" and suffix or nil,
					matchAlpha = kind == "Egg",
					matchTint = kind ~= "Bread",
				})
			end
		else
			Skin.attach(model, food[1], CFrame.identity, size, { model.Slice })
		end
	elseif tool then
		local cf = kind == "EggMold" and CFrame.new(0.235, 0, 0) * CFrame.Angles(0, math.pi, 0) or CFrame.identity
		Skin.attach(model, tool[1], cf, tool[2], model:GetChildren())
	end
	return model
end

function ItemVisuals.setBreadStage(model, down, up)
	for _, side in { "Down", "Up" } do
		local group = model:FindFirstChild(side)
		local skin = group and group:FindFirstChild("IngredientSkin")
		if skin then skin:SetAttribute("Stage", side == "Down" and down or up) end
	end
end

function ItemVisuals.isTwoSided(kind: string): boolean
	return kind == "Bread" or kind == "Egg" or kind == "Ham" or kind == "Bacon"
end

-- 덜 굳은 계란을 틀에서 뺐을 때 퍼진 자국 (Down 그룹에 넣어 같이 색이 바뀐다)
function ItemVisuals.addSpill(model: Model)
	local down = model:FindFirstChild("Down")
	if not down or down:FindFirstChild("Spill") then
		return
	end
	local g = Instance.new("Model")
	g.Name = "Spill"
	g.Parent = down
	for _, def in { { 1.9, Vector3.new(0.18, 0, 0.1) }, { 1.6, Vector3.new(-0.25, 0, -0.2) }, { 1.2, Vector3.new(0.3, 0, -0.45) } } do
		Shapes.cylinderY(spec({
			name = "Blob",
			height = 0.04,
			diameter = def[1],
			cf = CFrame.new(def[2] + Vector3.new(0, 0.02, 0)),
			color = Cooking.Colors.Egg.raw,
			parent = g,
		}))
	end
end

-- 포장지: 토스트 아래쪽 2/3를 감싸는 종이 + 버터색 띠 + 스티커
function ItemVisuals.buildWrap(height: number): Model
	local wrap = Instance.new("Model")
	wrap.Name = "Wrap"
	local paperH = math.max(height * 0.68, 0.4)
	Shapes.roundedSlab(spec({
		name = "Paper",
		size = Vector3.new(1.66, paperH, 1.66),
		radius = 0.3,
		cf = CFrame.new(0, paperH / 2 - 0.02, 0),
		color = Palette.MilkCream,
		parent = wrap,
	}))
	Shapes.roundedSlab(spec({
		name = "Band",
		size = Vector3.new(1.7, 0.2, 1.7),
		radius = 0.31,
		cf = CFrame.new(0, paperH * 0.55, 0),
		color = Palette.ButterYellow,
		parent = wrap,
	}))
	local sticker = Shapes.part(spec({
		name = "Sticker",
		size = Vector3.new(0.9, 0.34, 0.04),
		cf = CFrame.new(0, paperH * 0.55, 0.86),
		color = Palette.ButterYellow,
		parent = wrap,
	}))
	Shapes.label(sticker, Enum.NormalId.Back, "BASAK", Palette.ToastBrown, { ppu = 80 })
	wrap.WorldPivot = CFrame.identity
	return wrap
end

return ItemVisuals
