# Brag App · Flutter TV5

## Xe ghép · TV4 (version 2)

Chọn **Đi xe ghép** trên màn hình đăng nhập, hoặc dòng **Đi xe ghép** (hành khách) / **Xe ghép** (tài xế) trong bảng dưới bản đồ ở màn hình chính. Phần xe ghép dùng REST và tài khoản backend thật; phiên JWT lưu riêng bằng Secure Storage, không dùng tài khoản mock/preview của các màn hình TV5. Đăng nhập bằng tài khoản đã có trong backend; tài xế do Admin tạo và duyệt.

Chạy backend theo README gốc, nạp `db/seed/seed_dev.sql` vào DB dev mới khi cần dữ liệu demo. Script seed xóa dữ liệu cũ; chỉ dùng cho DB dev/demo. Có 2 chuyến OPEN, 1 FULL, 3 booking và ngày khởi hành luôn tính từ lúc seed. Tài khoản khách `khach1@brag.local`, tài xế `taixe1@brag.local` hoặc `taixe2@brag.local`, mật khẩu mẫu `Brag@123`.

```sh
flutter run -d chrome --web-port=5173 --dart-define=BRAG_CARPOOL_MODE=true --dart-define=BRAG_CARPOOL_API_URL=http://localhost:8080 --dart-define-from-file=.env.local.json
```

`BRAG_CARPOOL_MODE=true` mở thẳng xe ghép. `BRAG_CARPOOL_API_URL` là địa chỉ backend, mặc định `http://localhost:8080`; Android emulator dùng `http://10.0.2.2:8080`. Thiếu key Goong có thể chạy với `--dart-define=MAP_TILES=false`, chọn điểm bằng địa chỉ và tọa độ thay vì bản đồ. CORS backend cho phép `http://localhost:5173` và `http://127.0.0.1:5173`; địa chỉ khác cấu hình bằng `brag.cors.allowed-origins` (danh sách phân cách dấu phẩy).

Hành khách tìm chuyến, xem chi tiết/cước/số ghế, chọn điểm đón, xác nhận đặt chỗ và xem **Chỗ đã đặt**. Tài xế đăng chuyến, xem **Chuyến tôi đăng**, danh sách khách/điểm đón và cập nhật bắt đầu → đón khách → hoàn thành. Khi lỗi hoặc xung đột, ứng dụng báo lý do và tải lại trạng thái; không giả lập thành công.

Chạy `flutter test` và `flutter analyze` trong thư mục này. Hai ca 409 trong `carpool_ui_test.dart` mô phỏng phản hồi chậm. Khi thiếu ghế, khách giữ được điểm đón và thấy số ghế mới. Khi chuyến đã đóng, ứng dụng quay lại danh sách và áp dụng lại bộ lọc.

Để thử với backend thật, dùng CSDL demo riêng vừa nạp seed. Lệnh `flutter test tool/carpool_live_test.dart --dart-define=BRAG_CHECK_PORT=8088` tạo chuyến mới và dùng bốn phiên REST trên máy local. Đổi cổng thành 8080 nếu dùng Docker Compose mặc định. Test này ghi dữ liệu, không tự đặt lại CSDL và chạy riêng với bộ widget test.

## Các màn hình TV5 và bản đồ dùng chung

Ứng dụng dùng Goong cho bản đồ vector (MapLibre), gợi ý địa chỉ, chi tiết địa điểm và tuyến đường theo loại xe. Khi kiểm tra hành trình, hành khách chọn xe máy, ô tô 4 chỗ hoặc ô tô 7 chỗ trước khi xem cước. Dữ liệu dùng thử báo cước theo loại xe và mời tài xế mẫu có đúng loại xe đã chọn. Khi có dữ liệu Goong, bản dùng thử tính cước theo số km của tuyến đã chọn.

Tạo hoặc cập nhật `.env.local.json` trong thư mục `mobile` (đã bỏ qua Git):

```json
{
  "GOONG_API_KEY": "YOUR_REST_API_KEY",
  "GOONG_MAPTILES_KEY": "YOUR_MAPTILES_KEY"
}
```

Maptiles Key tải nền bản đồ; REST API Key dùng cho Autocomplete V2, Children, Place Detail V2, Geocode, Direction và DistanceMatrix. Không hoán đổi hai key. Không cần Google Maps key hay Google Maps JavaScript API nữa.

Chạy từ thư mục `mobile`:

