import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../core/models.dart';
import '../../core/ui/theme.dart';
import '../../core/ui/widgets.dart';
import 'carpool_repository.dart';

/// The same departure, fare and capacity appear before and after opening a trip.
class CarpoolTripCard extends StatelessWidget {
  const CarpoolTripCard(this.trip, {super.key, this.onOpen});
  final CarpoolTrip trip;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final driver = trip.driver;
    final name = driver['fullName'] as String? ?? 'Tài xế';
    final details = [
      if (driver['vehiclePlate'] != null) driver['vehiclePlate'],
      if (onOpen == null && driver['phone'] != null) driver['phone'],
    ];
    final headline = Theme.of(context).textTheme.titleMedium
        ?.copyWith(fontWeight: FontWeight.w700, letterSpacing: -.4);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
              color: brandTint,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('HH:mm').format(trip.departure),
                          style: headline,
                        ),
                        Text(
                          DateFormat('dd/MM/yyyy').format(trip.departure),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          money(trip.price),
                          style: headline?.copyWith(color: brandGreen),
                        ),
                        Text(
                          'mỗi chỗ',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  RouteSummary(from: trip.origin, to: trip.destination),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      StatusBadge(
                        carpoolStatus(trip.status),
                        neutral:
                            trip.status == 'FULL' || trip.status == 'COMPLETED',
                        error: trip.status == 'CANCELLED',
                      ),
                      Text(
                        'Còn ${trip.seats}/${trip.totalSeats} chỗ',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                  const Divider(height: 24),
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 18,
                        backgroundColor: softFill,
                        child: Text(
                          initials(name),
                          style: const TextStyle(
                            color: brandGreen,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (details.isNotEmpty)
                              Text(
                                details.join(' · '),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                      if (onOpen != null)
                        const Icon(
                          Icons.arrow_forward_rounded,
                          color: brandGreen,
                          semanticLabel: 'Xem chuyến',
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CarpoolBookingCard extends StatelessWidget {
  const CarpoolBookingCard(this.booking, {super.key, required this.onOpen});
  final CarpoolBooking booking;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusBadge(
                  carpoolStatus(booking.status),
                  error: booking.status == 'CANCELLED',
                ),
                Text(
                  'Mã đặt chỗ #${booking.id}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '${booking.routeLabel} · ${booking.seats} chỗ',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            Text(
              'Đón tại ${booking.pickup.label}',
              style: const TextStyle(color: muted),
            ),
            const Divider(height: 24),
            Row(
              children: [
                Expanded(
                  child: Text(
                    money(booking.totalPrice),
                    style: const TextStyle(
                      color: brandGreen,
                      fontWeight: FontWeight.w700,
                      fontSize: 18,
                    ),
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_rounded,
                  color: brandGreen,
                  semanticLabel: 'Xem chuyến',
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
