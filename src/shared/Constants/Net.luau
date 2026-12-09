--!nonstrict
-- RemoteEvent 이름과 접근자. 서버가 생성하고 클라이언트는 기다린다.
--   Interact (C→S) target: Instance            상호작용 요청
--   Kitchen  (C→S) action: "exit"               주방 나가기
--   Notify   (S→C) key, args, tone              알림 문구
--   Orders   (S→C) tickets                       주문 목록 갱신
--   Fx       (S→C) name, position?               효과음/이펙트
--   Coach    (S→C) key, args, targets, flags     "지금 할 일" 안내와 강조 대상
--   Tutorial (C→S) action: "start" | "skip" | "restart" | "help" | "seen", id   튜토리얼·상황별 안내
--   Settings (C→S) { sensitivity, invertX, invertY, zoom }   카메라·조작 설정 저장
--   Progress (S→C) kind, payload                 레벨업·목표 달성 연출
--   Ops      (C→S) action                        주방 밖 운영 패널 (테이블 정리 등)

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = {}

Net.Events = { "Interact", "Kitchen", "Notify", "Orders", "Fx", "Coach", "Tutorial", "Language", "ShiftSummary", "BuyEquipment", "Shop", "Cosmetics", "Staff", "StudioDev" }

table.insert(Net.Events, "Bank")
table.insert(Net.Events, "Settings")
table.insert(Net.Events, "Progress")
table.insert(Net.Events, "Ops")
table.insert(Net.Events, "Shift") -- (C→S) "ready" | "finish"  다음 영업 시작 / 지금 마감

local folder: Folder? = nil

local function getFolder(): Folder
	if folder then
		return folder
	end
	if RunService:IsServer() then
		local f = ReplicatedStorage:FindFirstChild("Remotes")
		if not f then
			f = Instance.new("Folder")
			f.Name = "Remotes"
			f.Parent = ReplicatedStorage
		end
		for _, name in Net.Events do
			if not f:FindFirstChild(name) then
				local remote = Instance.new("RemoteEvent")
				remote.Name = name
				remote.Parent = f
			end
		end
		folder = f
	else
		folder = ReplicatedStorage:WaitForChild("Remotes")
	end
	return folder :: Folder
end

function Net.get(name: string): RemoteEvent
	local f = getFolder()
	if RunService:IsServer() then
		return f:FindFirstChild(name) :: RemoteEvent
	end
	return f:WaitForChild(name) :: RemoteEvent
end

function Net.setup()
	getFolder()
end

return Net
