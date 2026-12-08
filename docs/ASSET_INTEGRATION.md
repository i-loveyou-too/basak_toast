# 바삭 토스트 에셋 통합

## 소스와 적용 현황

두 압축에서 GLB 125개, PNG/JPG 78개, 제작 스크립트 15개를 확인했다. [전체 인덱스](../assets/library-index.json)에서 파일별 ID, 경계, 삼각형 수, 재질·이미지·스킨·애니메이션 수, 미리보기와 사용처를 찾을 수 있다. 바이트가 동일한 GLB는 없었다. 개별 파일과 합본에 반복된 모델은 날짜와 디자인 완성도, 조리 공간과의 호환성을 고려해 골랐다. [원본 라이브러리](../assets/Library)

| 게임 오브젝트 | 연결한 외형 | 연결 방식 |
| --- | --- | --- |
| 푸드트럭 | Core Food Truck 운전석·바퀴·차양·지붕·후면·간판 | 기존 셔터, 문, 바닥, 통로에 맞춰 부분 교체 |
| 매장 | Core Cafe Exterior 창·차양·지붕·간판, Core Cafe 카운터 | 확장 깊이와 실제 입구 폭에 맞춰 배치 |
| 조리대, 철판, 도마, 계란틀 | Assembly Station 하부장, Core Kitchen | 조리 상판, 슬롯, 바닥 중심 피벗에 연결. 철판 확장 시 외형과 슬롯 폭을 함께 갱신 |
| 식빵, 계란, 햄, 베이컨, 치즈, 버터 | Core Kitchen 개별 재료 | 레시피의 층 두께로 바닥 중심 정렬. 식빵은 면별로 생빵·노릇한 빵·탄 빵 교체 |
| 뒤집개, 계란물 통, 소스통, 재료통, 포장대 | Core Kitchen, Food Tools, Bread Crate | 주방 스테이션과 1인칭 손의 조작 경로에 연결 |
| 완성 토스트, 양상추, 토마토 | 조립 재료 모델, Food Tools 샌드위치, 개별 채소 | 완성 토스트에는 실제 조립한 재료를 표시. 샌드위치와 채소 단품은 매장 전시 장식 |
| 계산대, 픽업대, 키오스크, 배달 태블릿 | Cashier Counter, Pickup Counter, Core Devices | 주문과 장비 활성 상태를 표시하는 기존 화면 연결 |
| 테이블, 의자, 진열대, 냉장고, 벽 선반 | Core Furniture, Bakery Display, Retro Fridge, Bread Wall Shelf | 상점 배치 격자, 자리 계산, 청소 프롬프트 사용 |
| 직원 | Core Staff 보리·모모·도도 | 기존 손과 발 파트에 연결해 걷기와 손 뻗기 동작을 표시 |
| 기타 | Core 화분, Garden Patio 가로등 | 기존 구매·배치 조건 사용 |

초기 철판 V1/V2, 격자무늬 가구와 별도 Bread/Egg Griddle, 테마 합본과 개별 가구, 운영·고객 편의 설비는 원본에 보관했다. V4 플레이어 캐릭터 GLB는 텍스처 3개를 포함하며 스킨과 애니메이션이 없어 아바타 리그에 연결하지 않았다. 바닥·벽 구조 일부, 셔터, 트레이 슬롯 표시, 포장지, 맨손, 맵 배경 소품 일부는 기존 형태를 쓴다. 구매한 트럭·직원·가구 코스메틱을 장착하면 해당 코스메틱 렌더링 경로를 우선한다.

제작용 Python 스크립트는 입력과 출력 경로, 메시 생성 및 재질·텍스처 제작 방식을 읽어 분류했다. Blender 보조 스크립트는 미리보기 장면의 배치·카메라·조명을 설정한다. 첨부 제작 스크립트는 실행하지 않았다.

## 레지스트리와 Roblox 연결

[AssetRegistry](../src/shared/Visuals/AssetRegistry.luau)에 런타임 ID, 소스, 기본 크기, 배치 조건, 최소 매장 단계, 피벗, 상호작용 방식, 삼각형 수가 들어 있다. [런타임 인덱스](../assets/runtime-geometry.json)에 선택한 노드와 정점 수를 기록했다. 실제 stud 치수와 상호작용 위치는 Skin.attach 호출과 해당 슬롯·스테이션의 서버 좌표에 있다. 장비 해금과 구매 조건은 기존 Equipment, Shop, Staff 설정을 따른다.

