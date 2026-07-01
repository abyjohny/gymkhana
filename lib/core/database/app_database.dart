import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:gymkhana/core/enums/app_enums.dart';

part 'app_database.g.dart';

// 1. Organization Settings Profile
class OrganizationProfile extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get logoName => text().nullable()();
  TextColumn get phone => text().nullable()();
  TextColumn get address => text().nullable()();
  TextColumn get currencySymbol => text().withDefault(const Constant('\$'))();
  TextColumn get themeMode => textEnum<AppThemeMode>().withDefault(Constant(AppThemeMode.system.name))();
  TextColumn get timeZone => text().withDefault(const Constant('UTC'))();
  TextColumn get dateFormat => text().withDefault(const Constant('dd-MM-yyyy'))();
  TextColumn get currencyPosition => text().withDefault(const Constant('before'))(); // 'before' or 'after'
  
  @override
  Set<Column> get primaryKey => {id};
}

// 2. Members Table (Static Personal Info only)
class Members extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get membershipId => text().unique()(); // Format: GF-YYYY-XXXX
  TextColumn get fullName => text().withLength(min: 1, max: 100)();
  TextColumn get phone => text().withLength(min: 8, max: 15)();
  TextColumn get gender => textEnum<Gender>()();
  DateTimeColumn get dateOfBirth => dateTime().nullable()();
  TextColumn get emergencyContact => text()();
  TextColumn get address => text().nullable()();
  DateTimeColumn get joiningDate => dateTime()();
  TextColumn get photoName => text().nullable()(); // E.g., 'member_1.jpg'
  TextColumn get trainerName => text().nullable()();
  TextColumn get medicalNotes => text().nullable()();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()(); // Soft delete Support
}

// 3. Normalized Tags
class Tags extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().unique().withLength(min: 1, max: 50)();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

