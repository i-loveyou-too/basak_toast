--!nonstrict
-- 영업장 배정, 선택 및 주방 출입.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local World = require(Shared.Config.World)
local Net = require(Shared.Constants.Net)
local Localize = require(Shared.Localization.Localize)
local Loan = require(Shared.Config.Loan)
local Palette = require(Shared.Config.Palette)
local TruckBuilder = require(script.Parent.Parent.World.TruckBuilder)
local ShopBuilder = require(script.Parent.Parent.World.ShopBuilder)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local PlotService = {}

PlotService.trucks = {} -- 기존 주방 식별자(TruckId)로 트럭과 매장을 조회한다.
PlotService.assignments = {}
PlotService.order = {}

local KITCHEN_WALK_SPEED = 0
local NORMAL_WALK_SPEED = 16

function PlotService:Init(S)
	self.S = S
	local folder = Instance.new("Folder")
	folder.Name = "Trucks"
	folder.Parent = workspace
	for _, zone in World.Zones do
		local refs = TruckBuilder.build(zone.id, zone.truckCFrame, folder)
		refs.zone = zone
		refs.shop = ShopBuilder.build(zone.id .. "Shop", zone.shopCFrame, folder)
		self.trucks[refs.shop.id] = refs.shop
		self:makeOwnerSign(refs.shop)
		self.trucks[zone.id] = refs
		table.insert(self.order, zone.id)
		self:makeOwnerSign(refs)
	end
end

local function venuePreview(parent, refs, name, section)
	local preview = Instance.new("Model")
	preview.Name = name
	local shell = refs.model[section]:Clone()
	shell.Parent = preview
	for _, part in shell:GetDescendants() do
		if part:IsA("LayerCollector") or part:IsA("ProximityPrompt") then part:Destroy() end
	end
	preview.WorldPivot = refs.local_(0, 0, 0)
	preview:PivotTo(CFrame.identity)
	preview.Parent = parent
end

