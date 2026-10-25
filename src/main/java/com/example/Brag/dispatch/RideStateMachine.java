package com.example.Brag.dispatch;

public class RideStateMachine {

    public static RideStatus next(RideStatus currentStatus, RideAction action) {
        if (currentStatus == RideStatus.SEARCHING && action == RideAction.DISPATCH) {
            return RideStatus.DISPATCHING;
        }
        if (currentStatus == RideStatus.DISPATCHING && action == RideAction.DISPATCH) {
            return RideStatus.DISPATCHING; // Mời tài xế tiếp theo hoặc mở rộng bán kính
        }
        if (currentStatus == RideStatus.DISPATCHING && action == RideAction.ACCEPT) {
            return RideStatus.ACCEPTED;
        }
        if (currentStatus == RideStatus.ACCEPTED && action == RideAction.ARRIVE) {
            return RideStatus.ARRIVED;
        }
        if (currentStatus == RideStatus.ARRIVED && action == RideAction.START) {
            return RideStatus.IN_PROGRESS;
        }
        if (currentStatus == RideStatus.IN_PROGRESS && action == RideAction.COMPLETE) {
            return RideStatus.COMPLETED;
        }
        if ((currentStatus == RideStatus.SEARCHING || currentStatus == RideStatus.DISPATCHING)
                && action == RideAction.NO_DRIVER) {
            return RideStatus.CANCELLED;
        }
        if ((currentStatus == RideStatus.SEARCHING || currentStatus == RideStatus.DISPATCHING || currentStatus == RideStatus.ACCEPTED)
                && action == RideAction.CANCEL_BY_PASSENGER) {
            return RideStatus.CANCELLED;
        }

        // Chuyển trạng thái không hợp lệ -> ném ngoại lệ
        throw new RuntimeException("INVALID_STATE_TRANSITION");
    }
}