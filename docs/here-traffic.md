# Lớp giao thông HERE trên bản đồ Goong

## Chạy ở máy phát triển

Chạy lệnh từ thư mục gốc của dự án. Cần Java 21, PostgreSQL theo [hướng dẫn cài đặt](install.md) và Flutter. Trong tệp `.env` ở thư mục gốc, đặt `HERE_API_KEY` bằng khóa được phép dùng Traffic API v7. Spring đọc tệp này khi khởi động từ thư mục gốc. Có thể cấp biến cùng tên qua môi trường của tiến trình hoặc Docker Compose. Giữ nguyên cấu hình Goong.

Không đặt khóa HERE trong `mobile/.env.local.json`, Dart define, kho mã, ứng dụng, lệnh curl hoặc cấu hình phục vụ tệp tĩnh. Không bật ghi nhật ký URL và query string cho HTTP client, APM hoặc proxy đi ra ngoài. Khóa phải ở máy chủ kể cả khi triển khai web.

Khởi động backend sau khi PostgreSQL sẵn sàng.

```sh
./gradlew bootRun
```

Ở terminal thứ hai, dùng cấu hình Flutter chỉ chứa khóa Goong như [hướng dẫn ứng dụng](../mobile/README.md).

```sh
cd mobile
flutter pub get
flutter run -d chrome --web-port=5173 --dart-define-from-file=.env.local.json \
  --dart-define=BRAG_API_URL=http://localhost:8080 \
  --dart-define=BRAG_CARPOOL_API_URL=http://localhost:8080
```

Đăng nhập bằng tài khoản trên backend thật. Bản mock và bản dùng chung qua `tool/preview_api.dart` không cấp JWT của Spring. Các màn hình xe ghép dùng phiên đăng nhập xe ghép riêng. Trên thiết bị, thay localhost bằng địa chỉ backend có thể truy cập được.

## Sử dụng

Bấm nút đèn giao thông ở góc dưới trái bản đồ. Tính năng mặc định tắt. Phóng tới mức 12 trở lên. Chạm đường có màu để xem tên, tốc độ hiện tại, tốc độ khi đường thoáng và tình trạng giao thông. Chạm thanh màu để đọc chú giải, thời gian nguồn nếu có và bấm **Cập nhật ngay**. Giờ cập nhật là giờ nhận kết quả trên thiết bị. Vào chi tiết xe ghép, mở bản đồ toàn màn hình để dùng nút giao thông.

| Mức ùn tắc | Màu |
| --- | --- |
| 0 đến dưới 3 | Xanh lá `#22C55E` |
| 3 đến dưới 6 | Vàng `#FACC15` |
| 6 đến dưới 8 | Cam `#F97316` |
| 8 đến dưới 10 | Đỏ `#EF4444` |
| 10 | Đỏ sẫm `#991B1B` |
| HERE xác nhận đường đóng | Tím `#7C3AED`, ưu tiên hơn mức ùn tắc |
| Có dữ liệu tốc độ nhưng thiếu mức ùn tắc hợp lệ | Xám `#94A3B8` |

Đoạn không có dữ liệu không được tô xanh. Đoạn đảo chiều đang bị chặn, hình học lỗi và đoạn hoàn toàn thiếu số liệu được bỏ qua. Lớp này chỉ phục vụ hiển thị. Tính giá, chọn tuyến, ETA và điều phối vẫn sử dụng logic Goong hiện có.

## Giao thông trên từng tuyến ở màn hình Chọn loại xe

Khi bật giao thông, chỉ đường đi đang chọn được tô màu, có viền đậm và mũi tên. Tuyến thay thế giữ nét xám mảnh. Đường xung quanh giữ màu nền bản đồ. Khi đổi tuyến, màu giao thông chuyển sang đường mới. Khi dẫn đường, app chỉ tô đoạn còn lại của hành trình. Khi tắt giao thông, các tuyến trở lại màu ban đầu. Nhãn hiển thị mức nặng nhất quan sát được và tổng chiều dài ước tính ở mức đó. Đoạn xám có viền đậm trên tuyến đang chọn chưa có dữ liệu, kể cả phần ngoài vùng xem. Bấm vào tên để chọn tuyến hoặc bấm mũi tên để xem chi tiết mà không đổi tuyến. Chi tiết cho biết độ phủ theo chiều dài, tên đường và tốc độ nếu có. Thời điểm hiển thị ưu tiên giờ nguồn HERE, sau đó là giờ thiết bị nhận dữ liệu.

Ứng dụng dùng chung dữ liệu của vùng bản đồ đang xem để so sánh các tuyến. Không gọi riêng HERE cho từng tuyến. Chỉ mục trong bộ nhớ được bỏ khi thay vùng dữ liệu, đổi kiểu bản đồ, gặp lỗi, tắt lớp giao thông hoặc đóng màn hình. Mỗi mẫu cách nhau khoảng 10 m trên đường đi Goong được đối chiếu với đoạn HERE gần nhất, cùng chiều, lệch dưới khoảng 33 độ và cách dưới 12 m. Các đoạn trùng nhau chỉ được tính một lần tại mỗi mẫu. Kết quả có thể sai trên đường song hành, cầu vượt hoặc nơi hai bản đồ mô tả đường khác nhau. Không suy ra thời gian chậm trễ hay tự thay đổi tuyến, giá hoặc giờ đến.

