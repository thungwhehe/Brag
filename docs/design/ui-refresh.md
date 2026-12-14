# BRAG UI refresh

## 1. Hướng thiết kế

BRAG là ứng dụng đặt xe với ba vai trò: hành khách, tài xế và quản trị viên.
Ưu tiên thao tác đặt xe, đọc trạng thái chuyến và quản lý tài khoản nhanh.

Bản v2 bỏ những chi tiết khiến giao diện trông như sinh tự động: bảng màu xám zinc
mặc định, card lồng card, nền gradient, hình minh họa trang trí, avatar chữ tắt và
badge nền màu ở mọi nơi. Tham chiếu là cách các ứng dụng gọi xe thật trình bày:
nền trắng, danh sách có đường kẻ, chữ đen là chính, màu thương hiệu chỉ để chỉ
thao tác cần làm. Giữ font Be Vietnam Pro để hiển thị tiếng Việt đồng bộ.

## 2. Quy chuẩn

| Thuộc tính | Giá trị |
| --- | --- |
| Nền màn hình, surface | #FFFFFF |
| Dải ngăn nhóm, ghi chú, nút bị khóa | #F2F3F5 |
| Chữ chính, giá tiền | #121417 |
| Chữ phụ | #5D636E |
| Đường kẻ, viền ô nhập | #E4E6EA |
| Màu nhấn (nút chính, tab đang chọn, điểm đón) | #0F6B3E |
| Hàng đang chọn, thông báo chưa đọc, thẻ tài xế | #E8F5EF |
| Lỗi / thao tác nguy hiểm | #B42318 |
| Cần chú ý (chờ duyệt) | #9A4A06 |
| Bo góc | 10 nút và ô nhập; 12 khối như hộp lộ trình; 16 sheet và dialog |
| Cỡ chữ | 12 / 13 / 14 / 15 / 17 / 20 / 26 |
| Số | Giờ, giá và khoảng cách dùng số canh đều (tabular) |
| Mục tiêu chạm | Nút chính cao 52px; nút phụ tối thiểu 44px |

Không dùng gradient, đổ bóng trang trí hoặc hình minh họa không có nhiệm vụ.
Giá tiền luôn màu đen; màu nhấn chỉ dành cho thao tác hoặc lựa chọn.
Mỗi màn chỉ có một nút chính; thao tác phụ dùng nút viền hoặc nút chữ.
Trạng thái bình thường không cần badge; badge (chấm màu và chữ) chỉ để báo điều cần chú ý.

## 3. Component dùng chung

`theme.dart` thống nhất màu, cỡ chữ, ô nhập viền mảnh, nút, dialog, sheet, snackbar,
switch và thanh điều hướng.

`widgets.dart` cung cấp:

- `RouteBox`: điểm đón trên điểm đến trong một khối, nối bằng đường dọc, có chỗ cho nút đổi chiều.
- `RoutePointButton`, `RouteSummary`, `RouteDot`: điểm đón là chấm tròn màu nhấn, điểm đến là ô vuông đen, giống trên bản đồ.
- `LicensePlate`: biển số vẽ như biển thật để khách nhận xe.
- `SeatMeter`: số chỗ trống dạng ô ghế.
- `PersonAvatar`: avatar trung tính thay cho chữ tắt.
- `StatusBadge`: chấm màu và chữ, không nền.
- `Notice`: thông báo lỗi hoặc ghi chú trong trang.
- `SectionTitle`, `Surface`, `FareCard`, `ActionButton`, `MapScreen`, `MapPanel`.

`ActionButton` khóa trong lúc đang xử lý, hiển thị spinner và mở lại khi lỗi.
Thông báo lỗi tiếp tục dùng AppFailure và SnackBar hiện có.

## 4. Áp dụng theo màn

- Đăng nhập / đăng ký: giữ nguyên bản trước (hero bản đồ động, ô nhập nền xám có icon,
  nút cao 54px). Màn này có theme riêng trong `auth_screen.dart` nên không đổi theo theme v2.
- Đặt xe: "Đặt xe" và "Đi xe ghép" là hai tab gạch chân. Bước chọn xe dùng `RouteBox`
  có nút đổi chiều; loại xe là các hàng, hàng đang chọn tô nhạt và viền màu nhấn.
- Theo dõi chuyến: thẻ tài xế nền xanh nhạt #E8F5EF như bản trước, với biển số, xe, tên
  và nút Gọi / Nhắn tin nền trắng.
- Tài xế: lời mời chuyến hiện giá lớn, khoảng cách đón và độ dài chuyến trong một khối.
  Nút gọi hành khách là nút viền; nút hành động ở đáy là nút chính duy nhất.
- Xe ghép: danh sách chuyến dạng hàng (giờ, lộ trình, giá, biển số, ô ghế);
  trang chuyến có lộ trình kèm giờ, bộ chọn số chỗ − / +, hàng chọn điểm đón và
  thanh tổng tiền cố định ở đáy. Tài xế thấy hành khách đánh số theo thứ tự đón,
  không còn tọa độ thô. Kéo xuống để làm mới thay cho nút "Làm mới trạng thái".
- Quản trị: danh sách tài khoản và chuyến đi dạng hàng có đường kẻ; chỉ hiện badge
  cho tài khoản bị khóa hoặc chờ duyệt.
- Thông báo: hàng có đường kẻ, chưa đọc tô nhạt và có chấm.

Không thay backend, hợp đồng dữ liệu, điều kiện nhận/hủy chuyến hay quyền vai trò.

## 5. Rà soát và kiểm chứng

Chạy tại `mobile`:

```sh
flutter analyze
flutter test
flutter test test/ui_test.dart --dart-define=CAPTURE_UI=true --dart-define=CAPTURE_DIR=../../design/redesign/previews
```

Ảnh chụp cả 14 màn ở 390px; màn đặt xe và tài khoản có thêm ảnh desktop 1280px
và ảnh 360px phóng chữ 160%. `test/carpool_ui_test.dart` ghi ảnh các màn xe ghép
vào `build/tv4-screens`.

Ảnh từ widget test tắt tải nền bản đồ và tắt bóng đổ để ổn định kết quả: ô bản đồ là
placeholder của harness, và viền xám dày quanh nút nổi, mép sheet là bóng đổ được vẽ
đặc trong môi trường test, không phải thiết kế.
Chưa kiểm tra trực tiếp trên thiết bị Android/iOS hoặc bản đồ trực tuyến trong trình duyệt.
