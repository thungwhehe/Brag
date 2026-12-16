# Báo cáo kiểm thử V2 của TV4

TV4 tổng hợp kết quả toàn nhóm trên nền `main` tại `6f748a3`. Các thay đổi của TV4 được tách thành ba commit cho backend xe ghép (`39c06a3`), Flutter (`aeaac0e`) và kiểm thử API (`ceaea6a`). Môi trường kiểm thử gồm Windows, JDK 21, Spring Boot 4.1.1, PostgreSQL 16, Flutter 3.50.2 và Newman 6.2.3.

## Kết quả

[Ma trận](traceability-matrix.md) có đủ **34 FR và 9 NFR**. Trong 35 yêu cầu của V1/V2, 30 ca đại diện đạt trên phạm vi đã kiểm tra và 5 yêu cầu còn thiếu bằng chứng hoặc khác đặc tả. 8 yêu cầu V3 có ca thiết kế, chưa chạy. Không quy đổi tỷ lệ có test thành tỷ lệ hoàn thành sản phẩm.

| Bộ kiểm thử | Kết quả | Phạm vi |
|---|---:|---|
| JUnit unit | 344/344 | 43 ca thuộc package Carpool |
| Integration | 288/288 | PostgreSQL Testcontainers, 74 ca Carpool, 156 ca ma trận quyền |
| Flutter | 106/106 | Toàn bộ `mobile/test`, gồm hai ca tái hiện 409 |
| Flutter kết nối Spring Boot | 2/2 lượt | Bốn phiên JWT độc lập, dùng API thật, lưu token trong bộ nhớ |
| [Newman](postman-run.md) | 53/53 request, 82/82 assertion mỗi lượt | Hai lần nạp seed độc lập, cùng kết quả, 41 cặp phương thức và đường dẫn REST |
| Riêng Postman 07 | 12/12 request, 25/25 assertion | Có lần chạy riêng bằng `mobile/tool/check_carpool.cjs` |
| Flutter web | Build release thành công | Tắt bản đồ trực tuyến, mở thẳng xe ghép. Analyze có 33 thông báo deprecation mức info, không có warning hay error |

Hai báo cáo JUnit không có test lỗi hoặc bị bỏ qua. Thống kê riêng Carpool là tập con của số liệu chung. Chạy trên máy phát triển chưa xác nhận GPS thiết bị, FCM Android, Goong/HERE trực tuyến hoặc luồng hai emulator.

### Độ phủ JaCoCo

Từ `build/reports/jacoco/test/jacocoTestReport.xml` sau cả hai tác vụ test, cộng `covered` và `missed` của từng lớp trước khi chia. Chỉ số Service lọc tên lớp kết thúc bằng `Service`. Không cộng lặp số liệu cấp package và lớp.

| Phạm vi | Dòng | Nhánh |
|---|---:|---:|
| 18 lớp Service | 800/819 (97,68%) | 277/311 (89,07%) |
| Ba Service xe ghép | 105/105 (100%) | 25/26 (96,15%) |
| Toàn package Carpool | 254/258 (98,45%) | 34/38 (89,47%) |

## Kiểm thử xe ghép và kiểm tra chéo

**Ca tranh chấp.** `CarpoolBookingConcurrencyIT` dùng hai chốt đồng bộ để năm khách độc lập cùng đặt một ghế. Mỗi sức chứa được lặp 20 lần. Cả 40 lượt đều có đúng số booking bằng số ghế, chuyến FULL, số ghế còn lại bằng 0. Mọi khách còn lại nhận TRIP_NOT_OPEN. Các ca đua giữa đặt và bắt đầu, đón hai lần hoặc đón và hoàn thành nằm trong `CarpoolDriverIT`.

**Phản hồi 409 trên Flutter.** Đã tái hiện [góp ý TV2](../dispatch/week-6-tv2.md) bằng cách trì hoãn phản hồi chi tiết 50 ms. Nút xác nhận cũ bị gỡ khi tải lại nên không thể hiện lỗi. Màn hình chi tiết nay tự hiển thị lỗi trước khi làm mới. Ca thiếu ghế giữ điểm đón, cập nhật 3 xuống 1 ghế và chặn gửi lại 2 ghế. Ca chuyến đóng quay lại danh sách đã lọc. Hai widget test đều thất bại trước khi sửa và đạt sau khi sửa.

**Tương thích giao diện.** Ca thiếu ghế chọn 2 chỗ bằng danh sách thả xuống hoặc nút tăng số chỗ, rồi kiểm tra hộp thoại xác nhận đúng 2 chỗ trước khi mô phỏng lỗi 409. Bộ test Flutter đạt 106/106 trên bản TV4 và 120/120 khi ghép thử với các MR !46–!49 của TV5.