```sh
flutter pub get
flutter run -d chrome --dart-define-from-file=.env.local.json
# Android/iOS: chọn thiết bị tương ứng
flutter run --dart-define-from-file=.env.local.json
```

### Lớp giao thông HERE

Xem [cấu hình máy chủ, cách thử và hạn mức](../docs/here-traffic.md). Khóa HERE chỉ được đặt ở backend. Đăng nhập backend thật và bấm nút đèn giao thông để xem. Lớp giao thông mặc định tắt. Sau khi bật, ứng dụng tải dữ liệu lần đầu khi có tuyến rồi cập nhật mỗi 5 phút. Kéo hoặc thu phóng bản đồ không tạo truy vấn mới.

### Bản đồ, lộ trình và báo giá

- Khi mở bản đồ, ứng dụng chọn giao diện theo giờ thiết bị. Nút lớp bản đồ cho phép đổi kiểu trong phiên. Dùng nút định vị để đưa ghim về GPS, nút khung để xem toàn tuyến.
- Khi nhập địa chỉ, ứng dụng gửi vị trí gần nhất nếu có và dùng chung mã phiên cho tìm kiếm và chi tiết. Các địa điểm có cổng hỗ trợ chọn lối vào hoặc dùng địa điểm chính. Khoảng cách chỉ hiện khi Goong trả số liệu.
- Chọn tuyến bằng cách chạm đường hoặc nút thời gian ở màn hình chọn xe. Mỗi loại xe lưu lựa chọn riêng. Ứng dụng dùng mã SHA-256 của chuỗi overview polyline để tìm lại tuyến. Nếu sau khi đặt Goong đã bỏ tuyến đó, bản đồ dùng tuyến hiện có và giữ nguyên giá đã chốt. Tài xế có thể được dẫn đường lại khi lệch tuyến.
- Khi xe đến đón, đoạn xanh nối xe với điểm hẹn, đoạn mờ thể hiện chuyến sắp đi. Khi đang đi, thời gian còn lại được ước tính theo phần đường chưa đi hoặc tính lại từ GPS nếu lệch tuyến. Sau 30 giây không có vị trí mới, nhãn thời gian chuyển sang cảnh báo GPS cũ.
- Trong chi tiết xe ghép, tài xế xem các điểm còn chờ đón theo thứ tự gợi ý. Ứng dụng tối ưu tổng thời gian giữa tối đa tám điểm trung gian, giữ cố định điểm đầu và cuối. Khi thiếu ma trận, ứng dụng xếp theo vị trí dọc đường. Giờ đón tính theo lịch khởi hành, chưa tính thời gian chờ. Hành khách chỉ xem điểm đón của mình. Mốc lệch tuyến 500 m chỉ để nhắc kiểm tra điểm hẹn.

### Chạy với backend thật

Đặt biến môi trường `GOONG_API_KEY` cho backend Spring hoặc trong `.env` của Docker Compose trước khi khởi động. Dùng key riêng cho máy chủ khi triển khai. Flyway V3 thêm `vehicle_type` và `route_id` cho chuyến mới.

Với key máy chủ, API báo giá và đặt xe tự lấy số km từ Direction, làm tròn đến 0,01 km. Yêu cầu có thể kèm `routeId` và khi đặt có thêm `expectedFare`. Máy chủ từ chối báo giá cũ với HTTP 409 và trả HTTP 503 nếu không xác minh được đường đi. Khi chạy không có key máy chủ, cước dùng khoảng cách Haversine và ứng dụng tắt chọn tuyến cho đặt xe thật.

Hệ thống chỉ mời tài xế đúng loại xe. Trong mỗi vòng, DistanceMatrix xếp hạng tối đa năm tài xế gần nhất theo số phút đến đón cộng hai lần tỷ lệ từ chối bảy ngày. Nếu không có kết quả hợp lệ, điều phối dùng cách xếp hạng theo km và tỷ lệ từ chối.


Mặc định các màn hình TV5 dùng dữ liệu giả (`MockBragRepository`). Thêm `BRAG_API_URL` để đăng nhập, đặt xe, nhận cuốc và admin gọi backend Spring (`ApiBragRepository`):

```sh
flutter run -d chrome --web-port=5173 --dart-define-from-file=.env.local.json \
  --dart-define=BRAG_API_URL=http://localhost:8080 \
  --dart-define=BRAG_CARPOOL_API_URL=http://localhost:8080
```

