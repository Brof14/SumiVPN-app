# SumiVPN

Android VPN-клиент на sing-box. Основной сценарий: добавить подписку провайдера, выбрать сервер и подключиться.

## Возможности

- Импорт HTTPS-ссылки подписки провайдера или отдельной ссылки сервера.
- Списки серверов в обычном текстовом формате и base64; по одному серверу на строку.
- Совместимые с Happ заголовки и метаданные: название профиля, upload/download/total, срок действия, интервал обновления, сайт, поддержка, объявления и уведомление об окончании с URL продления.
- Те же метаданные можно передать в первых строках тела подписки с префиксом `#`; поддерживаются `announce`, `sub-info-text`, `sub-info-button-*` и `sub-expire-*`.
- Карточка подписки показывает использованный и общий трафик, срок действия, серверы, время последнего обновления и сообщение провайдера; ссылки сайта, поддержки и продления открываются через Android.
- Ручное обновление и периодическая проверка интервала провайдера при работающем приложении; при запуске и возвращении в приложение также проверяются просроченные обновления. Постоянная фоновая задача после закрытия приложения пока не реализована.
- При неудачном обновлении предыдущий рабочий список серверов сохраняется.
- Протоколы подписок: VLESS, VMess, Trojan, Shadowsocks SIP002, Hysteria2, TUIC, SOCKS4/5 и HTTP(S) proxy. Для VLESS/VMess/Trojan поддерживаются TCP, WebSocket, gRPC, HTTP, HTTPUpgrade и QUIC; для VLESS — REALITY и Vision flow.
- UDP packet encoding: стандартный XUDP, явные `xudp` и `packetaddr`.
- XHTTP и неизвестные транспорты отклоняются при импорте, а не превращаются в заведомо некорректный конфиг.
- Ограничения: тело подписки до 16 МБ, до 256 строк и до 256 сохранённых серверов.
- Выбор сохранённого сервера и подключение через Android `VpnService`.
- Выбор DNS: Cloudflare, Google или AdGuard. Новое значение применяется при следующем подключении.
- UUID выбранного VLESS-профиля отображается в настройках и доступен для копирования.
- Ссылки подписок, ключи и метаданные хранятся в Android encrypted storage.
- Реальное состояние VPN и таймер сессии из событий sing-box, а не имитация подключения.

## Технологии и лицензии

