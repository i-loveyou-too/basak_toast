--!nonstrict
-- 아이템(재료/도구/토스트) 레지스트리와 "손에 든 것" 관리.
-- 아이템은 서버에서만 생성되며 ID로 추적한다 → 클라이언트가 아이템을 복제할 수 없다.
-- 손에 든 아이템 모델은 ReplicatedStorage.HeldItems/<UserId> 로 옮겨 두고,
-- 클라이언트가 이를 복제해 1인칭 손 앞에 보여 준다.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local ItemVisuals = require(Shared.Visuals.ItemVisuals)
local Shapes = require(Shared.Visuals.Shapes)

local ItemService = {}

ItemService.items = {}
ItemService.held = {} -- [userId] = item
ItemService.busy = {} -- [userId] = true (포장 애니메이션 중 등)
ItemService.nextId = 0

local heldFolder: Folder

function ItemService:Init(S)
	self.S = S
	heldFolder = ReplicatedStorage:FindFirstChild("HeldItems") or Instance.new("Folder")
	heldFolder.Name = "HeldItems"
	heldFolder.Parent = ReplicatedStorage
end

function ItemService:Start()
	Players.PlayerRemoving:Connect(function(player)
		self:clearPlayer(player)
	end)
end

local function tagModel(model: Model, item)
	model:SetAttribute("Interact", "Item")
	model:SetAttribute("ItemId", item.id)
	model:SetAttribute("Kind", item.kind)
	model:SetAttribute("OwnerId", item.ownerId)
	model:SetAttribute("TruckId", item.truckId)
end

function ItemService:register(kind: string, owner: Player, truckId: string, model: Model)
	self.nextId += 1
	local item = {
		id = self.nextId,
		kind = kind,
		ownerId = owner.UserId,
		truckId = truckId,
		model = model,
		location = "None",
	}
	if ItemVisuals.isTwoSided(kind) then
		item.cook = { a = 0, b = 0, down = "a", flips = 0 }
		item.lastState = {}
	end
	tagModel(model, item)
	self.items[item.id] = item
	return item
end

function ItemService:create(kind: string, owner: Player, truckId: string)
	local model = ItemVisuals.build(kind)
	return self:register(kind, owner, truckId, model)
end

function ItemService:fromModel(model: Instance)
	local id = model:GetAttribute("ItemId")
	return id and self.items[id] or nil
end

function ItemService:destroy(item)
	if not item then
		return
	end
	self.items[item.id] = nil
	if item.model then
		item.model:Destroy()
	end
	item.location = "None"
end

-- 레지스트리에서만 제거하고 모델은 남긴다 (토스트 조립 시 재료 모델을 토스트에 합칠 때)
function ItemService:unregister(item)
	self.items[item.id] = nil
end

function ItemService:getHeld(player: Player)
	return self.held[player.UserId]
end

function ItemService:isBusy(player: Player): boolean
	return self.busy[player.UserId] == true
end

function ItemService:setBusy(player: Player, value: boolean)
	self.busy[player.UserId] = value or nil
	player:SetAttribute("KitchenBusy", value)
end

local function bumpVersion(player: Player)
	player:SetAttribute("HeldVersion", (player:GetAttribute("HeldVersion") or 0) + 1)
end

function ItemService:hold(player: Player, item)
	assert(self.held[player.UserId] == nil, "already holding")
	self.held[player.UserId] = item
	item.location = "Held"
	item.slot = nil
	local model = item.model
	model.Name = tostring(player.UserId)
	model:PivotTo(CFrame.identity)
	model.Parent = heldFolder
	player:SetAttribute("Held", item.kind)
	player:SetAttribute("HeldCooked", item.cook ~= nil and item.cook.flips > 0)
	player:SetAttribute("HeldHeated", item.cook ~= nil and (item.cook.a > 0 or item.cook.b > 0))
	bumpVersion(player)
end

-- 손을 비운다. 반환된 아이템의 모델은 호출한 쪽이 다른 곳으로 옮기거나 파괴해야 한다.
function ItemService:release(player: Player)
	local item = self.held[player.UserId]
	self.held[player.UserId] = nil
	if item then
		item.model.Name = item.kind .. "_" .. item.id
		item.location = "None"
	end
	player:SetAttribute("Held", "")
	player:SetAttribute("HeldCooked", false)
	player:SetAttribute("HeldHeated", false)
	bumpVersion(player)
	return item
end

-- 손에 든 아이템의 종류가 바뀔 때 (토스트 → 포장된 토스트)
function ItemService:refreshHeld(player: Player)
	local item = self.held[player.UserId]
	player:SetAttribute("Held", item and item.kind or "")
	bumpVersion(player)
end

function ItemService:clearPlayer(player: Player)
	local item = self:release(player)
	if item then
		self:destroy(item)
	end
	self:setBusy(player, false)
end

-- 토스트 모델: 조리대 재료 모델들을 하나로 묶는다
function ItemService:createToast(owner: Player, truckId: string, layers, baseCFrame: CFrame)
	local model = Instance.new("Model")
	model.Name = "Toast"
	local root = Shapes.part({
		name = "Root",
		size = Vector3.new(0.2, 0.2, 0.2),
		cf = baseCFrame,
		color = Color3.new(1, 1, 1),
		alpha = 1,
		collide = false,
		query = false,
		shadow = false,
		parent = model,
	})
	root:SetAttribute("AlwaysHidden", true)
	model.PrimaryPart = root
	local summary = {}
	for i, layer in layers do
		local layerModel = layer.model
		layerModel:SetAttribute("Interact", nil)
		layerModel:SetAttribute("ItemId", nil)
		layerModel.Name = "Layer" .. i .. "_" .. layer.kind
		layerModel.Parent = model
		table.insert(summary, { kind = layer.kind, quality = layer.layerQuality or 1 })
		self:unregister(layer)
	end
	local item = self:register("Toast", owner, truckId, model)
	item.layers = summary
	item.height = 0
	for _, l in layers do
		item.height += (l.layerHeight or 0)
	end
	return item
end

return ItemService