Chạy backend và nạp dữ liệu mẫu theo `../docs/install.md`. Đăng nhập bằng tài khoản backend: khách `khach1@brag.local`, tài xế `taixe1@brag.local` … `taixe6@brag.local`, admin `admin@brag.local`, mật khẩu `Brag@123`. Tài khoản `*@brag.demo` chỉ có trong dữ liệu giả.

#### WebSocket STOMP

Khi có `BRAG_API_URL`, ứng dụng tự kết nối tới `/ws` sau đăng nhập hoặc khôi phục phiên. HTTP dùng `ws://`, HTTPS dùng `wss://`. Nếu có reverse proxy, chuyển tiếp WebSocket Upgrade tới cùng backend. JWT nằm trong frame CONNECT. Hai phía gửi heartbeat mỗi 10 giây.

- Tài xế nhận và đóng lời mời theo `offerId`, đếm ngược tới `expiresAt`. Hành khách và tài xế nhận trạng thái chuyến sau khi backend lưu thành công. Các thao tác nhận, từ chối và cập nhật chuyến vẫn qua REST.
- Mọi vai trò nhận thông báo và lỗi theo [hợp đồng STOMP](../docs/contracts/STOMP.md). Ứng dụng hiển thị thông báo ngắn và đồng bộ số chưa đọc. Phiên xe ghép độc lập, mock và shared preview giữ nguyên.
- Khi mất kết nối, app tải trạng thái qua REST mỗi 2 giây và thử kết nối lại sau 5 giây. Sau khi đăng ký lại các kênh, app đối chiếu chuyến, lời mời và số chưa đọc trước khi xử lý tin mới. Khi kết nối ổn định, app kiểm tra lại trạng thái chuyến mỗi 15 giây và lấy GPS tài xế qua REST mỗi 5 giây. Danh sách admin vẫn cập nhật mỗi 2 giây.

Chạy thử hai phiên với **backend dev riêng đã nạp seed** và tài khoản mẫu đang rảnh. Lệnh sau tạo hai chuyến thật trong cơ sở dữ liệu thử nghiệm, hủy chuyến đầu và hoàn thành chuyến thứ hai. Test tắt việc tải trạng thái định kỳ để kiểm tra tin STOMP.

```sh
flutter test --dart-define=BRAG_API_URL=http://localhost:8080 tool/check_stomp_test.dart
```

#### GPS tài xế

- **Khi chờ cuốc:** tài xế đang Sẵn sàng gửi `PUT /drivers/me/location` cả khi chưa có chuyến, vì Cascade Dispatch chỉ mời tài xế đã có tọa độ. Lúc bấm **Bật nhận chuyến**, app gửi vị trí trước rồi mới báo online. Khi chờ, app chỉ gửi khi di chuyển từ 25 m hoặc sau 30 giây; khi đang chạy chuyến thì gửi mỗi lần GPS đổi từ 4 m.
- **Giới hạn gửi:** server chỉ nhận 30 lần cập nhật vị trí mỗi phút cho một tài xế (NFR-08), vượt quá sẽ trả 429. App giữ mỗi lần gửi cách nhau ít nhất 3 giây (`minSendInterval`). Fix đến sớm hơn được giữ lại, và fix mới nhất được gửi khi hết 3 giây, nên khách vẫn thấy vị trí cuối cùng.
- **Chạy nền:** khi tài xế đang Sẵn sàng hoặc đang chạy chuyến, GPS không dừng khi chuyển sang ứng dụng khác. Android chạy foreground service của `geolocator` kèm thông báo "Brag đang dùng vị trí của bạn" (quyền `FOREGROUND_SERVICE_LOCATION` cho Android 14). iOS bật `UIBackgroundModes: location` và hiện chỉ báo vị trí màu xanh. Bấm **Tạm nghỉ** hoặc đăng xuất thì GPS và service dừng.
- Trình duyệt tạm dừng tab bị ẩn, nên bản web chỉ giữ GPS khi đang chạy chuyến, như trước.
- Android 13 trở lên cần cấp quyền thông báo thì thông báo của foreground service mới hiện trên thanh trạng thái; GPS vẫn chạy nếu không cấp.

#### Trung tâm thông báo (FR-30)

Hành khách và tài xế có nút chuông cạnh nút tài khoản trên màn bản đồ. Số đỏ là số thông báo chưa đọc (`GET /notifications/unread-count`). Bấm chuông mở `/passenger/notifications` hoặc `/driver/notifications`:

