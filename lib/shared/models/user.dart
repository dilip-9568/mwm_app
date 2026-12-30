import 'package:flutter/foundation.dart';

import 'documents.dart';

/// An SAP Business One company database the user can sign in to.
@immutable
class Company {
  const Company({required this.dbName, required this.name, required this.country});
  final String dbName;
  final String name;
  final String country;

  // Same database = same company, so a re-fetched list still matches the
  // login dropdown's current selection.
  @override
  bool operator ==(Object other) => other is Company && other.dbName == dbName;

  @override
  int get hashCode => dbName.hashCode;
}

@immutable
class UserProfile {
  const UserProfile({
    required this.userCode,
    required this.displayName,
    required this.role,
    required this.defaultWarehouse,
    required this.shiftName,
    required this.shiftStart,
    required this.shiftEnd,
  });

  final String userCode;
  final String displayName;
  final String role;
  final String defaultWarehouse;
  final String shiftName;

  /// Shift start/end as minutes after midnight.
  final int shiftStart;
  final int shiftEnd;

  String get firstName => displayName.split(' ').first;

  String get initials {
    final parts = displayName.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }
}

@immutable
class Session {
  const Session({
    required this.user,
    required this.company,
    required this.startedAt,
    this.deniedPostings = const {},
    this.canReadStock = true,
  });
  final UserProfile user;
  final Company company;
  final DateTime startedAt;

  /// Documents SAP refuses to let this user add (checked at sign-in); their
  /// menus are hidden.
  final Set<SapObject> deniedPostings;

  /// Whether SAP lets this user run the app's saved queries, which read all
  /// stock (SAP authorization "Service Layer SQL Query"). Without it, Stock
  /// Info is hidden, and the screens that check stock say so when they open.
  final bool canReadStock;
}
