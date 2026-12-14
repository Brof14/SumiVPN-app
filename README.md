# SumiVPN

Минималистичный Android VPN-клиент на sing-box. Интерфейс построен вокруг трёх действий: добавить ключ, выбрать сервер и подключиться.

## Возможности

- Импорт VLESS share links: `vless://...`, ссылка без схемы (`UUID@host:port?... `), несколько строк или base64-подписка.
- Импорт HTTPS-ссылок подписки, содержащих VLESS share links.
- Выбор сохранённого сервера и подключение через Android `VpnService`.
- Выбор DNS: Cloudflare, Google или AdGuard. Новое значение применяется при следующем подключении.
- Локальное поле ID аккаунта. Оно не выполняет вход и не подтверждает подписку: для серверной авторизации нужен API провайдера.
- Сохранение импортированных ключей и ID в Android encrypted storage.
- Реальное состояние VPN и таймер сессии из событий sing-box, а не имитация подключения.

## Технологии и лицензии

- Flutter / Dart.
- [flutter_singbox_client](https://github.com/amir-zr/flutter_singbox_client), закреплённый на конкретном commit.
- [sing-box](https://github.com/SagerNet/sing-box) через `libbox.aar`.
- GPL-3.0: клиент и распространяемая сборка должны сохранять требования GPL. См. [LICENSE](LICENSE) и [NOTICE.md](NOTICE.md).

Репозиторий [Sora](https://github.com/levvs-one/sora) использовался только как ориентир по простоте сценария. Код и графические материалы из его текущей ветки не копируются: её LICENSE ограничивает копирование и распространение. Из [ByMeVPN-app](https://github.com/Brof14/ByMeVPN-app) не переносится Xray runtime; он несовместим с выбранным sing-box runtime.

## Требования

- Android 7.0 / API 24 или новее.
- Flutter stable и Dart, совместимые с зависимостями из `pubspec.yaml`.
- JDK 17 для Android-сборки.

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

## Релизная подпись

GitHub Actions собирает и тестирует приложение на push/PR. Для публикации APK в GitHub Releases необходимо добавить в Settings → Secrets and variables → Actions следующие repository secrets:

- `SUMI_KEYSTORE_BASE64` — base64 содержимое release keystore.
- `SUMI_KEYSTORE_PASSWORD`
- `SUMI_KEY_ALIAS`
- `SUMI_KEY_PASSWORD`

После этого push тега `vX.Y.Z` запустит подписанную сборку и публикацию APK для поддерживаемых ABI. Без этих секретов workflow намеренно не публикует релиз: APK, подписанный временным debug-ключом runner'а, не подходит для безопасных обновлений поверх предыдущей версии.

## Важные ограничения

- ID аккаунта хранится только локально. Он не привязывает ключ к серверной учётной записи и не проверяет оплату или срок подписки.
- Приложение не содержит собственного backend, биллинга или панели управления аккаунтом.
- Поддержка конкретной VLESS-конфигурации зависит от транспорта и параметров сервера. Конфигурация проверяется встроенным sing-box до запуска.
- Успешная сборка не заменяет проверку на реальном устройстве: нужны тесты IPv4/IPv6, DNS, смены сети, сна устройства и переподключения с реальными узлами.
- В текущем проекте нет заявления о прохождении Google Play VPN declaration или публикации в Google Play.

## Структура

- `lib/` — приложение, модели, VLESS parser и генератор sing-box config.
- `test/` — unit tests parser/config.
- `.github/workflows/` — CI, сборка APK и подписанная публикация по тегу.
- `PRIVACY.md` — описание локального хранения и сетевого поведения.