시각 전용 메시에는 물리 충돌·터치·레이캐스트가 꺼져 있다. 상호작용은 서버의 기존 클릭 영역과 물리 파트로 처리한다. 메시의 세부 외곽과 기존 충돌 볼륨에는 차이가 있을 수 있다. 음식은 층 높이에 맞추고 손에 들 때 기존 1인칭 축소 비율을 적용한다.

GLB 합본에서 필요한 노드를 분리하고 Z-up 원본을 Y-up으로 변환했다. 재질을 면 색으로 묶고 삼각형 수를 줄였다. 클라이언트는 Workspace에 등장한 ID만 디코딩하고 같은 메시를 재사용한다. API 권한이나 편집 가능한 메시의 메모리 예산 때문에 생성이 실패하면 기존 외형이 계속 표시된다. 원본 라이브러리는 Rojo 경로 밖에 있다.

## 빌드와 Studio 임포트

프로젝트 루트에서 실행한다.

```sh
python3.11 -m venv .venv
.venv/bin/pip install -r scripts/asset-requirements.txt
mkdir -p build
.venv/bin/python scripts/build_asset_library.py --studio-dir build/studio-glbs
rojo build -o build/BasakToast-GLB.rbxlx
```

- **플레이 테스트** — build/BasakToast-GLB.rbxlx를 Studio에서 열고 Play를 실행한다. LocalScript가 로컬 GLB 데이터에서 외형을 만드는 방식이므로 외부 Asset ID가 필요 없다. 공개 경험에서 사용하려면 경험 소유자가 **Experience Settings → Security → Allow Mesh / Image APIs**를 허용해야 한다. [Roblox EditableMesh 문서](https://create.roblox.com/docs/reference/engine/classes/EditableMesh)
- **직접 임포트** — 개별 모델 편집이나 Roblox 자산 등록에는 build/studio-glbs 또는 제공한 ZIP의 GLB를 Studio 3D Importer에서 연다. 모델 원점은 바닥 중앙으로 맞췄다. 배치할 때 레지스트리와 Skin.attach에 기록한 stud 치수와 회전을 적용한다. 임포트한 자산을 런타임 외형으로 사용하려면 별도의 바인딩과 소유권 확인이 필요하다. 현재 빌드는 로컬 변환 데이터를 사용한다. [Roblox 3D Importer 문서](https://create.roblox.com/docs/studio/importer)

## 검증 결과

| 검사 | 결과 |
| --- | --- |
| Luau 및 기존 로직 | 129개 파일 컴파일, 1,083개 검사 통과. 주문·조리·조립·판매 시뮬레이션, 장비 확장, 저장·복원 검사 포함 |
| 변환 데이터 | GLB 125개의 원본 해시와 66개 메시의 인덱스·길이·삼각형 상한, 양면 재료의 분할 높이 확인 |
| Rojo | Studio 장소 파일 빌드 완료 |
| Roblox Studio | 자동 실행이 Play 전환에서 멈췄고 MCP에 연결된 Studio가 없었다 |
| 입력과 화면 | PC 클릭, 모바일 터치, 카메라·직원 애니메이션, 화면의 모델·충돌 확인이 남아 있다 |
| 미리보기 | [주방 전후 배치 비교](previews/kitchen-comparison.jpg), [트럭·매장·직원 외관](previews/exterior.jpg). 변환 모델과 배치값을 사용해 오프라인으로 렌더링했다 |

Studio에서 PC와 모바일 에뮬레이터를 각각 열고 주문, 재료 선택, 양면 굽기, 뒤집기, 쌓기, 포장, 결제, 버리기를 확인한다. 확장 철판 7·8번 슬롯과 조립대, 매장 입구, 직원 동작, 1인칭 손의 시야 가림을 확인한다. 클라이언트 Explorer에서 BasakMesh_ 접두사가 붙은 MeshPart를 확인하고 Output의 Basak assets 경고를 살핀다.
