# DỰ ÁN BRAG - GROUP 16

Tài liệu hướng dẫn cài đặt môi trường, cấu hình dự án và quy chuẩn làm việc (Git Workflow) cho các thành viên trong nhóm.

Chạy thử nhanh (Docker, dữ liệu mẫu, tài khoản demo, ứng dụng Flutter, kiểm thử, lỗi thường gặp): xem [docs/install.md](docs/install.md). Schema CSDL đầy đủ: [db/schema.sql](db/schema.sql).

---

## I. Yêu cầu hệ thống và Công nghệ sử dụng

### 1. Phần mềm và Công cụ bắt buộc
* **IDE**: IntelliJ IDEA (Khuyến nghị kích hoạt bản Ultimate thông qua EduMail).
* **JDK**: Java 21 (Bắt buộc đúng phiên bản).
* **Docker Desktop**: chạy PostgreSQL và app (không cần cài PostgreSQL riêng, xem mục III).
* **API Testing Tool**: Postman.

### 2. Danh mục công nghệ dự án
* **Core Framework**: Spring Boot
* **Modules**:
    * Spring WebMVC
    * Spring Data JPA
    * Spring Validation
    * JSON Web Token (JWT)
* **Database**: PostgreSQL

---

## II. Cấu hình xác thực GitLab và Clone dự án

Thành viên thực hiện liên kết tài khoản thông qua Personal Access Token để đồng bộ mã nguồn trực tiếp từ IDE.

### Bước 1: Khởi tạo Token trên GitLab
1. Truy cập GitLab: `https://gitlab.nqtuan0192.me`
2. Chọn biểu tượng **User Avatar** (góc trên bên phải) -> **Edit profile** -> chọn mục **Access Tokens** ở menu bên trái.
3. Điền thông tin tạo token:
    * **Token name**: Đặt tên đại diện (Ví dụ: `IntelliJ-Token`).
    * **Scopes**: Tích chọn `read_repository`,`write_repository`,`read_user`,`api`
4. Chọn **Create personal access token** và sao lưu chuỗi Token được cấp phát (Token chỉ hiển thị một lần duy nhất).

### Bước 2: Tích hợp vào IntelliJ IDEA và Clone dự án
1. Khởi động IntelliJ -> chọn **Settings** (hoặc tổ hợp phím `Ctrl + Alt + S` trên Windows) -> tìm đến mục **Version Control** -> **GitLab**.
2. Chọn biểu tượng dấu cộng (`+` - Add Account):
    * **Server**: `https://gitlab.nqtuan0192.me`
    * **Token**: Dán mã Token đã lưu ở Bước 1.
    * Chọn **Log In**.
3. Sau khi xác thực thành công:
    * Chọn **File** -> **New** -> **Project from Version Control...**
    * Chọn dự án: `group16/brag` -> bấm **Clone**.

---

## III. Chạy dự án bằng Docker

Chỉ cần cài **Docker Desktop**. Không cần cài PostgreSQL; build và unit test không cần cơ sở dữ liệu.

### 1. Chạy cả app và cơ sở dữ liệu

```bash
docker compose up --build          # lần đầu mất vài phút để tải thư viện
```

- API: `http://localhost:8080`. PostgreSQL 16: `localhost:55432` (cổng lạ để không đụng PostgreSQL hay container khác trên máy), database `brag_db`, user và mật khẩu `postgres`.
- Bảng do Flyway tạo tự động từ `src/main/resources/db/migration` khi app khởi động; Hibernate chỉ kiểm tra (`ddl-auto=validate`). Không sửa file migration đã gộp vào `main`, mỗi thay đổi schema là một file `V<n>__<mo_ta>.sql` mới.
- Nạp dữ liệu mẫu (mật khẩu mọi tài khoản `Brag@123`), chạy sau khi app đã khởi động:

  ```bash
  docker compose --profile seed run --rm seed
  ```

- Dừng: `docker compose down`. Xóa sạch dữ liệu để làm lại từ đầu: `docker compose down -v`.
- Muốn đổi cổng hoặc mật khẩu: chép `.env.example` thành `.env` rồi sửa. File `.env` không được commit.

### 2. Lập trình trong IntelliJ

Chỉ bật cơ sở dữ liệu bằng Docker, còn app chạy trong IntelliJ để debug:

```bash
docker compose up -d db
```

Sau đó mở `BragApplication.java` → **Run**. Cấu hình mặc định trong `application.properties` đã trỏ đúng tới DB này.

### 3. Build và kiểm thử

| Lệnh | Cần gì? | Ghi chú |
|---|---|---|
| `./gradlew build` | Không | Biên dịch và chạy unit test |
| `./gradlew test` | Không | Chỉ unit test; báo cáo ở `build/reports/tests/test/index.html` |
| `./gradlew integrationTest` | Docker đang chạy | Các test gắn `@Tag("integration")`; Testcontainers tự bật PostgreSQL 16 riêng (không dùng DB dev ở cổng 55432) |
| `./gradlew test integrationTest jacocoTestReport` | Docker đang chạy | **Bắt buộc chạy trước khi mở Merge Request** (nhóm không có CI); độ phủ ở `build/reports/jacoco/test/html/index.html` |

