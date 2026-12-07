import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:app_projekt/core/database/app_database.dart';

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  return AppDatabase();
});