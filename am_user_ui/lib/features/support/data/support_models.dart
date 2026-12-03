class SupportIssue {
  const SupportIssue({
    required this.id,
    required this.ticketNumber,
    required this.ticketCode,
    required this.userId,
    required this.email,
    required this.title,
    required this.description,
    required this.category,
    required this.platform,
    required this.module,
    required this.attachmentUrls,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.titlePresetId,
    this.closedByName,
    this.closedByEmail,
    this.resolvedAt,
    this.commentCount = 0,
  });

  final String id;
  final int ticketNumber;
  final String ticketCode;
  final String userId;
  final String email;
  final String title;
  final String description;
  final String category;
  final String platform;
  final String module;
  final String? titlePresetId;
  final List<String> attachmentUrls;
  final String status;
  final String? closedByName;
  final String? closedByEmail;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? resolvedAt;
  final int commentCount;

  bool get isEditable => status == 'open' || status == 'in_progress';

  bool get isClosedBucket =>
      status == 'closed' || status == 'resolved' || status == 'cancelled';

  bool get isOpenBucket => status == 'open' || status == 'in_progress';

  factory SupportIssue.fromJson(Map<String, dynamic> json) {
    final ticketNumber = (json['ticket_number'] as num?)?.toInt() ?? 0;
    final code = json['ticket_code']?.toString();
    return SupportIssue(
      id: json['id']?.toString() ?? '',
      ticketNumber: ticketNumber,
      ticketCode: (code != null && code.isNotEmpty)
          ? code
          : '#TKT-${ticketNumber.toString().padLeft(4, '0')}',
      userId: json['user_id']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      description: json['description']?.toString() ?? '',
      category: json['category']?.toString() ?? 'bug',
      platform: json['platform']?.toString() ?? 'web',
      module: json['module']?.toString() ?? 'other',
      titlePresetId: json['title_preset_id']?.toString(),
      attachmentUrls: (json['attachment_urls'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      status: json['status']?.toString() ?? 'open',
      closedByName: json['closed_by_name']?.toString(),
      closedByEmail: json['closed_by_email']?.toString(),
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      resolvedAt: json['resolved_at'] == null
          ? null
          : DateTime.tryParse(json['resolved_at'].toString()),
      commentCount: (json['comment_count'] as num?)?.toInt() ?? 0,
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

class SupportComment {
  const SupportComment({
    required this.id,
    required this.issueId,
    required this.authorType,
    required this.authorName,
    required this.body,
    required this.createdAt,
    this.authorUserId,
    this.authorEmail,
  });

  final String id;
  final String issueId;
  final String authorType;
  final String? authorUserId;
  final String authorName;
  final String? authorEmail;
  final String body;
  final DateTime createdAt;

  bool get isResolver => authorType == 'resolver';

  factory SupportComment.fromJson(Map<String, dynamic> json) {
    return SupportComment(
      id: json['id']?.toString() ?? '',
      issueId: json['issue_id']?.toString() ?? '',
      authorType: json['author_type']?.toString() ?? 'user',
      authorUserId: json['author_user_id']?.toString(),
      authorName: json['author_name']?.toString() ?? '',
      authorEmail: json['author_email']?.toString(),
      body: json['body']?.toString() ?? '',
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
    );
  }
}