**Viết integration test mới:** kế thừa `com.example.Brag.support.IntegrationTestBase` (đã có `@Tag("integration")`,
`@SpringBootTest`, MockMvc, PostgreSQL container). Tạo dữ liệu bằng helper thay vì dựa vào seed:
`createAdmin()`, `createPassenger()`, `createDriver()` (đã duyệt, CAR_4), `createDriver(VehicleType)`, `createUnapprovedDriver()`.
Mỗi helper trả về `TestUser(id, email, role, bearer)`; gửi kèm token bằng `withAuth(post("/api/v1/..."), user)`.
Mật khẩu mọi tài khoản là `Brag@123`. DB dùng chung cả lần chạy, không rollback, nên email/biển số luôn lấy từ
`uniqueEmail(...)`, `uniquePlate()`, `uniqueSuffix()`. Ví dụ: `CarpoolTripIT`, `AdminDriverIT`.

Trên Windows dùng `gradlew.bat` thay cho `./gradlew`.

---

## IV. Quy chuẩn Git Workflow

### Quy tắc chung
* Nhánh `main` là nhánh nguồn chuẩn cuối cùng, được bảo vệ (Protected Branch).
* **Nghiêm cấm commit hoặc push trực tiếp mã nguồn lên nhánh `main`**.
* Toàn bộ các tác vụ chức năng đều phải được phát triển trên nhánh riêng biệt và gộp vào hệ thống thông qua Merge Request (MR).

---

### Quy trình thực hiện chức năng

#### 1. Tạo nhánh tính năng
Mỗi thành viên khi tiếp nhận công việc cần khởi tạo một nhánh mới từ nhánh `main` được cập nhật mới nhất.
Quy ước đặt tên nhánh: `feature/<ten-tinh-nang>` (Ví dụ: `feature/login`, `feature/user-management`).

Thực hiện trong Terminal:
```bash
# Cập nhật code mới nhất từ nhánh main
git checkout main
git pull origin main

# Tạo và chuyển sang nhánh làm việc mới
git checkout -b feature/<ten-tinh-nang>
```

#### 2. Lập trình và Kiểm thử cục bộ
* Triển khai code theo nhiệm vụ được giao.
* **Yêu cầu bắt buộc**: Chạy dự án và kiểm thử toàn bộ các API liên quan trên Postman, đảm bảo hoạt động chính xác và không phát sinh lỗi trước khi commit.

#### 3. Commit và Push mã nguồn
Sau khi kiểm thử hoàn tất:
```bash
git add .
git commit -m "feat: mo ta ngan gon ve chuc nang vua phat trien"
git push -u origin feature/<ten-tinh-nang>
```

#### 4. Khởi tạo Merge Request (MR)
Sau khi push thành công, hệ thống GitLab trên Terminal sẽ trả về thông báo kèm đường dẫn khởi tạo:

```text
remote: To create a merge request for feature/<ten-tinh-nang>, visit:
remote:   https://gitlab.nqtuan0192.me/group16/brag/-/merge_requests/new?merge_request%5Bsource_branch%5D=feature%2F<ten-tinh-nang>
```

Các bước hoàn tất Merge Request:
1. Nhấn giữ phím `Ctrl` và nhấp chuột vào đường link trên Terminal để chuyển đến giao diện tạo MR trên trình duyệt.
2. Kiểm tra các trường thông tin:
    * **Source branch**: Nhánh tính năng của bạn.
    * **Target branch**: `main`.
    * **Title**: Tên chức năng ngắn gọn, rõ ràng.
    * **Assignee**: Gán cho Nhóm trưởng / Quản trị viên dự án chịu trách nhiệm duyệt.
3. Chọn **Create merge request**.
4. Quản trị viên sẽ tiến hành đánh giá mã nguồn (Code Review) và xử lý gộp mã nguồn vào nhánh `main`.

---

## V. Bảng giá cước dịch vụ (Pricing Table - FR-04, FR-28)

Bảng giá cước cơ sở cho 3 loại phương tiện (quản lý bởi TV3 · Huy Quang):

| Loại xe (`vehicleType`) | Giá mở cửa (`baseFare`) | Đơn giá mỗi km (`perKmRate`) | Ví dụ 2,81 km (hệ số 1,0) | Ví dụ 2,81 km (hệ số 1,3) |
|---|---|---|---|---|
| `MOTORBIKE` (Xe máy) | 10.000 VND | 5.000 VND/km | 25.000 VND | 32.000 VND |
| `CAR_4` (Ô tô 4 chỗ) | 12.000 VND | 9.000 VND/km | 38.000 VND | 49.000 VND |
| `CAR_7` (Ô tô 7 chỗ) | 15.000 VND | 11.000 VND/km | 46.000 VND | 60.000 VND |

### Công thức tính cước
$$\text{Cước} = \left\lceil \frac{(\text{Giá mở cửa} + \text{km} \times \text{Đơn giá}) \times \text{Hệ số cao điểm}}{1.000} \right\rceil \times 1.000$$

- **Làm tròn**: Làm tròn lên đến 1.000 VND gần nhất (khớp hợp đồng Postman Collection).
- **Hệ số giá cao điểm (`surgeMultiplier`)**:
  - Tỉ lệ nhu cầu / nguồn cung: $r = \frac{\text{Demand}}{\text{Supply}}$
  - Nếu $r \le 1,0$: $\text{surgeMultiplier} = 1,0$
  - Nếu $r > 1,0$: $\text{surgeMultiplier} = \min(2,0, \text{round}(1,0 + 0,5 \times (r - 1,0), 1))$
- **Cấu hình**: Các tham số giá có thể tùy chỉnh trong `application.properties` qua tiền tố `brag.pricing.rates.<VEHICLE_TYPE>`.
