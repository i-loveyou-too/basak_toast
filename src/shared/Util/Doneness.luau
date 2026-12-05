--!nonstrict
-- 굽기 상태 계산과 색상 보간 (GDD 10.2)

local Cooking = require(script.Parent.Parent.Config.Cooking)

local Doneness = {}

Doneness.Order = { "Raw", "Undercooked", "Perfect", "Overcooked", "Burnt" }

function Doneness.profile(kind: string, side: string)
	if kind == "Egg" then
		return side == "a" and Cooking.Profiles.EggA or Cooking.Profiles.EggB
	end
	return Cooking.Profiles[kind]
end

function Doneness.state(t: number, p): string
	if t < p.rawUntil then
		return "Raw"
	elseif t < p.perfectStart then
		return "Undercooked"
	elseif t <= p.perfectEnd then
		return "Perfect"
	elseif t < p.burntAt then
		return "Overcooked"
	end
	return "Burnt"
end

function Doneness.score(state: string): number
	return Cooking.DonenessScore[state] or 0
end

function Doneness.color(kind: string, t: number, p): Color3
	local c = Cooking.Colors[kind]
	if t <= p.perfectStart then
		local a = math.clamp(t / p.perfectStart, 0, 1)
		a = 1 - (1 - a) * (1 - a) -- ease-out: 처음에 빨리 색이 오른다
		return c.raw:Lerp(c.perfect, a)
	elseif t <= p.perfectEnd then
		-- 완벽 구간 안에서도 아주 살짝 진해진다
		local a = (t - p.perfectStart) / math.max(p.perfectEnd - p.perfectStart, 0.01)
		return c.perfect:Lerp(c.burnt, a * 0.08)
	end
	local a = math.clamp((t - p.perfectEnd) / math.max(p.burntAt - p.perfectEnd, 0.01), 0, 1)
	return c.perfect:Lerp(c.burnt, 0.08 + a * 0.92)
end

return Doneness