- Danh sách mới nhất trước, mỗi lần 20 thông báo, nút **Xem thêm** tải trang kế tiếp. Kéo xuống để tải lại.
- Thông báo mới qua STOMP (`NOTIFICATION_CREATED`) được thêm vào đầu danh sách ngay, kèm snackbar ngắn. Khi mất kết nối, số chưa đọc được hỏi lại mỗi 10 giây.
- Bấm một thông báo để đánh dấu đã đọc (`PATCH /notifications/{id}/read`). Nếu thông báo thuộc chuyến đang diễn ra thì app mở chuyến đó. **Đánh dấu đã đọc tất cả** gọi `POST /notifications/read-all`.
- Dữ liệu giả (`MockBragRepository`) sinh thông báo cùng nội dung với backend: tài xế nhận chuyến, tới điểm đón, hoàn thành, hết tài xế, khách hủy, tài khoản tài xế được duyệt. Shared preview không có thông báo nên không hiện chuông. Admin không nhận thông báo nào nên cũng không có chuông.
- Chưa làm FR-31 (push qua FCM): cần dự án Firebase và file cấu hình `google-services.json`/`GoogleService-Info.plist`.

#### Lịch sử chuyến, giá cao điểm và bật/tắt nhận chuyến

- **Chuyến đi của tôi (FR-03):** hành khách mở từ nút tài khoản → **Chuyến đi của tôi** (`/passenger/history`). Danh sách lấy từ `GET /rides/history`, mới nhất trước, mỗi lần 20 chuyến; nút **Xem thêm** tải trang kế tiếp, kéo xuống để tải lại. Mỗi dòng có thời gian, trạng thái, điểm đón/đến, loại xe, tài xế và giá cước. Chuyến còn đang chạy thì bấm vào để mở lại.
- **Giá cao điểm (FR-28):** báo giá và chuyến đọc `surgeMultiplier`. Khi hệ số lớn hơn 1, dòng chọn xe hiện "Giá cao điểm ×1,5" và thẻ cước ghi giá đã gồm hệ số. Nếu `POST /rides` trả `FARE_CHANGED` (giá đã tăng sau khi báo giá), app báo cho khách và tải báo giá mới; khách phải bấm đặt lại với giá mới.
- **Bật/tắt nhận chuyến (UC-08):** gọi `PATCH /drivers/me/availability`. Tài xế chưa duyệt không bật được, và không tắt được khi đang có chuyến; app hiện lý do.

Giới hạn hiện tại của backend:
- Chưa có danh sách hành khách cho admin: admin chỉ thấy danh sách tài xế.
- Vị trí hành khách không gửi lên server: **Chia sẻ vị trí với tài xế** chỉ có tác dụng trên dữ liệu giả.

Build và xem bản web:

```sh
python3 tool/build_web.py
python3 tool/serve_web.py
```

Mở `http://localhost:5173`. Nếu Flutter chưa có trong PATH, truyền `--flutter /path/to/flutter/bin/flutter` cho `build_web.py`. SDK trên máy này: `/Users/lenangson/.cache/tooling/flutter-3.47.8/bin/flutter`.

Bản web chạy thử dùng chung dữ liệu chuyến qua máy chủ local của `serve_web.py`. Mở hai hồ sơ trình duyệt riêng, đăng nhập `ha@brag.demo` và `tuan@brag.demo`, rồi vào cùng một chuyến sau khi tài xế nhận cuốc. Hành khách thấy GPS tài xế và có thể bật **Chia sẻ vị trí với tài xế**. Máy chủ giữ dữ liệu trong bộ nhớ cho đến khi khởi động lại. Khi cần chọn Dart SDK thủ công, truyền `--dart /path/to/flutter/bin/dart` cho `serve_web.py`.

Để thử vị trí tài xế bằng con trỏ, build với `python3 tool/build_web.py --driver-simulation` rồi chạy `python3 tool/serve_web.py`. Đăng nhập tài xế, bật **Mô phỏng vị trí** và bấm vào các điểm trên bản đồ. Sau khi tài xế nhận cuốc, vị trí vừa chọn được chia sẻ với hành khách qua máy chủ chạy thử. Nút đến điểm đón, đón khách và hoàn thành chuyến vẫn cần xác nhận. Tắt mô phỏng để quay lại GPS thiết bị. Bản build mặc định tắt chế độ này. Với backend thật (`BRAG_API_URL`), vị trí mô phỏng được gửi lên server trong lúc chạy chuyến.

