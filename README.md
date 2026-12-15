# SumiVPN

Минималистичный Android VPN-клиент на sing-box. Интерфейс построен вокруг трёх действий: добавить ключ, выбрать сервер и подключиться.

## Возможности

- Импорт VLESS share links: `vless://...`, ссылка без схемы (`UUID@host:port?... `), несколько строк или base64-подписка.
- Импорт HTTPS-ссылок подписки, содержащих VLESS share links.
- Выбор сохранённого сервера и подключение через Android `VpnService`.
- Выбор DNS: Cloudflare, Google или AdGuard. Новое значение применяется при следующем подключении.
- UUID выбранного VLESS-профиля отображается в настройках и доступен для копирования. Это идентификатор ключа, а не аккаунт SumiVPN.
- Сохранение импортированных ключей в Android encrypted storage.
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
- Android SDK и JDK 17.

## Запуск локально

```bash
flutter pub get
flutter analyze
flutter test
flutter run
```

Release APK:

```bash
flutter build apk --release --split-per-abi
```

Без настроенного release keystore локальная release-сборка не предназначена для распространения. Подписанные APK для пользователей публикуются через GitHub Actions после настройки четырёх secrets ниже.

## Релизная подпись

GitHub Actions выполняет анализ, тесты и ARM64 debug-сборку на push/PR. Релиз создаётся только для тега формата `vX.Y.Z`; workflow подставляет версию из тега и монотонный `versionCode` из номера запуска.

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

Публикация:

```bash
git tag v0.0.1
git push origin v0.0.1
```

Workflow собирает отдельно APK для ARM64 и ARMv7, вычисляет SHA-256 и прикладывает файлы к GitHub Release. Без всех четырёх secrets релизный job завершится ошибкой, а не опубликует APK с временной debug-подписью.

## Важные ограничения

- У приложения нет аккаунтов, биллинга и собственной проверки подписки. UUID в настройках — идентификатор выбранного VLESS-профиля.
- Приложение не содержит собственного backend, биллинга или панели управления аккаунтом.
- Поддержка конкретной VLESS-конфигурации зависит от транспорта и параметров сервера. Конфигурация проверяется встроенным sing-box до запуска.
- Успешная сборка не заменяет проверку на реальном устройстве: нужны тесты IPv4/IPv6, DNS, смены сети, сна устройства и переподключения с реальными узлами.
- В текущем проекте нет заявления о прохождении Google Play VPN declaration или публикации в Google Play.

## Структура

- `lib/` — приложение, модели, VLESS parser и генератор sing-box config.
- `test/` — unit-тесты парсера и генератора конфигурации.
- `integration_test/` — Android Emulator tests in the root Flutter application, using the same Android host project as the shipped APK. Run from the repository root with an Android Emulator: `flutter test --reporter expanded integration_test/singbox_config_test.dart -d emulator-5554`. These tests check whether the bundled sing-box core accepts the generated configurations; they do not prove connectivity to a production VPN server.
- `.github/workflows/` — CI, сборка APK и подписанная публикация по тегу.
- `PRIVACY.md` — описание локального хранения и сетевого поведения.
