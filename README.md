<p align="center"><img src="Telegram/Telegram-iOS/Icons.xcassets/YuGramIcon.imageset/YuGramIcon@3x.png" width="108" alt="YuGram"></p>

# YuGram для iOS

Неофициальный клиент на базе [Telegram-iOS](https://github.com/TelegramMessenger/Telegram-iOS). Проект не связан с командой Telegram. Исходный код опубликован с сохранением лицензии.

## Где найти функции

Откройте **Настройки → Настройки YuGram**. Чтобы скопировать числовой Telegram ID человека, нажмите на него в профиле. ID пользователя и код установки YuGram отличаются.

| Раздел | Возможности |
| --- | --- |
| Режим призрака | При включении и возврате в приложение YuGram отправляет статус «не в сети», отменяет видимый набор текста и скрывает новый набор, запись голоса и кружков. Автоматические отметки о прочтении в чатах отключаются. Активность в других клиентах, отправка сообщений и просмотр историй могут выдать вас. |
| Удалённые сообщения | Включите «Сохранять удалённые» для нужного аккаунта. Уже полученное входящее сообщение останется на этом устройстве с пометкой «Удалено» рядом со временем и станет чуть прозрачнее. |
| Оформление | Падающие снежинки в чатах, метки коллекционных имён и локальных NFT в профилях. Снег отключается при энергосбережении или уменьшении движения в iOS. |
| Войсченджер | Настройте звук голосовых сообщений и видеокружков по отдельности. Кроме обычного голоса есть 11 эффектов — ниже, выше, робот, эхо, рация, гигант, гелий, тремоло, 8 бит, хор и пещера. Выберите эффект до записи. Звонки и диктовка не меняются. |
| Кружки до 60 FPS | Включено по умолчанию. Если подходящего формата нет или двум камерам не хватает ресурсов, YuGram запрашивает 30 FPS. При необходимости переключение между камерами происходит с одним активным объективом. Реальная частота зависит от iPhone и нагрузки. Для экономии заряда выключите «Кружки до 60 FPS» до начала записи. |
| Видеокружки | Пикселизация лица, размытие, клоун и вопросительный знак. Маски используют разрешение 400 × 400 и могут терять лицо в движении. Проверьте результат перед отправкой. |
| Локальный баланс | Бесплатно добавляйте Stars и GRAM. Баланс и локальные подарки хранятся отдельно для каждого аккаунта на этом устройстве. |
| Модерация | Откройте `/menu` в личном чате с ботом. Владелец выдаёт бейджи в разделе «Бейджи». Самолёт владельца или администратора и значок разработчика `{}` появляются рядом с именем в шапке профиля. |

### Коллекция из маркета подарков

1. Пополните нужную валюту в **Настройки → Настройки YuGram → Локальный баланс**.
2. Откройте каталог перепродажи конкретного подарка. Над сеткой переключите **Telegram → Локально**. Новый экран маркета всегда открывается в режиме обычных платежей Telegram.
3. Нажмите на лот. На экране **YuGram · Локально** выберите одну из валют с ценой у этого лота и подтвердите списание. Если выбран другой получатель, локальная копия всё равно попадёт только в вашу коллекцию.
4. Откройте **Мои NFT** в маркете или **Мои локальные NFT** в настройках YuGram. В своём профиле нажмите на строку «Локальные NFT · YuGram». Видимость строки управляется переключателем в разделе «Оформление».

В локальном режиме YuGram использует графику и номер подарка из каталога. Копия не меняет владельца оригинала, её нельзя передать, перепродать или вывести в блокчейн. Повторное открытие купленного экземпляра не списывает средства. Для загрузки графики может понадобиться интернет.

### Приватность

**Как работают локальные копии.** Настройка по умолчанию выключена. Она действует в личных и секретных чатах, группах, темах и каналах. При получении удаления YuGram сохраняет текст, подписи и поддерживаемые вложения в базе этого аккаунта на устройстве. Доступность файлов зависит от кеша. Приложение не восстанавливает сообщения, которых нет на устройстве, и пропускает одноразовые медиа, сообщения с таймером и служебные события. Ручное удаление в YuGram и очистка чата не создают копий. Удаление с другого вашего устройства может прийти как обычное удаление с сервера.

Чтобы убрать одну копию, удерживайте её и выберите **Удалить копию**. Для очистки всех копий текущего аккаунта откройте **Настройки YuGram → Удалённые сообщения → Удалить все копии**. Отключение переключателя прекращает сохранение новых копий. Старые остаются до удаления.

**Приватность.** При активации и примерно раз в минуту открытый клиент проверяет статус блокировки на сервере YuGram. Клиент передаёт случайный ключ из Keychain по HTTPS. Сервер видит IP-адрес соединения и хранит привязанные коды установки и данные модерации. При привязке через бота код установки связывается с Telegram ID. ID и роль обладателя бейджа становятся видимыми другим клиентам. Переписка, номера телефонов, данные входа и список контактов не нужны для модерации. Блокировка сохраняется после перезапуска и смены аккаунта, пока доступна та же запись Keychain. На экране блокировки MP3 воспроизводится по нажатию.

[Команды бота и развёртывание сервера](YuGramBot/README.md) · [Исходник иконки](branding/YuGram/YuGram.svg)

## Сборка YuGram

1. Получите собственные [API ID и API hash](https://core.telegram.org/api/obtaining_api_id). Добавьте их как секреты Actions с именами `TELEGRAM_API_ID` и `TELEGRAM_API_HASH`. Без них запускается техническая тестовая сборка с конфигурацией CI исходного проекта.
2. Откройте **Actions → YuGram IPA → Run workflow**. Выберите ветку `master`, оставьте `macos-26-intel` (Xcode 26.6) и нажмите **Run workflow**. Для смены машины запустите новую сборку. **Re-run jobs** повторяет старый запуск с прежними настройками. Обновления `master` также запускают сборку на Intel Mac.
3. Один запуск может использовать до трёх Mac по очереди. Если за 3 ч 55 мин IPA ещё не готов, задание `build` сохраняет завершённые задачи Bazel в кеш. GitHub автоматически запускает `resume`, а при необходимости и `finish`. Каждому из них отведено до 5 часов до сохранения кеша. Новый Mac повторяет незавершённые задачи. Ожидание свободной машины и загрузка кеша могут занять дополнительное время. После выпуска IPA оставшиеся задания пропускаются.
4. При плановой остановке Bazel пишет `build interrupted`. Дождитесь зелёной отметки у шага **Confirm the checkpoint is available**. Если `finish` сообщил о сохранённом кеше и попросил продолжить, нажмите **Re-run failed jobs**. Так сохранится номер сборки. Если GitHub уже удалил кеш, используйте **Run workflow** для нового запуска. После исправления ошибки выберите **Run workflow** на обновлённой ветке. GitHub попробует восстановить кеш с предыдущей сборки на том же типе Mac. Bazel переиспользует результаты, для которых не изменились входные данные.
5. Успешная сборка сохраняет `YuGram.ipa` в **Artifacts** на 7 дней. В публичном репозитории участники GitHub могут скачать артефакт. Параметры API можно извлечь из бинарного файла и промежуточных результатов компиляции. В публичном репозитории доступ к кешу возможен и из запросов на слияние. Не встраивайте токен бота в приложение.
6. GitHub Actions сохраняет IPA без подписи. Перед установкой на iPhone подпишите приложение и его расширения своим сертификатом с действующими профилями. Для полноценной сборки настройте собственные идентификаторы приложения и групп, сертификаты, профили расширений и push-уведомления по инструкции ниже. При выпуске своего форка замените адрес API модерации в `submodules/YuGramKit/Sources/DeviceModeration.swift`.

Оба варианта собирают IPA для устройств ARM64. С Xcode 26.6 демонстрация экрана идёт через расширение, недоступны отладочная проверка SIM и системные данные о сгибе и перекрытиях экрана iPhone Duo. Для сборки с SDK iOS 27.1 выберите `xcode-27` (Apple Silicon).

---

# Telegram iOS Source Code Compilation Guide

We welcome all developers to use our API and source code to create applications on our platform.
There are several things we require from **all developers** for the moment.

# Creating your Telegram Application

1. [**Obtain your own api_id**](https://core.telegram.org/api/obtaining_api_id) for your application.
2. Please **do not** use the name Telegram for your app — or make sure your users understand that it is unofficial.
3. Kindly **do not** use our standard logo (white paper plane in a blue circle) as your app's logo.
3. Please study our [**security guidelines**](https://core.telegram.org/mtproto/security_guidelines) and take good care of your users' data and privacy.
4. Please remember to publish **your** code too in order to comply with the licences.

# Quick Compilation Guide

## Get the Code

```
git clone --recursive -j8 https://github.com/TelegramMessenger/Telegram-iOS.git
```

## Setup Xcode

Install Xcode (directly from https://developer.apple.com/download/applications or using the App Store).

## Adjust Configuration

1. Generate a random identifier:
```
openssl rand -hex 8
```
2. Create a new Xcode project. Use `Telegram` as the Product Name. Use `org.{identifier from step 1}` as the Organization Identifier.
3. Open `Keychain Access` and navigate to `Certificates`. Locate `Apple Development: your@email.address (XXXXXXXXXX)` and double tap the certificate. Under `Details`, locate `Organizational Unit`. This is the Team ID.
4. Edit `build-system/template_minimal_development_configuration.json`. Use data from the previous steps.

## Generate an Xcode project

```
python3 build-system/Make/Make.py \
    --cacheDir="$HOME/telegram-bazel-cache" \
    generateProject \
    --configurationPath=build-system/template_minimal_development_configuration.json \
    --xcodeManagedCodesigning
```

# Advanced Compilation Guide

## Xcode

1. Copy and edit `build-system/appstore-configuration.json`.
2. Copy `build-system/fake-codesigning`. Create and download provisioning profiles, using the `profiles` folder as a reference for the entitlements.
3. Generate an Xcode project:
```
python3 build-system/Make/Make.py \
    --cacheDir="$HOME/telegram-bazel-cache" \
    generateProject \
    --configurationPath=configuration_from_step_1.json \
    --codesigningInformationPath=directory_from_step_2
```

## IPA

1. Repeat the steps from the previous section. Use distribution provisioning profiles.
2. Run:
```
python3 build-system/Make/Make.py \
    --cacheDir="$HOME/telegram-bazel-cache" \
    build \
    --configurationPath=...see previous section... \
    --codesigningInformationPath=...see previous section... \
    --buildNumber=100001 \
    --configuration=release_arm64
```

# FAQ

## Xcode is stuck at "build-request.json not updated yet"

Occasionally, you might observe the following message in your build log:
```
"/Users/xxx/Library/Developer/Xcode/DerivedData/Telegram-xxx/Build/Intermediates.noindex/XCBuildData/xxx.xcbuilddata/build-request.json" not updated yet, waiting...
```

Should this occur, simply cancel the ongoing build and initiate a new one.

## Telegram_xcodeproj: no such package 

Following a system restart, the auto-generated Xcode project might encounter a build failure accompanied by this error:
```
ERROR: Skipping '@rules_xcodeproj_generated//generator/Telegram/Telegram_xcodeproj:Telegram_xcodeproj': no such package '@rules_xcodeproj_generated//generator/Telegram/Telegram_xcodeproj': BUILD file not found in directory 'generator/Telegram/Telegram_xcodeproj' of external repository @rules_xcodeproj_generated. Add a BUILD file to a directory to mark it as a package.
```

If you encounter this issue, re-run the project generation steps in the README.


# Tips

## Codesigning is not required for simulator-only builds

Add `--disableProvisioningProfiles`:
```
python3 build-system/Make/Make.py \
    --cacheDir="$HOME/telegram-bazel-cache" \
    generateProject \
    --configurationPath=path-to-configuration.json \
    --codesigningInformationPath=path-to-provisioning-data \
    --disableProvisioningProfiles
```

## Versions

Each release is built using a specific Xcode version (see `versions.json`). The helper script checks the versions of the installed software and reports an error if they don't match the ones specified in `versions.json`. It is possible to bypass these checks:

```
python3 build-system/Make/Make.py --overrideXcodeVersion build ... # Don't check the version of Xcode
```
