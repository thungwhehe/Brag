package com.example.Brag.location;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.Mockito.when;

import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;
import com.example.Brag.user.DriverProfile;
import com.example.Brag.user.DriverProfileRepository;
import com.example.Brag.user.Role;
import com.example.Brag.user.User;
import com.example.Brag.user.VehicleType;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.mockito.Mock;
import org.mockito.junit.jupiter.MockitoExtension;
import org.springframework.http.HttpStatus;

@ExtendWith(MockitoExtension.class)
class LocationServiceTest {

    @Mock
    private DriverProfileRepository driverProfileRepository;

    private LocationService service;

    @BeforeEach
    void setUp() {
        service = new LocationService(driverProfileRepository);
    }

    @Test
    void updateLocation_writesCoordinatesAndTimestamp() {
        DriverProfile profile = profile(5L);
        when(driverProfileRepository.findById(5L)).thenReturn(Optional.of(profile));

        service.updateLocation(5L, 21.0055, 105.8432);

        assertThat(profile.getLat()).isEqualTo(21.0055);
        assertThat(profile.getLng()).isEqualTo(105.8432);
        assertThat(profile.getLocationUpdatedAt()).isNotNull();
    }

    @Test
    void updateLocation_unknownDriver_returns404() {
        when(driverProfileRepository.findById(999L)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.updateLocation(999L, 21.0055, 105.8432))
                .isInstanceOfSatisfying(ApiException.class, ex -> {
                    assertThat(ex.getStatus()).isEqualTo(HttpStatus.NOT_FOUND);
                    assertThat(ex.getCode()).isEqualTo(ErrorCodes.NOT_FOUND);
                });
    }

    private static DriverProfile profile(Long id) {
        User user = new User("taixe" + id + "@brag.local", "hash", "Tài xế " + id, "0910000000", Role.DRIVER);
        user.setId(id);
        DriverProfile profile = new DriverProfile(user, "29A-111.11", VehicleType.CAR_4);
        profile.setUserId(id);
        return profile;
    }
}
