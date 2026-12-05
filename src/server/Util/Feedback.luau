--!nonstrict
-- 서버 → 클라이언트 알림/이펙트 전송 도우미

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage:WaitForChild("Shared").Constants.Net)

local Feedback = {}

-- tone: "info" | "good" | "bad"
function Feedback.notify(player: Player, key: string, args: { [string]: any }?, tone: string?)
	if player and player.Parent then
		Net.get("Notify"):FireClient(player, key, args or {}, tone or "info")
	end
end

function Feedback.fx(player: Player, name: string, position: Vector3?)
	if player and player.Parent then
		Net.get("Fx"):FireClient(player, name, position)
	end
end

return Feedback