**Luồng thật.** Mỗi lượt chạy từ [seed dùng chung](../../db/seed/seed_dev.sql). Postman tạo chuyến #4, đặt hai ghế, đặt quá chỗ bị từ chối, hoàn thành với một ghế trống. Test Dart tạo chuyến #5, đặt 2 ghế, thử thêm 2 khi còn 1, đặt nốt 1 rồi thử đặt sau khi FULL. Truy vấn PostgreSQL sau mỗi lượt xác nhận #5 ở COMPLETED, tổng vé 3 ghế, còn 0 và hai booking đã đón. Các mã này chỉ cố định khi chạy đúng thứ tự trên seed mới.

**Ride, Dispatch và Flutter chung.** Lượt chạy cũ có hai assertion sai vì từ chối cuốc đã nhận và hủy chuyến đã hoàn tất. Bộ mới giữ kiểm tra 409 cho lời mời cũ, tạo chuyến thứ hai để kiểm tra từ chối 204 và hủy 200. Đã đối chiếu giá chốt và mã tuyến với báo giá, quyền PASSENGER của current/history, API trạng thái tài xế và xác thực truy vấn giao thông. Ma trận quyền kiểm tra 39 endpoint có xác thực × bốn trường hợp. Hai endpoint công khai nằm ở Postman 01.

**Thời gian mời.** Dùng seed mới, cho taixe1 cập nhật vị trí theo PM-02-02, kết nối `/ws` và đăng ký `/user/queue/ride-offers`. Với khach1, đo bằng cùng đồng hồ đơn điệu từ trước khi gửi PM-03-02 tới khi nhận RIDE_OFFER đúng rideId, rồi hủy trước lượt sau. Năm mẫu loopback lần lượt là 36, 27, 24, 29 và 25 ms. Chưa tính vẽ UI và độ trễ mạng ngoài máy.

## Những điểm cần nêu khi bảo vệ

| Mã | Quan sát | Cách xác nhận phần còn thiếu |
|---|---|---|
| FR-28 | `RideService.currentSurgeMultiplier` dùng tổng cầu và cung, chưa lọc bán kính 3 km | So sánh cùng một tập tài xế trước và sau khi đưa họ ra ngoài vùng |
| FR-31 | Token và thông báo trong ứng dụng hoạt động. `LoggingPushSender` ghi log | Kiểm tra khi dùng FCM thật trên Android, bao gồm nhận push khi app chạy nền |
| NFR-05 | Rà soát các tệp `*Controller.java` thấy `DeviceTokenController` dùng trực tiếp repository | TV1 xác nhận ngoại lệ này hoặc chuyển thao tác token vào Service |
| NFR-07 | [Kết quả k6 của TV3](../ride/final-load-report.md) chỉ đo báo giá, tối đa 20 VU trong 2 phút | Cần số liệu riêng cho tạo chuyến và vị trí ở 200 VU trong 5 phút nếu giữ ngưỡng gốc |
| NFR-08 | Vị trí có giới hạn 30. Đọc `/users/me` tuần tự 61 lần bằng một JWT trong 447 ms đều trả 200 | Kiểm tra ngưỡng chung 60/phút nếu nhóm vẫn áp dụng tiêu chí gốc |

## Chạy lại

Dùng [hướng dẫn cài đặt](../install.md). Chuẩn bị một database demo riêng, khởi động backend ở cổng 8088 và nạp seed trước mỗi lượt. Script seed có TRUNCATE. Không dùng database đang chứa dữ liệu cần giữ. Từ gốc repo trên PowerShell:

```powershell
./gradlew.bat build integrationTest jacocoTestReport
npm install --prefix build/tv4-tooling --no-save newman@6.2.3
node docs/contracts/postman/run-local.cjs
Set-Location mobile
flutter test
flutter test tool/carpool_live_test.dart --dart-define=BRAG_CHECK_PORT=8088
flutter analyze --no-fatal-infos
flutter build web --release --dart-define=BRAG_CARPOOL_MODE=true --dart-define=BRAG_CARPOOL_API_URL=http://localhost:8080 --dart-define=MAP_TILES=false
```

Bản web trên trỏ tới cổng demo mặc định 8080. Đổi sang 8088 khi dùng cùng server với Newman. Báo cáo HTML nằm trong `build/reports/tests/` và `build/reports/jacoco/test/html/`. Không chia sẻ bản xuất chứa JWT. Xem [kịch bản demo](demo-script-tv4.md) để trình bày trực tiếp.
