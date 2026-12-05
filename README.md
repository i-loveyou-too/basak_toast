# BASAK TOAST (바삭토스트)

귀여운 3D 마을에서 푸드트럭을 몰고 다니며 직접 한국식 토스트를 굽고 파는 Roblox 게임.
1인칭 요리 시뮬레이션 + 경영 타이쿤 + 감성 여행. 기획 전체는 [`docs/GDD.md`](docs/GDD.md).

현재 단계: **Phase 0(프로젝트·아트 기반) + Phase 1(버티컬 슬라이스) 1차 구현** — 진행 상황은 [`docs/ROADMAP.md`](docs/ROADMAP.md), 작업 보고는 [`docs/DEV_LOG.md`](docs/DEV_LOG.md).

---

## 실행 방법 (macOS)

1. **Rokit 설치** (Roblox 툴체인 관리자)
   ```sh
   curl -sSf https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.sh | bash
   ```
2. **프로젝트 도구 설치** — 이 폴더에서
   ```sh
   rokit install        # rokit.toml 의 rojo / selene / stylua 설치
   ```
3. **Roblox Studio에 Rojo 플러그인 설치**
   ```sh
   rojo plugin install
   ```
4. **동기화 서버 실행**
   ```sh
   rojo serve
   ```
5. Studio에서 **새 Baseplate** 를 열고 → 플러그인 탭 **Rojo → Connect**.
6. Studio 설정 (한 번만)
   - `Lighting.Technology` → **Future** (부드러운 그림자, 코드에서 변경 불가)
   - 저장 테스트를 하려면 `Game Settings → Security → Enable Studio Access to API Services` 켜기
     (꺼져 있어도 게임은 돌아가며, "이번 플레이는 저장되지 않아요" 알림이 뜬다)
7. **Play (F5)**.

> 빌드 파일만 만들고 싶다면: `rojo build -o BasakToast.rbxlx`

## 조작

| 동작 | PC | 모바일 |
|---|---|---|
| 이동 (마을) | WASD | 가상 조이스틱 |
| 주방 들어가기 | 화면 아래 **[주방 들어가기]** 버튼, 또는 트럭 뒷문에서 **E** | 버튼 탭 |
| 상호작용 (집기·놓기·뒤집기·주문 받기·건네기) | 커서를 대상에 올리고 **좌클릭** | 대상을 **탭** |
| 주방에서 둘러보기 | **A/D** 또는 **←/→** 누르고 있기, 우클릭 드래그, 트랙패드 두 손가락 | 화면 양옆 **◀ ▶** 버튼, 드래그 |
| 지금 할 일 안내 켜기/끄기 | **H** 또는 [도움말] 버튼 | [도움말] 버튼 |
| 레시피북 | **B** | [레시피북] 버튼 |
| 주방 나가기 | **Q** 또는 우하단 버튼 | 우하단 버튼 |
| 카메라 감도·반전, 튜토리얼 다시 하기 | 주방의 [카메라 설정] | 같은 버튼 |

주방 안에서는 캐릭터가 조리대 뒤에 고정되고, 카메라는 조리대 전체와 영업창 밖 손님이 한 화면에 들어오는 시점으로 바뀐다.

## 첫 플레이 (튜토리얼)

처음 접속하면 환영 화면이 뜨고, 내 트럭 뒷문 앞에서 시작한다. 이후 화면 위 **"지금 할 일"** 패널과
**초록색으로 빛나는 물건(▼ 화살표)** 을 차례로 누르면 첫 손님에게 바삭 햄치즈 토스트를 팔 수 있다.

- 안내는 서버가 실제 주방 상태(철판·도마·손에 든 것·주문)를 보고 매번 다시 계산한다. 순서를 틀리거나 재료를 태워도 그 상태에서 다음 할 일을 알려 준다.
- 튜토리얼 손님은 한 명만 오고, 메뉴는 햄치즈 고정, 기다리다 떠나지 않는다.
- 첫 판매를 끝내면 튜토리얼 완료가 저장되고 일반 영업이 시작된다. 이후에도 안내는 H로 켜고 끌 수 있다.
- 빨간 테두리 = 급한 일(뒤집기, 틀 빼기). 흐린 테두리 = 지켜보기만 하면 되는 재료.

