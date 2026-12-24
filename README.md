# Zapret Installer — Discord + YouTube всегда, остальные сайты нет

Готовый установщик для Windows 10/11: скачивает официальный
[flowseal/zapret-discord-youtube](https://github.com/flowseal/zapret-discord-youtube),
ставит его службой с автозапуском и **ограничивает обход только Discord и YouTube**.

## Быстрая установка

1. Скачайте `setup.exe` из [Releases](../../releases/latest) (или из корня репозитория).
2. Запустите `setup.exe` и подтвердите окно UAC («Да»).
3. Дождитесь сообщения `ГОТОВО` и `Discord: 200`, `YouTube: 200`.

Установка занимает ~20–60 секунд при наличии интернета. Если ни одна стратегия
не сработала — установщик честно сообщит об этом и вернёт код ошибки.

## Что именно делает установщик

- Скачивает релиз **2.0.0** и проверяет SHA256 (`d684dd56...`) по данным GitHub API.
- Распаковывает в `C:\zapret` (без кириллицы, вне OneDrive).
- Заменяет списки доменов:
  - `lists\list-general.txt` — 24 discord-домена;
  - `lists\list-google.txt` — 18 youtube-доменов;
  - `lists\ipset-all.txt` — заглушка `203.0.113.113/32` (IP-фильтр выключен);
  - `Game Filter` и проверка обновлений выключены.
- Подбирает **рабочую стратегию под вашего провайдера** через официальный
  `service.bat`, проверяя реальную доступность `discord.com/app` и `youtube.com`.
- Создаёт службу `zapret` с `start= auto` — обход активен всегда в фоне,
  включая после перезагрузки.

Системный прокси, `hosts` и настройки других приложений не меняются.

## Удаление

```cmd
setup.exe /uninstall
```

Или запустите `installer\Удалить.bat` от имени администратора. Будут удалены
службы `zapret` / `WinDivert`, процесс `winws2.exe` и папка `C:\zapret`.

## Если не работает

- **Антивирус:** WinDivert иногда определяется как `RiskTool` — добавьте
  `C:\zapret` в исключения и запустите установщик снова, не отключая защиту.
  `setup.exe` не подписан цифровой подписью, поэтому тоже может вызвать реакцию.
- **YouTube не открывается:** включите Secure DNS (DoH), например
  `https://dns.google/dns-query`, в браузере или Windows.
- **Нужна другая стратегия:** `C:\zapret\service.bat` → `Install Service` →
  выбрать другой вариант, затем перезапустить Discord/браузер.
- **Не нажимайте `Update IPSet List`** в `service.bat`: это заменит заглушку на
  ~33 000 IP и обход начнёт затрагивать другие сайты, а не только Discord/YouTube.

Лог установки: `%TEMP%\zapret-install.log`.

## Сборка из исходников

Нужен Windows с .NET Framework 4.x (`csc.exe` в
`C:\Windows\Microsoft.NET\Framework64\v4.0.30319\`):

```cmd
csc /nologo /target:exe /optimize+ /out:setup.exe ^
  /resource:installer\install.ps1,install.ps1 ^
  /resource:installer\Удалить.bat,remove.bat ^
  /resource:installer\README.txt,README.txt ^
  src\Setup.cs
```

Также в репозитории лежит `Zapret-Installer.zip` — архив со скриптами
(`Установить.bat`, `install.ps1`, `Удалить.bat`, `README.txt`) без exe.

## Благодарность

Сам обход и стратегии — работа [Flowseal](https://github.com/Flowseal) и
[bol-van](https://github.com/bol-van/zapret2). Этот репозиторий содержит только
упаковку/установщик и сужение списков под Discord и YouTube. Лицензия MIT.