## Triển khai và hạn mức

Flutter gửi JWT và tham số `bbox` theo thứ tự tây, nam, đông, bắc đến `GET /api/v1/traffic/flow`. Spring kiểm tra bốn tọa độ, mỗi cạnh tối đa 0,35 độ và tích hai cạnh tối đa 0,05 độ vuông. Chỉ máy chủ gọi [HERE Traffic API v7](https://docs.here.com/traffic-api/docs/send-request-readme) với `locationReferencing=shape`. Giới hạn kết nối 3 giây và yêu cầu 7 giây. Lỗi quyền của HERE được trả dưới dạng 502 kèm mã riêng để không đăng xuất người dùng BRAG. Các lỗi xác thực và phân quyền dừng truy vấn tự động.

Mỗi link hợp lệ trở thành một LineString GeoJSON theo thứ tự kinh độ, vĩ độ. Tốc độ được nhân 3,6. Máy chủ chỉ chuyển tiếp thuộc tính cần dùng. Phản hồi đặt `Cache-Control: no-store`. Ứng dụng chỉ đưa hình học của tuyến đang đi vào nguồn MapLibre `here-traffic-source` và cập nhật cùng lớp `here-traffic-layer` trong mỗi kiểu bản đồ.

- Khi chưa có đường đi, khi tắt lớp giao thông hoặc khi zoom dưới 12, ứng dụng không gửi yêu cầu mới. Mỗi lần bật đủ điều kiện, đổi kiểu bản đồ đang bật, cập nhật thủ công hoặc đổi vùng xem đáng kể sau 800 ms đứng yên thường phát sinh 1 yêu cầu. Thay đổi dưới 8% theo các cạnh so với vùng đã yêu cầu được bỏ qua. Việc hủy trên máy khách có thể diễn ra sau khi HERE đã nhận và tính phí yêu cầu.
- Ví dụ bật một lần, kéo sang 5 vùng khác nhau rồi cập nhật thủ công một lần tương đương khoảng 7 yêu cầu. Không dùng số này để suy ra giá tiền hoặc số giao dịch tính phí.
- Mặc định `TRAFFIC_AUTO_REFRESH=false`, `TRAFFIC_REFRESH_SECONDS=300`. Sau khi xác nhận giá và hạn mức, có thể thêm `--dart-define=TRAFFIC_AUTO_REFRESH=true` và `--dart-define=TRAFFIC_REFRESH_SECONDS=300` khi build Flutter. Chu kỳ dưới 60 giây bị vô hiệu hóa. Năm phút tương đương khoảng 12 lần cập nhật mỗi giờ đứng yên khi mở bản đồ, ngoài lần bật đầu tiên.
- Cửa sổ trượt 60 giây cho tối đa 12 truy vấn mỗi tài khoản và 90 truy vấn trên mỗi tiến trình Spring. Chạy nhiều bản sao cần giới hạn chung tại gateway hoặc hệ thống phân tán. Đặt cảnh báo ngân sách và hạn mức ở tài khoản HERE.
- Trước khi phát hành, đối chiếu hợp đồng, quyền dùng Traffic Flow tại Việt Nam, quyền hiển thị trên Goong, cách ghi công HERE và nhà cung cấp bên thứ ba, logo, điều kiện lưu trữ và yêu cầu thông báo cho người dùng. Kiểm tra cả điều khoản Goong. Dòng © HERE trong giao diện cần được đối chiếu với giấy phép cụ thể. Xem [điều khoản nền tảng HERE](https://legal.here.com/us-en/terms/here-platform-terms) và [tài liệu Flow](https://docs.here.com/traffic-api/docs/flow). Chưa bật bộ nhớ đệm cho dữ liệu giao thông.

## Kiểm thử không gọi HERE

```sh
./gradlew test build
cd mobile
flutter analyze --no-fatal-infos
flutter test
flutter build web --dart-define-from-file=.env.local.json \
  --dart-define=BRAG_API_URL=http://localhost:8080 \
  --dart-define=BRAG_CARPOOL_API_URL=http://localhost:8080
```

Khi kiểm tra trình duyệt, dùng mock chặn API để tránh truy vấn thật. Kiểm tra bản build và Network không có khóa HERE. Chỉ yêu cầu đến BRAG có đường dẫn giao thông và chỉ có `bbox` trong query. Kiểm tra bật tắt nhiều lần, đổi kiểu, di chuyển, thu phóng, chuyển ứng dụng sang nền, mất mạng và quay lại.

## Thử trực tiếp tùy chọn, có thể phát sinh phí

Chỉ chạy khi đã kiểm tra gói dịch vụ. Máy chủ cần khóa hợp lệ. Cấp JWT đăng nhập BRAG qua biến `BRAG_TOKEN` trong terminal. Lệnh dưới đây kiểm tra khu vực Đại học Bách khoa Hà Nội qua backend và chỉ in số đoạn đường cùng thời điểm nguồn.

```sh
curl --fail --silent --show-error \
  -H "Authorization: Bearer ${BRAG_TOKEN:?Thiếu JWT BRAG}" \
  'http://localhost:8080/api/v1/traffic/flow?bbox=105.830,20.995,105.855,21.018' \
  | python3 -c "import json,sys; d=json.load(sys.stdin); print(len(d['features']), d.get('sourceUpdated'))"
```
