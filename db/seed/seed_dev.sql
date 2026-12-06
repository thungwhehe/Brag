-- =====================================================================
-- Brag App - dữ liệu mẫu cho máy dev, test tay và demo
-- KHÔNG phải migration Flyway. Chạy tay sau khi ứng dụng đã tạo schema:
--   psql -h localhost -U postgres -d brag_db -f db/seed/seed_dev.sql
-- Chạy lại được: file tự xóa dữ liệu cũ trước khi thêm.
--
-- Mật khẩu của MỌI tài khoản: Brag@123  (BCrypt $2a$10, Spring BCryptPasswordEncoder đọc được)
--
-- Điểm đón chuẩn để test: cổng Đại học Bách khoa Hà Nội (21.00500, 105.84300).
-- Tài xế đặt ở các khoảng cách 2, 2, 4, 4, 6, 8 km so với điểm đó
-- => test được ba bậc bán kính 3 km / 5 km / 7 km và một tài xế ngoài 7 km.
-- =====================================================================

BEGIN;

TRUNCATE carpool_bookings, carpool_trips, ride_dispatch_attempts, rides, driver_profiles, users
    RESTART IDENTITY CASCADE;
-- bảng của V2 (nếu đã có)
DO $$
BEGIN
    IF to_regclass('public.notifications') IS NOT NULL THEN
        EXECUTE 'TRUNCATE notifications, device_tokens RESTART IDENTITY CASCADE';
    END IF;
END $$;

-- ----------------------------------------------------------------- users
INSERT INTO users (id, email, password_hash, full_name, phone, role, is_active) VALUES
 ( 1, 'admin@brag.local',  '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Quản trị viên',     '0900000001', 'ADMIN',     TRUE),
 ( 2, 'khach1@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Nguyễn Văn Khách',  '0900000002', 'PASSENGER', TRUE),
 ( 3, 'khach2@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Trần Thị Hai',      '0900000003', 'PASSENGER', TRUE),
 ( 4, 'khach3@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Lê Văn Ba',         '0900000004', 'PASSENGER', TRUE),
 ( 5, 'taixe1@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Phạm Tài Một',      '0910000001', 'DRIVER',    TRUE),
 ( 6, 'taixe2@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Hoàng Tài Hai',     '0910000002', 'DRIVER',    TRUE),
 ( 7, 'taixe3@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Vũ Tài Ba',         '0910000003', 'DRIVER',    TRUE),
 ( 8, 'taixe4@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Đỗ Tài Bốn',        '0910000004', 'DRIVER',    TRUE),
 ( 9, 'taixe5@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Bùi Tài Năm',       '0910000005', 'DRIVER',    TRUE),
 (10, 'taixe6@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Ngô Tài Sáu',       '0910000006', 'DRIVER',    TRUE),
 (11, 'taixe7@brag.local', '$2a$10$l8JdBXsu9.GYw.WtAjIoqujlF/NylVOB/NalHZYUaV/s/Q0QBDy1m', 'Đinh Chờ Duyệt',    '0910000007', 'DRIVER',    TRUE);

SELECT setval(pg_get_serial_sequence('users', 'id'), (SELECT max(id) FROM users));

-- ------------------------------------------------------- driver_profiles
--  taixe1  2 km phía bắc       taixe2  2 km phía đông
--  taixe3  4 km phía bắc       taixe4  4 km phía nam
--  taixe5  6 km phía tây       taixe6  8 km phía nam (ngoài bán kính 7 km)
--  taixe7  chưa được duyệt, offline (dùng để demo Admin duyệt - FR-13)
INSERT INTO driver_profiles (user_id, vehicle_plate, vehicle_type, is_approved, is_online, lat, lng, location_updated_at) VALUES
 ( 5, '29A-111.11', 'CAR_4',     TRUE,  TRUE,  21.02299, 105.84300, now()),
 ( 6, '29A-222.22', 'CAR_4',     TRUE,  TRUE,  21.00500, 105.86227, now()),
 ( 7, '29A-333.33', 'CAR_7',     TRUE,  TRUE,  21.04097, 105.84300, now()),
 ( 8, '29B1-444.44','MOTORBIKE', TRUE,  TRUE,  20.96903, 105.84300, now()),
 ( 9, '30E-555.55', 'CAR_4',     TRUE,  TRUE,  21.00500, 105.78520, now()),
 (10, '30F-666.66', 'CAR_4',     TRUE,  TRUE,  20.93305, 105.84300, now()),
 (11, '30G-777.77', 'CAR_4',     FALSE, FALSE, NULL,     NULL,      NULL);

-- --------------------------------------------------------- carpool (V2)
-- Một chuyến ghép đang mở, khởi hành sau 2 ngày, 4 ghế, khach1 đã đặt 2 ghế.
INSERT INTO carpool_trips (id, driver_id, origin_text, origin_lat, origin_lng,
                           destination_text, dest_lat, dest_lng, departure_time,
                           total_seats, available_seats, price_per_seat, status) VALUES
 (1, 5, 'Đại học Bách khoa Hà Nội', 21.00500, 105.84300,
        'Sân bay Nội Bài', 21.22120, 105.80720, date_trunc('hour', now()) + interval '2 days',
        4, 2, 120000, 'OPEN'),
 (2, 6, 'Bến xe Mỹ Đình', 21.02850, 105.77860,
        'TP. Hải Phòng', 20.84490, 106.68810, date_trunc('hour', now()) + interval '3 days',
        3, 3, 150000, 'OPEN'),
 (3, 5, 'Đại học Bách khoa Hà Nội', 21.00500, 105.84300,
        'Bến xe Mỹ Đình', 21.02850, 105.77860, date_trunc('hour', now()) + interval '1 day',
        2, 0, 80000, 'FULL');
SELECT setval(pg_get_serial_sequence('carpool_trips', 'id'), (SELECT max(id) FROM carpool_trips));

INSERT INTO carpool_bookings (id, trip_id, passenger_id, seats, pickup_text, pickup_lat, pickup_lng, status) VALUES
 (1, 1, 2, 2, 'Cổng Parabol, ĐHBK', 21.00470, 105.84270, 'CONFIRMED'),
 (2, 3, 3, 1, 'Thư viện Tạ Quang Bửu', 21.00420, 105.84610, 'CONFIRMED'),
 (3, 3, 4, 1, 'Cổng Trần Đại Nghĩa', 21.00330, 105.84500, 'CONFIRMED');
SELECT setval(pg_get_serial_sequence('carpool_bookings', 'id'), (SELECT max(id) FROM carpool_bookings));

COMMIT;

-- Kiểm tra nhanh khoảng cách (Haversine, km) từ điểm đón chuẩn tới từng tài xế:
-- SELECT u.email,
--        round((6371 * 2 * asin(sqrt(
--            power(sin(radians(d.lat - 21.00500) / 2), 2) +
--            cos(radians(21.00500)) * cos(radians(d.lat)) *
--            power(sin(radians(d.lng - 105.84300) / 2), 2))))::numeric, 2) AS km
-- FROM driver_profiles d JOIN users u ON u.id = d.user_id
-- WHERE d.lat IS NOT NULL ORDER BY km;
