# TV4 — hoàn thiện version 2 đến 6/12/2026

## Phạm vi và sản phẩm

Theo kế hoạch đã đọc: tuần 6 (23–29/11) làm giao diện xe ghép cho khách và tài xế; tuần 7 (30/11–6/12) hoàn thiện Postman và dữ liệu demo. Phần phân lại màn hình Notification trong WBS là đề xuất chưa chốt nên không đưa vào phạm vi TV4. Hủy chuyến, hủy chỗ và bộ lọc ngày vẫn thuộc version 3.

- Flutter: đăng nhập bằng tài khoản backend, tìm chuyến theo điểm đi/đến, phân trang, xem chi tiết, chọn địa điểm qua Goong/bản đồ hoặc nhập địa chỉ/tọa độ, xem tổng cước và đặt chỗ.
- Hành khách xem lại chỗ đã đặt sau khi đóng/mở app. Tài xế đăng chuyến với giờ khởi hành/số chỗ/giá hợp lệ, xem chuyến mình đăng, xem khách/điểm đón, bắt đầu, đánh dấu đã đón và hoàn thành.
- Có loading, danh sách rỗng, thử lại, lỗi theo mã backend, xử lý phiên hết hạn/khóa tài khoản. Không gửi lặp thao tác đang xử lý; sau xung đột tải lại trạng thái server. Booking vừa xác nhận khóa nút đặt lại trên màn hình đó.
- Định dạng tiền nguyên VND, thời gian gửi ISO-8601 UTC và hiển thị theo giờ máy; không dùng ID mock để gửi tới backend.
- Hai API còn thiếu đã được triển khai theo Postman: `GET /api/v1/carpool/trips/mine` chỉ DRIVER và `GET /api/v1/carpool/bookings/mine` chỉ PASSENGER. Lọc theo mã người dùng từ JWT, có phân trang; booking/mine kèm thông tin chuyến và tài xế đúng response mẫu.
- Không đổi migration. REST web dùng CORS với danh sách origin local cụ thể, không wildcard và không bỏ xác thực.

## Điểm tích hợp với TV5

Module `mobile/lib/features/carpool/` có repository REST và màn hình riêng, tái sử dụng theme, chọn địa điểm, bản đồ, hộp thoại và nút dùng chung. Vào `/carpool` từ nút **Đi xe ghép** ở trang đăng nhập hoặc biểu tượng **Xe ghép** trên app bar. `BRAG_CARPOOL_MODE=true` mở trực tiếp module này.

`BragRepository` hiện tại của TV5 vẫn là mock hoặc shared preview. Do chưa có repository xác thực backend chung trong main, module xe ghép dùng phiên backend riêng, khóa Secure Storage `brag_carpool_session`. Không chuyển tài khoản mock/preview thành người dùng backend. Có thể hợp nhất phiên khi TV1/TV5 cung cấp adapter backend chung.

## Hợp đồng và dữ liệu demo

Thư mục `07 Xe ghép (TV4)` có đủ 11 request cho V2. Bổ sung assertion cho `mine` (thông tin chuyến, tài xế, phân trang), giữ nguyên URL/request/response đã chốt. API start/pickup/complete giữ nguyên quy tắc và timestamp của tuần 5.

Seed tạo 1 Admin, 3 khách, 7 tài xế, 3 chuyến ghép và 3 booking:

| Chuyến | Tài xế | Trạng thái | Số chỗ còn lại | Demo |
|---|---|---|---|---|
| 1 · Bách khoa → Nội Bài | taixe1 | OPEN | 2/4 | Khách 1 đã đặt 2 ghế; khách khác thử đặt quá chỗ |
| 2 · Mỹ Đình → Hải Phòng | taixe2 | OPEN | 3/3 | Luồng đặt mới → bắt đầu → đón → hoàn thành |
| 3 · Bách khoa → Mỹ Đình | taixe1 | FULL | 0/2 | Hai khách 2/3, kiểm tra khởi hành khi FULL |

