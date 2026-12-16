# Defense Q&A – TV3

TV3 owns **Ride/Pricing** and **Location/WebSocket**, and co-reviews **Dispatch**.

## A. Ride and pricing

**1. Vì sao dùng Haversine?**
Đơn giản, không cần dịch vụ ngoài, đủ chính xác cho khoảng cách chim bay của bản
demo. Kết quả làm tròn 2 chữ số để khớp `NUMERIC(6,2)` và response Postman.

**2. Cước được làm tròn thế nào?**
`ceil((baseFare + km × perKmRate) × surge / 1000) × 1000`. Ví dụ 37.290đ thành
38.000đ; 48.477đ thành 49.000đ. Code ở `FareCalculator`.

**3. Công thức surge?**
`r = demand / supply`; `r ≤ 1` thì 1.0; `r > 1` thì
`min(2.0, round(1 + 0.5 × (r − 1), 1))`; supply = 0 và demand > 0 thì 2.0.

**4. Demand và supply lấy từ đâu?**
Demand = số chuyến `SEARCHING` + `DISPATCHING`. Supply = tài xế `is_online`,
`is_approved`, `current_ride_id IS NULL` và tài khoản đang hoạt động.

**5. Vì sao chốt surge lúc tạo chuyến?**
Giá không đổi khi khách chờ lâu, tránh tranh cãi và khớp UC-11. Estimate chỉ
trả giá tham khảo; create mới ghi `rides.surge_multiplier` và `fare`.

**6. FR-29 được chặn mấy lớp?**
Hai lớp: Service kiểm tra `existsByPassengerIdAndStatusIn` trước khi tạo; unique
partial index `ux_rides_active_passenger` là lớp cuối. Nếu hai request đồng thời
lọt qua, Service bắt `DataIntegrityViolationException` và trả 409.

**7. Hủy chuyến khóa gì và vì sao?**
`PESSIMISTIC_WRITE` trên dòng `rides` để hai request hủy không chen nhau, và để
trạng thái đọc được luôn nhất quán trước khi chuyển qua `RideStateMachine`.

**8. Tài xế được giải phóng khi nào?**
Khi hủy chuyến `ACCEPTED` hoặc khi tài xế `COMPLETE`: service khóa
`driver_profiles` và đặt `current_ride_id = NULL`.

**9. Lịch sử chuyến phân trang thế nào?**
`GET /rides/history?page&size`, sắp xếp `created_at DESC`, `size` kẹp 1..100,
`page` âm thành 0. Driver profile của cả trang được nạp một lần bằng
`findAllById`.

**10. Vì sao dùng `PageResponse`?**
Cùng format `{content, page, size, totalElements, totalPages}` với Admin và
Carpool, Flutter chỉ cần một kiểu parse.

**11. Ai điều khiển trạng thái chuyến?**
`RideStateMachine` của TV2. TV3 chỉ gọi `next(status, action)`, không tự viết
lại bảng chuyển trạng thái.

**12. Khi nào trả 409 `INVALID_STATE_TRANSITION`?**
Khi state machine từ chối, ví dụ `START` lúc `ACCEPTED`, hủy lúc `COMPLETED`,
hoặc gọi driver-location khi chuyến đã kết thúc.

## B. Location and WebSocket

**13. NFR-08 giới hạn thế nào?**
Mỗi tài xế 30 request/phút cho `PUT /drivers/me/location`. Request thứ 31 nhận
429 `RATE_LIMITED` kèm `Retry-After: 2` trước khi vào controller.

**14. Vì sao Bucket4j và refill greedy?**
Bucket4j có sẵn thuật toán token bucket, dễ test. Greedy 30 token/phút tương
đương 1 token mỗi 2 giây, không dồn token như interval refill.

**15. Vì sao dùng servlet filter thay vì HandlerInterceptor?**
Filter chạy sau Spring Security nên đọc được `AuthUser`; đăng ký bằng
`FilterRegistrationBean` nên không bị `@WebMvcTest` quét vào mọi slice.

**16. Chạy nhiều instance thì rate limit có đúng?**
Không. Bucket đang nằm trong bộ nhớ từng instance. Version 1 chạy một instance;
nếu scale ngang phải chuyển bucket sang Redis (Bucket4j có hỗ trợ).

**17. `stale` trong driver-location nghĩa là gì?**
`true` khi `location_updated_at` null hoặc cũ hơn 30 giây, đúng mô tả Postman.
Flutter hiện cảnh báo mất tín hiệu khi `stale = true`.

