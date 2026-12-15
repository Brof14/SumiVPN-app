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
- `SUMI_FIELD_TEST_APPROVED` — точное значение `YES`, устанавливай только после успешной проверки на физическом Android-устройстве с реальным VLESS-сервером.

### Проверка перед релизом

Установи тестовую сборку на физический телефон и проверь:

1. Импорт рабочего VLESS-ключа и корректность отображения выбранного сервера.
2. Запрос системного VPN-разрешения, подключение, реальную загрузку сайтов и передачу трафика.
3. Открытие IPv4- и IPv6-ресурсов, работу DNS и выбранного DNS-профиля.
4. Переключение Wi-Fi/мобильной сети, блокировку экрана, пробуждение и восстановление соединения.
5. Отключение из приложения и системного уведомления; после отключения трафик должен идти напрямую.
6. Повторное подключение после принудительного закрытия приложения и перезагрузки телефона.

Если какой-либо пункт не пройден, не устанавливай `SUMI_FIELD_TEST_APPROVED`. Этот gate не заменяет проверку: он фиксирует явное подтверждение владельца проекта.

Публикация:

```bash
git tag v0.0.1
git push origin v0.0.1
```

Workflow собирает отдельно APK для ARM64 и ARMv7, проверяет подписи, вычисляет SHA-256 и прикладывает файлы к GitHub Release. Без четырёх signing secrets и `SUMI_FIELD_TEST_APPROVED=YES` релизный job завершится ошибкой и не опубликует APK.

## Важные ограничения

- У приложения нет аккаунтов, биллинга и собственной проверки подписки. UUID в настройках — идентификатор выбранного VLESS-профиля.
- Приложение не содержит собственного backend, биллинга или панели управления аккаунтом.
- Поддержка конкретной VLESS-конфигурации зависит от транспорта и параметров сервера. Конфигурация проверяется встроенным sing-box до запуска.
- Успешная сборка не заменяет проверку на реальном устройстве: нужны тесты IPv4/IPv6, DNS, смены сети, сна устройства и переподключения с реальными узлами.
- Зафиксированный upstream `flutter_singbox_client` на commit `c8538b7bd3eca2d8618fc5dae495215cc535a9e4` включает Android core sing-box `1.14.0-alpha.20`. Это prerelease-ядро, не стабильная production-версия. Перед публикацией необходимо обновить или самостоятельно пересобрать совместимые Android bridge и `libbox.aar` на стабильном sing-box, затем повторить emulator и field tests. CI разрешает prerelease-ядро при PR-проверках, но блокирует релизный тег, если runtime сообщает alpha/beta/rc/dev.
- В текущем проекте нет заявления о прохождении Google Play VPN declaration или публикации в Google Play.

## Структура

- `lib/` — приложение, модели, VLESS parser и генератор sing-box config.
- `test/` — unit-тесты парсера и генератора конфигурации.
- `integration_test/` — проверки встроенного sing-box в Android Emulator. CI запускает их в изолированной временной копии приложения с тем же Android host project. Зависимость `integration_test` намеренно не добавлена в production `pubspec.yaml`: она регистрирует тестовый Android-плагин, который не должен попадать в релизный APK. Тесты проверяют принятие конфигураций ядром, но не подтверждают подключение к реальному VPN-серверу.
- `.github/workflows/` — CI, сборка APK и подписанная публикация по тегу.
- `PRIVACY.md` — описание локального хранения и сетевого поведения.
