# BRAG UI refresh

## 1. Hướng thiết kế

BRAG là ứng dụng đặt xe với ba vai trò: hành khách, tài xế và quản trị viên.
Ưu tiên thao tác đặt xe, đọc trạng thái chuyến và quản lý tài khoản nhanh.
Chọn phong cách nền sáng trung tính, chữ màu than, xanh emerald làm điểm nhấn.
Giữ font Be Vietnam Pro đã có để hiển thị tiếng Việt đồng bộ.

Ba tham chiếu component từ registry chính thức @shadcn đã kiểm tra qua MCP:

- [Button](https://ui.shadcn.com/docs/components/button): phân cấp primary, outline và hành động phụ.
- [Input](https://ui.shadcn.com/docs/components/input): đường viền mảnh, nền sáng, trạng thái focus rõ.
- [Tabs](https://ui.shadcn.com/docs/components/tabs), ví dụ tabs-demo new-york-v4: nhóm thao tác có trạng thái được chọn rõ, nhịp khoảng cách và tiêu đề gọn.

Dự án sử dụng Flutter. Đây là hệ widget Flutter lấy cảm hứng từ các tham chiếu trên,
không cài component React hoặc bổ sung thư viện Flutter bên thứ ba mang tên shadcn.

## 2. Quy chuẩn

| Thuộc tính | Giá trị |
| --- | --- |
| Nền | #FAFAFA |
| Surface | #FFFFFF |
| Chữ chính | #18181B |
| Chữ phụ | #61616B |
| Viền | #E4E4E7 |
| Hành động chính / chọn điểm | #087F5B |
| Lỗi / thao tác nguy hiểm | #B42318 |
| Bo góc | 8px ở input, button, surface; 12px ở dialog; 6px ở badge |
| Khoảng cách | Chủ yếu 4 / 8 / 12 / 16 / 24 / 32 |
| Cỡ chữ | 12 phụ, 14 nội dung, 16 nội dung lớn, 18/22 tiêu đề, 30 điểm nhấn |
| Mục tiêu chạm | Button tối thiểu 48px; trường địa điểm tự giãn theo chữ |

Không thêm gradient, đổ bóng trang trí, icon tiêu đề hoặc các khối thống kê không có nhiệm vụ.
Giá cước dùng chữ đậm màu than; màu xanh dành cho thao tác hoặc trạng thái có ý nghĩa.

## 3. Component dùng chung

`theme.dart` thống nhất input, button, card, dialog, switch và navigation.
`widgets.dart` cung cấp Surface, ActionButton, StatusBadge, RoutePointButton và MapPanel.
Badge vai trò/trạng thái tài khoản bình thường có biến thể neutral.
ActionButton khóa trong lúc đang xử lý, hiển thị spinner tương phản với nền và mở lại khi lỗi.
Thông báo lỗi tiếp tục dùng AppFailure và SnackBar hiện có.

## 4. Màn hình mẫu và áp dụng

Màn hình mẫu: PassengerHome.

- Chọn trực tiếp trường điểm đón hoặc điểm đến để xác định điểm đang sửa trên bản đồ.
- Viền, màu nền và semantic selected cùng biểu diễn lựa chọn.
- Đổi chiều hai điểm bằng nút có tooltip.
- Nút xem cước / tiếp tục chuyến cố định dưới vùng nhập, không cần tìm khi cuộn.
- Chỉ dẫn thay đổi theo điểm đang chọn; GPS vẫn cập nhật điểm đón.
- Desktop: panel rộng 400px bên trái, bản đồ chiếm phần còn lại.
- Mobile: bản đồ phía trên, panel cuộn, CTA cố định phía dưới.

Áp dụng quy chuẩn component lên toàn bộ 14 màn hình hiện có.
Đăng nhập/đăng ký dùng bố cục login-03/signup-03: nền xám nhạt #F4F4F5, logo phía trên,
card trắng căn giữa và nút chính màu than. Nhãn nằm trên ô nhập, không có placeholder.
Signup giữ họ tên, email, số điện thoại; bổ sung xác nhận mật khẩu phải khớp.
Các trường xếp một cột để dễ nhập trên điện thoại; giữ validation và luồng xác thực hiện có.
Quản lý tài khoản dùng một danh sách có đường phân cách, avatar trung tính và badge ít màu hơn.
Các card hành trình vẫn giữ khi thực sự nhóm thông tin một chuyến.
Các luồng xác nhận, theo dõi, tài xế và lịch sử dùng theme và MapPanel chung.
Không thay backend, hợp đồng dữ liệu, điều kiện nhận/hủy chuyến hay quyền vai trò.

## 5. Rà soát và kiểm chứng

Đã kiểm tra shadcn MCP: registry @shadcn, button/input/tabs và tabs-demo.
Checklist shadcn được áp dụng tương ứng Flutter: import, dependency, analyzer và kiểm thử UI.

Chạy tại `brag/mobile`:

```sh
flutter analyze
flutter test --dart-define=CAPTURE_UI=true --dart-define=CAPTURE_DIR=../../design/redesign/previews
```

Ảnh chụp cả 14 màn hình ở 390px; màn hình đặt xe và tài khoản có thêm ảnh desktop 1280px
và ảnh 360px phóng chữ 160%. CAPTURE_DIR cho phép giữ nguyên các ảnh Stitch gốc.

Kiểm thử bổ sung xác nhận chọn/đổi điểm được truyền sang màn hình xác nhận ở
360/768/1280px và chữ 160%; CTA luôn nằm trong viewport; thao tác đang chờ bị khóa,
lỗi được hiển thị và nút có thể dùng lại.
Bộ kiểm thử sẵn có tiếp tục xác nhận luồng đặt → nhận → đến → đón → hoàn thành,
phân quyền, hết hạn lời mời và responsive. `signup_test.dart` kiểm tra mật khẩu xác nhận
không khớp và đăng ký thành công ở 360px với chữ phóng 160%.

Ảnh từ widget test tắt tải nền bản đồ để ổn định kết quả; ô bản đồ trong ảnh là placeholder
của harness, không phải thiết kế mới của nền bản đồ và không xác nhận Google Maps trực tuyến.
Chưa kiểm tra trực tiếp trên thiết bị Android/iOS hoặc bản đồ trực tuyến trong trình duyệt.
