# Tài khoản dùng thử Brag

Bản Flutter hiện chạy `MockBragRepository`. Mở http://localhost:5173 và đăng nhập bằng các tài khoản có sẵn:

| Vai trò | Họ tên | Email | Mật khẩu |
| --- | --- | --- | --- |
| Hành khách | Trần Thu Hà | ha@brag.demo | Brag@123 |
| Tài xế ô tô 4 chỗ | Nguyễn Minh Tuấn | tuan@brag.demo | Brag@123 |
| Tài xế xe máy | Vũ Minh Khoa | khoa@brag.demo | Brag@123 |
| Tài xế ô tô 7 chỗ | Đặng Hoàng Phúc | phuc@brag.demo | Brag@123 |
| Quản trị viên | Sơn · Quản trị viên | admin@brag.demo | Brag@123 |

Ba tài xế ở bảng trên đã được duyệt và đang sẵn sàng nhận chuyến theo đúng loại xe.

## Tài khoản cho tình huống bổ sung

| Tình huống | Email | Mật khẩu |
| --- | --- | --- |
| Tài xế chưa được duyệt | nam@brag.demo | Brag@123 |
| Tài xế bị khóa | long@brag.demo | Brag@123 |

## Cách thử

- Hành khách: chọn điểm đón, điểm đến và loại phương tiện, rồi xem cước, đặt hoặc hủy chuyến.
- Tài xế: xem lời mời, nhận chuyến và cập nhật tiến trình chuyến đi.
- Quản trị viên: quản lý tài khoản, duyệt tài xế và theo dõi chuyến đi.

Bản web chạy qua `tool/serve_web.py` chia sẻ chuyến giữa hai hồ sơ trình duyệt. Hãy đăng nhập hành khách và tài xế tương ứng trước khi đặt để kịp nhận lời mời trong 15 giây. Khi chạy Flutter trực tiếp với mock, đổi vai trò trong cùng phiên app để tiếp tục chuyến.

Nguồn tài khoản: `lib/core/data/mock_brag_repository.dart`. Đây là tài khoản demo, không phải tài khoản Goong hay dữ liệu tài khoản backend.
