# Tuần 5 — Dispatch (TV2)

Phạm vi: vá lỗi điều phối, kiểm thử hồi quy và đo độ phủ Service cho bản demo Version 1.

## Thay đổi trong nhánh này

- `GET /api/v1/drivers/me/offers/current` chỉ trả lời lời mời khi offer còn `PENDING`, chưa hết hạn và chuyến vẫn ở trạng thái `DISPATCHING`. Việc kiểm tra trạng thái chuyến ngăn app khôi phục một offer của chuyến vừa bị hủy trong khoảng thời gian chờ dọn offer.
- Bổ sung test cho các nhánh còn thiếu của `DispatchPersistenceService`.
- Bổ sung kiểm thử hủy chuyến trong lúc offer đang chờ: xác nhận bản ghi offer được đóng, API không trả offer cũ và tài xế không nhận được chuyến đã hủy.
- Bổ sung kiểm thử tranh chấp đồng thời giữa khách hủy và tài xế accept trên PostgreSQL thật.
- Bổ sung test Cascade xác nhận hủy `ScheduledFuture`, phát `OFFER_CLOSED` với lý do `RIDE_CANCELLED` và không mời tài xế tiếp theo sau khi hủy.

## Kiểm thử tự động và JaCoCo

Lệnh chạy trên Windows PowerShell:

```powershell
.\gradlew.bat --console=plain test integrationTest jacocoTestReport
```

Kết quả chạy ngày 15/12/2026: `BUILD SUCCESSFUL`; 306 unit test và 246 integration test, không có failure, error hoặc test bị bỏ qua. Integration test dùng PostgreSQL qua Testcontainers.

| Lớp | Line | Instruction | Branch |
|---|---:|---:|---:|
| `CascadeDispatchService` | 94,4% | 94,2% | 77,6% |
| `DispatchService` | 96,2% | 98,2% | 88,9% |
| `DispatchPersistenceService` | 100% | 100% | 100% |
| `RideStateMachine` | 94,4% | 96,4% | 100% |

Báo cáo HTML: `build/reports/jacoco/test/html/index.html`.

## Hợp đồng và tích hợp Flutter

- Postman Collection parse thành JSON hợp lệ; endpoint và payload không đổi nên chưa cần sửa ví dụ request/response. Chưa chạy collection against server bằng Postman/Newman.
- Backend cung cấp `expiresAt` tuyệt đối trong REST offer và dùng cùng response cho sự kiện STOMP. Collection yêu cầu app tính countdown dựa trên `expiresAt`.
- **Handoff TV5:** `ApiBragRepository._storeOffer()` hiện tính deadline mới bằng đồng hồ thiết bị cộng `ttlSeconds`, thay vì dùng `expiresAt` do server gửi. Vì vậy chưa thể xác nhận countdown Flutter khớp tuyệt đối với deadline server. Cần TV5 cập nhật parser/test và kiểm tra trên emulator; Flutter/Dart SDK không có trên PATH của môi trường kiểm thử này.

## Dữ liệu demo

- `db/seed/seed_dev.sql` có sáu tài xế đã duyệt, online ở các khoảng cách dự kiến 2, 2, 4, 4, 6 và 8 km từ điểm đón mẫu; có thêm một tài xế chưa duyệt và offline. Chưa chạy seed trong lần rà soát này vì script `TRUNCATE` dữ liệu hiện có trước khi nạp mẫu.
- `mobile/DEMO_ACCOUNTS.md` ghi rõ các tài khoản trong đó dùng `MockBragRepository`, không phải tài khoản backend. Demo trên API thật cần dùng tài khoản sau khi nạp seed DB hoặc một bộ dữ liệu backend tương đương.

## Việc phối hợp còn chờ

- Bug Bash 90 phút trên Postman/emulator cho Ride/Location hoặc Carpool và việc tạo GitLab issue cần buổi kiểm thử chéo với thành viên sở hữu các service đó. Chưa có kết quả Bug Bash hoặc issue report được cung cấp.
- Chưa kiểm thử trực tiếp luồng trên hai emulator. Automated backend integration test không thay thế bước này.
- Chưa push/MR/merge các thay đổi của nhánh. Chưa gắn tag `v1.0`; đây là mốc phát hành của cả nhóm và cần xác nhận trạng thái release trước khi tag. Ngày kế hoạch 22/11/2026 đã qua.