Mốc ngày tính tương đối từ lúc seed, không hết hạn theo ngày tài liệu. `seed_dev.sql` có TRUNCATE: chỉ nạp vào DB dev/demo được phép xóa; không nạp vào DB đang có dữ liệu cần giữ.

## Ma trận kiểm thử

| Yêu cầu | Bằng chứng tự động |
|---|---|
| FR-18 | UI kiểm tra số ghế/địa điểm; repository gửi UTC, tọa độ và tiền; backend validation/integration test có sẵn |
| FR-20, FR-21 | Widget test xác nhận start → pickup → complete và tải lại trạng thái; backend test trạng thái, quyền sở hữu và tranh chấp tuần 5 |
| FR-22 | REST pagination/query; widget lỗi kết nối → thử lại → danh sách; backend lọc OPEN/tương lai và from/to |
| FR-23, NFR-02 | UI chọn điểm hợp lệ và chỉ gửi một booking; lỗi 409 có lý do; backend test khóa ghế đồng thời |
| NFR-03 | Token bearer, lưu/khôi phục/xóa phiên; 401 không trả dữ liệu giả; mine không lẫn người dùng; CORS vẫn cần JWT |
| Hợp đồng API | Newman chạy đủ thư mục 07 trên Spring Boot và PostgreSQL 16 thật |

### Cách chạy

```powershell
# Từ gốc repo, Java 21 và Docker đang chạy
./gradlew.bat clean build integrationTest jacocoTestReport

# Từ mobile
flutter test
flutter analyze
flutter build web --dart-define=BRAG_CARPOOL_MODE=true --dart-define=BRAG_CARPOOL_API_URL=http://localhost:8080
```

Newman dùng backend local riêng ở 8088 và PostgreSQL demo riêng đã seed; không đụng DB dev đang làm việc:

```powershell
# Từ gốc repo, cần Node.js/npm
npm install --prefix build/tv4-tooling --no-save newman
node mobile/tool/check_carpool.cjs
```

Runner đăng nhập tài khoản seed trong bộ nhớ, không in JWT, chạy toàn bộ thư mục 07 và ghi tóm tắt `build/tv4-postman-result.json`. Có thể đặt `BRAG_CHECK_URL` để đổi cổng local. Không chạy với môi trường production.

### Kết quả ngày 6/12

- Backend `clean build integrationTest jacocoTestReport`, rồi kiểm tra lại `build integrationTest jacocoTestReport` sau khi mở rộng ma trận quyền: thành công, 266 unit test và 154 integration test, không lỗi.
- Newman: 11 request và 18 assertion thành công trên server Spring Boot local/PostgreSQL 16, gồm ca âm đặt quá chỗ.
- Flutter: 45 test có sẵn/repository và 4 widget test xe ghép thành công; bản web release build thành công.
- Kiểm tra trực tiếp trình duyệt với backend thật: khách 1 đặt 1 ghế chuyến 2, số ghế 3 → 2; tài xế 2 thấy đúng khách/điểm đón, start → pickup → complete, trạng thái cuối COMPLETED và booking PICKED_UP.
- Đã xem ảnh kết xuất ở 390×844 và ảnh trình duyệt. Chưa build/chạy APK trên thiết bị Android hoặc iOS; thao tác tìm kiếm Goong/bản đồ tái sử dụng module đã có, lần kiểm tra trình duyệt dùng nhập địa chỉ/tọa độ.
- Máy kiểm tra dùng Flutter 3.50.2/Dart 3.14.2, Java 21. Flutter SDK mới báo các info deprecation `flutter/material.dart` từ mã dùng chung của main; không di chuyển toàn ứng dụng sang thư viện Material mới trong phạm vi TV4.
- `pubspec.lock` cập nhật 3 dependency gián tiếp do Flutter SDK quản lý (`meta`, `test_api`, `vector_math`); không thêm package ứng dụng mới.

Artifact local: `build/reports/tests/`, `build/reports/jacoco/test/html/`, `build/tv4-postman-result.json`, `build/tv4-browser-completed.jpg`, `mobile/build/tv4-screens/` và `mobile/build/web/`.
