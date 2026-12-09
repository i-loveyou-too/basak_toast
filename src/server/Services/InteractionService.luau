--!nonstrict
-- 클라이언트 상호작용 요청 검증과 분배 (GDD 20장 기술 원칙)
--   · RemoteEvent 인자 타입 검증
--   · 요청 빈도 제한
--   · 주방 안에 있는지, 자기 트럭인지(매장 소유권), 상호작용 거리 확인

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Cooking = require(Shared.Config.Cooking)
local Net = require(Shared.Constants.Net)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local InteractionService = {}

local lastRequest = {}

function InteractionService:Init(S)
	self.S = S
end

function InteractionService:Start()
	Net.get("Interact").OnServerEvent:Connect(function(player, target, mode, ticketId)
		local ok, err = pcall(self.onInteract, self, player, target, mode, ticketId)
		if not ok then
			warn("[Interaction] 처리 중 오류:", err)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

local function targetPosition(target: Instance): Vector3?
	if target:IsA("Model") then
		-- PrimaryPart가 없는 스테이션 모델도 있으므로 피벗 대신 바운딩 박스 중심을 쓴다
		local cf = target:GetBoundingBox()
		return cf.Position
	elseif target:IsA("BasePart") then
		return target.Position
	end
	return nil
end

function InteractionService:onInteract(player: Player, target, mode, ticketId)
	if typeof(target) ~= "Instance" or not target:IsDescendantOf(workspace) then
		return
	end
	if mode ~= nil and mode ~= "flip" then return end
	if self.S.ProgressionService then self.S.ProgressionService:touch(player) end
	if ticketId ~= nil and (type(ticketId) ~= "number" or not (ticketId >= 1) or ticketId % 1 ~= 0) then return end
	local t = os.clock()
	if lastRequest[player] and t - lastRequest[player] < Cooking.InteractCooldown then
		return
	end
	lastRequest[player] = t

	if player:GetAttribute("InKitchen") ~= true then
		return
	end
	local kind = target:GetAttribute("Interact")
	if type(kind) ~= "string" then
		return
	end
	local refs = self.S.PlotService:getTruck(player)
	if not refs or target:GetAttribute("TruckId") ~= refs.id then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local pos = targetPosition(target)
	if not root or not pos or (pos - root.Position).Magnitude > Cooking.InteractRange then
		return
	end
	if kind ~= "Window" and self.S.ItemService:isBusy(player) then
		return
	end

	local ts = self.S.CookingService.trucks[refs.id]
	if not ts then
		return
	end
	if player:GetAttribute("SauceReady") == true and kind ~= "Board" and kind ~= "HoldingSlot" and kind ~= "SauceBottle" and kind ~= "Window" then
		return Feedback.notify(player, "notify.sauceChooseBoard", nil, "info")
	end
	if mode == "flip" then
		local item
		if kind == "Item" then
			item = self.S.ItemService:fromModel(target)
		elseif kind == "GriddleSlot" then
			local slot = ts.slots[target:GetAttribute("SlotIndex")]
			item = slot and slot.item
		else
			return
		end
		if not item or item.location ~= "Griddle" then return end
	end
	if kind == "Customer" then
		return self.S.CustomerService:onInteract(player, ts, target)
	elseif kind == "ShopPickup" and refs.isShop and target == refs.pickup then
		return self.S.CustomerService:pickup(player, refs, ticketId)
	elseif kind == "StaffHandoff" and target == refs.staffHandoff and target.CanQuery then
		return self.S.StaffService:handoff(player, refs, ticketId)
	elseif kind == "Window" and (target == refs.shutter or target == refs.shutterHandle) then
		return self.S.CustomerService:toggleOpen(player, ts)
	end
	return self.S.CookingService:handle(player, ts, target, kind, mode)
end

return InteractionService
