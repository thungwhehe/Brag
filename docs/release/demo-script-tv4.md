# Demo xe ghép và câu hỏi bảo vệ của TV4

Mục tiêu trong ba phút là cho thấy một chuyến có giới hạn ghế, cách ứng dụng phản hồi khi hai khách cùng muốn đặt và cách chủ chuyến xác nhận đón khách.

## Chuẩn bị

- Dùng [backend và seed demo](../install.md) mới. Không nạp lại seed vào CSDL dùng chung khi nhóm đang demo. Nếu đã chạy Newman, chọn đúng chuyến **#2**, tránh nhầm với chuyến do bài kiểm tra tạo thêm.
- Dùng hai phiên ứng dụng độc lập, A và B. Vào **Đi xe ghép**, đăng nhập ở màn hình xe ghép. Tài khoản mẫu dưới đây có đuôi `@brag.local` và mật khẩu `Brag@123`. Có thể dùng hai emulator, địa chỉ backend trên Android là `http://10.0.2.2:8080`.
- Khi thiếu key bản đồ, chạy với `--dart-define=MAP_TILES=false`. Dùng điểm đón **Cổng Bến xe Mỹ Đình**, vĩ độ `21.0285`, kinh độ `105.7786`.

## Hai khách cùng đặt, sau đó chuyển sang tài xế

| Thời gian | Thao tác | Điều cần chỉ trên màn hình |
|---|---|---|
| 0:00–0:30 | A đăng nhập khach1, B đăng nhập khach2. Cả hai mở chuyến #2 Mỹ Đình → Hải Phòng | 3/3 chỗ, 150.000 đ mỗi ghế. Cả hai chọn 2 chỗ và nhập điểm đón |
| 0:30–1:00 | A xác nhận trước, B giữ nguyên màn hình cũ rồi xác nhận | A có mã đặt 2 chỗ giá 300.000 đ. B nhận lỗi thiếu ghế, thấy còn 1 và vẫn giữ điểm đón |
| 1:00–1:30 | B đổi thành 1 chỗ, đặt thành công. Quay lại danh sách và mở **Chỗ đã đặt** | Chuyến FULL không còn trong danh sách mở. Mỗi khách thấy đúng booking của mình |
| 1:30–2:30 | A đăng xuất, đăng nhập taixe2. Trong **Chuyến tôi đăng**, mở #2, bắt đầu, xác nhận đón từng khách rồi hoàn thành | Chủ chuyến thấy 2 khách, tổng 3 ghế. Không nhận thêm đặt chỗ từ lúc bắt đầu. Thời điểm đón do server ghi |
| 2:30–3:00 | B về **Chỗ đã đặt**, làm mới và mở lại chuyến | Booking đã đón, chuyến hoàn thành. Đối chiếu mã đặt và tiền của B |

**Biến thể hết chỗ ngay khi xác nhận.** Với seed mới, để A và B cùng mở #2. A đặt cả 3 ghế trước. B gửi 1 ghế từ màn hình cũ. Ứng dụng báo chuyến đã đóng rồi về danh sách đã lọc. Nếu chỉ có một phiên, dùng taixe1 mở chuyến #3 đã FULL để chỉ rõ hai điểm đón.

**Dự phòng.** Khi chưa có hai thiết bị, chạy `flutter test tool/carpool_live_test.dart --dart-define=BRAG_CHECK_PORT=8088` từ `mobile` với backend demo ở 8088. Bài này tự tạo chuyến, dùng bốn phiên và kiểm tra cả hai mã 409. Nếu giao diện gặp lỗi, dùng Postman 01 rồi 07. Nếu backend dừng, dùng [kết quả lưu](postman-run.md) và [báo cáo](test-report-tv4.md). Hai lần chạy tự động chưa thay thế việc tập chung với nhóm.

## Câu hỏi thường gặp

**Hai khách cùng thấy còn một ghế thì ai được đặt?**

Giao dịch lấy khóa ghi dòng chuyến trước sẽ kiểm tra và đặt nếu đủ điều kiện. Giao dịch tiếp theo đọc trạng thái sau khi giao dịch trước kết thúc. Khi ghế cuối đã được đặt, trạng thái là FULL. Năm luồng tranh hai và ba ghế đều đã được kiểm tra trên PostgreSQL.

**Vì sao có hai lỗi 409 khác nhau?**

Thứ tự kiểm tra là OPEN, chưa tới giờ đi, đủ ghế rồi mới xét đặt trùng. Khi còn một ghế nhưng xin hai, API trả NOT_ENOUGH_SEATS. Khi đã FULL hoặc đã bắt đầu, API trả TRIP_NOT_OPEN. Ứng dụng không tự giảm số ghế và gửi thay khách.

**Nếu tài xế bắt đầu đúng lúc có khách đặt thì sao?**

Hai thao tác cùng khóa dòng chuyến. Đặt trước thì booking được giữ. Bắt đầu trước thì yêu cầu đặt bị từ chối. Khi hoàn thành, khách chưa lên xe giữ CONFIRMED, hệ thống không tự ghi đã đón.

**Ai được xem số điện thoại, điểm đón và ai gửi thông báo?**

Backend kiểm tra vai trò và đối chiếu người dùng từ JWT với chủ chuyến trước khi trả danh sách. Sự kiện đặt thành công được phát trong giao dịch, listener của TV1 xử lý sau commit. Thông báo trong ứng dụng hoạt động, push Android đang dùng bộ ghi log.

**Phần Flutter dùng chung với TV5 xử lý mất mạng thế nào?**

Luồng gọi xe thường dùng STOMP để nhận sự kiện, đối chiếu lại trạng thái qua REST khi kết nối lại. Xe ghép dùng REST và phiên riêng `brag_carpool_session`. Khi mất phản hồi, kiểm tra **Chỗ đã đặt** trước khi thử lại. Tài khoản mock không thay thế JWT của backend.

**Tại sao mọi test đều xanh mà vẫn còn yêu cầu chưa đạt đủ?**

Mỗi test chỉ kiểm tra điều kiện đã viết. Ví dụ bài tải hiện có đo báo giá với tối đa 20 người dùng ảo, còn NFR-07 yêu cầu tạo chuyến và cập nhật vị trí ở 200 người dùng. [Ma trận](traceability-matrix.md) tách riêng các giới hạn này.
