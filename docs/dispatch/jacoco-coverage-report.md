# Báo cáo độ phủ JaCoCo — Dispatch (TV2)

## Phạm vi và cách chạy

- Nhánh kiểm tra: `docs/dispatch-week8-quality`, tạo từ `origin/main` tại commit `a53cc04`.
- Ngày chạy: 16/12/2026. Mốc Tuần 8 (13/12) đã qua; đây là lượt kiểm tra trên `main` mới nhất mà remote cung cấp tại thời điểm chạy.
- Lệnh: `./gradlew test integrationTest jacocoTestReport` (PowerShell dùng JDK hợp lệ để khởi chạy Gradle Wrapper; Gradle dùng Java toolchain 21).
- Môi trường integration test: PostgreSQL 16 Testcontainers.

## Kết quả kiểm thử

| Bộ test | Tổng | Lỗi | Error | Bỏ qua |
|---|---:|---:|---:|---:|
| Unit (`test`) | 324 | 0 | 0 | 0 |
| Integration (`integrationTest`) | 252 | 0 | 0 | 0 |

`252` integration test gồm 251 test hiện có trên `origin/main` và một test REST concurrency được bổ sung trong nhánh báo cáo này. MR Tuần 7 `test/dispatch-ride-e2e-it` chưa được gộp khi chạy, nên bốn test `RideLifecycleRestIT` chưa có trong con số trên. Không ghi 255 là kết quả của `main`; sau khi MR đó được merge cần chạy lại regression để chốt số mới.

## Độ phủ package và các lớp dịch vụ

| Phạm vi | Instructions | Lines | Branches |
|---|---:|---:|---:|
| Toàn package `com.example.Brag.dispatch` | 1.657/1.707 (**97,1%**) | 385/399 (**96,5%**) | 135/156 (**86,5%**) |
| `CascadeDispatchService` | 570/605 (**94,2%**) | 152/161 (**94,4%**) | 45/58 (**77,6%**) |
| `DispatchService` | 213/217 (**98,2%**) | 51/53 (**96,2%**) | 16/18 (**88,9%**) |
| `DispatchPersistenceService` | 100% | 38/38 (**100%**) | 20/20 (**100%**) |
| `RideStateMachine` | 96,4% | 17/18 (**94,4%**) | 38/38 (**100%**) |

Cả bốn lớp trọng tâm đều vượt ngưỡng 70% theo line và branch coverage. Package tổng có 21 nhánh chưa chạy; số này gồm các nhánh ở lớp hỗ trợ/giá trị dữ liệu ngoài bốn lớp trọng tâm.

## Hai hàm lõi

| Hàm | Branch coverage | Line coverage |
|---|---:|---:|
| `RideStateMachine.next(...)` | **38/38 (100%)** | 17/17 (100%) |
| `DispatchService.acceptRide(...)` | **12/12 (100%)** | 24/24 (100%) |

## Giải thích phần chưa phủ

- `CascadeDispatchService`: các nhánh phòng vệ khi context điều phối đã mất/thay thế, attempt hoặc offer không còn khớp, và nhánh xử lý lỗi phụ khi hủy chuyến cũng ném lỗi. Đây là các lối thoát lỗi/trạng thái stale; không làm giảm ngưỡng coverage của lớp dưới 70%.
- `DispatchService`: nhánh reject khi chuyến không còn `DISPATCHING` và khi offer đã hết hạn chưa được đi qua trong lượt này. `acceptRide` vẫn đủ 12/12 nhánh.
- `RideDispatchAttempt`: fallback `offeredAt == null` chưa chạy vì fixture và luồng điều phối đều khởi tạo thời điểm mời tường minh.
- `DriverCandidate`/`DriverRejectionRateRepository`: các nhánh từ chối dữ liệu khoảng cách/tỉ lệ không hợp lệ và giá trị rejection rate rỗng chưa phủ trong bộ hiện tại.
- Một dòng khai báo lớp `RideStateMachine` được JaCoCo đánh dấu chưa phủ; đây không phải nhánh nghiệp vụ. Hàm `next` vẫn đạt đủ 38/38 nhánh.

## Ảnh minh chứng từ báo cáo JaCoCo

Các ảnh được chụp từ HTML report sinh bởi chính lượt chạy trên. File HTML đầy đủ ở `build/reports/jacoco/test/html/index.html`.

### Tổng hợp package `dispatch`

![Tổng hợp coverage package dispatch](coverage-evidence/dispatch-package.png)

### Chi tiết `RideStateMachine.next(...)`

![RideStateMachine next có 38 trên 38 nhánh](coverage-evidence/ride-state-machine-next.png)

### Chi tiết `DispatchService.acceptRide(...)`

![DispatchService acceptRide đạt 100 phần trăm branch coverage](coverage-evidence/dispatch-service-acceptRide.png)
