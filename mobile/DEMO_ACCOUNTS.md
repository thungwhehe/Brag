# Tài khoản dùng thử Brag

Bản Flutter hiện chạy `MockBragRepository`. Mở http://localhost:5173 và đăng nhập bằng các tài khoản có sẵn:

| Vai trò | Họ tên | Email | Mật khẩu |
| --- | --- | --- | --- |
| Hành khách | Trần Thu Hà | ha@brag.demo | Brag@123 |
| Tài xế | Nguyễn Minh Tuấn | tuan@brag.demo | Brag@123 |
| Quản trị viên | Sơn · Quản trị viên | admin@brag.demo | Brag@123 |

Tài xế Tuấn đã được duyệt và đang bật sẵn sàng nhận chuyến.

## Tài khoản cho tình huống bổ sung

| Tình huống | Email | Mật khẩu |
| --- | --- | --- |
| Tài xế chưa được duyệt | nam@brag.demo | Brag@123 |
| Tài xế bị khóa | long@brag.demo | Brag@123 |

## Cách thử

- Hành khách: chọn điểm đón/đến, xem cước, đặt hoặc hủy chuyến.
- Tài xế: xem lời mời, nhận chuyến và cập nhật tiến trình chuyến đi.
- Quản trị viên: quản lý tài khoản, duyệt tài xế và theo dõi chuyến đi.

Để đổi vai trò, đăng xuất rồi đăng nhập bằng tài khoản tương ứng. Dữ liệu mock nằm trong bộ nhớ của từng phiên app; mở tab khác không đồng bộ chuyến. Khi thử một chuyến qua hai vai trò, đổi tài khoản trong cùng tab và không tải lại trang. Lời mời tài xế có thời hạn 15 giây nên cần chuyển tài khoản nhanh.

Nguồn tài khoản: `lib/core/data/mock_brag_repository.dart`. Đây là tài khoản demo, không phải tài khoản Goong hay dữ liệu tài khoản backend.
