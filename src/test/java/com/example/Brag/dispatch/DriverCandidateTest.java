package com.example.Brag.dispatch;

import org.junit.jupiter.api.Test;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.assertj.core.api.Assertions.within;

class DriverCandidateTest {

    @Test
    void scoreCombinesDistanceAndSevenDayRejectionRate() {
        DriverCandidate candidate = new DriverCandidate(10L, 0.06, 0.10);

        assertThat(candidate.getScore()).isCloseTo(0.26, within(0.000001));
    }

    @Test
    void lowerScoreSortsFirstAndDriverIdBreaksTiesDeterministically() {
        DriverCandidate low = new DriverCandidate(2L, 0.5, 0.0);
        DriverCandidate high = new DriverCandidate(1L, 0.6, 0.0);
        DriverCandidate sameScoreLowerId = new DriverCandidate(1L, 1.0, 0.0);
        DriverCandidate sameScoreHigherId = new DriverCandidate(2L, 1.0, 0.0);

        assertThat(low.compareTo(high)).isNegative();
        assertThat(sameScoreLowerId.compareTo(sameScoreHigherId)).isNegative();
    }

    @Test
    void rejectsInvalidCandidateInput() {
        assertThatThrownBy(() -> new DriverCandidate(null, 1.0, 0.0))
                .isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> new DriverCandidate(1L, -1.0, 0.0))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new DriverCandidate(1L, 1.0, 1.1))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
