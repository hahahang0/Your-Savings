import 'package:flutter_test/flutter_test.dart';
import 'package:yoursavings/services/notification_service.dart';

void main() {
  test('local notification identifiers are stable and distinct', () {
    expect(
      NotificationService.notificationId('event-123'),
      NotificationService.notificationId('event-123'),
    );
    expect(
      NotificationService.notificationId('event-123'),
      isNot(NotificationService.notificationId('task-123')),
    );
  });
}
