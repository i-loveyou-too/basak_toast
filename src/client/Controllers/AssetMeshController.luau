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
local waiting = {}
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
	-- The generated data has a bottom-center origin. A MeshPart made from an
	-- EditableMesh keeps the mesh's own origin (Studio check: it is not
	-- recentred), so the vertices are moved here to put the box center at the
	-- origin. attach() then lifts each part by half its height onto the anchor.
	local positions = table.create(vertexCount)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	local vertexStart = offset
	for i = 1, vertexCount do
		local position = Vector3.new(buffer.readi16(data, offset), buffer.readi16(data, offset + 2),
			buffer.readi16(data, offset + 4)) / 32760
		positions[i] = position
		low, high = low:Min(position), high:Max(position)
		offset += 9
	end
	local center = (low + high) / 2
	offset = vertexStart
	for i = 1, vertexCount do
		vertices[i] = mesh:AddVertex(positions[i] - center)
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
	return center, high - low
end

local users = {}
local retryAt = {}
local RETRY_DELAY = 4

-- Editable meshes share a small client memory budget. Free the templates that
-- no skin uses any more so the kitchen in front of the player can load.
local function freeUnusedTemplates()
	local freed = 0
	for id, template in cache do
		if template and (users[id] or 0) <= 0 then
			template.part:Destroy()
			template.mesh:Destroy()
			cache[id] = nil
			freed += 1
		end
	end
	return freed
end

local function createTemplate(id)
	local mesh
	local ok, result = pcall(function()
		mesh = AssetService:CreateEditableMesh()
		if not mesh then return nil end
		local center, size = decode(mesh, id)
		local part = AssetService:CreateMeshPartAsync(Content.fromObject(mesh), {
			CollisionFidelity = Enum.CollisionFidelity.Box,
		})
		return { part = part, center = center, size = size, mesh = mesh }
	end)
	if mesh and not (ok and result) then mesh:Destroy() end
	return ok, result
end

local function getTemplate(id)
	if cache[id] ~= nil then return cache[id] or nil end
	if disabled or not Geometry:FindFirstChild(id) then return nil end
	if retryAt[id] and os.clock() < retryAt[id] then return nil end

	local ok, result = createTemplate(id)
	if ok and not result and freeUnusedTemplates() > 0 then
		ok, result = createTemplate(id)
	end
	if not ok then
		disabled = true
		cache[id] = false
		warn("[Basak assets] Using original visual for " .. id .. ": " .. tostring(result))
		return nil
	end
	if not result then
		-- Budget is full: keep the original shape for now and try again later.
		if not retryAt[id] then
			warn("[Basak assets] Using original visual for " .. id .. " until mesh memory frees up")
		end
		retryAt[id] = os.clock() + RETRY_DELAY
		return nil
	end
	retryAt[id] = nil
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
	users[entry.id] = (users[entry.id] or 1) - 1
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
	if not template then
		if not entry then waiting[anchor] = true end
		return
	end
	if not anchor:IsDescendantOf(workspace) or templateId(anchor) ~= id then return end
	waiting[anchor] = nil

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
	users[id] = (users[id] or 0) + 1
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

local Players = game:GetService("Players")
local NEAR_DISTANCE = 140 -- 이 거리 안의 외형만 메시로 바꾼다
local FAR_DISTANCE = 220 -- 이보다 멀어지면 메시를 내려 메모리를 돌려준다

local function ownVenue()
	local player = Players.LocalPlayer
	local truckId = player and player:GetAttribute("TruckId")
	local trucks = truckId and workspace:FindFirstChild("Trucks")
	return trucks and (trucks:FindFirstChild("FoodTruck_" .. truckId) or trucks:FindFirstChild("Shop_" .. truckId))
end

-- 0: 내 주방(설비·재료·손에 든 것), 1: 내 트럭/매장 외관과 카메라 근처, nil: 멀어서 나중에
local KITCHEN_FOLDERS = { "Interior", "Stations", "Items" }
local function priority(anchor, venue, cameraPosition)
	local camera = workspace.CurrentCamera
	if camera and anchor:IsDescendantOf(camera) then return 0 end
	local character = Players.LocalPlayer and Players.LocalPlayer.Character
	if character and anchor:IsDescendantOf(character) then return 0 end
	if venue and anchor:IsDescendantOf(venue) then
		for _, name in KITCHEN_FOLDERS do
			local folder = venue:FindFirstChild(name)
			if folder and anchor:IsDescendantOf(folder) then return 0 end
		end
		return 1
	end
	if not cameraPosition or (anchor.Position - cameraPosition).Magnitude <= NEAR_DISTANCE then return 1 end
	return nil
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
			local venue = ownVenue()
			local camera = workspace.CurrentCamera
			local cameraPosition = camera and camera.CFrame.Position
			local first, later = {}, {}
			for object in pending do
				if object.Parent then
					local rank = priority(object, venue, cameraPosition)
					if rank == 0 then table.insert(first, object)
					elseif rank == 1 then table.insert(later, object)
					else waiting[object] = true end
				end
			end
			for _, object in first do attach(object) end
			for _, object in later do attach(object) end
		end
		working = false
	end)
end

-- 멀어진 남의 트럭·매장 메시는 내리고, 기다리던 외형은 다시 시도한다.
local function refreshDistance()
	local venue = ownVenue()
	local camera = workspace.CurrentCamera
	local cameraPosition = camera and camera.CFrame.Position
	if not cameraPosition then return end
	for anchor in active do
		if priority(anchor, venue, cameraPosition) == nil
			and (anchor.Position - cameraPosition).Magnitude > FAR_DISTANCE then
			remove(anchor)
			waiting[anchor] = true
		end
	end
	for anchor in waiting do
		if not anchor:IsDescendantOf(workspace) then
			waiting[anchor] = nil
		elseif priority(anchor, venue, cameraPosition) ~= nil then
			waiting[anchor] = nil
			queue(anchor)
		end
	end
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
		waiting[anchor] = nil
	end)
	for _, anchor in CollectionService:GetTagged(Skin.Tag) do watch(anchor) end
	task.spawn(function()
		while true do
			task.wait(2)
			refreshDistance()
		end
	end)
	local player = Players.LocalPlayer
	if player then
		player:GetAttributeChangedSignal("TruckId"):Connect(refreshDistance)
		player:GetAttributeChangedSignal("InKitchen"):Connect(refreshDistance)
	end
end

return Controller
