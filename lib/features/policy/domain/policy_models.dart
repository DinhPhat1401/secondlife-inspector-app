class PolicyVersionModel {
  final String id;
  final String policyType;
  final String audience;
  final String language;
  final String title;
  final String version;
  final String contentMarkdown;
  final String contentHash;
  final String? changeSummary;
  final String status;
  final bool mandatoryAcceptance;
  final bool requiresReacceptance;
  final DateTime? publishedAt;
  final DateTime? effectiveAt;
  final DateTime? updatedAt;
  final DateTime? scheduledAt;
  final DateTime? archivedAt;

  const PolicyVersionModel({
    required this.id,
    required this.policyType,
    this.audience = 'ALL_USERS',
    this.language = 'vi',
    required this.title,
    required this.version,
    required this.contentMarkdown,
    required this.contentHash,
    this.changeSummary,
    required this.status,
    this.mandatoryAcceptance = true,
    required this.requiresReacceptance,
    this.publishedAt,
    this.effectiveAt,
    this.updatedAt,
    this.scheduledAt,
    this.archivedAt,
  });

  String get typeLabel => policyTypeLabel(policyType);
  String get audienceDisplayLabel => audienceLabel(audience);
  String get statusDisplayLabel => statusLabel(status);
  bool get isActive => status.toUpperCase() == 'ACTIVE';

  factory PolicyVersionModel.fromJson(Map<String, dynamic> json) {
    final rawSummary = json['changeSummary']?.toString().trim();
    return PolicyVersionModel(
      id: (json['id'] ?? '').toString(),
      policyType: (json['policyType'] ?? 'TERMS_OF_SERVICE').toString(),
      audience: (json['audience'] ?? 'ALL_USERS').toString(),
      language: (json['language'] ?? 'vi').toString(),
      title: (json['title'] ??
              'Điều khoản sử dụng và Quy chế hoạt động SecondLife')
          .toString(),
      version: (json['version'] ?? '1.0.0').toString(),
      contentMarkdown: (json['contentMarkdown'] ?? '').toString(),
      contentHash: (json['contentHash'] ?? '').toString(),
      changeSummary:
          rawSummary != null && rawSummary.isNotEmpty ? rawSummary : null,
      status: (json['status'] ?? 'ACTIVE').toString(),
      mandatoryAcceptance: json['mandatoryAcceptance'] != false,
      requiresReacceptance: json['requiresReacceptance'] != false,
      publishedAt: parseDate(json['publishedAt']),
      effectiveAt: parseDate(json['effectiveAt']),
      updatedAt: parseDate(json['updatedAt']),
      scheduledAt: parseDate(json['scheduledAt']),
      archivedAt: parseDate(json['archivedAt']),
    );
  }

  static DateTime? parseDate(dynamic raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text)?.toLocal();
  }

  static String policyTypeLabel(String type) {
    switch (type.trim().toUpperCase()) {
      case 'TERMS_OF_SERVICE':
        return 'Điều khoản sử dụng chung';
      case 'INSPECTOR_TERMS':
        return 'Điều khoản Nhân viên kiểm định';
      case 'SELLER_TERMS':
        return 'Điều khoản Người bán';
      case 'BUYER_TERMS':
        return 'Điều khoản Người mua';
      case 'PRIVACY_POLICY':
        return 'Chính sách bảo mật';
      default:
        return 'Điều khoản & Chính sách';
    }
  }

  /// Maps backend PolicyAudience strictly without conflating INSPECTOR with
  /// INSPECTION_CENTER.
  static String audienceLabel(String audience) {
    switch (audience.trim().toUpperCase()) {
      case 'ALL_USERS':
        return 'Toàn bộ người dùng';
      case 'INSPECTOR':
        return 'Nhân viên kiểm định';
      case 'INSPECTION_CENTER':
        return 'Trung tâm kiểm định';
      case 'SELLER':
        return 'Người bán';
      case 'BUYER':
        return 'Người mua';
      case 'STAFF':
        return 'Nhân viên vận hành';
      default:
        return 'Người dùng hệ thống';
    }
  }

  static String statusLabel(String status) {
    switch (status.trim().toUpperCase()) {
      case 'ACTIVE':
        return 'Đang hiệu lực';
      case 'SUPERSEDED':
        return 'Đã thay thế';
      case 'ARCHIVED':
        return 'Đã lưu trữ';
      case 'SCHEDULED':
        return 'Đã lên lịch';
      case 'DRAFT':
        return 'Bản nháp';
      default:
        return 'Đang cập nhật';
    }
  }
}

