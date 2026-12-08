--!strict
-- 경제 공통 규칙.
-- OperatingReserve: 장비·매장·가구·직원 고용·꾸미기·대출 상환처럼 선택 지출은
-- 보유금을 이 금액 아래로 줄일 수 없다. 재료를 살 돈이 0원이 되어 더 이상 토스트를 만들 수 없는
-- 진행 불가(softlock)를 막기 위한 최소 영업 자금이다. 재료비와 급여는 영업 지출이라 제한하지 않는다.
-- 가장 싼 메뉴(바삭 에그: 식빵 2 + 계란물 + 버터)의 재료비보다 조금 높게 잡는다.

return {
	OperatingReserve = 1500,
	OperatingReasons = { ingredient = true, wage = true },
}
