# ColorButton — личное iOS-приложение

Это **публичный** репозиторий (github.com/tolomiesfelix-png/ColorButton). Личные данные сюда не писать. Обзор всего проекта и журнал — в родительской папке: `../CLAUDE.md` и `../docs/ИСТОРИЯ.md` (они не в git).

Сейчас это тестовое приложение: круглая кнопка по центру меняет цвет и даёт вибрацию. Из него же будет расти настоящее приложение владельца (разделы «Сегодня», «Книги» и т. д.) — **с тем же bundle id**, чтобы ставиться обновлением и не занимать новый слот.

## Как устроено

| Файл | Что это |
|---|---|
| `Sources/ColorButtonApp.swift` | Весь код приложения (SwiftUI, iOS 17+) |
| `Sources/en.lproj`, `Sources/ru.lproj` `/InfoPlist.strings` | Название на экране «Домой»: ColorButton / Кнопка |
| `project.yml` | Описание проекта для XcodeGen (файла `.xcodeproj` в репозитории нет, он генерируется при сборке) |
| `.github/workflows/build.yml` | Сборка в GitHub Actions и публикация `.ipa` |
| `ИНСТРУКЦИЯ.md` | Установка на iPhone для пользователя |

- Bundle id: `com.slavik.colorbutton`. Минимальная iOS: 17.0. Только iPhone, только портрет.
- Mac у владельца нет, Xcode локально недоступен. Компьютер: Windows 11, есть git, нет `gh`.

## Сборка

1. Любой `git push` в `main` запускает workflow (изменения только в `.md` сборку не запускают).
2. Runner `macos-15-intel`: `brew install xcodegen` → `xcodegen generate` → `xcodebuild` без подписи (`CODE_SIGNING_ALLOWED=NO`) → `Payload/ColorButton.app` → `ColorButton.ipa`.
3. `.ipa` публикуется в релиз с тегом `latest` (старый релиз удаляется). Постоянная ссылка:
   `https://github.com/tolomiesfelix-png/ColorButton/releases/download/latest/ColorButton.ipa`
4. Статус сборки можно смотреть без авторизации: `curl -s https://api.github.com/repos/tolomiesfelix-png/ColorButton/actions/runs?per_page=1`.

Пуш: `git push` из папки репозитория. Вход в GitHub закеширован в Git Credential Manager. Если снова попросит вход — запускать `git push` во вкладке терминала пользователя (окно входа из фонового процесса не показывается), вход делает сам пользователь.

## Установка на iPhone

SideStore на телефоне (поставлен через iloader с ПК). Подписывает бесплатным Apple ID владельца на 7 дней и продлевает сам по Wi-Fi при включённом LocalDevVPN.

Установка/обновление — открыть в Safari на iPhone:
```
sidestore://install?url=https://github.com/tolomiesfelix-png/ColorButton/releases/download/latest/ColorButton.ipa
```
Обновление поверх сохраняет данные приложения. Удаление приложения — стирает их.

Лимиты бесплатного Apple ID: 3 приложения одновременно **включая SideStore** (сейчас занято 2: SideStore + ColorButton), 10 новых App ID в неделю.

## Грабли (уже наступили — не повторять)

- **Кириллица в `CFBundleDisplayName`** → SideStore: «Bundle identifier unavailable: An invalid value 'Кнопка' was provided for the parameter 'appIdName'». В Info.plist имя только латиницей; русское — через `ru.lproj/InfoPlist.strings`.
- **ARM-раннер `macos-15`** дважды не выделился («The job was not acquired by Runner… capacity constraints»), задание отменялось через 15 минут. Работает `macos-15-intel`.
- **iTunes из Microsoft Store** не ставит службу Apple Mobile Device → iloader не видит iPhone. Нужен `iTunes64Setup.exe` с apple.com (стоит в `D:\Programs\iTunes`). После удаления Store-версии остался битый драйвер `appleusb.inf` (был `oem72.inf`) — Windows выбирала его и не могла установить. Лечение (нужен админ): `pnputil /delete-driver oem72.inf /uninstall`, `pnputil /remove-device <InstanceId iPhone>`, `pnputil /scan-devices`. Проверка: устройство `USB\VID_05AC&PID_12A8\…` должно называться «Apple Mobile Device USB Driver».
- **Вход в SideStore: ошибки 503 / 401 / -45063** — проблема Anisette-сервера. По документации SideStore: Settings → User Customizations → On-Device Anisette OFF; Settings → Anisette Servers → «SideStore (new)», Auto Rotation OFF; Anisette Client Config → Remote Server Sync → save as overrides; Reset adi.pb (keep headers); перезапустить и войти. Не помогло — другой сервер (SideStore (Windows ADI), jkcoxson, Lill q).
- **Счётчик «7 DAYS» сразу после установки SideStore** может просто крутиться без уведомления — это нормально, подпись свежая. Проверять установкой приложения.
- **Нет иконки** → SideStore показывает крутящуюся заглушку вместо иконки. Добавить AppIcon в следующей версии.

## Состояние и следующие шаги

- 08.12.2026: кнопка установлена и работает на iPhone.
- Дальше: превратить приложение в «Сегодня» + «Книги» (ждём ответа владельца по разделам, названию и стилю), добавить иконку, хранение данных на телефоне и выгрузку в файл.
