import 'dart:convert';

class InspectionOrder {
  final String id;
  final String? postId;
  final String? preListingQuoteId;
  final String? inspectionScope;
  final String postTitle;
  final List<String> postImageUrls;
  final double postPrice;

  final String? sellerId;
  final String sellerName;
  final String? sellerPhone;
  final String? sellerAddress;

  final String? buyerId;
  final String buyerName;
  final String? buyerPhone;
  final String? buyerAddress;

  final String? inspectorId;
  final String? inspectorName;
  final bool inspectorConfirmed;
  final DateTime? inspectorConfirmedAt;
  final bool assignmentLocked;

  final String? inspectionCenterId;
  final String? inspectionCenterName;

  final String orderType; // AT_HOME, AT_CENTER
  final String feePayer;
  final int? buyerFeePercent;
  final String status;
  final String? customerStatus;
  final String? note;

  final double inspectionFee;
  final double travelDistanceKm;
  final double travelFee;
  final double shippingFee;
  final double? returnShippingReserveFee;
  final double? buyerFeeShare;
  final double? sellerFeeShare;
  final double? buyerCommitmentDeposit;

  final DateTime? feeSettledAt;
  final DateTime? finalPaymentDeadline;
  final DateTime? finalPaymentPaidAt;

  final DateTime? appointmentScheduledAt;
  final String? appointmentShift;
  final String? appointmentNote;
  final String? appointmentStatus;
  final DateTime? counterScheduledAt;
  final String? counterShift;
  final String? counterNote;
  final String? appointmentRejectionReason;
  final String? homeCheckInCode;
  final DateTime? homeCheckedInAt;

  final String? tamperSealId;
  final String? barcode;
  final String? videoProofUrl;
  final String? unboxingVideoUrl;
  final List<String> evidencePhotoUrls;
  final String? checklistResultJson;
  final int? conditionScore;
  final String? conditionGrade;

  final String? appealStatus;
  final DateTime? appealDeadline;

  final double latitude;
  final double longitude;

  InspectionOrder({
    required this.id,
    this.postId,
    this.preListingQuoteId,
    this.inspectionScope,
    required this.postTitle,
    this.postImageUrls = const [],
    required this.postPrice,
    this.sellerId,
    required this.sellerName,
    this.sellerPhone,
    this.sellerAddress,
    this.buyerId,
    required this.buyerName,
    this.buyerPhone,
    this.buyerAddress,
    this.inspectorId,
    this.inspectorName,
    this.inspectorConfirmed = false,
    this.inspectorConfirmedAt,
    this.assignmentLocked = false,
    this.inspectionCenterId,
    this.inspectionCenterName,
    required this.orderType,
    required this.feePayer,
    this.buyerFeePercent,
    required this.status,
    this.customerStatus,
    this.note,
    this.inspectionFee = 0.0,
    this.travelDistanceKm = 0.0,
    this.travelFee = 0.0,
    this.shippingFee = 0.0,
    this.returnShippingReserveFee,
    this.buyerFeeShare,
    this.sellerFeeShare,
    this.buyerCommitmentDeposit,
    this.feeSettledAt,
    this.finalPaymentDeadline,
    this.finalPaymentPaidAt,
    this.appointmentScheduledAt,
    this.appointmentShift,
    this.appointmentNote,
    this.appointmentStatus,
    this.counterScheduledAt,
    this.counterShift,
    this.counterNote,
    this.appointmentRejectionReason,
    this.homeCheckInCode,
    this.homeCheckedInAt,
    this.tamperSealId,
    this.barcode,
    this.videoProofUrl,
    this.unboxingVideoUrl,
    this.evidencePhotoUrls = const [],
    this.checklistResultJson,
    this.conditionScore,
    this.conditionGrade,
    this.appealStatus,
    this.appealDeadline,
    this.latitude = 0.0,
    this.longitude = 0.0,
  });

  static DateTime? _parseDate(dynamic value) {
    if (value == null) return null;
    return DateTime.tryParse(value.toString());
  }

