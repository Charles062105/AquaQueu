class DeliverySlot {
  const DeliverySlot({
    required this.id,
    required this.date,
    required this.time,
    required this.capacity,
    required this.bookedCount,
    required this.isOpen,
  });

  final String id;
  final String date;
  final String time;
  final int capacity;
  final int bookedCount;
  final bool isOpen;

  bool get hasCapacity => isOpen && bookedCount < capacity;

  static String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}-'
      '${date.day.toString().padLeft(2, '0')}';

  static String timeKeyFor(int hour, int minute) =>
      '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';

  static String documentId(String date, String time) => '$date-$time';
}