**18. STOMP xác thực thế nào?**
`ChannelInterceptor` đọc header `Authorization: Bearer` ở frame CONNECT, gọi
`JwtService.parse`. Token rỗng/sai thì CONNECT bị từ chối.

**19. Token hợp lệ nhưng tài khoản bị khóa?**
Interceptor nạp user từ DB, kiểm tra `is_active` và lấy role mới nhất, giống
`JwtAuthFilter`. Không tin claim role trong token.

**20. Principal của STOMP là gì?**
`AuthUser`, `getName()` trả userId dạng chuỗi, nên
`convertAndSendToUser(userId, "/queue/ride-offers", ...)` định tuyến đúng phiên.

**21. Các kênh STOMP nào đã làm?**
Version 1: `/user/queue/ride-offers`, `/user/queue/ride-updates`,
`/user/queue/notifications`, `/user/queue/errors`. Kênh
`/topic/rides.{id}.location` để version 3.

**22. Vì sao không dùng SockJS?**
Hợp đồng chốt WebSocket thuần, Flutter dùng `stomp_dart_client`, heartbeat
10 giây hai chiều. Broker in-memory với tiền tố `/topic` và `/queue`.

**23. SUBSCRIBE vào chuyến của người khác bị chặn chưa?**
Đây là kiểm tra ở frame SUBSCRIBE cho kênh location (version 3). Hợp đồng đã
mô tả cách trả `ERROR/FORBIDDEN`; version 1 dùng REST polling nên chưa cần.

## C. Dispatch (service TV3 co-reviews)

**24. Cascade Dispatch chạy thế nào?**
Lấy tài xế online trong bán kính hiện tại, tính điểm, mời người điểm thấp nhất
qua `/user/queue/ride-offers`, hẹn giờ 15 giây. Hết giờ hoặc bị từ chối thì
mời ứng viên kế tiếp.

**25. Điểm ứng viên tính ra sao?**
`score = distanceKm + 2 × rejectionRate7d`. Điểm thấp hơn được mời trước; hòa
thì so `driverId` để kết quả ổn định.

**26. Mở rộng bán kính khi nào?**
Khi hết ứng viên ở bán kính hiện tại: 3 → 5 → 7 km. Hết 7 km thì dừng và
chuyển chuyến sang `CANCELLED` (NO_DRIVER).

**27. Vì sao test 15 giây không chờ thật?**
Tiêm `Clock` và cấu hình thời hạn; test chỉnh đồng hồ hoặc đặt thời hạn ngắn.
Test nhanh và không flaky.

**28. Hai tài xế bấm nhận cùng lúc thì sao?**
`PESSIMISTIC_WRITE` trên `rides`, state machine chỉ cho một chuyển
`DISPATCHING → ACCEPTED`; unique index `ux_attempt_pending_driver` là lớp cuối.
Kết quả: đúng 1 thành công, còn lại 409 `OFFER_NOT_ACTIVE`.

**29. State machine có những trạng thái nào?**
`SEARCHING → DISPATCHING → ACCEPTED → ARRIVED → IN_PROGRESS → COMPLETED`, nhánh
`CANCELLED`. Hành động hợp lệ nằm trong `RideAction`.

**30. Test đồng thời làm sao thật sự đồng thời?**
`CountDownLatch` giữ các luồng rồi thả cùng lúc, lặp bằng `@RepeatedTest` để
lỗi tranh chấp hiếm gặp vẫn lộ ra.

## D. Testing and architecture

**31. Vì sao integration test dùng PostgreSQL thật?**
H2 xử lý khóa và isolation khác PostgreSQL; test khóa bi quan trên H2 có thể
đạt nhưng sai trên máy thật. Nhóm dùng Testcontainers PostgreSQL 16.

**32. k6 cho kết quả gì?**
20 VUs, 2 phút, p95 15.91 ms, 0% lỗi, max 162 ms trên estimate. Đây là baseline
sức khỏe endpoint, không phải capacity test.

**33. Vì sao Flyway?**
Schema có version, chạy tự động khi khởi động, `ddl-auto=validate` nên Hibernate
không tự sửa bảng. Mỗi thay đổi là một file migration mới.

**34. Vì sao chia package theo service?**
Mỗi người sở hữu trọn controller/service/repository/test, ít xung đột và review
đúng người. Thay đổi ngoài package phải qua MR của chủ package.

**35. Điểm yếu và nếu làm lại?**
Surge đang là global thay vì theo khu vực; rate limit in-memory; k6 chưa phải
constant-arrival. Nếu làm lại sẽ tách surge theo vùng, đưa bucket sang Redis và
đo capacity thật.
