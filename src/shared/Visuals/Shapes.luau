--!nonstrict
-- 둥글고 통통한 로우폴리 스타일을 위한 기본 도형 빌더.
-- Phase 0 그레이박스/스타일 테스트용이며, 최종 모델은 Blender MeshPart로 교체한다. (docs/ART_BIBLE.md)

local Shapes = {}

local DEFAULT_MATERIAL = Enum.Material.SmoothPlastic
local Y_AXIS = CFrame.Angles(0, 0, math.pi / 2) -- Cylinder 축(X)을 Y로 세운다
local Z_AXIS = CFrame.Angles(0, math.pi / 2, 0) -- Cylinder 축(X)을 Z로 돌린다

Shapes.Y_AXIS = Y_AXIS
Shapes.Z_AXIS = Z_AXIS

--[[
spec = {
	shape = "Block" | "Ball" | "Cylinder" | "Wedge",
	size: Vector3, cf: CFrame, color: Color3,
	material?, parent?, name?, collide? (기본 true), query? (기본 true),
	alpha?, shadow? (기본 true), reflect?
}
]]
function Shapes.part(spec)
	local p
	if spec.shape == "Wedge" then
		p = Instance.new("WedgePart")
	else
		p = Instance.new("Part")
		p.Shape = Enum.PartType[spec.shape or "Block"]
	end
	p.Name = spec.name or "Part"
	p.Size = spec.size
	p.CFrame = spec.cf
	p.Color = spec.color
	p.Material = spec.material or DEFAULT_MATERIAL
	p.Anchored = true
	p.CanCollide = spec.collide ~= false
	p.CanTouch = false
	p.CanQuery = spec.query ~= false
	p.CastShadow = spec.shadow ~= false
	p.Transparency = spec.alpha or 0
	if spec.alpha and spec.alpha > 0 and spec.alpha < 1 then
		p:SetAttribute("BaseAlpha", spec.alpha)
	end
	p.Reflectance = spec.reflect or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = spec.parent
	return p
end

local function with(spec, overrides)
	local t = table.clone(spec)
	for k, v in overrides do
		t[k] = v
	end
	return t
end

function Shapes.ball(spec)
	return Shapes.part(with(spec, { shape = "Ball" }))
end

-- 세로 원기둥. spec.height, spec.diameter
function Shapes.cylinderY(spec)
	return Shapes.part(with(spec, {
		shape = "Cylinder",
		size = Vector3.new(spec.height, spec.diameter, spec.diameter),
		cf = spec.cf * Y_AXIS,
	}))
end

-- Z축 원기둥 (바퀴 등)
function Shapes.cylinderZ(spec)
	return Shapes.part(with(spec, {
		shape = "Cylinder",
		size = Vector3.new(spec.length, spec.diameter, spec.diameter),
		cf = spec.cf * Z_AXIS,
	}))
end

-- X축 원기둥
function Shapes.cylinderX(spec)
	return Shapes.part(with(spec, {
		shape = "Cylinder",
		size = Vector3.new(spec.length, spec.diameter, spec.diameter),
	}))
end

-- 위에서 봤을 때 모서리가 둥근 판 (XZ 평면 라운드). 식빵, 계란, 도마, 받침 등.
-- spec.radius. 결과는 Model 하나로 묶인다.
function Shapes.roundedSlab(spec)
	local group = Instance.new("Model")
	group.Name = spec.name or "Slab"
	local s = spec.size
	local r = math.min(spec.radius or 0.3, s.X / 2 - 0.01, s.Z / 2 - 0.01)
	local cf = spec.cf

	local function piece(size, offset, shape, rot)
		return Shapes.part(with(spec, {
			name = "Piece",
			parent = group,
			shape = shape,
			size = size,
			cf = cf * offset * (rot or CFrame.identity),
		}))
	end

	piece(Vector3.new(math.max(s.X - 2 * r, 0.05), s.Y, s.Z), CFrame.identity, "Block")
	piece(Vector3.new(s.X, s.Y, math.max(s.Z - 2 * r, 0.05)), CFrame.identity, "Block")
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			piece(
				Vector3.new(s.Y, 2 * r, 2 * r),
				CFrame.new(sx * (s.X / 2 - r), 0, sz * (s.Z / 2 - r)),
				"Cylinder",
				Y_AXIS
			)
		end
	end
	group.Parent = spec.parent
	return group
end

