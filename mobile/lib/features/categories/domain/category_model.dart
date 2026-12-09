/// Business-scoped product category model supporting optional parent nesting.
class CategoryModel {
  const CategoryModel({
    required this.id,
    required this.businessId,
    this.parentCategoryId,
    required this.name,
    this.description,
    required this.isArchived,
    required this.createdAt,
    required this.updatedAt,
  });

  factory CategoryModel.fromJson(Map<String, dynamic> json) {
    return CategoryModel(
      id: json['id'].toString(),
      businessId: json['business_id'].toString(),
      parentCategoryId: json['parent_category_id']?.toString(),
      name: json['name'].toString(),
      description: json['description']?.toString(),
      isArchived: json['is_archived'] == true,
      createdAt: DateTime.parse(json['created_at'].toString()),
      updatedAt: DateTime.parse(json['updated_at'].toString()),
    );
  }

  final String id;
  final String businessId;
  final String? parentCategoryId;
  final String name;
  final String? description;
  final bool isArchived;
  final DateTime createdAt;
  final DateTime updatedAt;
}
