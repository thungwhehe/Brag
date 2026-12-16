# Tuần 7 — Ride lifecycle REST integration (TV2)

## Phạm vi

Tạo `RideLifecycleRestIT` trên nhánh `test/dispatch-ride-e2e-it`, dựa trên `origin/main` mới fetch tại commit `a53cc04`. Test dùng `IntegrationTestBase` (Spring Boot + MockMvc + PostgreSQL 16 Testcontainers), tạo fixture người dùng/hồ sơ qua helper, đăng nhập qua REST để lấy JWT, rồi thực hiện luồng nghiệp vụ qua HTTP.

## Test cases

| Test method | Luồng và post-condition |
|---|---|
| `passengerLifecycleOverRest_completesRideAndNotifiesPassenger` | Hành khách tạo ride; hai tài xế online/cập nhật tọa độ bằng REST; đọc offer còn hạn; accept, arrive, start, complete; GET ride xác nhận driver/fare; xác nhận thông báo và `currentRideId` được giải phóng. |
| `rejectingFirstOffer_dispatchesNextDriverAndSecondDriverCompletesRide` | Tài xế gần nhất reject; tài xế kế tiếp lấy offer qua GET, accept và hoàn tất; DB xác nhận attempt REJECTED/PENDING và ride driver thứ hai. |
| `passengerCancellationDuringDispatch_makesLateAcceptConflict` | Hành khách hủy khi DISPATCHING; accept tiếp theo phải trả 409; current offer trả 204 và attempt được đóng. |
| `wrongRoleAndSkippedLifecycleState_areRejectedOverRest` | PASSENGER không thể accept/arrive (403); DRIVER accept; complete khi chưa arrive/start bị từ chối bằng 409. |

Ma trận Chương 9 bổ sung TC-DISP-032 đến TC-DISP-035 trong [`test-cases-dispatch.md`](./test-cases-dispatch.md).

## Review chéo đã kiểm tra ở local refs

- TV3: `origin/main` hiện chứa merge `7f0c5c7` (Bucket4j NFR-08) và `6147fda` (surge pricing). Đã rà code/test: giới hạn 30 request/phút theo `AuthUser.id`, HTTP 429 dùng lỗi chung; rate-limit store trong memory theo instance. Surge áp dụng demand/supply tổng thể, chưa có yếu tố thời gian/khu vực. Không đọc được trạng thái review/pipeline live của từng MR trong GitLab.
- TV4: mobile carpool commit `979af7e` có trong lịch sử `origin/main`. Finding còn lại ở UI 409 đã nêu trong [`week-6-tv2.md`](./week-6-tv2.md): repository map lỗi chỗ ngồi, nhưng màn hình chi tiết chưa catch để hiển thị lỗi. Cần TV4 xử lý trước khi xác nhận trải nghiệm lỗi tranh chấp.
- TV1: không xác định được một MR cuối riêng của TV1 từ yêu cầu mô tả; chưa gửi review/comment GitLab cho thành viên nào. Cần nhóm trưởng chỉ rõ MR cần review nếu khác các merge hiện có trong main.

## Kết quả xác minh cục bộ

Chạy full suite bằng Gradle 9.7.1, PostgreSQL Testcontainers và Java toolchain 21.0.9:

| Task | Test | Failures | Errors | Skipped |
|---|---:|---:|---:|---:|
| `test` | 324 | 0 | 0 | 0 |
| `integrationTest` | 255 | 0 | 0 | 0 |

Riêng `RideLifecycleRestIT`: 4 test, 0 failure/error/skip. Build kết thúc `BUILD SUCCESSFUL`.

## Lưu ý fixture và kiểm tra

- `IntegrationTestBase` dùng database dùng chung trong một lần chạy và không rollback; test dùng email/biển số duy nhất, đồng thời `@AfterEach` hủy ride còn active để dọn offer/timer nếu assertion thất bại.
- Tài khoản được tạo bằng helper fixture; JWT lấy qua API login. Tài xế được bật online qua `PATCH /api/v1/drivers/me/availability` và cập nhật tọa độ qua `PUT /api/v1/drivers/me/location`.
- Fixture E2E không dùng seed tài khoản cố định vì container được test tự tạo; happy path dùng điểm đón `21.00600, 105.84300`, cách điểm chuẩn demo trong `db/seed/seed_dev.sql` (`21.00500, 105.84300`) khoảng 111 m. Hai điểm cùng vùng 3 km và cùng kịch bản địa điểm. Seed demo TV4 dùng `khach1`, `taixe1`, `taixe2`; danh sách chuyến ghép nằm ở `docs/carpool/week-6-7-tv4.md`. Cần TV4 xác nhận dùng chung bộ seed này khi diễn tập app.
- POST create trả representation trạng thái ban đầu `SEARCHING`; test GET ride sau callback sau-commit để kiểm tra trạng thái persisted `DISPATCHING`.
- `gradlew.bat` mặc định gọi Oracle `java.exe` shim trong PATH và lệnh kiểm tra version bị treo; build cục bộ được chạy bằng JDK được cài tại máy, trong khi toolchain test dùng Java 21.0.9. Nếu shell của người dùng cũng chọn shim này, cần đặt `JAVA_HOME` về JDK hợp lệ trước khi chạy wrapper.
- Pipeline GitLab, review của TV1 và tag `v2.0-rc` chưa được xác minh trong lần này; lịch đóng băng trong kế hoạch là 6/12/2026 và đã qua so với ngày thực hiện 16/12/2026.
