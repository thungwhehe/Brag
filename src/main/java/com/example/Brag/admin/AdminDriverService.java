package com.example.Brag.admin;

import com.example.Brag.admin.dto.CreateDriverRequest;
import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.common.web.PageResponse;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.UserRepository;
import com.example.Brag.user.dto.DriverProfileResponse;
import jakarta.persistence.criteria.Join;
import jakarta.persistence.criteria.Predicate;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.core.NestedExceptionUtils;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Page;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Sort;
import org.springframework.data.jpa.domain.Specification;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

@Service
public class AdminDriverService {

    static final int MAX_PAGE_SIZE = 100;

    private final UserRepository userRepository;
    private final DriverProfileRepository driverProfileRepository;
    private final PasswordEncoder passwordEncoder;
    private final ApplicationEventPublisher events;

    public AdminDriverService(UserRepository userRepository, DriverProfileRepository driverProfileRepository,
                              PasswordEncoder passwordEncoder, ApplicationEventPublisher events) {
        this.userRepository = userRepository;
        this.driverProfileRepository = driverProfileRepository;
        this.passwordEncoder = passwordEncoder;
        this.events = events;
    }

    /**
     * UC-03: Admin tạo tài khoản tài xế. Tài khoản mới chưa được duyệt và đang offline.
     * Biển số lưu dạng chữ hoa, bỏ khoảng trắng hai đầu; so trùng sau khi bỏ mọi khoảng trắng.
     */
    @Transactional
    public DriverProfileResponse createDriver(CreateDriverRequest request) {
        String email = request.email().trim().toLowerCase(Locale.ROOT);
        String plate = request.vehiclePlate().trim().toUpperCase(Locale.ROOT);
        if (userRepository.existsByEmailIgnoreCase(email)) {
            throw emailExists();
        }
        if (driverProfileRepository.existsByNormalizedPlate(normalizePlate(plate))) {
            throw plateExists();
        }

        User user = new User(email, passwordEncoder.encode(request.password()), request.fullName().trim(),
                request.phone(), Role.DRIVER);
        try {
            userRepository.saveAndFlush(user);
            DriverProfile profile = driverProfileRepository.saveAndFlush(
                    new DriverProfile(user, plate, request.vehicleType()));
            return DriverProfileResponse.from(profile);
        } catch (DataIntegrityViolationException e) {
            // Hai Admin tạo cùng lúc: unique index trong DB là lớp chặn cuối
            String cause = String.valueOf(NestedExceptionUtils.getMostSpecificCause(e).getMessage());
            throw cause.contains("ux_driver_plate") ? plateExists() : emailExists();
        }
    }

    /** Danh sách tài xế, lọc tùy chọn theo approved, online và q (tên, email, biển số). Cũ nhất trước. */
    @Transactional(readOnly = true)
    public PageResponse<DriverProfileResponse> listDrivers(Boolean approved, Boolean online, String q,
                                                           int page, int size) {
        PageRequest pageable = PageRequest.of(Math.max(page, 0), Math.clamp(size, 1, MAX_PAGE_SIZE),
                Sort.by("createdAt").ascending());
        Page<DriverProfile> result = driverProfileRepository.findAll(filter(approved, online, q), pageable);
        return PageResponse.of(result, DriverProfileResponse::from);
    }

    /**
     * Duyệt hoặc thu hồi duyệt. Thu hồi thì chuyển luôn tài xế sang offline,
     * vì DB không cho tài xế chưa duyệt online (ck_driver_online_requires_approval).
     */
    @Transactional
    public DriverProfileResponse setApproval(Long driverId, boolean approved) {
        DriverProfile profile = driverProfileRepository.findById(driverId)
                .orElseThrow(() -> ApiException.notFound("Không tìm thấy tài xế"));
        boolean newlyApproved = approved && !profile.isApproved();
        profile.setApproved(approved);
        if (!approved) {
            profile.setOnline(false);
        }
        if (newlyApproved) {
            // Thông báo DRIVER_APPROVED (FR-31); duyệt lại tài xế đã duyệt thì không báo lần nữa
            events.publishEvent(new DriverApprovedEvent(driverId));
        }
        return DriverProfileResponse.from(profile);
    }

    static String normalizePlate(String plate) {
        return plate.replaceAll("\\s+", "").toUpperCase(Locale.ROOT);
    }

    private static Specification<DriverProfile> filter(Boolean approved, Boolean online, String q) {
        return (root, query, cb) -> {
            List<Predicate> predicates = new ArrayList<>();
            if (approved != null) {
                predicates.add(cb.equal(root.get("approved"), approved));
            }
            if (online != null) {
                predicates.add(cb.equal(root.get("online"), online));
            }
            if (q != null && !q.isBlank()) {
                Join<DriverProfile, User> user = root.join("user");
                String text = "%" + q.trim().toLowerCase(Locale.ROOT) + "%";
                String plate = "%" + normalizePlate(q) + "%";
                predicates.add(cb.or(
                        cb.like(cb.lower(user.get("fullName")), text),
                        cb.like(cb.lower(user.get("email")), text),
                        cb.like(cb.upper(cb.function("replace", String.class, root.get("vehiclePlate"),
                                cb.literal(" "), cb.literal(""))), plate)));
            }
            return cb.and(predicates.toArray(Predicate[]::new));
        };
    }

    private static ApiException emailExists() {
        return ApiException.conflict(ErrorCodes.EMAIL_ALREADY_EXISTS, "Email đã được sử dụng");
    }

    private static ApiException plateExists() {
        return ApiException.conflict(ErrorCodes.PLATE_ALREADY_EXISTS, "Biển số xe đã được đăng ký");
    }
}
