# Dispatch test cases and traceability (TV2)

Tuần 6 · Chương 9 · Bộ thiết kế test hộp đen, gắn mã yêu cầu với hợp đồng và test tự động hiện có.

## Phạm vi yêu cầu

| Mã | Diễn giải trong repo/hợp đồng | Thành phần, bằng chứng chính |
|---|---|---|
| FR-10 | Chọn tài xế phù hợp, phát lời mời và khôi phục offer PENDING còn hạn sau reconnect | STOMP `/user/queue/ride-offers`, `GET /api/v1/drivers/me/offers/current`, `CascadeDispatchService`, `CurrentOfferIT` |
| FR-11 | Tài xế nhận hoặc từ chối offer hiện tại; nhận cuốc kiểm tra offer và cập nhật ride/profile nguyên tử | `POST /api/v1/rides/{rideId}/accept`, `/reject`, `DispatchService`, `RideAcceptTest` |
| FR-17 | Cascade mời lần lượt; reject/timeout đóng offer và gọi tài xế kế tiếp | `CascadeDispatchService`, `CascadeDispatchServiceTest` |
| FR-26 | Xếp thứ tự theo `score = distanceKm + 2 × rejectionRate7d`, điểm thấp trước | `DriverCandidate`, `DriverCandidateTest`, `CascadeDispatchIntegrationTest` |
| FR-27 | Mở rộng phạm vi ứng viên theo các bậc bán kính đã cấu hình | `search_radius_km`, `CascadeDispatchServiceTest` |
| NFR-02 | Không gán một tài xế cho hai chuyến hoạt động; accept đồng thời chỉ commit một lần | unique index, `PESSIMISTIC_WRITE`, `RideAcceptConcurrencyIT` |
| FR-12 | Chuyển trạng thái chuyến từ ACCEPTED đến COMPLETED đúng thứ tự; chặn transition sai | `RideStateMachine`, `RideStateMachineTest` |
| FR-07 | Hủy chuyến đang điều phối phải đóng offer, dừng timer và chặn accept muộn (kiểm thử tích hợp TV2/TV3) | `DispatchCancellationIT` trên nhánh sửa Tuần 5; `CascadeDispatchService.cancelDispatch` |

**Lệch cần xác nhận trước khi đổi code:** tài liệu nhiệm vụ Tuần 6 mô tả mở rộng 3→5 km rồi kết thúc; migration và test hiện hành ghi 3→5→7 km. Ma trận dưới đây theo hợp đồng/schema trong repo (3/5/7 km). TV2 cần xác nhận Chương 6 với nhóm trước khi thay đổi hành vi.

## Kỹ thuật thiết kế

### Phân lớp tương đương (EP)

| Nhóm | Lớp hợp lệ | Lớp không hợp lệ cần kiểm tra |
|---|---|---|
| Hồ sơ tài xế | DRIVER, tài khoản active, profile approved + online, tọa độ hợp lệ, không có chuyến/offer khác | PASSENGER/ADMIN; profile chưa duyệt; user bị khóa; offline; đang có chuyến; đang giữ offer khác; thiếu tọa độ |
| Loại xe | Loại xe tài xế khớp loại xe trong ride | Loại xe không khớp; **hiện code chưa truyền vehicleType của ride vào bước chọn ứng viên** |
| Offer | PENDING và `expires_at > now`, ride DISPATCHING | TIMEOUT/REJECTED/CANCELLED, đã hết hạn, ride đã ACCEPTED/CANCELLED, offer thuộc tài xế khác |
| Quyền API | DRIVER có JWT hợp lệ | Không token (401), PASSENGER/ADMIN (403) |
| Ứng viên | Trong bán kính hiện tại, điểm hợp lệ | Ngoài bán kính; đã reject/timeout ở lượt hiện tại; tài xế bị chuyến khác lấy offer |

### Giá trị biên (BVA)

