# Newgram для iOS

Неофициальный клиент Telegram для iPhone и iPad. Автор: [@ouiexq](https://t.me/ouiexq), канал: [@NewgramDesktop](https://t.me/NewgramDesktop). Версия для Windows: [merphony/Newgram](https://github.com/merphony/Newgram).

Newgram для iOS основан на [AyuGram iOS](https://github.com/mapix3/AyuGram-iOS), тот на [Swiftgram](https://github.com/Swiftgram/Telegram-iOS), а Swiftgram на [Telegram для iOS](https://github.com/TelegramMessenger/Telegram-iOS). Клиент использует Telegram API и не связан с компанией Telegram.

## Чем отличается от AyuGram iOS

- вкладка «Главная», как в Newgram для Windows: «Ждут ответа» с кнопкой «Показать», выбор типов чатов и раскрывающийся список «Рекомендуем»;
- имя и иконки Newgram, 44 цвета на выбор;
- клиент не обращается к серверу AyuGram, поэтому функции, которым он нужен (уведомления через Bark, каталог плагинов, общие украшения профиля, встроенный ИИ AyuGram), выключены;
- клиент не входит на сервер Swiftgram, поэтому дата регистрации в профиле и настройки с их сервера недоступны.

Режим призрака, история удалённых и изменённых сообщений, плагины из файлов и оформление работают как в AyuGram.

## Установка

Скачайте IPA со страницы [последнего выпуска](../../releases/latest) и установите через Sideloadly, AltStore, SideStore, ESign или Feather.

## Сборка

1. В **Settings → Secrets and variables → Actions** добавьте `TELEGRAM_API_ID` и `TELEGRAM_API_HASH` с [my.telegram.org](https://my.telegram.org), `APPLE_TEAM_ID` (10 символов) и `APP_BUNDLE_ID`.
2. Откройте **Actions → Newgram iOS → Run workflow**.

## Лицензия

[GPL-2.0](LICENSE), как у AyuGram iOS, Swiftgram и Telegram для iOS.
