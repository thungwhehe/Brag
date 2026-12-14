import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'carpool_repository.dart';

const _figures = [FontFeature.tabularFigures()];

/// A trip: a scannable row in the list ([onOpen] set), or the head of the
/// trip page. Departure, fare and free seats read the same in both.
class CarpoolTripCard extends StatelessWidget {
  const CarpoolTripCard(this.trip, {super.key, this.onOpen});
  final CarpoolTrip trip;
  final VoidCallback? onOpen;

  String get _driverName => trip.driver['fullName'] as String? ?? 'Tài xế';
  String? get _plate => trip.driver['vehiclePlate'] as String?;

  Widget _status() => StatusBadge(
    carpoolStatus(trip.status),
    neutral: trip.status == 'FULL' || trip.status == 'COMPLETED',
    error: trip.status == 'CANCELLED',
  );

  Widget _seats() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      SeatMeter(free: trip.seats, total: trip.totalSeats),
      const SizedBox(width: 3),
      Text(
        'Còn ${trip.seats}/${trip.totalSeats} chỗ',
        style: const TextStyle(color: muted, fontSize: 13),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) =>
      onOpen == null ? _header(context) : _row(context);

  Widget _row(BuildContext context) {
    Widget point(String text, {bool destination = false}) => Row(
      children: [
        RouteDot(destination: destination, size: 7),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          ),
        ),
      ],
    );
    final closed = !trip.canBook;
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Opacity(
          opacity: closed && trip.status != 'IN_PROGRESS' ? .55 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 56,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('HH:mm').format(trip.departure),
                          style: const TextStyle(
                            fontSize: 17,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            fontFeatures: _figures,
                          ),
                        ),
                        Text(
                          DateFormat('dd/MM').format(trip.departure),
                          style: const TextStyle(
                            color: muted,
                            fontSize: 12,
                            fontFeatures: _figures,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      children: [
                        point(trip.origin.label),
                        const SizedBox(height: 4),
                        point(trip.destination.label, destination: true),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        money(trip.price),
                        style: const TextStyle(
                          fontSize: 15,
                          height: 1.4,
                          fontWeight: FontWeight.w700,
                          fontFeatures: _figures,
                        ),
                      ),
                      const Text(
                        'mỗi chỗ',
                        style: TextStyle(color: muted, fontSize: 12),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(left: 66),
                child: Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (_plate case final plate?) LicensePlate(plate),
                    Text(
                      _driverName,
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                    _seats(),
                    // Open trips are the normal case; only other states
                    // need a word.
                    if (trip.status != 'OPEN') _status(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final phone = trip.driver['phone'] as String?;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                DateFormat('dd/MM/yyyy').format(trip.departure),
                style: const TextStyle(color: muted, fontFeatures: _figures),
              ),
            ),
            _status(),
          ],
        ),
        const SizedBox(height: 12),
        RouteSummary(
          from: trip.origin,
          to: trip.destination,
          fromTime: DateFormat('HH:mm').format(trip.departure),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    money(trip.price),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const Text(
                    'mỗi chỗ',
                    style: TextStyle(color: muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            _seats(),
          ],
        ),
        const Divider(height: 28),
        Row(
          children: [
            const PersonAvatar(size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _driverName,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (phone != null)
                    Text(
                      phone,
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                ],
              ),
            ),
            if (_plate case final plate?) LicensePlate(plate, large: true),
          ],
        ),
      ],
    );
  }
}

class CarpoolBookingCard extends StatelessWidget {
  const CarpoolBookingCard(this.booking, {super.key, required this.onOpen});
  final CarpoolBooking booking;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onOpen,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${booking.routeLabel} · ${booking.seats} chỗ',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Đón tại ${booking.pickup.label}',
                  style: const TextStyle(color: muted, fontSize: 13),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    StatusBadge(
                      carpoolStatus(booking.status),
                      error: booking.status == 'CANCELLED',
                      neutral: booking.status == 'COMPLETED',
                    ),
                    Text(
                      'Mã đặt chỗ #${booking.id}',
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Text(
            money(booking.totalPrice),
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 15,
              fontFeatures: _figures,
            ),
          ),
          const Icon(
            Icons.chevron_right_rounded,
            color: muted,
            semanticLabel: 'Xem chuyến',
          ),
        ],
      ),
    ),
  );
}
