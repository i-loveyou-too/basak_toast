--!nonstrict
-- Decode only visible assets and share one mesh per geometry ID on this client.
local AssetService = game:GetService("AssetService")
local CollectionService = game:GetService("CollectionService")
local EncodingService = game:GetService("EncodingService")
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Skin = require(Shared.Visuals.AssetSkin)
local Geometry = Shared.Visuals.AssetGeometry

local Controller = {}
local cache = {}
local active = {}
local fallbackOwners = {}
local occluderFades = {}
local queued = {}
local working = false
local disabled = false

local function decode(mesh, id)
	local encoded = require(Geometry[id]):gsub("%s", "")
	local data = EncodingService:Base64Decode(buffer.fromstring(encoded))
	local vertexCount = buffer.readu16(data, 0)
	local triangleCount = buffer.readu16(data, 2)
	local colorCount = buffer.readu8(data, 4)
	local offset = 5
	local vertices, normals, colors = table.create(vertexCount), table.create(vertexCount), table.create(colorCount)
	for i = 1, colorCount do
		colors[i] = mesh:AddColor(Color3.fromRGB(buffer.readu8(data, offset), buffer.readu8(data, offset + 1),
			buffer.readu8(data, offset + 2)), 1)
		offset += 4
	end
	for i = 1, vertexCount do
		vertices[i] = mesh:AddVertex(Vector3.new(buffer.readi16(data, offset), buffer.readi16(data, offset + 2),
			buffer.readi16(data, offset + 4)) / 32760)
		local normal = Vector3.new(buffer.readi8(data, offset + 6), buffer.readi8(data, offset + 7), buffer.readi8(data, offset + 8))
		normals[i] = mesh:AddNormal(normal.Magnitude > 0 and normal.Unit or Vector3.yAxis)
		offset += 9
	end
	for _ = 1, triangleCount do
		local a = buffer.readu16(data, offset) + 1
		local b = buffer.readu16(data, offset + 2) + 1
		local c = buffer.readu16(data, offset + 4) + 1
		local color = colors[buffer.readu8(data, offset + 6) + 1]
		local face = mesh:AddTriangle(vertices[a], vertices[b], vertices[c])
		mesh:SetFaceColors(face, { color, color, color })
		mesh:SetFaceNormals(face, { normals[a], normals[b], normals[c] })
		offset += 7
	end
end

local function getTemplate(id)
	if cache[id] ~= nil then return cache[id] or nil end

	if disabled or not Geometry:FindFirstChild(id) then return nil end
	local mesh
	local ok, result = pcall(function()
		mesh = AssetService:CreateEditableMesh()
		if not mesh then return nil end
		decode(mesh, id)
		local center, size = mesh:GetCenter(), mesh:GetSize()
		local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
		return { part = part, center = center, size = size, mesh = mesh }
	end)
	if not ok or not result then
		if mesh then mesh:Destroy() elseif not ok then disabled = true end
		cache[id] = false
		warn("[Basak assets] Using original visual for " .. id .. ": " .. tostring(result or "editable mesh budget exhausted"))
		return nil
	end
	cache[id] = result
	return result
end

local function updateMeshFade(entry)
	local modifier = 0
	for fallback in entry.fallback do
		local fade = occluderFades[fallback]
		if fade then modifier = math.max(modifier, fade.modifier) end
	end
	entry.part.LocalTransparencyModifier = modifier
end

-- The camera raycasts against the original geometry. Keep it hidden when a
-- skin is loaded and fade the visible mesh instead.
function Controller.setOccluderFade(fallback, modifier)
	local entry = fallbackOwners[fallback]
	local fade = occluderFades[fallback]
	if modifier then
		if not fade then
			fade = { previous = entry and entry.fallback[fallback] or fallback.LocalTransparencyModifier }
			occluderFades[fallback] = fade
		end
		fade.modifier = modifier
	elseif fade then
		occluderFades[fallback] = nil
		modifier = fade.previous
	end
	if entry then
		updateMeshFade(entry)
	elseif modifier and fallback.Parent then
		fallback.LocalTransparencyModifier = modifier
	end
end

local function remove(anchor)
	local entry = active[anchor]
	if not entry then return end
	for _, connection in entry.connections do connection:Disconnect() end
	if entry.part then entry.part:Destroy() end
	for fallback, modifier in entry.fallback do
		fallbackOwners[fallback] = nil
		local fade = occluderFades[fallback]
		fallback.LocalTransparencyModifier = fade and fade.modifier or modifier
	end
	active[anchor] = nil
end

