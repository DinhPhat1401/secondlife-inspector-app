import 'package:dio/dio.dart';

class AppException implements Exception {
  final String message;
  final int? statusCode;
  final String? errorCode;

  const AppException({
    required this.message,
    this.statusCode,
    this.errorCode,
  });

  @override
  String toString() => message;

  static String? _asSafeString(dynamic value) {
    if (value == null) return null;
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.isEmpty) return null;
      final lower = trimmed.toLowerCase();
      if (lower.startsWith('<!doctype html') || lower.startsWith('<html')) {
        return null;
      }
      return trimmed;
    }
    if (value is num || value is bool) {
      return value.toString();
    }
    if (value is List) {
      final parts = value
          .map(_asSafeString)
          .whereType<String>()
          .where((s) => s.isNotEmpty)
          .toList();
      return parts.isEmpty ? null : parts.join('; ');
    }
    if (value is Map) {
      final parts = <String>[];
      for (final entry in value.entries) {
        final v = _asSafeString(entry.value);
        if (v != null && v.isNotEmpty) {
          parts.add(v);
        }
      }
      return parts.isEmpty ? null : parts.join('; ');
    }
    final fallback = value.toString().trim();
    return fallback.isEmpty ? null : fallback;
  }

  static AppException fromDio(DioException error) {
    final statusCode = error.response?.statusCode;
    final data = error.response?.data;

    String? backendMessage;
    String? errorCode;

    if (data is Map) {
      backendMessage =
          _asSafeString(data['message']) ??
          _asSafeString(data['detail']) ??
          _asSafeString(data['errors']) ??
          _asSafeString(data['error']);
      errorCode =
          _asSafeString(data['errorCode']) ?? _asSafeString(data['code']);
    } else if (data is String) {
      backendMessage = _asSafeString(data);
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return AppException(
          message:
              backendMessage ??
              'Kết nối đến máy chủ quá thời gian chờ. Vui lòng thử lại.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case DioExceptionType.connectionError:
        return AppException(
          message:
              backendMessage ??
              'Không thể kết nối đến máy chủ. Vui lòng kiểm tra kết nối mạng.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case DioExceptionType.cancel:
        return AppException(
          message: 'Yêu cầu đã bị hủy.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case DioExceptionType.badCertificate:
        return AppException(
          message: 'Lỗi chứng chỉ bảo mật máy chủ.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case DioExceptionType.badResponse:
      case DioExceptionType.unknown:
      default:
        break;
    }

    switch (statusCode) {
      case 400:
        return AppException(
          message:
              backendMessage ??
              'Yêu cầu không hợp lệ. Vui lòng kiểm tra lại thông tin.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case 401:
        return AppException(
          message:
              backendMessage ??
              'Phiên đăng nhập đã hết hạn hoặc thông tin xác thực không hợp lệ.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case 403:
        return AppException(
          message:
              backendMessage ?? 'Bạn không có quyền thực hiện thao tác này.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case 404:
        return AppException(
          message: backendMessage ?? 'Không tìm thấy dữ liệu yêu cầu.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case 409:
        return AppException(
          message:
              backendMessage ??
              'Dữ liệu đã bị thay đổi hoặc xung đột trạng thái. Vui lòng làm mới.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case 413:
        return AppException(
          message:
              backendMessage ??
              'Tệp tải lên vượt quá dung lượng cho phép của hệ thống.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case 422:
        return AppException(
          message:
              backendMessage ??
              'Dữ liệu gửi lên không hợp lệ. Vui lòng kiểm tra lại các trường bắt buộc.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case 428:
        return AppException(
          message:
              backendMessage ??
              'Bạn cần đọc và đồng ý phiên bản điều khoản bắt buộc mới nhất trước khi tiếp tục thao tác này.',
          statusCode: statusCode,
          errorCode: errorCode ?? 'POLICY_ACCEPTANCE_REQUIRED',
        );
      case 429:
        return AppException(
          message:
              backendMessage ??
              'Bạn đang gửi quá nhiều yêu cầu. Vui lòng thử lại sau ít phút.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      case 503:
        return AppException(
          message:
              backendMessage ??
              'Hệ thống đang tạm bảo trì hoặc quá tải. Vui lòng thử lại sau.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
      default:
        if (statusCode != null && statusCode >= 500) {
          return AppException(
            message:
                backendMessage ??
                'Máy chủ đang gặp sự cố. Vui lòng thử lại sau.',
            statusCode: statusCode,
            errorCode: errorCode,
          );
        }
        return AppException(
          message:
              backendMessage ??
              'Không thể xử lý yêu cầu lúc này. Vui lòng thử lại.',
          statusCode: statusCode,
          errorCode: errorCode,
        );
    }
  }

  static String messageFromError(
    Object error, {
    String fallback = 'Đã xảy ra lỗi không xác định. Vui lòng thử lại.',
  }) {
    if (error is AppException) {
      return error.message;
    }
    if (error is DioException) {
      return fromDio(error).message;
    }
    if (error is StateError) {
      final msg = error.message.trim();
      if (msg.isNotEmpty) return msg;
    }
    return fallback;
  }
}