- Flutter / Dart.
- [flutter_singbox_client](https://github.com/amir-zr/flutter_singbox_client), закреплённый на конкретном commit.
- [sing-box](https://github.com/SagerNet/sing-box) через `libbox.aar`.
- GPL-3.0: клиент и распространяемая сборка должны сохранять требования GPL. См. [LICENSE](LICENSE) и [NOTICE.md](NOTICE.md).

Репозиторий [Sora](https://github.com/levvs-one/sora) использовался только как ориентир по простоте сценария. Код и графические материалы из его текущей ветки не копируются: её LICENSE ограничивает копирование и распространение. Из [ByMeVPN-app](https://github.com/Brof14/ByMeVPN-app) не переносится Xray runtime; он несовместим с выбранным sing-box runtime.

## Платформы

- **Android:** поддерживается текущей реализацией.
- **iOS:** пока не поддерживается. Flutter-код интерфейса переносим, но закреплённая версия `flutter_singbox_client` объявляет только Android-платформу. Для iOS требуется отдельная реализация VPN через Network Extension и системный tunnel provider.
## Требования

- Android 7.0 / API 24 или новее.
- Flutter 3.50.3 (версия закреплена в CI), Dart из этой поставки.
- Android SDK, Android NDK r28 и JDK 17.
- Go 1.26.11, Git и Python 3 для сборки стабильного Android AAR sing-box.

## Запуск локально

```bash
flutter pub get
bash tool/build_android_singbox.sh
flutter analyze lib test
flutter test
flutter run
```

Скрипт фиксирует исходный commit `v1.14.9`, ограничивает upstream build tags набором, необходимым SumiVPN, собирает `libbox.aar` и заменяет AAR в локальном Pub cache. На Windows запускай его из Git Bash или WSL после настройки `ANDROID_HOME` и `ANDROID_NDK_HOME`. CI выполняет ту же сборку автоматически.

Release APK:

```bash
flutter build apk --release --split-per-abi
```

Перед локальной release-сборкой сначала выполни `bash tool/build_android_singbox.sh`, чтобы APK использовал стабильное ядро. Без настроенного release keystore локальная сборка не предназначена для распространения. Подписанные APK для пользователей публикуются через GitHub Actions после настройки signing secrets и прохождения проверок ниже.

## Релизная подпись

GitHub Actions собирает стабильный Android AAR sing-box из закреплённого upstream commit, затем использует этот же артефакт в анализе, unit-тестах, Android Emulator и сборке APK. На push/PR собираются ARM64 debug и ARMv7/ARM64 release preflight APK; релиз создаётся только для тега `vX.Y.Z`, после повторной проверки stable core, field-test approval и подписи. Версия приложения берётся из тега, `versionCode` — из номера workflow run.

Для проверки на физическом телефоне CI также подписывает preflight APK временным тестовым ключом, который создаётся заново для каждого запуска. Артефакт `sumi-preflight-apks` содержит ARM64 и ARMv7 APK и SHA-256. Это **не production-подпись**: тестовый APK нельзя обновить production APK. Перед установкой production-версии удали тестовую сборку; затем установи релиз, подписанный постоянным keystore проекта.

Перед первым релизом создай отдельный release keystore локально. Пример для JDK 17:

```bash
keytool -genkeypair -v \
  -keystore sumi-release.jks \
  -alias sumi \
  -keyalg RSA -keysize 4096 \
  -validity 10000
```

Сохрани `sumi-release.jks` и пароли в надёжном резервном месте. Потеря keystore не позволит выпускать обновления с прежней подписью. Не добавляй keystore или его base64-копию в Git.

В PowerShell закодируй keystore:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes(".\\sumi-release.jks")) |
  Set-Content -Encoding ascii -NoNewline ".\\sumi-release.jks.base64"
```

В GitHub открой Settings → Secrets and variables → Actions и создай repository secrets:

- `SUMI_KEYSTORE_BASE64` — содержимое файла `sumi-release.jks.base64`.
- `SUMI_KEYSTORE_PASSWORD` — пароль keystore.
- `SUMI_KEY_ALIAS` — `sumi` (или выбранный alias).
- `SUMI_KEY_PASSWORD` — пароль ключа.
- `SUMI_FIELD_TEST_APPROVED_SHA` — полный commit SHA, который был установлен на физическое Android-устройство и прошёл весь checklist ниже. Перед созданием release-тега получи SHA через `git rev-parse HEAD`; значение секрета должно точно совпадать с commit, на который указывает тег. Старое подтверждение от другого commit не подходит.

### Проверка перед релизом

В workflow artifact `sumi-preflight-apks` лежат подписанные временным CI-ключом тестовые сборки для ARM64 и ARMv7. Для ARM64 установка через ADB:

```bash
adb install sumi-vpn-arm64-preflight.apk
```

Тестовый ключ создаётся заново для каждого CI-запуска. Поэтому перед установкой другой preflight-сборки из нового запуска удали старую; перед установкой production APK тестовую сборку также нужно удалить. Временная подпись никогда не используется для production-релизов.

Установи тестовую сборку на физический телефон с реальным VLESS-сервером и проверь:

1. Импорт рабочего VLESS-ключа и корректность отображения выбранного сервера.
2. Запрос системного VPN-разрешения, подключение, реальную загрузку сайтов и передачу трафика.
3. Открытие IPv4- и IPv6-ресурсов, работу DNS и выбранного DNS-профиля.
4. Переключение Wi-Fi/мобильной сети, блокировку экрана, пробуждение и восстановление соединения.
5. Отключение из приложения и системного уведомления; после отключения трафик должен идти напрямую.
6. Повторное подключение после принудительного закрытия приложения и перезагрузки телефона.

Если какой-либо пункт не пройден, не устанавливай `SUMI_FIELD_TEST_APPROVED_SHA`. Gate сравнивает его с `GITHUB_SHA` релизного тега, поэтому подтверждение нельзя случайно перенести на другой commit. Этот механизм фиксирует ручное подтверждение владельца проекта и не заменяет саму проверку.

Публикация:

```bash
git tag v0.0.1
git push origin v0.0.1
```

Workflow собирает отдельно APK для ARM64 и ARMv7, проверяет подписи, вычисляет SHA-256 и прикладывает файлы к GitHub Release. Без четырёх signing secrets и `SUMI_FIELD_TEST_APPROVED_SHA`, совпадающего с точным `GITHUB_SHA` релизного тега, release job завершится ошибкой и не опубликует APK.

## Важные ограничения

- У приложения нет собственных аккаунтов и биллинга. Данные о тарифе и трафике отображаются только тогда, когда их прислал провайдер; приложение не подтверждает оплату и не заменяет личный кабинет провайдера. UUID в настройках — идентификатор выбранного VLESS-профиля.
- Приложение не содержит собственного backend, биллинга или панели управления аккаунтом.
- Поддержка конкретной конфигурации зависит от протокола, транспорта и параметров сервера. Конфигурация проверяется встроенным sing-box до запуска.
- Успешная сборка и Android Emulator не заменяют проверку на реальном устройстве: нужны тесты IPv4/IPv6, DNS, смены сети, сна устройства и переподключения с реальными узлами. В CI нет реального VLESS-сервера и не выполняется end-to-end проверка прохождения пользовательского трафика.
- Автоматический запуск VPN после перезагрузки и Android Always-on VPN в этой версии не поддерживаются; подключение запускается пользователем из приложения.
- В upstream `flutter_singbox_client` закреплённый AAR содержит `sing-box 1.14.0-alpha.20`, поэтому он не попадает в APK. `tool/build_android_singbox.sh` заменяет его на Android `libbox.aar`, собранный из официального стабильного `sing-box v1.14.9` (commit `45705f2fd5aaece9b64ee55802b5ec04e658c6a0`). Для SumiVPN включены Android TUN, VLESS, uTLS и QUIC; неиспользуемые Naive/Cronet, Tailscale, OpenVPN/OpenConnect, Clash API и USB/IP исключены. CI передаёт одинаковый AAR в Android Emulator и APK build.
- В текущем проекте нет заявления о прохождении Google Play VPN declaration или публикации в Google Play.

## Структура

- `lib/` — приложение, модели, VLESS parser и генератор sing-box config.
- `test/` — unit-тесты парсера и генератора конфигурации.
- `integration_test/` — проверки встроенного sing-box в Android Emulator. CI запускает их в изолированной временной копии приложения с тем же Android host project. Зависимость `integration_test` намеренно не добавлена в production `pubspec.yaml`: она регистрирует тестовый Android-плагин, который не должен попадать в релизный APK. Тесты проверяют принятие конфигураций ядром, но не подтверждают подключение к реальному VPN-серверу.
- `tool/build_android_singbox.sh` — сборка закреплённого стабильного Android `libbox.aar`.
- `tool/patch_flutter_singbox_android.sh` — идемпотентный Android adapter для стабильного sing-box API; неиспользуемые Tailscale SSH, platform shell и bridge отключены.
- `.github/workflows/` — CI, сборка нативного ядра, APK и подписанная публикация по тегу.
- `PRIVACY.md` — описание локального хранения и сетевого поведения.
