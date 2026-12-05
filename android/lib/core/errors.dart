import 'package:dio/dio.dart';

/// Ошибка API с уже готовым для показа текстом.
class ApiException implements Exception {
  const ApiException(this.message, {this.code, this.statusCode});

  final String message;
  final String? code;
  final int? statusCode;

  bool get isUnauthorized {
    // 401 при входе означает неверные данные, а не истёкшую сессию.
    if (code == 'invalid_credentials' || code == 'invalid_server_password') {
      return false;
    }
    return statusCode == 401 ||
        code == 'no_token' ||
        code == 'invalid_token' ||
        code == 'token_revoked' ||
        code == 'no_connect_token' ||
        code == 'invalid_connect_token';
  }

  @override
  String toString() => message;
}

String humanizeApiError({String? code, int? statusCode}) {
  final byCode = switch (code) {
    'invalid_credentials' => 'Неверный логин или пароль',
    'invalid_server_password' ||
    'no_connect_token' ||
    'invalid_connect_token' => 'Неверный пароль сервера',
    'user_banned' => 'Аккаунт заблокирован',
    'captcha_failed' =>
      'Сервер требует капчу. Вход из мобильного приложения пока недоступен.',
    'registration_closed' => 'Регистрация на этом сервере закрыта',
    'missing_fields' => 'Заполните все поля',
    'missing_username' => 'Введите логин',
    'password_too_short' => 'Пароль слишком короткий — минимум 6 символов',
    'username_too_short' => 'Логин слишком короткий — минимум 3 символа',
    'username_taken' => 'Этот логин уже занят',
    'invalid_token' ||
    'token_revoked' ||
    'no_token' => 'Сессия истекла, войдите снова',
    'not_found' || 'user_not_found' || 'chat_not_found' => 'Не найдено',
    'not_member' => 'Нет доступа к чату',
    'rate_limited' => 'Слишком много попыток. Подождите немного',
    'invalid_type' => 'Некорректный тип чата',
    'no_rights' || 'not_admin' => 'Недостаточно прав',
    'content_too_large' => 'Сообщение слишком большое',
    'offline' => 'Сервер недоступен',
    _ => null,
  };
  if (byCode != null) return byCode;

  return switch (statusCode) {
    400 => 'Некорректный запрос',
    401 => 'Требуется авторизация',
    403 => 'Доступ запрещён',
    404 => 'Не найдено',
    429 => 'Слишком много попыток. Подождите немного',
    final int code when code >= 500 => 'Ошибка на сервере. Попробуйте позже',
    _ => 'Неизвестная ошибка',
  };
}

ApiException mapApiError(Object error) {
  if (error is ApiException) return error;

  if (error is DioException) {
    final status = error.response?.statusCode;
    final data = error.response?.data;
    String? code;
    if (data is Map && data['error'] != null) {
      code = data['error'].toString();
    }
    if (code != null || status != null) {
      return ApiException(
        humanizeApiError(code: code, statusCode: status),
        code: code,
        statusCode: status,
      );
    }

    final message = switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout => 'Сервер не отвечает. Проверьте адрес',
      DioExceptionType.connectionError =>
        'Не удалось подключиться к серверу. Проверьте адрес и сеть',
      DioExceptionType.badCertificate =>
        'Не удалось проверить сертификат сервера',
      DioExceptionType.cancel => 'Запрос отменён',
      _ => 'Ошибка сети. Проверьте подключение',
    };
    return ApiException(message);
  }

  return ApiException('Неизвестная ошибка: $error');
}
