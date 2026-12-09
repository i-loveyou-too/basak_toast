--!nonstrict
-- 하루 3회 영업 (Config/Shift). 영업 상태 기계:
--   Rest(휴식·준비) → Open(영업, 남은 시간 카운트다운) → Closing(새 손님 없음, 접수한 주문 마무리)
--   → 주방 정리·정산(CustomerService:clearTruck) → Rest(다음 시간대). 저녁 뒤에는 하루 총정산 후 다음 날.
-- 튜토리얼·연습 모드에서는 시간이 흐르지 않는다(튜토리얼이 끝나는 순간부터 카운트다운).
-- 플레이어 표시용 속성: Day, ShiftPeriod, ShiftPhase, ShiftEndsAt, ShiftSeconds

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Shift = require(Shared.Config.Shift)
local Net = require(Shared.Constants.Net)
local Feedback = require(script.Parent.Parent.Util.Feedback)

local ShiftService = {}
ShiftService.states = {} -- [player] = { phase, endsAt, closingUntil, truckId }

local TOTAL_KEYS = { "revenue", "tips", "ingredients", "refunds", "wages", "fees", "served", "wasted", "net" }

local function now()
	return workspace:GetServerTimeNow()
end

function ShiftService:Init(S)
	self.S = S
end

function ShiftService:Start()
	Net.get("Shift").OnServerEvent:Connect(function(player, action)
		if action == "ready" then
			self:ready(player)
		elseif action == "finish" then
			self:finishNow(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		self.states[player] = nil
	end)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.5 then return end
		acc = 0
		for player, state in self.states do
			local ok, err = pcall(self.tick, self, player, state)
			if not ok then warn("[Shift] 처리 오류:", err) end
		end
	end)
end

function ShiftService:data(player)
	local data = self.S.PlayerDataService:get(player)
	return data and data.shift
end

function ShiftService:state(player)
	local state = self.states[player]
	if not state then
		state = { phase = "Rest" }
		self.states[player] = state
	end
	return state
end

-- 튜토리얼·연습 중에는 영업 시간이 흐르지 않는다
local function untimed(S, refs): boolean
	return refs == nil or S.CustomerService.inTutorial(refs)
		or (not refs.isShop and refs.owner ~= nil and refs.owner:GetAttribute("PracticeMode") == true)
end

function ShiftService:publish(player: Player)
	local shift = self:data(player)
	if not shift or not player.SetAttribute or not player.Parent then return end
	local state = self:state(player)
	player:SetAttribute("Day", shift.day)
	player:SetAttribute("ShiftPeriod", Shift.period(shift.period).id)
	player:SetAttribute("ShiftPhase", state.phase)
	player:SetAttribute("ShiftEndsAt", state.phase == "Closing" and state.closingUntil or state.endsAt)
	player:SetAttribute("ShiftSeconds", Shift.duration())
end

----------------------------------------------------------------------------- 시작

-- 영업창을 열거나 [영업 시작]을 누르면 호출된다 (CustomerService:openStore가 실제로 가게를 연다)
function ShiftService:onOpened(player: Player, refs)
	local state = self:state(player)
	state.phase = "Open"
	state.truckId = refs.id
	state.closingUntil = nil
	state.endsAt = not untimed(self.S, refs) and now() + Shift.duration() or nil
	self:publish(player)
end

function ShiftService:ready(player: Player)
	local refs = self.S.PlotService:getTruck(player)
	local state = self:state(player)
	if not refs or state.phase ~= "Rest" or self.S.CustomerService:isOpen(refs.id) then return end
	self.S.CustomerService:openStore(player, refs)
end

----------------------------------------------------------------------------- 진행

function ShiftService:tick(player: Player, state)
	if state.phase == "Rest" then return end
	local S = self.S
	local refs = S.PlotService:getTruck(player)
	-- 다른 경로로 가게가 닫혔다면(트럭 반납·장소 이동) 정산 없이 휴식으로 돌린다
	if not refs or refs.id ~= state.truckId or not S.CustomerService:isOpen(refs.id) then
		state.phase, state.endsAt, state.closingUntil = "Rest", nil, nil
		self:publish(player)
		return
	end
	local t = now()
	if state.phase == "Open" then
		if not state.endsAt then
			if untimed(S, refs) then return end
			-- 튜토리얼이 끝나는 순간부터 이번 영업 시간을 센다
			state.endsAt = t + Shift.duration()
			self:publish(player)
			return
		end
		if t >= state.endsAt then self:beginClosing(player, refs, state) end
	elseif state.phase == "Closing" then
		if t >= (state.closingUntil or t) or not S.CustomerService:hasOpenWork(refs) then
			self:finish(player, refs)
		end
	end
end

-- 영업시간 종료: 새 손님을 받지 않고, 아직 주문을 받지 않은 손님은 돌려보낸다.
function ShiftService:beginClosing(player: Player, refs, state)
	state.phase = "Closing"
	state.closingUntil = now() + Shift.ClosingGraceSeconds
	self.S.CustomerService:stopIntake(refs)
	self:publish(player)
	local hasWork = self.S.CustomerService:hasOpenWork(refs)
	Feedback.notify(player, hasWork and "shift.closingOrders" or "shift.closingNow", nil, "info")
	Feedback.fx(player, "UIClick")
end

-- [지금 마감] 버튼: 남은 주문은 취소되고 남은 음식은 폐기된다
function ShiftService:finishNow(player: Player)
	local refs = self.S.PlotService:getTruck(player)
	local state = self:state(player)
	if not refs or state.phase == "Rest" or not self.S.CustomerService:isOpen(refs.id) then return end
	self:finish(player, refs)
end

local function addTotals(today, summary)
	for _, key in TOTAL_KEYS do
		today[key] = (today[key] or 0) + (summary[key] or 0)
	end
end

-- 주방 정리(남은 음식 폐기·초기화) → 정산 → 다음 시간대로. 영업창을 닫아도 여기로 온다.
function ShiftService:finish(player: Player, refs)
	local S = self.S
	local state = self:state(player)
	local timed = state.endsAt ~= nil or state.phase == "Closing"
	local summary = S.CustomerService:clearTruck(refs.id)
	S.OrderService:clearOwner(player.UserId)
	state.phase, state.endsAt, state.closingUntil = "Rest", nil, nil

	local shift = self:data(player)
	if summary and shift and timed then
		summary.day = shift.day
		summary.period = Shift.period(shift.period).id
		addTotals(shift.today, summary)
		if shift.period >= #Shift.Periods then
			-- 저녁 마감: 하루 총정산을 함께 보내고 다음 날 아침으로
			summary.dayTotals = table.clone(shift.today)
			shift.today = {}
			shift.day += 1
			shift.period = 1
		else
			shift.period += 1
		end
		summary.nextDay = shift.day
		summary.nextPeriod = Shift.period(shift.period).id
		S.PlayerDataService:markDirty(player)
	end
	self:publish(player)
	if summary then
		Net.get("ShiftSummary"):FireClient(player, summary)
	end
	return summary
end

return ShiftService
