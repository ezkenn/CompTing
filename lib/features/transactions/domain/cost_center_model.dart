class CostCenterModel {
  const CostCenterModel({
    required this.id,
    required this.code,
    required this.name,
    this.description,
  });

  final String id;
  final String code;
  final String name;
  final String? description;

  String get displayLabel => '$code - $name';

  factory CostCenterModel.fromJson(Map<String, dynamic> json) {
    return CostCenterModel(
      id: json['id'].toString(),
      code: (json['code'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      description: json['description'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'code': code,
        'name': name,
        'description': description,
      };
}
