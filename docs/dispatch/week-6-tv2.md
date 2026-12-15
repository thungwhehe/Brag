# Tuần 6 — Dispatch (TV2)

Phạm vi theo kế hoạch 23–29/11: review TV3/TV4, viết bộ test case truy vết cho các FR của Dispatch, và ghi lại gap đầu vào cho integration test Tuần 7. Không thêm tính năng backend mới trong tài liệu bàn giao này.

## Kết quả rà soát TV3

Đã đọc diff local của `origin/feature/location-rate-limit` tại ref `0574110` (Bucket4j NFR-08, surge pricing, test và tài liệu). Trạng thái MR và CI live chưa kiểm chứng được: trang GitLab đang yêu cầu đăng nhập.

| Hạng mục | Kết quả review |
|---|---|
| NFR-08, cấu hình Bucket4j | Mỗi DRIVER dùng bucket riêng theo `AuthUser.id`; giới hạn capacity 30 và greedy refill 30/phút. PASS cho mô hình một instance/demo; test có biên 30/31 và cô lập bucket giữa tài xế. |
| HTTP 429 | Dùng `SecurityErrorWriter`, format lỗi chung, mã `RATE_LIMITED`, có `Retry-After`; không thấy trả stack trace thô. PASS trên code/test đã đọc. |
| Rủi ro rate limit | Bucket lưu trong `ConcurrentHashMap` trong bộ nhớ, nên mỗi replica có quota riêng và restart reset quota. Tài liệu TV3 đã ghi rõ đây là giới hạn của demo; NFR phải dùng store chia sẻ nếu triển khai nhiều instance. `Retry-After` hiện cố định 2s, chưa kiểm tra thời gian token tiếp theo khi bucket refill dở. Ghi thành review note, không chặn bản demo một node. |
| FR-28, surge | Estimate và create đều tính surge bằng cùng công thức demand/supply; create chốt multiplier cùng fare vào ride. Các test kiểm tra tỷ lệ demand/supply và fare. |
| Biên thời gian/khu vực của surge | Tài liệu TV3 ghi demand/supply là số đếm toàn hệ thống và pricing theo vùng là việc tương lai; chưa có vùng/khung giờ. Đây khác với câu mô tả “biên thời gian/khu vực” trong yêu cầu Tuần 6. Cần thống nhất Chương 6/hợp đồng; không nên duyệt như đã có giá theo vùng/giờ. |
| Hiển thị multiplier cho khách | Backend branch có `surgeMultiplier` trong estimate/ride response. Nhưng tìm trong `mobile/lib` và `mobile/test` hiện không thấy field này; `FareEstimate` của Flutter chỉ có `km` và `fare`. Vì vậy chưa xác nhận được hệ số đang hiển thị trên màn hình khách như kế hoạch yêu cầu. Cần TV5 nối model/UI và test widget, hoặc xác nhận phạm vi TV3 chỉ là API. |
| Ảnh hưởng tới dispatch | Thay đổi được rà chỉ tác động estimate/create và response fare; chưa thấy thay đổi trực tiếp trong cascade dispatch. Dù vậy, review phát hiện gap hiện hữu TV2 được ghi ở phần “Findings Dispatch”. |

**Review decision:** code nội bộ đã rà; chưa đăng comment/approve MR vì GitLab yêu cầu đăng nhập và chưa đọc được trạng thái pipeline/branch mới nhất.

## Kết quả rà soát TV4

Đã đọc module `mobile/lib/features/carpool/` và widget/repository tests trên code đã merge vào `origin/main` (nhánh `feature/carpool-mobile-v2` đã có merge trong lịch sử local). Không có quyền xem trạng thái MR TV4 hiện thời trên GitLab.

| Hạng mục | Kết quả review |
|---|---|
| Luồng khách/tài xế | Có danh sách/tìm chuyến, đặt chỗ và xem booking của khách; tài xế tạo chuyến, xem điểm đón, start, pickup và complete. |
| Loading/rỗng/lỗi | Có loading, danh sách rỗng, lỗi và retry ở trang danh sách/chi tiết; có widget test cho mất kết nối rồi retry. |
| Điều hướng/phân quyền UI | Nút tạo chuyến chỉ hiện với DRIVER; nội dung điểm đón chỉ nạp cho đúng chủ tài xế; khách có luồng booking riêng. API vẫn là lớp phân quyền quyết định cuối. |
| **Finding — 409 chưa được hiển thị trong widget** | Repository ánh xạ `NOT_ENOUGH_SEATS` thành thông báo, nhưng `_CarpoolDetailState.perform()` chỉ `finally { await load(); }`, không catch lỗi từ `repo.book()`. Khi booking tranh chấp trả 409, exception bị ném lại khỏi callback; không thấy state UI nào hiển thị thông báo lỗi. Test repo có ca 409, nhưng widget test chưa chứng minh lỗi được trình bày. Cần TV4 bắt lỗi, hiện thông báo và tải lại chỗ còn lại trước khi duyệt phần này. |

