# Flash для Android

Нативный клиент мессенджера Flash на Flutter. Без WebView: весь интерфейс и сетевой
слой написаны на Dart.

Первый этап (M1–M5):

- вход по логину и паролю на выбранном сервере;
- несколько профилей серверов с переключением;
- список чатов с непрочитанными, закреплением, mute/block-статусами;
- переписка: история, отправка и приём сообщений в реальном времени;
- AES-256-GCM шифрование сообщений, как в веб-клиенте;
- онлайн-статусы, автоматическое переподключение WebSocket;
- сохранение JWT и connect-token в Android Keystore (flutter_secure_storage).

## Требования

- Flutter 3.50+ / Dart 3.14+
- Android SDK Platform 36, Build Tools 36
- JDK 21
- Android 7.0+ (minSdk 24)

## Запуск

```bash
flutter pub get
flutter run
```

Сборка APK:

```bash
flutter build apk --debug
# готовый файл: build/app/outputs/flutter-apk/app-debug.apk
```

Проверки:

```bash
flutter analyze
flutter test
```

Сетевой слой можно проверить без Android: поднимите локальный сервер Flash
(по умолчанию `127.0.0.1:2212`) и выполните

```bash
dart run tool/e2e_local.dart
```

Скрипт проверяет регистрацию, вход, список чатов, WebSocket, presence,
шифрование AES-GCM, отметку прочтения, закрепление и блокировку.

## Как устроено

```
lib/
  app.dart                 MaterialApp.router и тема
  router.dart              go_router + redirect по состоянию входа
  core/
    theme.dart             палитра Flash (#050505 / #ff2d6f)
    errors.dart            коды ошибок API → тексты на русском
    storage.dart           SharedPreferences + FlutterSecureStorage
  models/
    server_profile.dart    профиль сервера, нормализация URL, ws-адрес
    user.dart              текущий пользователь
    chat.dart              чат и собеседник
    message.dart           сообщение
  services/
    api_client.dart        Dio-клиент API Flash
    socket_service.dart    WebSocket с reconnect/backoff
    message_crypto.dart    AES-256-GCM для сообщений
  state/
    app_controller.dart    профили, сессия, вход/выход
    appearance_controller.dart  акцент и обои
    chats_controller.dart  список чатов + обработка WS-событий
    chat_messages_controller.dart  история, отправка, расшифровка
    realtime_events.dart   общая шина WS-событий
    presence.dart          online-пользователи и статус соединения
  screens/                 splash, серверы, вход, регистрация, чаты,
                           переписка, профиль, оформление, настройки
  widgets/                 аватар, логотип, статус, ошибки
```

### Профили серверов

- Список профилей хранится в `SharedPreferences` (`flash.profiles.v1`).
- JWT и connect-token каждого профиля — в `FlutterSecureStorage`
  (`flash.jwt.<id>`, `flash.connect_token.<id>`).
- При добавлении сервера выполняется `GET /api/server-info`, чтобы проверить адрес.
  Если сервер защищён паролем, пароль проверяется через `POST /api/connect`.
- Официальный сервер по умолчанию: `https://flash-msg.site`.
- Для `localhost` и приватных сетей автоматически используется `http://`
  (например, `192.168.1.10:2212` → `http://192.168.1.10:2212`).
  В манифесте включён `usesCleartextTraffic`, чтобы можно было подключаться
  к локальному серверу без HTTPS.

### Вход

1. `POST /api/connect` с паролем сервера → `connect_token`;
2. `POST /api/login` с `X-Connect-Token` → JWT и объект пользователя;
3. JWT сохраняется в защищённом хранилище, профиль запоминает последний логин.

Регистрация: `POST /api/register` с `X-Connect-Token` и полями `username`,
`password`, `display_name`. Экран доступен из формы входа.

Если на сервере включена reCAPTCHA, приложение сообщает, что вход из нативного
клиента пока недоступен: капча требует браузера/WebView, а WebView в проекте
принципиально не используется.

### Realtime

- Подключение: `wss://<host>/ws?token=<JWT>`.
- Обрабатываются события `presence`, `message`, `message_edited`,
  `message_deleted`, `read`, `chat_updated`, `chat_deleted`.
- При новом сообщении чат поднимается наверх и увеличивает счётчик непрочитанных.
- Открытая переписка сразу расшифровывает сообщение и отмечает его прочитанным.
- Переподключение с задержкой 1→2→4→…→30 секунд и джиттером.
- Если сервер закрыл сокет кодом 1008, клиент проверяет сессию через `/api/me`
  и при 401 возвращает на экран входа.

### Сообщения

- История: `GET /api/messages/:chat_id?limit=100`.
- Ключ чата: `GET /api/chats/:chat_id/key`.
- Отправка: `POST /api/messages`.
- AES-256-GCM: 12-байтовый IV, ciphertext + 16-байтовый tag в base64.
- Показываются текст, время, автор в группах, статус отправки; поддерживаются
  `message_edited` и `message_deleted`.

### Файлы

- Вложение: выбор через системный пикер, `POST /api/upload` с SHA-256 и `chat_id`.
- Отправка: `POST /api/messages` с `file_id` и зашифрованной подписью.
- Скачивание: `GET /api/files/:id` с JWT; изображения показываются в пузыре,
  остальные файлы открываются через системное приложение.
- Ограничение сервера: 50 МБ, изображения/видео/аудио/PDF/архивы.

### Настройки

- Профиль: имя, username, «о себе», аватар (`POST /api/profile`,
  `POST /api/profile/avatar`).
- Оформление: 6 акцентных цветов и 6 вариантов обоев чата; сохраняется локально.
- Сервер: активный профиль, состояние соединения, смена сервера.
- Аккаунт: выход и удаление аккаунта.
- `GET /api/server-info` показывает, открыта ли регистрация; новый аккаунт
  создаётся через `POST /api/register` после `POST /api/connect`.

## Что дальше

- стикеры, реакции, ответы на сообщения и редактирование в UI;
- светлая тема и загрузка своих обоев;
- WebRTC-звонки (сигналинг уже описан событиями `call_*`);
- FCM-push (на сервере пока только web-push);
- капча и кастомная иконка приложения.

Серверная часть не изменялась: клиент использует существующие эндпоинты
`/api/server-info`, `/api/connect`, `/api/login`, `/api/register`, `/api/me`,
`/api/profile`, `/api/chats`, `/api/messages/:chat_id`, `/api/chats/:chat_id/key`,
`/api/messages`, `/api/upload`, `/api/files/:id`, `/api/chats/read`,
`/api/chats/pin`, `/api/chats/block` и `/ws`.