| Đại lượng | Giá trị kiểm tra | Kỳ vọng |
|---|---|---|
| Bán kính 3 km | 2.99 / 3.00 / 3.01 km | 2.99 và 3.00 thuộc vòng 3 km; 3.01 chỉ được xét sau mở rộng |
| Bán kính 5 km | 4.99 / 5.00 / 5.01 km | 4.99 và 5.00 thuộc vòng 5 km; 5.01 chỉ được xét ở vòng kế tiếp theo schema hiện tại |
| Bán kính 7 km | 6.99 / 7.00 / 7.01 km | 6.99 và 7.00 thuộc vòng 7 km; 7.01 không được mời, tìm kiếm kết thúc theo hợp đồng |
| Hạn offer 15 giây | nhận tại 14.9s / đúng `expiresAt` / 15.1s | 14.9s được chấp nhận nếu ride/driver còn hợp lệ; tại hoặc sau `expiresAt` trả 409 `OFFER_NOT_ACTIVE` |
| Cạnh tranh accept | 1 request đơn / 2 request đồng thời / 10 request đồng thời | Chỉ một transaction nhận được ride commit; request còn lại 409, trạng thái DB nhất quán |

### Bảng quyết định: accept offer

| ID | Ride tồn tại | Ride DISPATCHING | Offer PENDING, của tài xế, chưa hết hạn | Profile DRIVER active/approved | Tài xế rảnh | Kết quả HTTP / thay đổi dữ liệu |
|---|---|---|---|---|---|---|
| A1 | Có | Có | Có | Có | Có | 200; ride ACCEPTED, driver/current_ride_id được gán, offer ACCEPTED; sau commit hủy timer và phát OFFER_CLOSED |
| A2 | Không | – | – | – | – | 404 `NOT_FOUND`; không ghi dữ liệu |
| A3 | Có | Không | – | – | – | 409 `OFFER_NOT_ACTIVE`; không gán tài xế |
| A4 | Có | Có | Không / hết hạn / không thuộc tài xế | – | – | 409 `OFFER_NOT_ACTIVE`; không đổi ride |
| A5 | Có | Có | Có | Không (profile thiếu/chưa duyệt/user khóa) | – | 403 `FORBIDDEN`; không đổi ride |
| A6 | Có | Có | Có | Có | Không (profile có current ride hoặc ride hoạt động) | 409 `USER_HAS_ACTIVE_RIDE`; không đổi ride |
| A7 | Có | Ban đầu có, request khác đã nhận trước | Offer đã được đóng hoặc ride không còn DISPATCHING | Có | Có | 409; chỉ transaction thắng được giữ trạng thái ACCEPTED |
| A8 | Có | Có | Có | Có | Có | Không có DRIVER token hoặc vai trò sai: 401/403 tại security layer, service không chạy |

### Bảng quyết định: RideStateMachine

| Trạng thái hiện tại | Action hợp lệ | Trạng thái kế tiếp |
|---|---|---|
| SEARCHING | DISPATCH, CANCEL_BY_PASSENGER, NO_DRIVER | DISPATCHING, CANCELLED, CANCELLED |
| DISPATCHING | DISPATCH, ACCEPT, CANCEL_BY_PASSENGER, NO_DRIVER | DISPATCHING, ACCEPTED, CANCELLED, CANCELLED |
| ACCEPTED | ARRIVE, CANCEL_BY_PASSENGER | ARRIVED, CANCELLED |
| ARRIVED | START | IN_PROGRESS |
| IN_PROGRESS | COMPLETE | COMPLETED |
| COMPLETED | Không có | Mọi action trả 409 `INVALID_STATE_TRANSITION` |
| CANCELLED | Không có | Mọi action trả 409 `INVALID_STATE_TRANSITION` |

Mọi cặp trạng thái/action không liệt kê ở trên phải trả 409. `RideStateMachineTest.testNextState` có 49 tổ hợp (7 trạng thái × 7 action), gồm 11 transition hợp lệ và **38 transition bị cấm**.

## Ma trận test case truy vết

> Ghi chú bằng chứng: tên test bên dưới xác nhận có test source tương ứng; trạng thái `PASS` trong lần chạy hiện tại chưa được xác minh. Lệnh Gradle không trả kết quả trong lần audit này; xem [`week-6-tv2.md`](./week-6-tv2.md).

