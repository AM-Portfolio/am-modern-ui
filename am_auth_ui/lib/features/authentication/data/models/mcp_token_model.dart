/// A personal agent (MCP) token as identity lists it. The secret is never listed.
class McpTokenModel {
  const McpTokenModel({
    required this.tokenId,
    required this.label,
    required this.scope,
    required this.status,
    required this.createdAt,
    required this.expiresAt,
    this.lastUsedAt,
  });

  final String tokenId;
  final String label;
  final String scope;

  /// `active`, `expired` or `revoked`.
  final String status;
  final double createdAt;
  final double expiresAt;
  final double? lastUsedAt;

  bool get isActive => status == 'active';

  McpTokenAccess get access {
    final parts = scope.split(' ');
    if (parts.contains('mcp:tools')) return McpTokenAccess.full;
    if (parts.contains('mcp:create')) return McpTokenAccess.createRead;
    return McpTokenAccess.read;
  }

  /// Lifetime it was made with, so a replacement can get the same one.
  int get ttlDays => ((expiresAt - createdAt) / 86400).round().clamp(1, 365);

  factory McpTokenModel.fromJson(Map<String, dynamic> json) => McpTokenModel(
        tokenId: json['token_id'] as String,
        label: json['label'] as String,
        scope: json['scope'] as String? ?? '',
        status: json['status'] as String,
        createdAt: (json['created_at'] as num).toDouble(),
        expiresAt: (json['expires_at'] as num).toDouble(),
        lastUsedAt: (json['last_used_at'] as num?)?.toDouble(),
      );
}

enum McpTokenAccess {
  read('read', 'Read only'),
  createRead('create_read', 'Create and read'),
  full('full', 'Full');

  const McpTokenAccess(this.tier, this.label);

  /// Value identity expects in `access_tier`.
  final String tier;
  final String label;
}