local function templateId(anchor)
	if anchor:GetAttribute("UseOriginal") then return nil end
	local id = anchor:GetAttribute("AssetId")
	local states = anchor:GetAttribute("States")
	if states then
		local stage = anchor:GetAttribute("Stage")
		local prefix = stage == "Burnt" and "bread_burnt_" or
			(stage == "Perfect" or stage == "Overcooked") and "bread_golden_" or "bread_raw_"
		return prefix .. states
	end
	return id
end

local function attach(anchor)
	if not anchor:IsDescendantOf(workspace) then return end
	local id = templateId(anchor)
	if not id then remove(anchor) return end
	local entry = active[anchor]
	if entry and entry.id == id then return end
	local template = getTemplate(id)
	if not template or not anchor:IsDescendantOf(workspace) or templateId(anchor) ~= id then return end

	remove(anchor)
	local part = template.part:Clone()
	part.Name = "BasakMesh_" .. id
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = not anchor:GetAttribute("NoShadow")
	part.Color = Color3.new(1, 1, 1)
	part.Material = Enum.Material.SmoothPlastic
	part.Reflectance = 0

	entry = { id = id, part = part, fallback = {}, connections = {} }
	active[anchor] = entry
	local primary, follow
	local function updateTransform()
		part.Size = anchor.Size * template.size
		local cf = follow and follow.CFrame * anchor:GetAttribute("FollowOffset") or anchor.CFrame
		part.CFrame = cf * CFrame.new(anchor.Size * template.center)
	end
	local function updateAppearance()
		if primary then
			part.Transparency = anchor:GetAttribute("MatchAlpha") and primary.Transparency
				or (primary.Transparency == 1 and 1 or 0)
			if anchor:GetAttribute("MatchTint") then part.Color = primary.Color end
		end
	end
	local function bind(ref)
		if not ref:IsA("ObjectValue") then return end
		local function refresh()
			local original = ref.Value
			if not original or not original:IsA("BasePart") then return end
			if ref.Name == "FollowVisual" then
				if follow ~= original then
					follow = original
					table.insert(entry.connections, original:GetPropertyChangedSignal("CFrame"):Connect(updateTransform))
					updateTransform()
				end
				return
			end
			if entry.fallback[original] == nil then
				local fade = occluderFades[original]
				entry.fallback[original] = fade and fade.previous or original.LocalTransparencyModifier
				fallbackOwners[original] = entry
				original.LocalTransparencyModifier = 1
				if fade then updateMeshFade(entry) end
			end
			if ref.Name == "PrimaryVisual" and not primary then
				primary = original
				table.insert(entry.connections, original:GetPropertyChangedSignal("Transparency"):Connect(updateAppearance))
				if anchor:GetAttribute("MatchTint") then
					table.insert(entry.connections, original:GetPropertyChangedSignal("Color"):Connect(updateAppearance))
				end
				updateAppearance()
			end
		end
		table.insert(entry.connections, ref:GetPropertyChangedSignal("Value"):Connect(refresh))
		refresh()
	end
	for _, ref in anchor:GetChildren() do bind(ref) end
	table.insert(entry.connections, anchor.ChildAdded:Connect(bind))
	table.insert(entry.connections, anchor:GetPropertyChangedSignal("CFrame"):Connect(updateTransform))
	table.insert(entry.connections, anchor:GetPropertyChangedSignal("Size"):Connect(updateTransform))
	updateTransform()
	part.Parent = anchor
end

local function queue(anchor)
	if not anchor:IsDescendantOf(workspace) then return end
	queued[anchor] = true
	if working then return end
	working = true
	task.defer(function()
		while next(queued) do
			local pending = queued
			queued = {}
			for object in pending do attach(object) end
		end
		working = false
	end)
end

function Controller.init()
	local watched = {}
	local function watch(anchor)
		if watched[anchor] or not anchor:IsA("BasePart") then return end
		watched[anchor] = {
			anchor.AncestryChanged:Connect(function()
				if anchor:IsDescendantOf(workspace) then queue(anchor) else remove(anchor) end
			end),
			anchor:GetAttributeChangedSignal("AssetId"):Connect(function() queue(anchor) end),
			anchor:GetAttributeChangedSignal("Stage"):Connect(function() queue(anchor) end),
			anchor:GetAttributeChangedSignal("UseOriginal"):Connect(function() queue(anchor) end),
		}
		queue(anchor)
	end
	CollectionService:GetInstanceAddedSignal(Skin.Tag):Connect(watch)
	CollectionService:GetInstanceRemovedSignal(Skin.Tag):Connect(function(anchor)
		local connections = watched[anchor]
		if connections then
			for _, connection in connections do connection:Disconnect() end
			watched[anchor] = nil
		end
		remove(anchor)
		queued[anchor] = nil
	end)
	for _, anchor in CollectionService:GetTagged(Skin.Tag) do watch(anchor) end
end

return Controller
