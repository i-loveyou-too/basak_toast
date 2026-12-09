--!nonstrict
-- 2026-12 영업 흐름·토스트 잠금 문구. Strings.luau 끝에서 StringsUX 다음에 병합된다(같은 키는 이 파일 우선).

return {
	ko = {
		-- 완성 토스트 잠금
		["notify.toastLocked"] = "완성된 토스트예요. 집어서 포장하거나 버려 주세요.",
		["hint.toastLocked"] = "완성된 토스트 · 빈손으로 집기",
		-- 재료 위 게이지에 통합된 계란 틀 결과
		["gauge.eggRunny"] = "퍼졌어요",
		["gauge.eggNice"] = "깔끔해요!",

		-- 하루 3회 영업
		["shift.dayLabel"] = "{day}일차",
		["shift.period.Morning"] = "아침",
		["shift.period.Lunch"] = "점심",
		["shift.period.Evening"] = "저녁",
		["shift.open"] = "영업 중",
		["shift.resting"] = "휴식 중",
		["shift.closing"] = "마무리",
		["shift.ready"] = "영업 시작",
		["shift.finishNow"] = "지금 마감",
		["shift.closingOrders"] = "영업시간이 끝났어요! 받은 주문만 마무리해요.",
		["shift.closingNow"] = "영업시간이 끝났어요. 주방을 정리하고 정산할게요.",
		["shift.receiptHeader"] = "{day}일차 {period} 영업 정산",
		["shift.dayTotalHeader"] = "{day}일차 하루 총정산",
		["shift.restHint"] = "휴식 중에는 장비 구매·대출 상환·직원 관리·꾸미기를 할 수 있어요. 남은 음식은 정리됐어요.",
		["shift.readyNext"] = "{day}일차 {period} 영업 준비 완료",

		-- 푸드트럭 확장·장비
		["equipment.TruckExpansion"] = "푸드트럭 확장",
		["equipment.TruckExpansionEffect"] = "조리 공간이 넓어지고 시점이 높아져요. 8칸 철판·2구 계란 틀 해금",
		["equipment.DoubleEggMold"] = "2구 계란 틀",
		["equipment.DoubleEggMoldEffect"] = "틀 하나로 계란 {to}개를 한 번에 구워요",
		["equipment.needsExpansion"] = "트럭 확장 필요",
		["equipment.truckOnly"] = "푸드트럭 전용",
		["feature.TruckExpansion"] = "푸드트럭 확장",
		["feature.DoubleEggMold"] = "2구 계란 틀",
	},
	en = {
		["notify.toastLocked"] = "This toast is finished. Pick it up to wrap or toss it.",
		["hint.toastLocked"] = "Finished toast · pick up with empty hands",
		["gauge.eggRunny"] = "Spread out",
		["gauge.eggNice"] = "Neat!",

		["shift.dayLabel"] = "Day {day}",
		["shift.period.Morning"] = "Morning",
		["shift.period.Lunch"] = "Lunch",
		["shift.period.Evening"] = "Evening",
		["shift.open"] = "Open",
		["shift.resting"] = "Break",
		["shift.closing"] = "Wrap-up",
		["shift.ready"] = "Open shop",
		["shift.finishNow"] = "Close now",
		["shift.closingOrders"] = "Time's up! Finish the orders you took.",
		["shift.closingNow"] = "Time's up. Cleaning the kitchen and settling up.",
		["shift.receiptHeader"] = "Day {day} · {period} shift",
		["shift.dayTotalHeader"] = "Day {day} total",
		["shift.restHint"] = "On break you can buy equipment, repay the loan, manage staff and decorate. Leftover food was cleared.",
		["shift.readyNext"] = "Ready for Day {day} · {period}",

		["equipment.TruckExpansion"] = "Truck expansion",
		["equipment.TruckExpansionEffect"] = "Wider kitchen and a higher view. Unlocks the 8-slot griddle and double egg mold",
		["equipment.DoubleEggMold"] = "Double egg mold",
		["equipment.DoubleEggMoldEffect"] = "One mold cooks {to} eggs at once",
		["equipment.needsExpansion"] = "Needs expansion",
		["equipment.truckOnly"] = "Truck only",
		["feature.TruckExpansion"] = "Truck expansion",
		["feature.DoubleEggMold"] = "Double egg mold",
	},
}