| Mã | FR | Kỹ thuật | Tiền điều kiện | Bước / dữ liệu | Kết quả mong đợi | Test tự động ánh xạ / trạng thái |
|---|---|---|---|---|---|---|
| TC-DISP-001 | FR-10, FR-26, FR-27 | EP | Ride DISPATCHING; tài xế active, approved, online, rảnh, có tọa độ và đúng loại xe | Chạy Cascade với tài xế hợp lệ và tài xế chưa duyệt/offline/bận/sai loại xe | Chỉ tài xế hợp lệ được xét; offer được lưu PENDING trước khi gửi | `CascadeDispatchIntegrationTest.testFullDatabaseQueryAndDispatchLogic` kiểm tra driver hợp lệ và lưu offer; **thiếu test âm từng lớp** |
| TC-DISP-002 | FR-26 | EP | Hai tài xế cùng trong bán kính | Tài xế A rejection rate cao nhưng gần hơn; B điểm tổng thấp hơn | Mời tài xế có score thấp hơn trước | `CascadeDispatchServiceTest.invitesCandidateWithLowestDistanceAndRejectionScore` PASS |
| TC-DISP-003 | FR-26 | EP | Hai tài xế có cùng score | So thứ tự với driverId khác nhau | Tie-break ổn định theo driverId tăng dần | `DriverCandidateTest.lowerScoreSortsFirstAndDriverIdBreaksTiesDeterministically` PASS |
| TC-DISP-004 | FR-26 | EP + BVA | Có lịch sử offer finalized, pending, cancelled trong 7 ngày và lịch sử cũ hơn 7 ngày | Tạo ACCEPTED/REJECTED/TIMEOUT/CANCELLED; đặt một kết quả ngay trong/ngoài mốc 7 ngày | Chỉ REJECTED/TIMEOUT trong 7 ngày đóng góp tử số; ACCEPTED đóng góp mẫu số; PENDING/CANCELLED và lịch sử cũ bị loại | `CascadeDispatchIntegrationTest.rejectionRateUsesOnlyFinalizedAttemptsFromTheLastSevenDays` kiểm tra loại kết quả và 8 ngày; **GAP:** chưa thử sát đúng mốc 7 ngày |
| TC-DISP-005 | FR-27 | BVA | Tài xế hợp lệ cách điểm đón 2.99, 3.00, 3.01 km | Chạy Cascade ở vòng đầu | 2.99/3.00 thuộc vòng 3 km; 3.01 không được mời cho đến khi mở rộng | **GAP:** chưa có test chính xác ba giá trị biên |
| TC-DISP-006 | FR-27 | BVA | Tài xế hợp lệ ở 4.99, 5.00, 5.01 km | Hết ứng viên vòng 3; chạy vòng kế tiếp | 4.99/5.00 đủ điều kiện ở 5 km; 5.01 chỉ ở 7 km theo schema | `CascadeDispatchServiceTest.expandsRadiusFromThreeToFiveToSevenAndStopsAfterLastTimeout` test 4/6 km; **GAP biên chính xác** |
| TC-DISP-007 | FR-27 | BVA | Tài xế ở 6.99, 7.00, 7.01 km hoặc không có tài xế | Hết ứng viên tại vòng 5/7 | 6.99/7.00 được mời; 7.01 không được mời; cuối cùng kết thúc trạng thái tìm kiếm đúng contract | `CascadeDispatchServiceTest.noCandidatesAtAnyRadiusEndsWithoutSendingOffers` chỉ kiểm tra không phát offer; **GAP** kiểm tra biên 7 km và trạng thái/event cuối |
| TC-DISP-008 | FR-27 | Decision Table | Chuyến SEARCHING và không có tài xế phù hợp trong mọi vòng | Bắt đầu điều phối | Không gửi offer; ride kết thúc CANCELLED và phát sự kiện `NO_DRIVER` | `ConcurrentRideDispatchIT.secondRideSkipsDriverHoldingFirstOffer` kiểm tra một trường hợp không còn ứng viên và trạng thái CANCELLED; **GAP:** chưa xác nhận event NO_DRIVER trong test end-to-end |
| TC-DISP-009 | FR-10, FR-17 | EP | Tài xế được mời; ride DISPATCHING | Bắt đầu Cascade | Ghi `ride_dispatch_attempts=PENDING`, gửi `RIDE_OFFER` qua `/user/queue/ride-offers`, `expiresAt=offeredAt+15s` | `CascadeDispatchServiceTest.sendsOfferWithFifteenSecondServerExpiry` kiểm tra STOMP/expiry/timer; `CascadeDispatchIntegrationTest.testFullDatabaseQueryAndDispatchLogic` kiểm tra lưu DB và ride DISPATCHING |
| TC-DISP-010 | FR-10 | EP | Offer đang PENDING, còn hạn, thuộc tài xế đã đăng nhập | GET `/api/v1/drivers/me/offers/current` | 200; đúng ride/offer và `expiresAt`, `ttlSeconds` do server tính | `CurrentOfferIT.currentOfferIsPrivateAndExpiredOffersAreHidden` PASS |
| TC-DISP-011 | FR-10 | EP | Offer hết hạn/đã đóng/thuộc tài xế khác | Gọi current offer | Không lộ offer; 204 | `CurrentOfferIT.currentOfferIsPrivateAndExpiredOffersAreHidden` PASS cho private/expired; trạng thái từng loại chưa đủ |
| TC-DISP-012 | FR-10, FR-07 | Decision Table | Ride đã CANCELLED nhưng offer PENDING trong lúc cleanup chưa xong | Gọi current offer | 204; tài xế không thể khôi phục chuyến đã hủy | **GAP trên `origin/main`:** query hiện chỉ lọc `PENDING`/`expires_at`, không lọc trạng thái `rides`; test bảo vệ `CurrentOfferIT.pendingOfferForCancelledRideIsHiddenBeforeCleanupFinishes` nằm trên nhánh Week 5, chưa có trên base này |
| TC-DISP-013 | FR-11, NFR-02 | Decision Table | Ride DISPATCHING; offer đúng tài xế còn hạn; driver approved, active, rảnh | POST `/api/v1/rides/{id}/accept` | 200; ride ACCEPTED; gán driver/current_ride_id; offer ACCEPTED; chỉ sau commit mới hủy timer và phát OFFER_CLOSED | `RideAcceptTest.acceptsCurrentUnexpiredOfferAndReservesDriver` kiểm tra DB state; `CascadeDispatchServiceTest.acceptanceCancelsTimeoutAndMakesLateTimeoutHarmless` kiểm tra xử lý acceptance trực tiếp; **GAP:** chưa có IT xác minh synchronization chạy sau commit và không chạy khi transaction rollback |
| TC-DISP-014 | FR-11 | BVA | Offer còn hiệu lực đến 14.9s | Accept ngay trước `expiresAt` | 200 nếu mọi điều kiện còn đúng | `RideAcceptTest.acceptsCurrentUnexpiredOfferAndReservesDriver` chỉ kiểm tra expiry tương lai; **GAP** kiểm tra sát biên 14.9s |
| TC-DISP-015 | FR-11 | BVA | Offer hết hạn đúng tại `expiresAt` hoặc sau đó | Accept tại 15.0/15.1s | 409 `OFFER_NOT_ACTIVE`; ride không đổi | `RideAcceptTest.expiredOffer_returns409` kiểm tra `expiresAt == now`; **partial** chưa có 15.1s |
| TC-DISP-016 | FR-11 | EP | Ride không tồn tại / đã rời DISPATCHING / không có offer PENDING của caller | POST accept | 404 khi ride thiếu; còn lại 409 `OFFER_NOT_ACTIVE`; không đổi DB | `RideAcceptTest.missingRide_returns404`, `.rideNoLongerDispatching_returns409`, `.driverWithoutPendingOffer_returns409` PASS |
| TC-DISP-017 | FR-11 | EP | Profile thiếu/chưa duyệt/user khóa | POST accept bằng tài khoản DRIVER | 403 `FORBIDDEN`; không gán ride | `RideAcceptTest.missingDriverProfile_returns403`, `.unapprovedDriver_returns403`, `.inactiveDriver_returns403` PASS |
| TC-DISP-018 | FR-11, NFR-02 | EP | Driver có `current_ride_id` hoặc ride active nhưng pointer rỗng | POST accept | 409 `USER_HAS_ACTIVE_RIDE`; DB giữ chuyến ban đầu | `RideAcceptTest.driverAlreadyHasRide_returns409`, `.activeRideExistsEvenWhenProfilePointerIsEmpty_returns409` PASS |
| TC-DISP-019 | FR-11 | EP | Không token/PASSENGER/ADMIN | Gọi accept, reject, current offer | 401/403 theo Security contract; service không chạy | `RoleMatrixIT`, `DispatchControllerTest`; kiểm tra đủ ba endpoint trên MR trước khi duyệt |
| TC-DISP-020 | FR-11, FR-17 | Decision Table | Offer PENDING của caller, ride DISPATCHING, timer đang chạy | POST reject | 204; offer REJECTED; sau commit hủy đúng timer, phát OFFER_CLOSED `REJECTED` và mời ứng viên kế tiếp | `RideAcceptTest.rejectMarksAttemptAndAdvancesCascade` kiểm tra trạng thái/delegate; `CascadeDispatchServiceTest.rejectionInvitesNextCandidateAndStaleTimeoutDoesNotSkipAnotherDriver` kiểm tra gọi ứng viên tiếp và callback cũ; **GAP:** chưa assert riêng timer cancel, OFFER_CLOSED `REJECTED` và callback sau rollback |
| TC-DISP-021 | FR-11, FR-17 | EP | Offer hết hạn/không thuộc caller/ride đã kết thúc | POST reject | 409 `OFFER_NOT_ACTIVE`; không mời nhầm ứng viên tiếp theo | **GAP:** unit test reject hiện chỉ có luồng thành công |
| TC-DISP-022 | FR-17 | BVA | Offer timeout tại `expiresAt` và callback timeout chạy | Chạy ScheduledFuture tại/sau hạn | Offer chuyển TIMEOUT đúng một lần; phát OFFER_CLOSED `TIMEOUT`; mời người kế tiếp; không mời lại người cũ | `CascadeDispatchServiceTest.timeoutInvitesNextCandidate` kiểm tra mời tiếp; `.expandsRadiusFromThreeToFiveToSevenAndStopsAfterLastTimeout` kiểm tra OFFER_CLOSED `TIMEOUT`; `DispatchPersistenceServiceTest.expireOfferMarksAttemptTimedOutAtExpiryBoundary` kiểm tra boundary DB nhưng **chỉ có trên nhánh Week 5, chưa nằm trong `origin/main`** |
| TC-DISP-023 | FR-17 | EP | Một tài xế đã REJECTED/TIMEOUT; còn ứng viên khác | Reject/timeout lặp hoặc callback timeout cũ chạy muộn | Không mời lại tài xế cũ, callback cũ không bỏ qua ứng viên mới | `CascadeDispatchServiceTest.rejectionInvitesNextCandidateAndStaleTimeoutDoesNotSkipAnotherDriver` PASS |
| TC-DISP-024 | FR-11, NFR-02 | BVA | Một offer hợp lệ; 10 worker gọi service bean cùng lúc với cùng DRIVER | Gửi 10 POST accept đồng thời | Chính xác 1 thành công; 9 lần 409; một ride ACCEPTED và một offer ACCEPTED | `RideAcceptConcurrencyIT.tenDuplicateRequestsFromInvitedDriver_canOnlyCommitOnce` PASS trên PostgreSQL/Testcontainers |
| TC-DISP-025 | FR-11, NFR-02 | BVA | 10 driver nhưng chỉ một driver có offer PENDING | 10 driver gọi accept cùng ride | Một driver được mời thắng; 9 driver không được mời nhận 409; không gán nhầm tài xế | `RideAcceptConcurrencyIT.tenDriversRacingForOneRide_canOnlyAcceptTheSingleActiveOffer` PASS |
| TC-DISP-026 | FR-07, FR-11, FR-17 | Decision Table | Khách hủy khi timer đang chạy hoặc tranh chấp với accept | Cancel và accept đồng thời; sau đó gọi current offer | Hủy thắng thì offer đóng, timer dừng, OFFER_CLOSED `RIDE_CANCELLED`, accept 409; không có driver bị gán | `DispatchCancellationIT` trên nhánh Week 5; phụ thuộc MR Week 5 chưa merge vào base hiện tại |
| TC-DISP-027 | FR-12 | Decision Table | Ride lần lượt ở từng trạng thái | Thử mọi action DISPATCH/ACCEPT/ARRIVE/START/COMPLETE/CANCEL_BY_PASSENGER/NO_DRIVER | Transition hợp lệ theo bảng; 38 tổ hợp sai trả 409 `INVALID_STATE_TRANSITION` | `RideStateMachineTest.testNextState` ánh xạ đủ 49 tổ hợp (11 hợp lệ, 38 bị từ chối); chưa chạy lại trong lần audit này |
| TC-DISP-028 | FR-10 | EP | Một yêu cầu xe máy/ô tô và các tài xế có loại xe trùng/khác, cùng đủ điều kiện còn lại | Tạo ride cho từng loại xe rồi chạy dispatch | Chỉ tài xế có loại xe phù hợp được xét | **BLOCKER/GAP:** `Ride` và schema `rides` không lưu loại xe; `RideService` không truyền loại xe vào `startDispatch`; `findAvailableDrivers()` không nhận filter loại xe. Cần phối hợp TV3/TV2 sửa contract/schema và thêm test hồi quy |
| TC-DISP-029 | FR-11, NFR-02 | BVA | Một offer còn hạn; hai worker cùng gọi accept qua Spring Bean | Dùng barrier để hai request bắt đầu đồng thời | Chính xác một request 200, request còn lại 409; một ride ACCEPTED và một offer ACCEPTED | **GAP:** `RideAcceptConcurrencyIT` hiện chỉ chạy cỡ 10; chưa có mức 2 request |
| TC-DISP-030 | FR-11, FR-17 | EP | Offer PENDING còn hạn; client gửi body reject theo Postman | POST reject với `reason=TOO_FAR` và thử không gửi reason | 204; offer REJECTED và cascade tiến tiếp; payload phải được xử lý theo contract hoặc loại khỏi contract, không âm thầm bỏ qua | **GAP/contract mismatch:** Postman mô tả `reason` tùy chọn, nhưng `DispatchController.reject` không nhận request body và không lưu/đọc reason |
| TC-DISP-031 | FR-10, NFR-02 | EP | Driver active/approved/online; `current_ride_id` NULL nhưng có ride ACCEPTED/ARRIVED/IN_PROGRESS | Chạy Cascade tìm ứng viên | Không gửi offer cho tài xế đang có ride hoạt động | **GAP:** `findAvailableDrivers()` chỉ lọc `currentRideId IS NULL`; `hasActiveRide()` chặn accept sau khi offer đã đến tài xế, nhưng bộ chọn chưa loại người này |
| TC-DISP-032 | FR-10, FR-11, FR-12, FR-30 | EP + Decision Table | Hành khách và 2 tài xế đã login qua REST; tài xế online, vị trí trong 3 km | REST create → GET current offer → accept → arrive → start → complete → GET ride và notifications | 201/200 theo contract; offer hết hạn trong tương lai; ride DISPATCHING → ACCEPTED → ARRIVED → IN_PROGRESS → COMPLETED; có driver/fare; profile được giải phóng; có thông báo vòng đời | `RideLifecycleRestIT.passengerLifecycleOverRest_completesRideAndNotifiesPassenger` |
| TC-DISP-033 | FR-11, FR-17, FR-12 | Decision Table | Hai tài xế online trong 3 km; tài xế gần nhất được mời trước | Driver 1 reject; driver 2 khôi phục offer, accept và hoàn tất | Offer 1 REJECTED; offer 2 PENDING rồi ACCEPTED; ride hoàn tất với driver 2 | `RideLifecycleRestIT.rejectingFirstOffer_dispatchesNextDriverAndSecondDriverCompletesRide` |
| TC-DISP-034 | FR-07, FR-11, FR-17 | Decision Table | Ride DISPATCHING có offer PENDING | Hành khách cancel; driver accept ngay sau đó và gọi current offer | Cancel trả CANCELLED; accept trả 409 `OFFER_NOT_ACTIVE`; current offer 204; attempt được đóng | `RideLifecycleRestIT.passengerCancellationDuringDispatch_makesLateAcceptConflict` |
| TC-DISP-035 | FR-11, FR-12 | EP + BVA | Ride DISPATCHING, offer PENDING còn hạn | Passenger thử accept/arrive; driver accept rồi gọi complete khi chưa arrive/start | Passenger nhận 403; driver accept 200; complete nhảy cóc trả 409 `INVALID_STATE_TRANSITION` | `RideLifecycleRestIT.wrongRoleAndSkippedLifecycleState_areRejectedOverRest` |

