
package com.example.Brag.dispatch;
import com.example.Brag.common.error.ApiException;
import com.example.Brag.common.error.ErrorCodes;

import org.junit.jupiter.api.Assertions;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

public class RideStateMachineTest {

    @ParameterizedTest
    @CsvSource({
            // SEARCHING: 7 truong hop
            "SEARCHING, DISPATCH, DISPATCHING",
            "SEARCHING, ACCEPT, ERROR",
            "SEARCHING, ARRIVE, ERROR",
            "SEARCHING, START, ERROR",
            "SEARCHING, COMPLETE, ERROR",
            "SEARCHING, CANCEL_BY_PASSENGER, CANCELLED",
            "SEARCHING, NO_DRIVER, CANCELLED",

            // DISPATCHING: 7 truong hop
            "DISPATCHING, DISPATCH, DISPATCHING",
            "DISPATCHING, ACCEPT, ACCEPTED",
            "DISPATCHING, ARRIVE, ERROR",
            "DISPATCHING, START, ERROR",
            "DISPATCHING, COMPLETE, ERROR",
            "DISPATCHING, CANCEL_BY_PASSENGER, CANCELLED",
            "DISPATCHING, NO_DRIVER, CANCELLED",

            // ACCEPTED: 7 truong hop
            "ACCEPTED, DISPATCH, ERROR",
            "ACCEPTED, ACCEPT, ERROR",
            "ACCEPTED, ARRIVE, ARRIVED",
            "ACCEPTED, START, ERROR",
            "ACCEPTED, COMPLETE, ERROR",
            "ACCEPTED, CANCEL_BY_PASSENGER, CANCELLED",
            "ACCEPTED, NO_DRIVER, ERROR",

            // ARRIVED: 7 truong hop
            "ARRIVED, DISPATCH, ERROR",
            "ARRIVED, ACCEPT, ERROR",
            "ARRIVED, ARRIVE, ERROR",
            "ARRIVED, START, IN_PROGRESS",
            "ARRIVED, COMPLETE, ERROR",
            "ARRIVED, CANCEL_BY_PASSENGER, ERROR",
            "ARRIVED, NO_DRIVER, ERROR",

            // IN_PROGRESS: 7 truong hop
            "IN_PROGRESS, DISPATCH, ERROR",
            "IN_PROGRESS, ACCEPT, ERROR",
            "IN_PROGRESS, ARRIVE, ERROR",
            "IN_PROGRESS, START, ERROR",
            "IN_PROGRESS, COMPLETE, COMPLETED",
            "IN_PROGRESS, CANCEL_BY_PASSENGER, ERROR",
            "IN_PROGRESS, NO_DRIVER, ERROR",

            // COMPLETED: 7 truong hop
            "COMPLETED, DISPATCH, ERROR",
            "COMPLETED, ACCEPT, ERROR",
            "COMPLETED, ARRIVE, ERROR",
            "COMPLETED, START, ERROR",
            "COMPLETED, COMPLETE, ERROR",
            "COMPLETED, CANCEL_BY_PASSENGER, ERROR",
            "COMPLETED, NO_DRIVER, ERROR",

            // CANCELLED: 7 truong hop
            "CANCELLED, DISPATCH, ERROR",
            "CANCELLED, ACCEPT, ERROR",
            "CANCELLED, ARRIVE, ERROR",
            "CANCELLED, START, ERROR",
            "CANCELLED, COMPLETE, ERROR",
            "CANCELLED, CANCEL_BY_PASSENGER, ERROR",
            "CANCELLED, NO_DRIVER, ERROR"
    })

    void testNextState(
            RideStatus from,
            RideAction action,
            String expected) {

        if ("ERROR".equals(expected)) {
            ApiException ex = Assertions.assertThrows(
                    ApiException.class,
                    () -> RideStateMachine.next(from, action)
            );

            Assertions.assertEquals(
                    ErrorCodes.INVALID_STATE_TRANSITION,
                    ex.getCode()
            );
        } else {
            Assertions.assertEquals(
                    RideStatus.valueOf(expected),
                    RideStateMachine.next(from, action)
            );
        }
    }
}
