// app_enums.dart

enum TransactionType {
  payment('Payment'),
  refund('Refund'),
  discount('Discount / Write-off'),
  adjustment('Adjustment');

  final String label;
  const TransactionType(this.label);
}

enum Gender {
  male('Male'),
  female('Female'),
  other('Other');

  final String label;
  const Gender(this.label);
}

enum PaymentMethod {
  cash('Cash'),
  upi('UPI'),
  card('Card'),
  bankTransfer('Bank Transfer'),
  none('None');

  final String label;
  const PaymentMethod(this.label);
}

enum AppThemeMode {
  light('Light Mode'),
  dark('Dark Mode'),
  system('System Default');

  final String label;
  const AppThemeMode(this.label);
}

enum AttendanceSource {
  manual('Manual'),
  qr('QR Code'),
  face('Face ID');

  final String label;
  const AttendanceSource(this.label);
}

enum MembershipStatus {
  active('Active'),
  expired('Expired'),
  pending('Pending'),
  frozen('Frozen');

  final String label;
  const MembershipStatus(this.label);
}
