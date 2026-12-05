# 월드 · 차량 연동

## 플레이

푸드트럭은 공원과 학교 앞에서 한 대씩 시작한다. 영업을 마치고 마지막 손님이 떠나면 운전할 수 있다. **F**로 타고, **WASD** 또는 화면 버튼으로 운전한다. 옅은 버터색으로 표시된 칸의 화살표 방향에 맞춰 정차한 뒤 **P** 또는 주차 버튼을 누르면 차가 중앙에 정렬되고 내린다. 빈 영업 칸은 공원과 학교에 각각 두 곳이다. 도중에 내리려면 정차 후 **X**를 누른다.

마을 서쪽 도로를 따라 솔바람 캠핑장으로 이동한다. 도착 칸에 있는 공용 캠핑카 1대를 운전할 수 있고, 연두색 도착·전망 칸에 주차한다. 캠핑카 옆문으로 들어가면 침대, 테이블, 수납장, 러그, 커튼이 있는 실내를 볼 수 있다. 야영지에서는 모닥불과 휴식 좌석을 이용할 수 있다.

주말 산책이나 바쁜 영업 사이에 목적지를 쉽게 찾도록 [Welcome to Bloxburg](https://www.roblox.com/games/185655149/Welcome-to-Bloxburg)의 생활 시설, [Brookhaven RP](https://www.roblox.com/games/4924922222/Brookhaven-RP)의 차량·마을 이동, [Restaurant Tycoon 2](https://www.roblox.com/games/3398014311/Restaurant-Tycoon-2)의 고객이 보이는 매장 배치를 참고했다. 마을, 간판, 차량, NPC는 기존 팔레트와 Shapes 기반 원본으로 구성했다.

## 서버 연동

- **`TruckId`**는 차량 생성 시 고정된다. `Park`와 `School`은 현재 트럭 슬롯의 초기 ID이며 현재 영업 장소는 모델의 **`ParkingBayId`**와 **`ServiceZoneId`**에서 조회한다. 플레이어 **`WorldRegionId`**는 도보와 탑승 시 서버에서 갱신된다.
- **`TruckBuilder.move(refs, cf)`**는 기존 트럭과 주방 인스턴스를 이동하고, 보드·포장·주방 입출구·셔터·손님 대기열 기준 좌표를 새 위치로 변환한다. 매장과 주방 상태는 기존 ID를 그대로 사용한다.
- **`VehicleService:isServiceParked(truckId)`**는 운전자가 내린 영업 칸 주차만 허용한다. **`CustomerService:toggleOpen`**에서 개점 전에 호출한다. 기존 정산·카메라·레시피·저장 스키마에는 변화가 없다.
- **`Remotes.Drive`**의 클라이언트 요청은 `("move", throttle, steer)`, `("park")`, `("exit")`이다. 입력 가속 범위는 [-1, 1]이다. 서버가 운전자·착석·빈도·유효기간·충돌·구역·주차 조건을 검사한다. 주차 예약은 서버 세션에만 유지된다.
- 지역을 추가하려면 `World.Regions`에 경계와 고유 ID를 등록하고, `World.Bays`에 해당 지역의 주차 칸을 추가한 뒤 `TownDetails` 또는 별도 월드 빌더에서 지면과 연결 도로를 만든다. 주차 칸의 `CFrame.RightVector`가 진입 방향이다.
- 상점·은행·정비소 NPC는 대화와 길 안내를 제공한다. 재고 구매, 대출 상환, 수리 비용은 기존 담당 서비스와 연동할 후속 범위다. 캠핑카는 세션 내 공용 차량이며 차량 구매·개인 소유·커스터마이징은 별도 범위다.

## 로컬 검증

`rojo build -o BasakToast-WorldVehicle.rbxlx`로 독립 로컬 파일을 만든다. Studio에서 이 파일을 열고 **Play** 또는 **Server & Clients(2명)** 로 확인한다. 운영 게임을 열거나 Publish할 필요가 없다.

1. 할당받은 트럭에 탑승한다. 다른 플레이어의 트럭에 탑승할 수 없는지 확인한다.
2. 초기 영업 칸에서 출발한다. 미주차 상태에서 셔터 열기 거부, 잘못된 방향과 차종의 주차 거부, 장애물 앞 정지를 확인한다.
3. 맞는 빈 칸에 주차하고 나간 다음 주방에 들어간다. 셔터를 열고 손님이 새 위치에 줄을 서는지와 기존 조리·정산 흐름을 확인한다.
4. 영업 중 및 손님 퇴장 중 출발 제한, 두 플레이어의 동시 주차 경쟁, 운전 중 리셋·연결 종료를 확인한다.
5. 캠핑장 이동, 캠핑카 주차와 옆문 출입, 모닥불과 좌석, 모바일 화면 버튼을 확인한다.

Studio 엔진에서 월드 생성과 차량 좌표를 먼저 점검하려면 로컬 빌드와 `tests/world_studio_smoke.luau`의 절대 경로를 다음 명령에 넘긴다.

```sh
/Applications/RobloxStudio.app/Contents/MacOS/RobloxStudio \
  --task RunScript --localPlaceFile /path/to/BasakToast-WorldVehicle.rbxlx \
  --runScriptFile /path/to/tests/world_studio_smoke.luau --quitAfterExecution
```

이 스크립트는 엔진에서 초기 주차 칸의 충돌, 좌표 이동, 주차 예약, 장애물 감지를 확인한다. 클라이언트 입력·좌석 이동·멀티플레이는 위 Play 절차에서 확인한다.
