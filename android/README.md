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
    message.dart           сообщение и реакции
    sticker.dart           стикеры и стикер-паки
  services/
    api_client.dart        Dio-клиент API Flash
    socket_service.dart    WebSocket с reconnect/backoff
    message_crypto.dart    AES-256-GCM для сообщений
  state/
    app_controller.dart    профили, сессия, вход/выход
    appearance_controller.dart  акцент и обои
    chats_controller.dart  список чатов + обработка WS-событий
    chat_messages_controller.dart  история, отправка, расшифровка
    call_controller.dart   WebRTC-звонки и сигналинг
    realtime_events.dart   общая шина WS-событий
    realtime_sender.dart   общий WebSocket для отправки сигналов
    presence.dart          online-пользователи и статус соединения
  screens/                 splash, серверы, вход, регистрация, чаты,
                           переписка, просмотрщик медиа, звонок, профиль,
                           стикеры, оформление, настройки, профиль
                           пользователя, нижняя пилюля «Чаты/Настройки»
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
  `message_deleted`, `message_reaction`, `read`, `chat_updated`, `chat_deleted`.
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
- Долгое нажатие на сообщение: быстрые реакции, ответ, профиль автора,
  копирование текста, изменение и удаление своих сообщений. Двойной тап — ответ.
- Редактирование: `POST /api/messages/edit` (текст и IV шифруются заново);
  изменение приходит всем участникам событием `message_edited`.
- Удаление: `POST /api/messages/delete`; сообщение исчезает у всех.
- Реакции: `POST /api/messages/react` с `msg_id` и `emoji`; повторное нажатие
  снимает реакцию. Обновления приходят событием `message_reaction`.
- Ответы: `reply_to` при отправке; в пузыре показывается цитата оригинала.

### Звонки

- Аудио- и видеозвонки между пользователями Flash: кнопки в шапке личного чата
  и в профиле пользователя.
- Сигналинг — через тот же WebSocket событиями `call_invite`, `call_accept`,
  `call_offer`, `call_answer`, `call_ice`, `call_reject`, `call_end`,
  `call_busy`, `call_unavailable`; сервер их только пересылает.
- ICE-серверы: `GET /api/ice` (STUN/TURN), при недоступности — STUN Google.
- Медиа идёт напрямую (WebRTC, `flutter_webrtc`), не через сервер.
- Экран звонка: аватар и имя, таймер, приём/отклонение, выключение микрофона,
  камеры, локальное превью и удалённое видео на весь экран.
- Если камера недоступна, видеозвонок автоматически переходит в аудио.
- Входящий звонок показывается поверх любого экрана; при отсутствии ответа
  через 45 секунд звонок отменяется.

### Стикеры

- Отправка: `POST /api/messages` с `file_id` и `is_sticker=1`.
- Пикер: `GET /api/stickers/packs` — свои и добавленные паки.
- Нажатие на чужой стикер открывает его пак (`GET /api/stickers/by-file/:id`);
  пак можно добавить себе (`POST /api/stickers/packs/subscribe`), но нельзя
  редактировать. Если сервер не отдал пак по `file_id`, клиент ищет его в общем
  списке паков.
- Стикеры рисуются без пузыря и подписи, как в Telegram.
- Свои паки: экран «Стикеры» в настройках или кнопка «Мои паки» в пикере.
  Создание — `POST /api/stickers/packs/create`, загрузка картинок —
  `POST /api/stickers/add` (multipart, поле `sticker`, SHA-256), удаление —
  `POST /api/stickers/packs/delete`.

### Файлы

- Вложение: кнопка «+» открывает шторку **Галерея / Файл / Камера / Видео**;
  загрузка идёт через `POST /api/upload` с SHA-256 и `chat_id`.
- Отправка: `POST /api/messages` с `file_id` и зашифрованной подписью.
- Скачивание: `GET /api/files/:id` с JWT. Метаданные файла (`file_name`,
  `file_mime`, `file_size`) приходят вместе с сообщением.
- Фото и видео открываются во встроенном полноэкранном просмотрщике: листание
  влево/вправо по всем медиа чата, зум фото, воспроизведение видео и сохранение
  в галерею.
- Остальные вложения открываются системным приложением или сохраняются через
  диалог: картинки — в галерею (`gal`), файлы — `file_picker`.
- Ограничение сервера: 50 МБ, изображения/видео/аудио/PDF/архивы.

### Профили людей

- `GET /api/users/:username` — ник, имя, «о себе», аватар, last_seen.
- Профиль открывается из шапки личного чата, из имени автора в группе и из
  меню сообщения.
- Кнопка «Написать» создаёт личный чат (`POST /api/chats/direct`) и открывает
  переписку.

### Настройки

- Профиль: имя, username, «о себе», аватар (`POST /api/profile`,
  `POST /api/profile/avatar`).
- Оформление: 12 акцентных цветов, 12 градиентных обоев, свои обои из
  галереи и размер текста (4 варианта). Всё сохраняется локально.
- Сервер: активный профиль, состояние соединения, смена сервера.
- Аккаунт: выход и удаление аккаунта.
- `GET /api/server-info` показывает, открыта ли регистрация; новый аккаунт
  создаётся через `POST /api/register` после `POST /api/connect`.

## Что дальше

- светлая тема;
- FCM-push для входящих звонков и сообщений при закрытом приложении
  (на сервере пока web-push);
- капча и кастомная иконка приложения.

На сервере добавлены реакции и поиск сообщения по id, а также пак стикера по
`file_id` и флаг подписки:

- `POST /api/messages/react`
- `GET /api/messages/:chat_id/search?q=<message_id>`
- `GET /api/stickers/by-file/:file_id`
- `is_subscribed` в `GET /api/stickers/packs`

Остальные эндпоинты: `/api/server-info`, `/api/connect`, `/api/login`,
`/api/register`, `/api/me`, `/api/users/:username`, `/api/profile`,
`/api/chats`, `/api/chats/direct`, `/api/messages/:chat_id`,
`/api/chats/:chat_id/key`, `/api/messages`, `/api/upload`, `/api/files/:id`,
`/api/chats/read`, `/api/chats/pin`, `/api/chats/block`, `/api/ice` и `/ws`.
