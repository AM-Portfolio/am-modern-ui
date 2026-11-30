class SupportIssue {
  const SupportIssue({
    required this.id,
    required this.userId,
    required this.email,
    required this.title,
    required this.description,
    required this.category,
    required this.platform,
    required this.attachmentUrls,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.resolvedAt,
  });

  final String id;
  final String userId;
  final String email;
  final String title;
  final String description;
  final String category;
  final String platform;
  final List<String> attachmentUrls;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? resolvedAt;

  bool get isEditable => status == 'open' || status == 'in_progress';

  factory SupportIssue.fromJson(Map<String, dynamic> json) {
    return SupportIssue(
      id: json['id']?.toString() ?? '',
      userId: json['user_id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'bug',
      platform: json['platform']?.toString() ?? 'web',
      attachmentUrls: (json['attachment_urls'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      status: json['status']?.toString() ?? 'open',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      resolvedAt: json['resolved_at'] == null
          ? null
          : DateTime.tryParse(json['resolved_at'].toString()),
    );
  }
}

class SupportIssueList {
  const SupportIssueList({required this.items, required this.total});

  final List<SupportIssue> items;
  final int total;

  factory SupportIssueList.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final items = raw is List
        ? raw
            .whereType<Object>()
            .map(
              (e) => SupportIssue.fromJson(
                e is Map<String, dynamic>
                    ? e
                    : Map<String, dynamic>.from(e as Map),
              ),
            )
            .toList()
        : <SupportIssue>[];
    return SupportIssueList(
      items: items,
      total: (json['total'] as num?)?.toInt() ?? items.length,
    );
  }
}