  static double? _parseNullableDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value != null) return double.tryParse(value.toString());
    return null;
  }

  static double _parseDouble(dynamic value, [double fallback = 0.0]) {
    return _parseNullableDouble(value) ?? fallback;
  }

  factory InspectionOrder.fromJson(Map<String, dynamic> json) {
    final images = (json['postImageUrls'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList() ??
        [];

    String? rawNote = json['note']?.toString();
    final rawEvidence = json['evidencePhotoUrls'] ?? json['proofPhotos'] ?? json['inspectorPhotos'];
    List<String> parsedEvidencePhotos = [];
    if (rawEvidence is List) {
      parsedEvidencePhotos = rawEvidence
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }

    if (rawNote != null && rawNote.isNotEmpty) {
      final photosRegex = RegExp(r'\s*\[Photos:\s*(\[.*?\]|.*?)\]\s*$', dotAll: true);
      final match = photosRegex.firstMatch(rawNote);
      if (match != null) {
        if (parsedEvidencePhotos.isEmpty) {
          final groupContent = match.group(1)?.trim() ?? '';
          if (groupContent.startsWith('[') && groupContent.endsWith(']')) {
            try {
              final decoded = jsonDecode(groupContent);
              if (decoded is List) {
                parsedEvidencePhotos = decoded
                    .map((e) => e.toString().trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
              }
            } catch (_) {
              final inner = groupContent.substring(1, groupContent.length - 1);
              parsedEvidencePhotos = inner
                  .split(',')
                  .map((s) => s.trim().replaceAll('"', '').replaceAll("'", ''))
                  .where((s) => s.isNotEmpty)
                  .toList();
            }
          } else if (groupContent.isNotEmpty) {
            parsedEvidencePhotos = groupContent
                .split(',')
                .map((s) => s.trim().replaceAll('"', '').replaceAll("'", ''))
                .where((s) => s.isNotEmpty)
                .toList();
          }
        }
        rawNote = rawNote.replaceFirst(photosRegex, '').trim();
      }
    }

    final double parsedLat = _parseDouble(json['latitude'], 0.0);
    final double parsedLng = _parseDouble(json['longitude'], 0.0);

    return InspectionOrder(
      id: json['id']?.toString() ?? '',
      postId: json['postId']?.toString(),
      preListingQuoteId: json['preListingQuoteId']?.toString(),
      inspectionScope: json['inspectionScope']?.toString(),
      postTitle: json['postTitle']?.toString() ?? '',
      postImageUrls: images,
      postPrice: _parseDouble(json['postPrice'], 0.0),
      sellerId: json['sellerId']?.toString(),
      sellerName: json['sellerName']?.toString() ?? '',
      sellerPhone: json['sellerPhone']?.toString(),
      sellerAddress: json['sellerAddress']?.toString(),
      buyerId: json['buyerId']?.toString(),
      buyerName: json['buyerName']?.toString() ?? '',
      buyerPhone: json['buyerPhone']?.toString(),
      buyerAddress: json['buyerAddress']?.toString(),
      inspectorId: json['inspectorId']?.toString(),
      inspectorName: json['inspectorName']?.toString() ?? '',
      inspectorConfirmed: json['inspectorConfirmed'] == true,
      inspectorConfirmedAt: _parseDate(json['inspectorConfirmedAt']),
      assignmentLocked: json['assignmentLocked'] == true,
      inspectionCenterId: json['inspectionCenterId']?.toString(),
      inspectionCenterName: json['inspectionCenterName']?.toString(),
      orderType: json['orderType']?.toString() ?? 'AT_HOME',
      feePayer: json['feePayer']?.toString() ?? 'SPLIT_50_50',
      buyerFeePercent: json['buyerFeePercent'] is num
          ? (json['buyerFeePercent'] as num).toInt()
          : null,
      status: json['status']?.toString() ?? 'SCHEDULED',
      customerStatus: json['customerStatus']?.toString(),
      note: rawNote,
      inspectionFee: _parseDouble(json['inspectionFee'], 0.0),
      travelDistanceKm: _parseDouble(json['travelDistanceKm'], 0.0),
      travelFee: _parseDouble(json['travelFee'], 0.0),
      shippingFee: _parseDouble(json['shippingFee'], 0.0),
      returnShippingReserveFee: _parseNullableDouble(json['returnShippingReserveFee']),
      buyerFeeShare: _parseNullableDouble(json['buyerFeeShare']),
      sellerFeeShare: _parseNullableDouble(json['sellerFeeShare']),
      buyerCommitmentDeposit: _parseNullableDouble(json['buyerCommitmentDeposit']),
      feeSettledAt: _parseDate(json['feeSettledAt']),
      finalPaymentDeadline: _parseDate(json['finalPaymentDeadline']),
      finalPaymentPaidAt: _parseDate(json['finalPaymentPaidAt']),
      appointmentScheduledAt: _parseDate(json['appointmentScheduledAt']),
      appointmentShift: json['appointmentShift']?.toString(),
      appointmentNote: json['appointmentNote']?.toString(),
      appointmentStatus: json['appointmentStatus']?.toString(),
      counterScheduledAt: _parseDate(json['counterScheduledAt']),
      counterShift: json['counterShift']?.toString(),
      counterNote: json['counterNote']?.toString(),
      appointmentRejectionReason: json['appointmentRejectionReason']?.toString(),
      homeCheckInCode: json['homeCheckInCode']?.toString(),
      homeCheckedInAt: _parseDate(json['homeCheckedInAt']),
      tamperSealId: json['tamperSealId']?.toString(),
      barcode: json['barcode']?.toString(),
      videoProofUrl: json['videoProofUrl']?.toString(),
      unboxingVideoUrl: json['unboxingVideoUrl']?.toString(),
      evidencePhotoUrls: parsedEvidencePhotos,
      checklistResultJson: json['checklistResultJson']?.toString(),
      conditionScore: json['conditionScore'] is num ? (json['conditionScore'] as num).toInt() : null,
      conditionGrade: json['conditionGrade']?.toString(),
      appealStatus: json['appealStatus']?.toString(),
      appealDeadline: _parseDate(json['appealDeadline']),
      latitude: parsedLat,
      longitude: parsedLng,
    );
  }

  bool get isAtHome => orderType == 'AT_HOME';
  bool get isAtCenter => orderType == 'AT_CENTER';
  bool get isPreListing =>
      inspectionScope?.toUpperCase() == 'PRE_LISTING' ||
      (preListingQuoteId != null && preListingQuoteId!.isNotEmpty);
  bool get hasBuyer =>
      !isPreListing && (buyerName.trim().isNotEmpty || (buyerId != null && buyerId!.isNotEmpty));
  bool get isCompleted => status == 'PASSED' || status == 'FAILED' || status == 'COMPLETED';

  bool get canConfirmTask {
    if (inspectorConfirmed) return false;
    const readyStatuses = {
      'DISPATCHED',
      'SCHEDULED',
      'SHIPPING_TO_CENTER',
      'RECEIVED_AT_CENTER',
      'AWAITING_INSPECTION',
      'WAITING_INSPECTION',
    };
    if (!readyStatuses.contains(status)) return false;
    if (isAtHome && appointmentStatus?.toUpperCase() != 'CONFIRMED') {
      return false;
    }
    return true;
  }

  bool get canStartInspection {
    if (status == 'CONFIRMED_PENDING_DISPATCH') return false;
    const validAssignedStatuses = {
      'SCHEDULED',
      'RECEIVED_AT_CENTER',
      'AWAITING_INSPECTION',
      'WAITING_INSPECTION',
    };
    if (isAtHome) {
      if (appointmentStatus?.toUpperCase() != 'CONFIRMED') {
        return false;
      }
      if (status == 'DISPATCHED') {
        return inspectorConfirmed;
      }
      return validAssignedStatuses.contains(status);
    }
    if (status == 'DISPATCHED') {
      return inspectorConfirmed;
    }
    return validAssignedStatuses.contains(status);
  }

  String get appointmentShiftLabel {
    switch (appointmentShift?.toUpperCase()) {
      case 'MORNING':
        return 'Ca sáng (08:30 - 12:00)';
      case 'AFTERNOON':
        return 'Ca chiều (13:30 - 17:30)';
      default:
        return appointmentShift ?? '';
    }
  }

  String get statusLabel {
    switch (status) {
      case 'WAITING_SELLER_APPROVAL':
        return 'Chờ người bán duyệt';
      case 'WAITING_BUYER_APPROVAL':
        return 'Chờ người mua xác nhận';
      case 'WAITING_FEE_PAYMENT':
        return 'Chờ ký quỹ phí';
      case 'PENDING_PAYMENT':
        return 'Chờ thanh toán';
      case 'WAITING_FINAL_PAYMENT':
        return 'Chờ thanh toán phần còn lại';
      case 'PAYMENT_EXPIRED':
        return 'Hết hạn thanh toán';
      case 'PRE_LISTING_INSPECTION_PENDING':
        return 'Chờ kiểm định trước đăng';
      case 'PRE_LISTING_INSPECTION_PASSED':
        return 'Đạt kiểm định trước đăng';
      case 'PRE_LISTING_INSPECTION_FAILED':
        return 'Không đạt kiểm định trước đăng';
      case 'CONFIRMED_PENDING_DISPATCH':
        return 'Chờ điều phối';
      case 'DISPATCHED':
        return 'Đã phân công KTV';
      case 'SCHEDULED':
        return 'Đã lên lịch hẹn';
      case 'SHIPPING_TO_CENTER':
        return 'Đang chuyển về TT';
      case 'RECEIVED_AT_CENTER':
        return 'Đã nhận tại Trung tâm';
      case 'AWAITING_INSPECTION':
      case 'WAITING_INSPECTION':
        return 'Chờ kiểm định';
      case 'INSPECTING':
        return 'Đang kiểm định';
      case 'PASSED':
        return 'Đạt chuẩn (PASSED)';
      case 'FAILED':
        return 'Không đạt (FAILED)';
      case 'DELIVERING_TO_BUYER':
        return 'Đang giao người mua';
      case 'DELIVERED_TO_BUYER':
        return 'Đã giao người mua';
      case 'APPEALED':
        return 'Đang khiếu nại';
      case 'DISPUTED':
        return 'Đang tranh chấp';
      case 'RETURNING_TO_SELLER':
        return 'Đang hoàn trả người bán';
      case 'RETURNED_TO_SELLER':
        return 'Đã hoàn trả người bán';
      case 'REFUNDED':
        return 'Đã hoàn tiền';
      case 'COMPLETED':
        return 'Hoàn tất';
      case 'CANCELLED':
        return 'Đã hủy';
      case 'EXPIRED':
        return 'Đã hết hạn';
      default:
        return status;
    }
  }

  InspectionOrder copyWith({
    String? id,
    String? postId,
    String? preListingQuoteId,
    String? inspectionScope,
    String? postTitle,
    List<String>? postImageUrls,
    double? postPrice,
    String? sellerId,
    String? sellerName,
    String? sellerPhone,
    String? sellerAddress,
    String? buyerId,
    String? buyerName,
    String? buyerPhone,
    String? buyerAddress,
    String? inspectorId,
    String? inspectorName,
    bool? inspectorConfirmed,
    DateTime? inspectorConfirmedAt,
    bool? assignmentLocked,
    String? inspectionCenterId,
    String? inspectionCenterName,
    String? orderType,
    String? feePayer,
    int? buyerFeePercent,
    String? status,
    String? customerStatus,
    String? note,
    double? inspectionFee,
    double? travelDistanceKm,
    double? travelFee,
    double? shippingFee,
    double? returnShippingReserveFee,
    double? buyerFeeShare,
    double? sellerFeeShare,
    double? buyerCommitmentDeposit,
    DateTime? feeSettledAt,
    DateTime? finalPaymentDeadline,
    DateTime? finalPaymentPaidAt,
    DateTime? appointmentScheduledAt,
    String? appointmentShift,
    String? appointmentNote,
    String? appointmentStatus,
    DateTime? counterScheduledAt,
    String? counterShift,
    String? counterNote,
    String? appointmentRejectionReason,
    String? homeCheckInCode,
    DateTime? homeCheckedInAt,
    String? tamperSealId,
    String? barcode,
    String? videoProofUrl,
    String? unboxingVideoUrl,
    List<String>? evidencePhotoUrls,
    String? checklistResultJson,
    int? conditionScore,
    String? conditionGrade,
    String? appealStatus,
    DateTime? appealDeadline,
    double? latitude,
    double? longitude,
  }) {
    return InspectionOrder(
      id: id ?? this.id,
      postId: postId ?? this.postId,
      preListingQuoteId: preListingQuoteId ?? this.preListingQuoteId,
      inspectionScope: inspectionScope ?? this.inspectionScope,
      postTitle: postTitle ?? this.postTitle,
      postImageUrls: postImageUrls ?? this.postImageUrls,
      postPrice: postPrice ?? this.postPrice,
      sellerId: sellerId ?? this.sellerId,
      sellerName: sellerName ?? this.sellerName,
      sellerPhone: sellerPhone ?? this.sellerPhone,
      sellerAddress: sellerAddress ?? this.sellerAddress,
      buyerId: buyerId ?? this.buyerId,
      buyerName: buyerName ?? this.buyerName,
      buyerPhone: buyerPhone ?? this.buyerPhone,
      buyerAddress: buyerAddress ?? this.buyerAddress,
      inspectorId: inspectorId ?? this.inspectorId,
      inspectorName: inspectorName ?? this.inspectorName,
      inspectorConfirmed: inspectorConfirmed ?? this.inspectorConfirmed,
      inspectorConfirmedAt: inspectorConfirmedAt ?? this.inspectorConfirmedAt,
      assignmentLocked: assignmentLocked ?? this.assignmentLocked,
      inspectionCenterId: inspectionCenterId ?? this.inspectionCenterId,
      inspectionCenterName: inspectionCenterName ?? this.inspectionCenterName,
      orderType: orderType ?? this.orderType,
      feePayer: feePayer ?? this.feePayer,
      buyerFeePercent: buyerFeePercent ?? this.buyerFeePercent,
      status: status ?? this.status,
      customerStatus: customerStatus ?? this.customerStatus,
      note: note ?? this.note,
      inspectionFee: inspectionFee ?? this.inspectionFee,
      travelDistanceKm: travelDistanceKm ?? this.travelDistanceKm,
      travelFee: travelFee ?? this.travelFee,
      shippingFee: shippingFee ?? this.shippingFee,
      returnShippingReserveFee: returnShippingReserveFee ?? this.returnShippingReserveFee,
      buyerFeeShare: buyerFeeShare ?? this.buyerFeeShare,
      sellerFeeShare: sellerFeeShare ?? this.sellerFeeShare,
      buyerCommitmentDeposit: buyerCommitmentDeposit ?? this.buyerCommitmentDeposit,
      feeSettledAt: feeSettledAt ?? this.feeSettledAt,
      finalPaymentDeadline: finalPaymentDeadline ?? this.finalPaymentDeadline,
      finalPaymentPaidAt: finalPaymentPaidAt ?? this.finalPaymentPaidAt,
      appointmentScheduledAt: appointmentScheduledAt ?? this.appointmentScheduledAt,
      appointmentShift: appointmentShift ?? this.appointmentShift,
      appointmentNote: appointmentNote ?? this.appointmentNote,
      appointmentStatus: appointmentStatus ?? this.appointmentStatus,
      counterScheduledAt: counterScheduledAt ?? this.counterScheduledAt,
      counterShift: counterShift ?? this.counterShift,
      counterNote: counterNote ?? this.counterNote,
      appointmentRejectionReason: appointmentRejectionReason ?? this.appointmentRejectionReason,
      homeCheckInCode: homeCheckInCode ?? this.homeCheckInCode,
      homeCheckedInAt: homeCheckedInAt ?? this.homeCheckedInAt,
      tamperSealId: tamperSealId ?? this.tamperSealId,
      barcode: barcode ?? this.barcode,
      videoProofUrl: videoProofUrl ?? this.videoProofUrl,
      unboxingVideoUrl: unboxingVideoUrl ?? this.unboxingVideoUrl,
      evidencePhotoUrls: evidencePhotoUrls ?? this.evidencePhotoUrls,
      checklistResultJson: checklistResultJson ?? this.checklistResultJson,
      conditionScore: conditionScore ?? this.conditionScore,
      conditionGrade: conditionGrade ?? this.conditionGrade,
      appealStatus: appealStatus ?? this.appealStatus,
      appealDeadline: appealDeadline ?? this.appealDeadline,
      latitude: latitude ?? this.latitude,
      longitude: longitude ?? this.longitude,
    );
  }
}