class PolicyAcceptanceStatusModel {
  final String policyType;
  final String audience;
  final String language;
  final String activePolicyVersionId;
  final String activeVersion;
  final String activeTitle;
  final String? changeSummary;
  final DateTime? publishedAt;
  final DateTime? effectiveAt;
  final bool mandatoryAcceptance;
  final bool requiresReacceptance;
  final bool requiresAcceptance;
  final bool acceptedCurrentVersion;
  final DateTime? acceptedAt;
  final DateTime? lastConfirmedAt;
  final String? lastAcceptedVersion;
  final DateTime? lastAcceptedAt;

  const PolicyAcceptanceStatusModel({
    required this.policyType,
    this.audience = 'ALL_USERS',
    this.language = 'vi',
    required this.activePolicyVersionId,
    required this.activeVersion,
    required this.activeTitle,
    this.changeSummary,
    this.publishedAt,
    this.effectiveAt,
    this.mandatoryAcceptance = true,
    this.requiresReacceptance = true,
    required this.requiresAcceptance,
    required this.acceptedCurrentVersion,
    this.acceptedAt,
    this.lastConfirmedAt,
    this.lastAcceptedVersion,
    this.lastAcceptedAt,
  });

  String get typeLabel => PolicyVersionModel.policyTypeLabel(policyType);
  String get audienceDisplayLabel => PolicyVersionModel.audienceLabel(audience);

  bool get isReacceptance =>
      lastAcceptedVersion != null &&
      lastAcceptedVersion!.trim().isNotEmpty &&
      !acceptedCurrentVersion;

  factory PolicyAcceptanceStatusModel.fromJson(Map<String, dynamic> json) {
    final rawSummary = json['changeSummary']?.toString().trim();
    final rawLastVersion = json['lastAcceptedVersion']?.toString().trim();
    return PolicyAcceptanceStatusModel(
      policyType: (json['policyType'] ?? 'TERMS_OF_SERVICE').toString(),
      audience: (json['audience'] ?? 'ALL_USERS').toString(),
      language: (json['language'] ?? 'vi').toString(),
      activePolicyVersionId: (json['activePolicyVersionId'] ?? '').toString(),
      activeVersion: (json['activeVersion'] ?? '').toString(),
      activeTitle: (json['activeTitle'] ?? '').toString(),
      changeSummary:
          rawSummary != null && rawSummary.isNotEmpty ? rawSummary : null,
      publishedAt: PolicyVersionModel.parseDate(json['publishedAt']),
      effectiveAt: PolicyVersionModel.parseDate(json['effectiveAt']),
      mandatoryAcceptance: json['mandatoryAcceptance'] != false,
      requiresReacceptance: json['requiresReacceptance'] != false,
      requiresAcceptance: json['requiresAcceptance'] == true,
      acceptedCurrentVersion: json['acceptedCurrentVersion'] == true,
      acceptedAt: PolicyVersionModel.parseDate(json['acceptedAt']),
      lastConfirmedAt: PolicyVersionModel.parseDate(json['lastConfirmedAt']),
      lastAcceptedVersion:
          rawLastVersion != null && rawLastVersion.isNotEmpty
              ? rawLastVersion
              : null,
      lastAcceptedAt: PolicyVersionModel.parseDate(json['lastAcceptedAt']),
    );
  }
}

class PendingPoliciesModel {
  final bool hasPendingPolicies;
  final List<PolicyAcceptanceStatusModel> pendingPolicies;

  const PendingPoliciesModel({
    required this.hasPendingPolicies,
    required this.pendingPolicies,
  });

  const PendingPoliciesModel.empty()
      : hasPendingPolicies = false,
        pendingPolicies = const [];

  int get pendingCount => pendingPolicies.length;

  bool get requiresBlockingConsent =>
      hasPendingPolicies || pendingPolicies.isNotEmpty;

  factory PendingPoliciesModel.fromJson(Map<String, dynamic> json) {
    final rawList =
        json['pendingPolicies'] ?? json['policies'] ?? json['items'];
    final items = rawList is List
        ? rawList
            .whereType<Map>()
            .map(
              (entry) => PolicyAcceptanceStatusModel.fromJson(
                Map<String, dynamic>.from(entry),
              ),
            )
            .where(
              (item) =>
                  item.activePolicyVersionId.isNotEmpty &&
                  (!item.acceptedCurrentVersion || item.requiresAcceptance),
            )
            .toList()
        : <PolicyAcceptanceStatusModel>[];

    final hasPending = json['hasPendingPolicies'] == true ||
        json['requiresAcceptance'] == true ||
        items.isNotEmpty;

    return PendingPoliciesModel(
      hasPendingPolicies: hasPending,
      pendingPolicies: items,
    );
  }
}
