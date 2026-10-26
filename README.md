# DỰ ÁN BRAG - GROUP 16

Tài liệu hướng dẫn cài đặt môi trường, cấu hình dự án và quy chuẩn làm việc (Git Workflow) cho các thành viên trong nhóm.

---

## I. Yêu cầu hệ thống và Công nghệ sử dụng

### 1. Phần mềm và Công cụ bắt buộc
* **IDE**: IntelliJ IDEA (Khuyến nghị kích hoạt bản Ultimate thông qua EduMail).
* **JDK**: Java 21 (Bắt buộc đúng phiên bản).
* **Database**: PostgreSQL.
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

## III. Cấu hình cục bộ và Khởi chạy dự án

### 1. Cơ sở dữ liệu

**Cách 1 (khuyến nghị): Docker Compose.** Cần cài Docker Desktop. Tại thư mục gốc dự án:

```bash
docker compose up -d        # bật PostgreSQL 16: DB brag_db, user postgres, mật khẩu postgres
docker compose down -v      # xóa sạch DB khi muốn làm lại từ đầu
```

Cấu hình mặc định trong `application.properties` khớp sẵn với Docker Compose, không cần sửa gì.

**Cách 2: PostgreSQL tự cài trên máy.** Tạo database `brag_db`, rồi đặt biến môi trường thay vì sửa `application.properties` (để không commit mật khẩu cá nhân lên repo). Trong IntelliJ: Run → Edit Configurations → BragApplication → Environment variables:

```text
DB_URL=jdbc:postgresql://localhost:5432/brag_db;DB_USERNAME=postgres;DB_PASSWORD=mat_khau_cua_ban
```

**Schema và dữ liệu mẫu.** Bảng do Flyway tạo tự động từ `src/main/resources/db/migration` ở lần chạy đầu tiên; Hibernate chỉ kiểm tra (`ddl-auto=validate`). Không sửa file migration đã gộp vào `main`, mỗi thay đổi schema là một file `V<n>__<mo_ta>.sql` mới. Nạp dữ liệu mẫu (mật khẩu mọi tài khoản: `Brag@123`):

```bash
docker compose exec -T db psql -U postgres -d brag_db < db/seed/seed_dev.sql
```

### 2. Thực thi ứng dụng
1. Chờ IntelliJ hoàn tất quá trình tải và lập chỉ mục các thư viện phụ thuộc (Dependencies).
2. Điều hướng đến: `src/main/java/.../BragApplication.java`.
3. Nhấp chuột phải vào file và chọn **Run 'BragApplication'**.
4. Kiểm tra trạng thái hoạt động thông qua Postman hoặc trình duyệt tại địa chỉ: `http://localhost:8080`.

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