# Ma trận truy vết yêu cầu và kiểm thử của nhóm 16

Mỗi dòng là một ca kiểm thử đại diện. Cột đầu dùng mã trong [đề xuất dự án](https://claude.ai/artifact/GSS5fbCiB9cjVKaDirxCgt#59305354-551e). Mã PM dẫn tới [kết quả chạy Postman](postman-run.md). Các lớp Java nằm trong [src/test](../../src/test/java/com/example/Brag), các tệp Dart nằm trong [mobile/test](../../mobile/test), trừ [ca chạy với API thật](../../mobile/tool/carpool_live_test.dart).

TV4 tổng hợp và chạy hồi quy. Chủ module viết các bộ kiểm thử gốc theo [phân công](https://claude.ai/artifact/GSS5fbCiB9cjVKaDirxCgt#085ae972-206c). Cột TV ghi người phụ trách nghiệp vụ, TV5 phụ trách giao diện chung. Kết quả áp dụng cho ca đã mô tả trên môi trường trong [báo cáo](test-report-tv4.md). “Một phần” nêu rõ phần còn thiếu. “V3” là ca thiết kế trước, chưa chạy. Lọc theo ngày ở FR-22 và cập nhật GPS dưới 2 giây ở NFR-01 thuộc V3.

## Chức năng

| Mã | Ca | TV | Kỹ thuật, tiền điều kiện và thao tác | Kết quả mong đợi | Bằng chứng và kết quả thực tế |
|---|---|---|---|---|---|
| FR-01 | TC-F01 | 1,5 | Phân lớp. Đăng nhập đúng, sai mật khẩu rồi mở trang Admin bằng tài khoản khách | Cấp JWT đúng vai trò hoặc 401, chặn khách vào Admin | Đạt · PM-01-03 đến PM-01-08, `ui_test.dart` |
| FR-02 | TC-F02 | 1 | Phân lớp. Đăng ký email mới rồi gửi lại | 201 tạo hành khách, 409 EMAIL_ALREADY_EXISTS | Đạt · PM-01-01, PM-01-02, `signup_test.dart` |
| FR-03 | TC-F03 | 3,5 | Widget. Tìm địa điểm, chọn cổng đón và chọn đích | Giữ đúng điểm đã chọn và lộ trình | Đạt với dữ liệu kiểm thử · `goong_test.dart`, `map_experience_test.dart`, `journey_test.dart` |
| FR-04 | TC-F04 | 3 | Giá trị biên. Ước tính CAR_4 ở 0 km và khi có cao điểm | Cước mở cửa ở 0 km, cước và hệ số đúng trước xác nhận | Đạt · `FareCalculatorTest`, PM-03-01 |
| FR-05 | TC-F05 | 3 | REST. Khách rảnh xác nhận tuyến và cước đã báo | 201, có mã chuyến, đúng loại xe và không vượt báo giá | Đạt · PM-03-02, `RideApiIT` |
| FR-06 | TC-F06 | 3,5 | Trạng thái. Đọc vị trí trước và sau khi tài xế nhận | 409 khi chưa có tài xế, sau đó trả tọa độ cho khách | Đạt ở REST V1/V2 · `RideLifecycleIT`, `DriverLocationTest`, PM-05-01 |
| FR-07 | TC-F07 | 3 | Trạng thái. Hủy khi đang điều phối, sau đó thử nhận muộn | CANCELLED và lời mời hết hiệu lực | Đạt · PM-05-07, `RideLifecycleRestIT.passengerCancellationDuringDispatch_makesLateAcceptConflict` |
| FR-08 | TC-F08 | 1 | Vai trò. Đăng nhập taixe1 do hệ thống cấp, mở màn hình tài xế | Token tài xế và đúng hồ sơ | Đạt · PM-01-06, `api_repository_test.dart`, `carpool_entry_test.dart` |
| FR-09 | TC-F09 | 3,5 | Trạng thái. Tài xế đã duyệt bật nhận cuốc, gửi vị trí, tắt khi rảnh | Bật/tắt thành công, PUT trả 204, chặn tài xế chưa duyệt | Đạt ở API · PM-02-01, PM-02-02, `DriverAvailabilityIT`. Chưa đo GPS thiết bị |
| FR-10 | TC-F10 | 2,5 | Thời gian. Tạo chuyến khi tài xế đã đăng ký kênh STOMP, cho bộ đếm về 0 | Đúng rideId, hạn 15 giây, nút nhận hết hiệu lực | Đạt · TC-N01, `CascadeDispatchServiceTest.sendsOfferWithFifteenSecondServerExpiry`, `ui_test.dart` |
| FR-11 | TC-F11 | 2 | Trạng thái. Nhận rồi từ chối lại, từ chối lời mời mới | 200 ACCEPTED, 409 OFFER_NOT_ACTIVE, 204 cho lời mời mới | Đạt · PM-04-02, PM-04-03, PM-05-06 |
| FR-12 | TC-F12 | 2,3 | Trạng thái. Tài xế nhận cuốc rồi đến, đón và hoàn thành | ARRIVED → IN_PROGRESS → COMPLETED, tài xế rảnh | Đạt · PM-05-02 đến PM-05-04, `RideLifecycleIT` |
| FR-13 | TC-F13 | 1 | REST. Admin tạo tài xế, lọc chờ duyệt, duyệt taixe7 | 201, danh sách đúng, cập nhật phê duyệt | Đạt · PM-06-01 đến PM-06-03, `AdminDriverIT` |
| FR-14 | TC-F14 | 1 | Quyền. Khóa khách rồi thử JWT cũ, mở khóa và thử tự khóa Admin | Chặn JWT khi khóa, cho phép lại khi mở, tự khóa trả 403 | Đạt · `AdminUserStatusIT`, PM-06-04 đến PM-06-06 |
| FR-15 | TC-F15 | 1 | Phân lớp. Admin mở bản đồ khi có một tài xế online và một offline | Chỉ hiện tài xế online tại vị trí mới nhất | V3 · mẫu 09, bản đồ Admin |
| FR-16 | TC-F16 | 1 | REST. Admin lọc lịch sử và mở chuyến đã hoàn thành | Đúng chuyến, các lần mời theo thứ tự | Đạt · PM-06-07, PM-06-08, `AdminRideIT` |
| FR-17 | TC-F17 | 2 | Trạng thái. Tài xế từ chối hoặc hết hạn, sau đó hết ứng viên | Đổi ứng viên, không mời lặp, hủy khi hết danh sách | Đạt · `CascadeDispatchServiceTest`, `RideLifecycleRestIT.rejectingFirstOffer_dispatchesNextDriverAndSecondDriverCompletesRide` |
| FR-18 | TC-F18 | 4 | Biên. Đăng chuyến sau 29 phút, 29:59 và 30:00, thử 0/1/8/9 ghế | Nhận từ 30 phút và 1–8 ghế, tạo OPEN đủ ghế | Đạt · `CreateCarpoolTripRequestValidationTest`, `CarpoolTripServiceTest`, PM-07-01 |
| FR-19 | TC-F19 | 4 | Trạng thái. Chủ chuyến hủy chuyến có hai booking đang hiệu lực | Chuyến và hai booking cùng bị hủy, không nhận thêm khách | V3 · mẫu 09, hủy chuyến ghép |
| FR-20 | TC-F20 | 4 | Quyền. Chủ chuyến và tài xế khác cùng đọc danh sách sau khi khách đặt | Chủ thấy đúng khách và điểm đón, người khác nhận 403 | Đạt · `CarpoolDriverIT.enforcesAuthenticationRoleAndTripOwnership`, PM-07-08 |
| FR-21 | TC-F21 | 4 | Trạng thái. Bắt đầu từ OPEN hoặc FULL, thử đặt thêm, đón từng khách và kết thúc | Từ chối đặt mới, ghi thời điểm đón, kết thúc COMPLETED | Đạt · PM-07-09 đến PM-07-12, `CarpoolDriverIT`, `carpool_live_test.dart` |
| FR-22 | TC-F22 | 4 | Phân lớp. Lọc điểm đi/đến khi có chuyến mở, đầy và quá giờ | Chỉ OPEN trong tương lai, đúng tuyến, tăng dần theo giờ | Đạt V2 · `CarpoolTripIT.listsTripsWithOptionalFilters`, PM-07-02. Ngày đi để V3 |
| FR-23 | TC-F23 | 4 | Bảng quyết định. Đặt 2/3 ghế, thử thêm 2, đặt trùng và đặt sau khi bắt đầu | 201, còn 1 ghế, các nhánh lỗi trả đúng mã 409 | Đạt · PM-07-04 đến PM-07-08, PM-07-10, `CarpoolBookingServiceTest`, `carpool_ui_test.dart` |
| FR-24 | TC-F24 | 4 | Biên. Khách hủy ghế cuối trên chuyến FULL trước giờ đi rồi thử lại sau giờ đi | Hoàn ghế đúng một lần, FULL → OPEN, chặn hủy muộn | V3 · mẫu 09, hủy đặt chỗ |
| FR-25 | TC-F25 | 4 | Quyền. Admin và khách mở lịch sử xe ghép cùng mã chuyến | Admin thấy chuyến và các booking, khách bị chặn | V3 · mẫu 09, lịch sử xe ghép Admin |
| FR-26 | TC-F26 | 2 | Phân lớp. So hai ứng viên có chi phí và tỷ lệ từ chối khác nhau, sau đó cho bằng điểm | Chọn điểm thấp nhất, hòa thì dùng mã tài xế | Đạt · `DriverCandidateTest`, `CascadeDispatchServiceTest.invitesCandidateWithLowestDistanceAndRejectionScore` |
| FR-27 | TC-F27 | 2 | Biên. Cho hết ứng viên ở từng bán kính | Tìm lần lượt 3, 5, 7 km rồi dừng | Đạt · `CascadeDispatchServiceTest.expandsRadiusFromThreeToFiveToSevenAndStopsAfterLastTimeout` |
| FR-28 | TC-F28 | 3 | Biên. Đổi tỷ lệ cầu/cung ở 1, 1,1, 3, 5 và đưa tài xế ra ngoài 3 km | Hệ số 1, 1,1, 2, 2, chốt theo vùng lúc tạo | Một phần · `FareCalculatorTest`, `RideServiceTest` đạt công thức và chốt giá. `currentSurgeMultiplier` đếm toàn hệ thống |
| FR-29 | TC-F29 | 3 | Trạng thái. Khách có chuyến hoạt động gửi yêu cầu thứ hai | 409 ACTIVE_RIDE_EXISTS, không tạo trùng | Đạt · PM-03-03, `RideApiIT` |
| FR-30 | TC-F30 | 1,5 | Sự kiện. Đặt chỗ, xem danh sách, đánh dấu một rồi tất cả đã đọc | Khách và tài xế nhận thông báo, số chưa đọc cập nhật | Đạt · `NotificationIT`, `notifications_test.dart`, PM-08-02 đến PM-08-05 |
| FR-31 | TC-F31 | 1 | Tích hợp. Đăng ký thiết bị, duyệt tài xế, đặt chỗ, nhắc giờ và kiểm tra push Android | Giao dịch thành công mới phát, thiết bị nhận push, lỗi gửi không làm mất booking | Một phần · PM-08-01, PM-08-06, `NotificationFailureIT`, `DepartureReminderIT`. `LoggingPushSender` chưa gửi FCM thật |
| FR-32 | TC-F32 | — | Trạng thái. Ví đủ tiền thanh toán chuyến hoàn thành, thử khi chưa hoàn thành | Ghi nợ đúng cước, từ chối sai trạng thái | V3 · mẫu 09, thanh toán |
| FR-33 | TC-F33 | — | Đối soát. Mở ví sau một lần nạp và một lần trả cước | Số dư khớp lịch sử, không thấy ví khác | V3 · mẫu 09, ví và giao dịch |
| FR-34 | TC-F34 | — | Quyền. Admin nạp tiền thử, khách gửi cùng lệnh | Tăng đúng số tiền một lần, khách nhận 403 | V3 · mẫu 09, nạp thử |

## Phi chức năng

| Mã | Ca | TV | Kỹ thuật, tiền điều kiện và thao tác | Kết quả mong đợi | Bằng chứng và kết quả thực tế |
|---|---|---|---|---|---|
| NFR-01 | TC-N01 | 2,3,5 | Đo thời gian từ trước POST chuyến tới khi nhận RIDE_OFFER đúng mã qua STOMP, xem chu kỳ lấy GPS | Mời dưới 1 giây, GPS V1/V2 mỗi 5 giây khi có STOMP | Đạt trên máy local · 5 mẫu 24–36 ms, `ApiBragRepository` đặt chu kỳ 5 giây khi kết nối. Chưa đo trên LAN hoặc thiết bị |
| NFR-02 | TC-N02 | 2,4 | Đồng thời. 10 yêu cầu nhận cuốc, 5 khách tranh 2 rồi 3 ghế | Một lần nhận cuốc thành công, đúng 2 hoặc 3 booking, còn 0 ghế | Đạt · `RideAcceptConcurrencyIT`, `CarpoolBookingConcurrencyIT` lặp 20 lần mỗi sức chứa |
| NFR-03 | TC-N03 | 1 | Ma trận. 39 API cần đăng nhập × không token và ba vai trò, thử JWT sai/hết hạn, xem bộ băm | 401 khi thiếu/sai JWT, 403 khi sai quyền, mật khẩu BCrypt | Đạt · 156 ca `RoleMatrixIT`, `JwtServiceTest`, `AuthServiceTest`, `SecurityConfig.passwordEncoder` |
| NFR-04 | TC-N04 | 1,4 | Biên và phân lớp. Tọa độ sai, email đổi hoa thường, biển số trùng có khoảng trắng | 400 khi sai dữ liệu, 409 khi trùng, CSDL có chỉ mục duy nhất | Đạt · `AdminDriverIT`, `RegisterRequestValidationTest`, `CreateCarpoolTripRequestValidationTest`, migration V1 |
| NFR-05 | TC-N05 | Nhóm | Rà soát phụ thuộc của 14 Controller, lần theo giao dịch đặt ghế | Controller gọi Service, Service kiểm tra nghiệp vụ và dùng Repository | Một phần · Carpool đúng ba tầng. `DeviceTokenController` gọi trực tiếp `DeviceTokenRepository` |
| NFR-06 | TC-N06 | 2,4 | Gộp JaCoCo unit và integration, đối chiếu ca tranh chấp | Độ phủ dòng Service ≥70%, có test đồng thời FR-11 và FR-23 | Đạt · 800/819 dòng (97,68%), xem TC-N02 và báo cáo |
| NFR-07 | TC-N07 | 3 | Kiểm thử tải. 200 người dùng ảo trong 5 phút trên tạo chuyến và cập nhật vị trí | p95 <500 ms, lỗi <1% cho từng API | Một phần · [báo cáo k6](../ride/final-load-report.md) đo estimate với 20 VU trong 2 phút, p95 15,91 ms và 0% lỗi. Chưa chạy đúng tải mục tiêu |
| NFR-08 | TC-N08 | 3 | Biên. Gửi nhanh 31 cập nhật vị trí rồi thử 61 lần đọc hồ sơ cùng người dùng | Vượt 30 lần/phút ở vị trí và 60 lần/phút chung trả 429 | Một phần · `LocationRateLimitIT` xác nhận 429 và Retry-After. 61 lần GET /users/me trong 447 ms đều trả 200 |
| NFR-09 | TC-N09 | — | Đồng thời. Gửi hai lệnh trả tiền cho cùng một chuyến rồi cộng sổ cái | Một lần ghi nợ, số dư khớp tổng giao dịch | V3 · ví, chưa triển khai |

## Đọc thêm

- [Bộ test Dispatch](../dispatch/test-cases-dispatch.md) và [kiểm thử đồng thời](../dispatch/concurrency-report.md)
- [Bộ test Ride và Location](../ride/test-cases.md)
- [Bảng quyết định xe ghép](../carpool/week-3-4-tv4.md) và [kiểm thử quản lý khách](../carpool/week-5-tv4.md)
