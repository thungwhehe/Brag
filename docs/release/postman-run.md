# Kết quả Postman trên Spring Boot và PostgreSQL 16

Newman 6.2.3. 53/53 request đạt, 82 assertion, 0 lỗi.

Chạy một vòng với seed mới. HTTP 4xx ở ca âm là kết quả mong đợi. Thư mục 09 dành cho V3 và không gửi request.

| Mã | Thao tác | HTTP | Assertion | Kết quả |
|---|---|---:|---:|---|
| PM-01-01 | Đăng ký hành khách | 201 | 1 | Đạt |
| PM-01-02 | Đăng ký trùng email → 409 | 409 | 2 | Đạt |
| PM-01-03 | Đăng nhập sai mật khẩu → 401 | 401 | 2 | Đạt |
| PM-01-04 | Đăng nhập Admin | 200 | 1 | Đạt |
| PM-01-05 | Đăng nhập Hành khách | 200 | 1 | Đạt |
| PM-01-06 | Đăng nhập Tài xế | 200 | 1 | Đạt |
| PM-01-07 | Thông tin tài khoản hiện tại | 200 | 1 | Đạt |
| PM-01-08 | Hành khách gọi API Admin → 403 | 403 | 2 | Đạt |
| PM-02-01 | Bật Sẵn sàng | 200 | 1 | Đạt |
| PM-02-02 | Cập nhật vị trí | 204 | 1 | Đạt |
| PM-03-01 | Ước tính quãng đường và cước | 200 | 2 | Đạt |
| PM-03-02 | Tạo chuyến (tìm xe) | 201 | 2 | Đạt |
| PM-03-03 | Tạo chuyến lần 2 → 409 | 409 | 2 | Đạt |
| PM-03-04 | Chi tiết chuyến | 200 | 1 | Đạt |
| PM-03-05 | Chuyến đang hoạt động của tôi | 200 | 1 | Đạt |
| PM-03-06 | Lịch sử chuyến của tôi | 200 | 1 | Đạt |
| PM-03-07 | Giao thông ngoài vùng cho phép → 400 | 400 | 2 | Đạt |
| PM-04-01 | Lời mời đang chờ của tôi | 200 | 2 | Đạt |
| PM-04-02 | Nhận cuốc | 200 | 2 | Đạt |
| PM-04-03 | Từ chối sau khi nhận → 409 | 409 | 2 | Đạt |
| PM-05-01 | Vị trí tài xế của chuyến | 200 | 1 | Đạt |
| PM-05-02 | Tài xế: đã tới điểm đón | 200 | 2 | Đạt |
| PM-05-03 | Tài xế: đã đón khách | 200 | 2 | Đạt |
| PM-05-04 | Tài xế: hoàn thành | 200 | 2 | Đạt |
| PM-05-05 | Tạo chuyến khác để thử từ chối và hủy | 201 | 2 | Đạt |
| PM-05-06 | Từ chối lời mời mới | 204 | 1 | Đạt |
| PM-05-07 | Hủy chuyến (hành khách) | 200 | 2 | Đạt |
| PM-06-01 | Tạo tài khoản tài xế | 201 | 1 | Đạt |
| PM-06-02 | Danh sách tài xế chờ duyệt | 200 | 1 | Đạt |
| PM-06-03 | Duyệt tài xế | 200 | 1 | Đạt |
| PM-06-04 | Khóa tài khoản | 200 | 1 | Đạt |
| PM-06-05 | Mở khóa tài khoản | 200 | 1 | Đạt |
| PM-06-06 | Admin tự khóa mình | 403 | 2 | Đạt |
| PM-06-07 | Lịch sử chuyến | 200 | 1 | Đạt |
| PM-06-08 | Chi tiết chuyến (kèm các lần mời) | 200 | 1 | Đạt |
| PM-07-01 | Tài xế: đăng chuyến ghép | 201 | 1 | Đạt |
| PM-07-02 | Hành khách: tìm chuyến ghép đang mở | 200 | 2 | Đạt |
| PM-07-03 | Chi tiết chuyến ghép | 200 | 1 | Đạt |
| PM-07-04 | Hành khách: đặt chỗ | 201 | 2 | Đạt |
| PM-07-05 | Đặt quá số chỗ còn lại → 409 | 409 | 2 | Đạt |
| PM-07-06 | Hành khách: đặt chỗ của tôi | 200 | 3 | Đạt |
| PM-07-07 | Tài xế: chuyến ghép của tôi | 200 | 3 | Đạt |
| PM-07-08 | Tài xế: danh sách khách và điểm đón | 200 | 3 | Đạt |
| PM-07-09 | Tài xế: bắt đầu chuyến | 200 | 2 | Đạt |
| PM-07-10 | Đặt khi chuyến đã bắt đầu → 409 | 409 | 2 | Đạt |
| PM-07-11 | Tài xế: đánh dấu đã đón khách | 200 | 2 | Đạt |
| PM-07-12 | Tài xế: hoàn thành chuyến ghép | 200 | 2 | Đạt |
| PM-08-01 | Đăng ký token FCM | 204 | 1 | Đạt |
| PM-08-02 | Danh sách thông báo | 200 | 1 | Đạt |
| PM-08-03 | Số thông báo chưa đọc | 200 | 1 | Đạt |
| PM-08-04 | Đánh dấu một thông báo đã đọc | 200 | 1 | Đạt |
| PM-08-05 | Đánh dấu tất cả đã đọc | 200 | 1 | Đạt |
| PM-08-06 | Xóa token FCM khi đăng xuất | 204 | 1 | Đạt |