function PlotService:Start()
	for _, refs in self.trucks do
		if refs.isShop then self.S.ShopService:restore(refs, { level = 0, furniture = {} }) end
		refs.enterPrompt.Triggered:Connect(function(player)
			self:onEnterPrompt(player, refs)
		end)
		refs.exitPrompt.Triggered:Connect(function(player)
			if self:getTruck(player) == refs and player:GetAttribute("InKitchen") then
				self:exitKitchen(player)
			end
		end)
	end

	local representative = self.trucks[self.order[1]]
	local previews = Instance.new("Folder")
	previews.Name = "VenuePreviews"
	venuePreview(previews, representative, "Truck", "Body")
	venuePreview(previews, representative.shop, "Shop", "ShopShell")
	previews.Parent = ReplicatedStorage

	Net.get("Kitchen").OnServerEvent:Connect(function(player, action)
		if action == "exit" and player:GetAttribute("InKitchen") then
			self:exitKitchen(player)
		elseif action == "enter" and not player:GetAttribute("InKitchen") then
			-- The shop always validates proximity to its cooktop.
			self:enterKitchen(player)
		end
	end)

	Players.PlayerAdded:Connect(function(player)
		self:onPlayerAdded(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(function()
			self:onPlayerAdded(player)
		end)
	end
end

function PlotService:makeOwnerSign(refs)
	local anchor = refs.ownerSignAnchor
	local gui = Instance.new("BillboardGui")
	gui.Name = "OwnerTag"
	gui.Adornee = anchor
	gui.Size = UDim2.fromOffset(260, 40)
	gui.StudsOffset = Vector3.new(0, 2.4, 0)
	gui.MaxDistance = 120
	gui.Enabled = false
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.BackgroundColor3 = Palette.CreamLight
	label.BackgroundTransparency = 0.1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = Palette.ToastBrown
	label.TextScaled = true
	label.Parent = gui
	Instance.new("UICorner", label).CornerRadius = UDim.new(1, 0)
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 6)
	pad.PaddingBottom = UDim.new(0, 6)
	pad.Parent = label
	refs.ownerTag = gui
end

function PlotService:updateTruckSign(player: Player)
	local refs = self.assignments[player]
	if not refs then return end
	local locale = player:GetAttribute("Language") or "ko"
	local name = Localize.get(locale, "ui.truck", { name = player.DisplayName })
	local earned = player:GetAttribute("LoanPaidOff") == true
	refs.ownerTag.Text.Text = earned and (name .. "\n" .. Localize.get(locale, Loan.Reward.TitleKey)) or name
	refs.ownerSignAnchor.Color = earned and Loan.Reward.SignColor or Palette.CreamLight
end

function PlotService:onPlayerAdded(player: Player)
	local profile = self.S.PlayerDataService:load(player)
	if not player.Parent then
		-- 로드 중에 나간 경우
		self.S.PlayerDataService.profiles[player] = nil
		return
	end
	self.S.CosmeticService:load(player)
	player:SetAttribute("InKitchen", false)
	player:SetAttribute("Held", "")
	player:SetAttribute("StoreOpen", false)

	player.CharacterAdded:Connect(function(character)
		-- 리스폰 시 주방 상태 초기화 후 내 트럭 뒷문 앞에서 시작
		if player:GetAttribute("InKitchen") then
			player:SetAttribute("InKitchen", false)
		end
		self:placeAtTruck(player, character)
	end)

	for _, id in self.order do
		local refs = self.trucks[id]
		if refs.owner == nil then
			self.assignments[player] = refs
			local shop = profile.data.shop
			refs.owner = player
			refs.shop.owner = player
			refs.shop.cosmeticFurniture = profile.data.cosmetics.equipped.Furniture
			self.S.ShopService:restore(refs.shop, shop)
			self.S.CosmeticService:apply(player, "Truck", profile.data.cosmetics.equipped.Truck)
			self.S.CookingService:applyEquipment(id, profile.data.unlocks.equipment)
			self.S.CookingService:applyEquipment(refs.shop.id, shop.equipment)
			local locale = player:GetAttribute("Language") or "ko"
			self:updateTruckSign(player)
			player:GetAttributeChangedSignal("LoanPaidOff"):Connect(function() self:updateTruckSign(player) end)
			player:GetAttributeChangedSignal("Language"):Connect(function() self:updateTruckSign(player) end)
			refs.ownerTag.Enabled = true
			refs.shop.ownerTag.Text.Text = Localize.get(locale, "shop.owner", { name = player.DisplayName })
			refs.shop.ownerTag.Enabled = shop.level > 0
			self:activateVenue(player, shop.level > 0 and shop.selected == "Shop" and refs.shop or refs)
			if player.Character then
				self:placeAtTruck(player, player.Character)
			end
			task.delay(2, function()
				if player.Parent and player:GetAttribute("VenueType") == "Truck" then
					Feedback.notify(player, "notify.truckAssigned", { zone = Localize.get(locale, refs.zone.nameKey) }, "good")
				end
			end)
			return
		end
	end
	task.delay(2, function()
		Feedback.notify(player, "notify.noTruck", nil, "bad")
	end)
end

function PlotService:release(player: Player)
	self.S.CosmeticService:apply(player, "Truck", nil)
	for id, refs in self.trucks do
		if refs.owner == player then
			self.S.CustomerService:clearTruck(id)
			self.S.CookingService:resetTruck(id)
			self.S.CookingService:applyEquipment(id, nil)
			refs.owner = nil
			refs.ownerTag.Enabled = false
			if not refs.isShop then refs.ownerSignAnchor.Color = Palette.CreamLight end
			if refs.isShop then
				refs.cosmeticFurniture = nil
				self.S.ShopService:restore(refs, { level = 0, furniture = {} })
			end
		end
	end
	self.S.OrderService:clearOwner(player.UserId)
	self.assignments[player] = nil
	self.S.EconomyService:clear(player)
end

function PlotService:getTruck(player: Player)
	local id = player:GetAttribute("TruckId")
	local refs = id and self.trucks[id]
	if refs and refs.owner == player then
		return refs
	end
	return nil
end

function PlotService:getShopPlot(player)
	local truck = self.assignments[player]
	return truck and truck.shop
end

function PlotService:activateVenue(player, refs)
	local venue = refs.isShop and "Shop" or "Truck"
	self.S.EconomyService:selectVenue(player, venue)
	player:SetAttribute("VenueType", venue)
	player:SetAttribute("TruckId", refs.id)
	self.S.PlayerDataService:publish(player)
	self.S.CoachService:selectVenue(player, refs.isShop == true)
end

function PlotService:selectVenue(player, venue)
	local truck = self.assignments[player]
	if not truck then return end
	local refs = venue == "Shop" and truck.shop or truck
	if refs == self:getTruck(player) then return "selected" end
	if self.S.CustomerService:isOpen(truck.id) or self.S.CustomerService:isOpen(truck.shop.id) then return "closeFirst" end
	if self.S.ItemService:getHeld(player) or self.S.ItemService:isBusy(player) then return "emptyHands" end
	if player:GetAttribute("InKitchen") then self:exitKitchen(player) end
	self:activateVenue(player, refs)
	if player.Character then self:placeAtTruck(player, player.Character) end
	return "selected"
end

-- 접속/리스폰 직후 넓은 마을을 헤매지 않도록 내 트럭 뒷문 앞으로 옮긴다
function PlotService:placeAtTruck(player: Player, character: Model)
	task.spawn(function()
		local root = character:WaitForChild("HumanoidRootPart", 10)
		if not root then return end
		task.wait(0.2)
		local refs = self:getTruck(player)
		if refs and character == player.Character and character.Parent and not player:GetAttribute("InKitchen") then
			character:PivotTo((refs.arrivalCFrame or refs.exitCFrame) * CFrame.Angles(0, math.pi, 0))
		end
	end)
end

function PlotService:onEnterPrompt(player: Player, refs)
	if self:getTruck(player) ~= refs or player:GetAttribute("InKitchen") then
		return
	end
	self:enterKitchen(player)
end

function PlotService:enterKitchen(player: Player)
	local refs = self:getTruck(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not refs or not humanoid or humanoid.Health <= 0 then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then return end
	if refs.isShop and (root.Position - refs.kitchenEntrance.Position).Magnitude > math.max(World.ShopEnterRange, refs.enterPrompt.MaxActivationDistance + 1) then
		return
	end
	character:PivotTo(refs.standCFrame)
	-- 조리 중에는 제자리에 고정 (WASD가 시점 이동에 쓰이고, 몸이 밀려 카메라가 흔들리지 않게)
	root.AssemblyLinearVelocity = Vector3.zero
	root.Anchored = true
	humanoid.WalkSpeed = KITCHEN_WALK_SPEED
	humanoid.JumpHeight = 0
	humanoid.JumpPower = 0
	player:SetAttribute("InKitchen", true)
	self.S.OrderService:broadcast(player.UserId)
end

function PlotService:exitKitchen(player: Player)
	local refs = self:getTruck(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	player:SetAttribute("InKitchen", false)
	player:SetAttribute("SauceReady", false)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if refs and character then
		character:PivotTo(refs.exitCFrame)
	end
	if root then
		root.Anchored = false
	end
	if humanoid then
		humanoid.WalkSpeed = NORMAL_WALK_SPEED
		humanoid.JumpHeight = 7.2
		humanoid.JumpPower = 50
	end
end

return PlotService
