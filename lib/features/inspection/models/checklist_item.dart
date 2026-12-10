import 'dart:convert';

class ChecklistItem {
  final String id;
  final String itemTitle;
  final String criteriaDescription;
  final bool mandatory;
  final int orderIndex;
  bool? passed; // true = PASS, false = FAIL, null = not evaluated yet
  String inspectorNote;
  String? photoProofUrl;

  ChecklistItem({
    required this.id,
    required this.itemTitle,
    required this.criteriaDescription,
    this.mandatory = true,
    this.orderIndex = 0,
    this.passed,
    this.inspectorNote = '',
    this.photoProofUrl,
  });

  factory ChecklistItem.fromJson(Map<String, dynamic> json) {
    return ChecklistItem(
      id: json['id']?.toString() ?? '',
      itemTitle: json['itemTitle'] ?? json['title'] ?? '',
      criteriaDescription: json['criteriaDescription'] ?? json['description'] ?? '',
      mandatory: json['mandatory'] ?? true,
      orderIndex: json['orderIndex'] is int ? json['orderIndex'] : 0,
      passed: json['passed'],
      inspectorNote: json['inspectorNote'] ?? '',
      photoProofUrl: json['photoProofUrl'],
    );
  }

  Map<String, dynamic> toResultJson() {
    return {
      'itemId': id,
      'itemTitle': itemTitle,
      'passed': passed ?? false,
      'inspectorNote': inspectorNote,
      if (photoProofUrl != null) 'photoProofUrl': photoProofUrl,
    };
  }

  ChecklistItem copyWith({
    bool? passed,
    bool clearPassed = false,
    String? inspectorNote,
    String? photoProofUrl,
    bool clearPhotoProofUrl = false,
  }) {
    return ChecklistItem(
      id: id,
      itemTitle: itemTitle,
      criteriaDescription: criteriaDescription,
      mandatory: mandatory,
      orderIndex: orderIndex,
      passed: clearPassed ? null : (passed ?? this.passed),
      inspectorNote: inspectorNote ?? this.inspectorNote,
      photoProofUrl: clearPhotoProofUrl
          ? null
          : (photoProofUrl ?? this.photoProofUrl),
    );
  }

  static List<ChecklistItem> parseStoredResults(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(rawJson);
      List<dynamic> rawList = const [];
      if (decoded is List) {
        rawList = decoded;
      } else if (decoded is Map && decoded['items'] is List) {
        rawList = decoded['items'] as List;
      } else if (decoded is Map && decoded['checklistResults'] is List) {
        rawList = decoded['checklistResults'] as List;
      }
      var index = 1;
      return rawList.whereType<Map>().map((entry) {
        final map = Map<String, dynamic>.from(entry);
        final currentIdx = index++;
        return ChecklistItem(
          id: (map['itemId'] ?? map['id'] ?? 'stored-$currentIdx').toString(),
          itemTitle: (map['itemTitle'] ?? map['title'] ?? 'Tiêu chí #$currentIdx')
              .toString(),
          criteriaDescription:
              (map['criteriaDescription'] ?? map['description'] ?? '')
                  .toString(),
          mandatory: map['mandatory'] == true,
          orderIndex: map['orderIndex'] is int
              ? map['orderIndex'] as int
              : currentIdx,
          passed: map['passed'] is bool
              ? map['passed'] as bool
              : (map['isPassed'] is bool ? map['isPassed'] as bool : null),
          inspectorNote: (map['inspectorNote'] ?? map['note'] ?? '').toString(),
          photoProofUrl: map['photoProofUrl']?.toString(),
        );
      }).toList();
    } catch (_) {
      return const [];
    }
  }
}
