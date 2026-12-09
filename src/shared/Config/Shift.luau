--!nonstrict
-- 하루 영업 흐름 (아침 → 점심 → 저녁). 서버(ShiftService)와 클라이언트(시계·조명)가 같은 표를 쓴다.
--   영업(Open) → 영업시간 종료 → 주문 마무리(Closing) → 주방 정리·정산 → 휴식(Rest) → 준비 완료 → 다음 영업
--   저녁 영업이 끝나면 하루 총정산을 보여 주고 다음 날 아침으로 넘어간다. 일차와 시간대는 저장된다.

local Shift = {}

-- 영업 1회의 실제 시간(초). 기본 4분. 이 값만 바꾸면 된다.
-- Studio 테스트용: workspace 속성 "ShiftSeconds"(숫자)를 넣으면 그 값이 우선한다.
Shift.DurationSeconds = 240
Shift.MinSeconds = 30
Shift.MaxSeconds = 1800

-- 영업시간이 끝난 뒤 이미 접수한 주문을 마무리할 수 있는 최대 시간(초). 지나면 자동으로 마감한다.
Shift.ClosingGraceSeconds = 90

-- 시간대: 영업 중에는 open[1] → open[2] 시각으로 해가 움직이고, 휴식(이 시간대를 기다리는 중)은 rest 시각.
Shift.Periods = {
	{ id = "Morning", rest = 7.2, open = { 8.0, 11.0 } },
	{ id = "Lunch", rest = 11.4, open = { 11.8, 14.6 } },
	{ id = "Evening", rest = 16.6, open = { 17.2, 20.2 } },
}
-- 저녁 영업이 끝난 뒤(주문 마무리 중) 밤 시각
Shift.NightClock = 21.0

function Shift.duration(): number
	local override = workspace:GetAttribute("ShiftSeconds")
	if type(override) == "number" then
		return math.clamp(override, Shift.MinSeconds, Shift.MaxSeconds)
	end
	return Shift.DurationSeconds
end

function Shift.period(index: number?)
	return Shift.Periods[math.clamp(math.floor(index or 1), 1, #Shift.Periods)]
end

function Shift.indexOf(id: string?): number
	for i, p in Shift.Periods do
		if p.id == id then return i end
	end
	return 1
end

return Shift