## Gaps chuyển sang xử lý

1. **Blocker nghiệp vụ, có phụ thuộc TV3:** `CreateRideRequest` có loại xe nhưng `Ride`/bảng `rides` không lưu loại xe; Dispatch không thể chọn đúng loại xe chỉ từ `rideId`. Cần thống nhất migration/contract với TV3, sau đó thêm test `TC-DISP-028`.
2. **Biên và decision coverage:** bổ sung chính xác khoảng cách 3.00/5.00/7.00 km, 14.9/15.1 giây, 2 request đồng thời; test reject âm/hết hạn; assert timer + OFFER_CLOSED ở nhánh reject; kiểm chứng transaction callback accept/reject sau commit và không chạy khi rollback; test không có tài xế xác nhận event terminal.
3. **Tài liệu contract:** xác nhận 3→5 hay 3→5→7 với Chương 6; schema V1 và test đang dùng 3→5→7.
4. **Phụ thuộc nhánh:** các ca hủy offer trong `DispatchCancellationIT` và current offer của ride đã hủy nằm trên nhánh sửa Tuần 5; gộp MR Week 5 trước khi chạy lại ma trận đầy đủ trên main.
5. **Offer cũ sau hủy:** `DispatchOfferQueryRepository` chưa ràng buộc `rides.status = DISPATCHING`; lấy fix/test của MR Week 5 vào trước, hoặc bổ sung điều kiện này cùng test hồi quy nếu MR đó chưa giải quyết.
6. **Reason của reject:** Postman có body `reason` tùy chọn nhưng endpoint hiện bỏ qua. Nhóm cần chốt giữ trường này và xử lý hay xóa khỏi hợp đồng, rồi bổ sung test API.
7. **Driver bận với pointer thiếu:** `findAvailableDrivers()` chưa loại driver có ride `ACCEPTED/ARRIVED/IN_PROGRESS` nếu `current_ride_id` đang NULL. Accept có guard chống gán trùng, nhưng nên thêm lọc/test ở bước chọn ứng viên để không gửi offer vô ích.

## Integration test REST (Tuần 7)

Các ca TC-DISP-032 đến TC-DISP-035 chạy qua `MockMvc` với PostgreSQL Testcontainers từ `IntegrationTestBase`. Fixture người dùng/hồ sơ được tạo bằng helper của lớp cha; token được lấy qua `POST /api/v1/auth/login`, trạng thái online và vị trí được thiết lập qua API REST.

## Lệnh kiểm tra khi gộp các phụ thuộc

```powershell
.\gradlew.bat --console=plain test integrationTest jacocoTestReport
```

Test tích hợp cần Docker/Testcontainers. Bảng này là thiết kế và ánh xạ test; các ca ghi GAP chưa được xem là đã có kiểm thử tự động.