// 4. Member-to-Tags Junction Table
class MemberTags extends Table {
  IntColumn get memberId => integer().references(Members, #id, onDelete: KeyAction.cascade)();
  IntColumn get tagId => integer().references(Tags, #id, onDelete: KeyAction.cascade)();
  
  @override
  Set<Column> get primaryKey => {memberId, tagId};
}

// 5. Subscription Plans (Configurable Packages)
class Plans extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 50)();
  IntColumn get durationInMonths => integer()();
  IntColumn get price => integer()(); // Price in cents/paise (e.g. ₹999.00 -> 99900)
  IntColumn get joiningFee => integer().withDefault(const Constant(0))(); // Fee in cents/paise
  TextColumn get description => text().nullable()();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// 6. Memberships (Links Members to Plans over ranges of time)
class Memberships extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get memberId => integer().references(Members, #id)();
  IntColumn get planId => integer().references(Plans, #id)();
  DateTimeColumn get startDate => dateTime()();
  DateTimeColumn get endDate => dateTime()(); // Dynamic base end date (can be extended by freezes)
  IntColumn get price => integer()(); // Price locked in at subscription time (cents/paise)
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// 7. Membership Freezes (Log intervals of pauses)
class MembershipFreezes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get membershipId => integer().references(Memberships, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get freezeStartDate => dateTime()();
  DateTimeColumn get freezeEndDate => dateTime().nullable()(); // Null if current/active freeze
  TextColumn get reason => text().nullable()();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

// 8. Transactions (Double Entry / General Ledger Account)
class Transactions extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get membershipId => integer().references(Memberships, #id)();
  TextColumn get transactionType => textEnum<TransactionType>()();
  IntColumn get amount => integer()(); // In cents/paise. Positive for payments, negative for refunds/adjustments.
  DateTimeColumn get transactionDate => dateTime()();
  TextColumn get paymentMethod => textEnum<PaymentMethod>()();
  TextColumn get notes => text().nullable()();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// 9. Attendance
class Attendance extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get memberId => integer().references(Members, #id)();
  TextColumn get attendanceDate => text()(); // Format: YYYY-MM-DD to avoid time zone drift
  DateTimeColumn get checkInTime => dateTime()();
  DateTimeColumn get checkOutTime => dateTime().nullable()();
  IntColumn get durationInMinutes => integer().nullable()();
  TextColumn get source => textEnum<AttendanceSource>()();
  
  @override
  List<Set<Column>> get uniqueKeys => [
    {memberId, attendanceDate} // Disallow duplicate check-ins on the same calendar day
  ];
}

// 10. Body Measurements History
class Measurements extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get memberId => integer().references(Members, #id, onDelete: KeyAction.cascade)();
  RealColumn get weight => real().nullable()(); // kilograms
  RealColumn get height => real().nullable()(); // centimeters
  RealColumn get chest => real().nullable()(); // inches/cm
  RealColumn get waist => real().nullable()(); // inches/cm
  RealColumn get bodyFatPercentage => real().nullable()();
  RealColumn get bmi => real().nullable()();
  DateTimeColumn get date => dateTime()();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
}

// 11. Expense Categories
class ExpenseCategories extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().unique().withLength(min: 1, max: 50)();
  TextColumn get icon => text()(); // String key representing Material Icon name/point
  TextColumn get color => text()(); // Hex string (e.g. "#4CAF50")
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// 12. Operating Expenses
class Expenses extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get categoryId => integer().references(ExpenseCategories, #id)();
  IntColumn get amount => integer()(); // Cents/paise
  DateTimeColumn get date => dateTime()();
  TextColumn get description => text().nullable()();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// 13. Audit & Troubleshooting Action Logs
class ActivityLogs extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get action => text()();
  DateTimeColumn get timestamp => dateTime().withDefault(currentDateAndTime)();
  TextColumn get details => text().nullable()();
  TextColumn get entityType => text().nullable()(); // 'Member', 'Membership', 'Transaction', etc.
  IntColumn get entityId => integer().nullable()();
}

// 14. Extensibility Placeholder Table: Workout Plans
class WorkoutPlans extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get description => text().nullable()();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get deletedAt => dateTime().nullable()();
}

// 15. Extensibility Placeholder Table: Exercises
class Exercises extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().withLength(min: 1, max: 100)();
  TextColumn get description => text().nullable()();
  TextColumn get category => text().nullable()(); // E.g. 'Chest', 'Arms'
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

// 16. Extensibility Placeholder Table: Workout Assignments
class WorkoutAssignments extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get memberId => integer().references(Members, #id, onDelete: KeyAction.cascade)();
  IntColumn get workoutPlanId => integer().references(WorkoutPlans, #id, onDelete: KeyAction.cascade)();
  DateTimeColumn get assignedDate => dateTime()();
  TextColumn get notes => text().nullable()();
  
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}

@DriftDatabase(tables: [
  OrganizationProfile,
  Members,
  Tags,
  MemberTags,
  Plans,
  Memberships,
  MembershipFreezes,
  Transactions,
  Attendance,
  Measurements,
  ExpenseCategories,
  Expenses,
  ActivityLogs,
  WorkoutPlans,
  Exercises,
  WorkoutAssignments
])
class AppDatabase extends _$AppDatabase {
  AppDatabase()
      : super(
          driftDatabase(
            name: 'gymflow_db',
            web: DriftWebOptions(
              sqlite3Wasm: Uri.parse('sqlite3.wasm'),
              driftWorker: Uri.parse('drift_worker.js'),
            ),
          ),
        );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          
          // Seed initial default organization profile
          await into(organizationProfile).insert(
            OrganizationProfileCompanion.insert(
              name: 'My Fitness Center',
              currencySymbol: const Value('₹'),
              currencyPosition: const Value('before'),
              themeMode: const Value(AppThemeMode.system),
              timeZone: const Value('Asia/Kolkata'),
              dateFormat: const Value('dd-MM-yyyy'),
            ),
          );

          // Seed standard default expense categories
          final now = DateTime.now();
          final defaultCategories = [
            {'name': 'Rent', 'icon': 'home', 'color': '#E57373'},
            {'name': 'Electricity & Utilities', 'icon': 'bolt', 'color': '#FFD54F'},
            {'name': 'Salaries / Trainers', 'icon': 'people', 'color': '#64B5F6'},
            {'name': 'Equipment & Maintenance', 'icon': 'build', 'color': '#81C784'},
            {'name': 'Marketing & Ads', 'icon': 'campaign', 'color': '#BA68C8'},
            {'name': 'Supplements / Inventory', 'icon': 'shopping_basket', 'color': '#4DB6AC'},
            {'name': 'Miscellaneous', 'icon': 'more_horiz', 'color': '#90A4AE'},
          ];

          for (final cat in defaultCategories) {
            await into(expenseCategories).insert(
              ExpenseCategoriesCompanion.insert(
                name: cat['name']!,
                icon: cat['icon']!,
                color: cat['color']!,
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
          }

          // Seed default tags
          final defaultTags = ['VIP', 'Student', 'Corporate', 'Trainer', 'Morning Batch', 'Evening Batch'];
          for (final tag in defaultTags) {
            await into(tags).insert(
              TagsCompanion.insert(
                name: tag,
                createdAt: Value(now),
                updatedAt: Value(now),
              ),
            );
          }
        },
        onUpgrade: (m, from, to) async {
          // Versioned migration steps will be coded here as schema changes occur
        },
      );
}