## 햄치즈 토스트 한 개 만들기

1. **영업창(노란 셔터)** 클릭 → 셔터가 올라가고 손님이 온다 → 손님 클릭해 **주문 받기**
2. **버터** 집기 → 철판 클릭 (철판 전체에 발림, 식빵 4장 분량)
3. **식빵** 2장을 각각 집어 철판에 올리기
4. **계란 틀** 집기 → 철판에 놓기 → **계란물 통** 집기 → 틀 클릭해 붓기 (통은 자동으로 제자리)
5. **햄** 집어 철판에 올리기
6. 아랫면이 노릇해지면(안내가 빨간색으로 알려 줌) 클릭해 **뒤집기**
7. 계란이 굳으면(약 3.5초) 틀 클릭 → 틀은 자동으로 거치대로, 계란 뒤집기
8. 다 익은 재료를 집어 도마에 순서대로: 식빵 → 소스 → 계란 → 햄 → 치즈 → 소스 → 식빵
9. 도마 클릭 → 토스트 집기 → **포장대** 클릭 → 손님 클릭해 건네기 → 결제·팁·별점

굽기 상태: 생 → 덜 익음 → **완벽** → 많이 익음 → 탐. 각 면을 따로 계산한다.

## 폴더 구조

```
basak-toast/
  default.project.json     Rojo 매핑
  rokit.toml               툴체인 버전 고정
  docs/                    GDD, 아트 바이블, 레퍼런스, 로드맵, 개발 로그
  src/
    shared/                (ReplicatedStorage.Shared) 서버·클라 공용
      Config/              팔레트, 조리 밸런스, 월드 구역, 효과음 ID
      Recipes/Menu         메뉴·레시피 데이터 (하드코딩 금지)
      Localization/        ko/en 문구와 조회 함수
      Constants/Net        RemoteEvent 정의
      Types/               공용 타입
      Util/Doneness        굽기 상태·색 계산
      Util/Coach           "지금 할 일" 판단 (튜토리얼·도움말 공용, 순수 함수)
      Visuals/             둥근 도형 빌더, 음식/도구 모델 생성기
    server/                (ServerScriptService.Server)
      World/               마을·푸드트럭 생성 (Phase 0 그레이박스)
      Services/            PlayerData, Economy, Item, Plot, Order, Cooking, Customer, Interaction, Coach
      Util/                알림·트윈 도우미
    client/                (StarterPlayerScripts.Client)
      Controllers/         Camera, Interaction, ViewModel(손), Audio, Effects
      UI/HUD, CoachPanel   HUD, 지금 할 일 패널·강조·환영 화면
  assets/                  Blender 원본·내보낸 메시 (아트 교체용)
  tests/                   Studio 밖에서 돌리는 컴파일·로직 테스트
```

## 기술 원칙 요약

- 경제·조리 상태는 **서버 권한**. 클라이언트는 "무엇을 클릭했는지"만 보낸다.
- 모든 요청에서 타입·빈도·거리·트럭 소유권·주방 입장 여부를 검증한다.
- 아이템은 서버가 ID로 발급·추적 → 복제 불가. 서빙은 주문 상태를 먼저 닫은 뒤 지급 → 중복 지급 불가.
- 플레이어 데이터는 스키마 버전 + 기본값 채우기 마이그레이션, 재시도, 실패 시 "저장 안 함" 모드.
- 레시피·밸런스·문구·효과음은 전부 `src/shared/Config`, `Recipes`, `Localization` 의 데이터로 관리.

## 테스트

```sh
cd tests
npm install
npm test     # 전 파일 Luau 컴파일 검사 + 굽기/문구/메뉴/주문 정산 로직 테스트
```

이 테스트는 Studio 밖에서 문법과 순수 로직만 확인한다. 화면·물리·리플리케이션은 Studio Play 테스트로만 검증할 수 있다.
