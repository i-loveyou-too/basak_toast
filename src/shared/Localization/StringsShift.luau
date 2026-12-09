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
	},
	en = {
		["notify.toastLocked"] = "This toast is finished. Pick it up to wrap or toss it.",
		["hint.toastLocked"] = "Finished toast · pick up with empty hands",
		["gauge.eggRunny"] = "Spread out",
		["gauge.eggNice"] = "Neat!",
	},
}
