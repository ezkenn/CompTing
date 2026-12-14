enum UserRole {
  staf('staf', 'Staf Operasional'),
  finance('finance', 'Finance'),
  manager('manager', 'Manager'),
  admin('admin', 'Admin');

  const UserRole(this.dbValue, this.label);

  final String dbValue;
  final String label;

  static UserRole fromString(String? value) {
    switch (value?.toLowerCase()) {
      case 'manager':
        return UserRole.manager;
      case 'finance':
        return UserRole.finance;
      case 'admin':
        return UserRole.admin;
      case 'staf':
      default:
        return UserRole.staf;
    }
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.role,
    this.isActive = true,
  });

  final String id;
  final String fullName;
  final String email;
  final UserRole role;
  final bool isActive;

  bool get canViewBalances =>
      role == UserRole.finance ||
      role == UserRole.manager ||
      role == UserRole.admin;

  bool get canViewReports =>
      role == UserRole.finance || role == UserRole.manager;

  bool get canManageCategories =>
      role == UserRole.finance || role == UserRole.admin;

  bool get canManageMasterData => role == UserRole.admin;

  UserProfile copyWith({
    String? fullName,
    String? email,
    UserRole? role,
    bool? isActive,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      role: role ?? this.role,
      isActive: isActive ?? this.isActive,
    );
  }

  factory UserProfile.fromJson(
    Map<String, dynamic> json, {
    String emailFallback = '',
  }) {
    return UserProfile(
      id: json['id'].toString(),
      fullName: (json['full_name'] as String?) ?? 'Pengguna CompTing',
      email: (json['email'] as String?) ?? emailFallback,
      role: UserRole.fromString(json['role'] as String?),
      isActive: (json['is_active'] as bool?) ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'full_name': fullName,
        'email': email,
        'role': role.dbValue,
        'is_active': isActive,
      };
}
