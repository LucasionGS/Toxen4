import "package:flutter_test/flutter_test.dart";
import "package:toxen/components/notifications/toast_queue.dart";

void main() {
  test("shows up to the limit and queues the rest", () {
    final queue = ToastQueue<int>(limit: 2);
    expect(queue.add(1), isTrue);
    expect(queue.add(2), isTrue);
    expect(queue.add(3), isFalse);
    expect(queue.add(4), isFalse);
    expect(queue.shown, [1, 2]);
    expect(queue.waiting, [3, 4]);
  });

  test("closing a toast promotes the oldest waiting ones", () {
    final queue = ToastQueue<int>(limit: 2)
      ..add(1)
      ..add(2)
      ..add(3)
      ..add(4);
    expect(queue.remove((item) => item == 1), [3]);
    expect(queue.shown, [2, 3]);
    expect(queue.waiting, [4]);
  });

  test("removing a waiting toast promotes nothing", () {
    final queue = ToastQueue<int>(limit: 1)
      ..add(1)
      ..add(2);
    expect(queue.remove((item) => item == 2), isEmpty);
    expect(queue.shown, [1]);
    expect(queue.waiting, isEmpty);
  });

  test("update keeps the place of shown and waiting toasts", () {
    final queue = ToastQueue<int>(limit: 1)
      ..add(1)
      ..add(2);
    expect(queue.update((item) => item == 2, (item) => item * 10), isTrue);
    expect(queue.update((item) => item == 9, (item) => item), isFalse);
    expect(queue.shown, [1]);
    expect(queue.waiting, [20]);
  });
}