-- 옆에서 봤을 때 모서리가 둥근 상자 (YZ 평면 라운드, X축 방향으로 긴 형태). 차체, 지붕, 버스 같은 덩어리.
function Shapes.roundedBoxX(spec)
	local group = Instance.new("Model")
	group.Name = spec.name or "Box"
	local s = spec.size
	local r = math.min(spec.radius or 0.4, s.Y / 2 - 0.01, s.Z / 2 - 0.01)
	local cf = spec.cf

	local function piece(size, offset, shape)
		return Shapes.part(with(spec, {
			name = "Piece",
			parent = group,
			shape = shape,
			size = size,
			cf = cf * offset,
		}))
	end

	piece(Vector3.new(s.X, math.max(s.Y - 2 * r, 0.05), s.Z), CFrame.identity, "Block")
	piece(Vector3.new(s.X, s.Y, math.max(s.Z - 2 * r, 0.05)), CFrame.identity, "Block")
	for _, sy in { -1, 1 } do
		for _, sz in { -1, 1 } do
			piece(Vector3.new(s.X, 2 * r, 2 * r), CFrame.new(0, sy * (s.Y / 2 - r), sz * (s.Z / 2 - r)), "Cylinder")
		end
	end
	group.Parent = spec.parent
	return group
end

-- 모든 방향 모서리가 둥근 상자 (가구, 건물 덩어리). 파트 수가 많으므로 큰 덩어리에만 사용.
function Shapes.roundedBox(spec)
	local group = Instance.new("Model")
	group.Name = spec.name or "RoundBox"
	local s = spec.size
	local r = math.min(spec.radius or 0.4, s.X / 2 - 0.01, s.Y / 2 - 0.01, s.Z / 2 - 0.01)
	local cf = spec.cf

	local function piece(shape, size, offset, rot)
		return Shapes.part(with(spec, {
			name = "Piece",
			parent = group,
			shape = shape,
			size = size,
			cf = cf * offset * (rot or CFrame.identity),
		}))
	end

	-- 세 방향 십자 블록
	piece("Block", Vector3.new(s.X - 2 * r, s.Y - 2 * r, s.Z), CFrame.identity)
	piece("Block", Vector3.new(s.X - 2 * r, s.Y, s.Z - 2 * r), CFrame.identity)
	piece("Block", Vector3.new(s.X, s.Y - 2 * r, s.Z - 2 * r), CFrame.identity)
	local hx, hy, hz = s.X / 2 - r, s.Y / 2 - r, s.Z / 2 - r
	-- 12개 모서리 원기둥
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			piece("Cylinder", Vector3.new(s.X - 2 * r, 2 * r, 2 * r), CFrame.new(0, a * hy, b * hz))
			piece("Cylinder", Vector3.new(s.Y - 2 * r, 2 * r, 2 * r), CFrame.new(a * hx, 0, b * hz), Y_AXIS)
			piece("Cylinder", Vector3.new(s.Z - 2 * r, 2 * r, 2 * r), CFrame.new(a * hx, b * hy, 0), Z_AXIS)
		end
	end
	-- 8개 꼭짓점 구
	for _, a in { -1, 1 } do
		for _, b in { -1, 1 } do
			for _, c in { -1, 1 } do
				piece("Ball", Vector3.new(2 * r, 2 * r, 2 * r), CFrame.new(a * hx, b * hy, c * hz))
			end
		end
	end
	group.Parent = spec.parent
	return group
end

function Shapes.forEachPart(inst: Instance, fn)
	if inst:IsA("BasePart") then
		fn(inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			fn(d)
		end
	end
end

function Shapes.setColor(inst: Instance, color: Color3)
	Shapes.forEachPart(inst, function(p)
		if not p:GetAttribute("KeepColor") then
			p.Color = color
		end
	end)
end

function Shapes.setAlpha(inst: Instance, alpha: number)
	Shapes.forEachPart(inst, function(p)
		if not p:GetAttribute("AlwaysHidden") then
			p.Transparency = alpha
		end
	end)
end

-- 파트 표면에 글자를 붙인다 (간판, 메뉴판, 포장지 스티커)
function Shapes.label(part: BasePart, face: Enum.NormalId, text: string, color: Color3, opts)
	opts = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = opts.name or "Label"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = opts.ppu or 60
	gui.LightInfluence = opts.lightInfluence or 0.6
	gui.Parent = part
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = opts.font or Enum.Font.FredokaOne
	t.Text = text
	t.TextColor3 = color
	t.TextScaled = true
	t.TextWrapped = true
	t.Parent = gui
	if opts.padding then
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(opts.padding, 0)
		pad.PaddingRight = UDim.new(opts.padding, 0)
		pad.PaddingTop = UDim.new(opts.padding, 0)
		pad.PaddingBottom = UDim.new(opts.padding, 0)
		pad.Parent = t
	end
	return gui, t
end

return Shapes