Build APK cho demo trên Android emulator (backend chạy trên máy host ở cổng 8080, emulator gọi tới bằng `10.0.2.2`):

```sh
flutter build apk --release \
  --dart-define=BRAG_API_URL=http://10.0.2.2:8080 \
  --dart-define=BRAG_CARPOOL_API_URL=http://10.0.2.2:8080 \
  --dart-define=MAP_TILES=false --dart-define=BRAG_DRIVER_SIMULATION=true
```

Điện thoại thật thì thay `10.0.2.2` bằng IP LAN của máy chạy backend, và mở backend ra mạng LAN (`--server.address=0.0.0.0`). Backend demo không có HTTPS, nên `AndroidManifest.xml` bật `usesCleartextTraffic`; bỏ dòng này khi API chạy HTTPS. Bản release đang ký bằng debug key, chỉ dùng để cài thử, không đưa lên store.

Keys được nạp lúc build bằng `--dart-define-from-file`, nên thay key cần build/chạy lại. Keys trong client có thể được xem từ bản build; file local chỉ ngăn commit nhầm. Đặt giới hạn website/quota theo môi trường trong tài khoản Goong. Nếu cần giữ REST key ở server, chuyển các lời gọi trong `GoongService` qua backend trước khi phát hành.

Trên màn hình hành khách, chọn Điểm đón/Điểm đến rồi nhập ít nhất 3 ký tự; chọn một gợi ý để lấy tọa độ thật. Có thể chạm bản đồ hoặc dùng GPS như trước. Tìm kiếm chờ 500 ms sau lần gõ cuối; tuyến đường chờ 400 ms sau khi đổi điểm. Khi API lỗi, app báo lỗi và không vẽ đường thẳng thay cho tuyến đường thật. Nút thử lại tải lại bản đồ và tuyến đường. Attribution của nguồn bản đồ vẫn được giữ.

MapLibre GL được ghim ở 0.27.1 để tránh yêu cầu nâng nền tảng của 0.28. Chạy Android cần JDK 21 cho plugin; iOS cần iOS 13 trở lên; web cần WebGL2. Việc build native cần Android SDK/Xcode tương ứng.

Kiểm tra:

```sh
flutter analyze
flutter test
```

Tài liệu tích hợp: [Goong + MapLibre Flutter](https://help.goong.io/kb/app/flutter/tich-hop-maplibre-treemn-nen-ban-do-goong-trong-flutter/), [hai loại Goong key](https://document.goong.io/tutorial-API-key.html), [MapLibre GL 0.27.1](https://pub.dev/packages/maplibre_gl/versions/0.27.1).

Khi có quyền GPS, ứng dụng điền trước điểm đón. Hành khách có thể sửa điểm này trước khi xác nhận điểm đến và chọn xe.

Đường vẽ ưu tiên polyline từng chặng của Goong khi đủ dữ liệu, dùng overview khi thiếu chặng. Lớp GeoJSON giữ nguyên điểm đường đi (tolerance 0), cập nhật theo một bản chụp tọa độ và bỏ qua các lượt vẽ cũ. Tuyến đường có thể đi vòng theo đường một chiều hoặc dừng ở vị trí xe tiếp cận được gần điểm đã chọn.

Bản đồ gọi `GET https://rsapi.goong.io/Direction` với `origin=lat,lng`, `destination=lat,lng`, `vehicle=bike` cho xe máy hoặc `vehicle=car` cho ô tô, cùng REST API key. Hình học và tổng khoảng cách/thời gian được lấy từ cùng một kết quả Directions; ở màn hình kiểm tra hành trình, bên dưới phần chọn phương tiện, app hiển thị quãng đường, thời lượng và giờ đến nếu khởi hành ngay. Giờ đến tính bằng giờ trên thiết bị cộng thời lượng Directions, hiển thị khi Goong trả thời lượng hợp lệ cho cả tuyến. Mô tả tóm tắt chỉ xuất hiện khi Goong trả nội dung. App không tự nối thẳng hai marker khi không có tuyến đường.

Kiểm tra kết nối Directions bằng service thật của app (chạy từ `mobile`, đọc `.env.local.json`, không in key):

```sh
dart run tool/check_goong.dart
```

Kiểm tra giải mã polyline trên JavaScript (bắt lỗi số âm riêng trên web):

```sh
dart compile js tool/check_polyline_web.dart -o .dart_tool/check_polyline.js
node .dart_tool/check_polyline.js
```