**Review decision:** có finding cần TV4 sửa; không đánh dấu pass/approve. Gửi review/comment thật cần GitLab session và MR URL.

## Findings Dispatch cần xử lý

1. **Không thể lọc đúng loại xe (blocker, cần TV3 phối hợp):** `CreateRideRequest` nhận `vehicleType` nhưng `Ride` và bảng `rides` không lưu field này; `RideService` gọi `startDispatch(rideId, pickupLat, pickupLng)`; `CascadeDispatchService` gọi `findAvailableDrivers()` không tham số `VehicleType`. Query chỉ lọc user active, approved, online, không bận và có tọa độ. Vì vậy code hiện không thể bảo đảm xe máy chỉ nhận ride xe máy hoặc CAR_4/CAR_7 đúng loại. Đã đưa ca truy vết TC-DISP-028 vào [`test-cases-dispatch.md`](./test-cases-dispatch.md); cần thống nhất schema/contract với TV3 trước khi sửa.
2. **Hợp đồng bán kính lệch:** kế hoạch Tuần 6 nói 3→5 km, còn V1 schema và test hiện hành ghi 3→5→7 km. Test plan theo code/schema hiện có, chờ xác nhận Chương 6.
3. **Phụ thuộc Tuần 5:** các test hủy/chặn khôi phục offer mới thêm chưa nằm trên `origin/main` local; cần MR Tuần 5 được gộp trước khi chạy bộ integration test trên main.
4. **Offer cũ sau hủy:** query current offer trên base hiện tại không lọc trạng thái ride; có thể trả offer `PENDING` còn hạn trong lúc cleanup hủy chưa chạy. Fix/test đang có trên nhánh Week 5 nhưng chưa nằm trong base.
5. **Body reject lệch Postman:** collection gửi `reason` tùy chọn, controller hiện không đọc body. Cần chốt đồng bộ API contract với code.
6. **Bộ chọn tài xế và ride đang chạy:** `findAvailableDrivers()` chỉ kiểm tra `currentRideId IS NULL`, không loại ride active khi pointer thiếu; accept vẫn chặn nhận trùng nhưng offer đã được gửi. Có test đề xuất TC-DISP-031.

## Bàn giao test case

Đã tạo [`test-cases-dispatch.md`](./test-cases-dispatch.md), gồm:

- Traceability FR-10, FR-11, FR-17, FR-26, FR-27, NFR-02; bao gồm FR-12 state machine và FR-07 cancellation cross-check.
- Ba kỹ thuật bắt buộc: EP, BVA, Decision Table.
- Bảng quyết định accept và state machine; ma trận 31 test case có điều kiện, đầu vào, kết quả và tên test tự động/gap.
- Gap/issue để đưa vào integration test Tuần 7.

## Trạng thái hoàn thành

| Hạng mục | Trạng thái |
|---|---|
| Rà soát mã TV3/TV4 từ ref local | Hoàn tất; có review findings |
| Bộ test case truy vết Dispatch | Hoàn tất dưới dạng tài liệu; một số test được đánh dấu GAP, không tuyên bố đã tự động hóa hết |
| Review/approve và kiểm tra pipeline trên GitLab | Chưa thể hoàn tất vì trang private GitLab yêu cầu đăng nhập; chưa gửi comment hoặc approve |
| Issue cho bug loại xe, stale offer, reject reason, tài xế bận và finding UI 409 | Đã ghi rõ để chuyển thành issue; chưa tạo issue vì GitLab chưa đăng nhập |
| Kiểm tra test | Đã thử `gradlew.bat test --tests 'com.example.Brag.dispatch.*'`; lệnh không trả output/kết quả trong môi trường này và phải dừng. Flutter SDK không có trên PATH. Không coi test là pass; chưa chạy integrationTest/Newman/emulator. |

Branch tài liệu: `feature/dispatch-week-6-test-cases`, tạo từ `origin/main` để không trộn thay đổi với MR Tuần 5.
