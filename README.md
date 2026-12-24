<p align="center"><img src="ui/icon.png" width="104" alt="Фиолетовый значок Port Hunter с сетевым разъёмом"></p>
<h1 align="center">Port Hunter</h1>
<p align="center"><strong>Кто занял порт 5432?</strong><br>Найдите процесс, проверьте его адреса и освободите порт на macOS или Linux.</p>
<p align="center"><a href="https://github.com/wovisow/porthunter/releases/latest"><strong>Скачать приложение</strong></a> · <a href="#install">Установка</a> · <a href="#keys">Клавиши</a> · <a href="#build">Сборка</a></p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/dark.png">
    <source media="(prefers-color-scheme: light)" srcset="docs/images/light.png">
    <img src="docs/images/light.png" width="980" alt="Port Hunter в теме Iris показывает PostgreSQL на порту 5432 с адресами IPv4 и IPv6">
  </picture>
</p>

<a id="install"></a>
## Скачать и запустить

Откройте **Assets** на [странице релиза](https://github.com/wovisow/porthunter/releases/latest). Выберите один файл для своего компьютера. Для готовых пакетов компилятор, Rust и Node.js не нужны.

| Система | Файл | Что внутри |
| --- | --- | --- |
| Mac с чипом Apple M1 и новее | [PortHunter-macOS-arm64.zip](https://github.com/wovisow/porthunter/releases/latest/download/PortHunter-macOS-arm64.zip) | Port Hunter.app |
| Mac с процессором Intel | [PortHunter-macOS-x86_64.zip](https://github.com/wovisow/porthunter/releases/latest/download/PortHunter-macOS-x86_64.zip) | Port Hunter.app |
| Linux x86_64 | [PortHunter-linux-x86_64.tar.gz](https://github.com/wovisow/porthunter/releases/latest/download/PortHunter-linux-x86_64.tar.gz) | Исполняемый PortHunter.AppImage |
| Debian и Ubuntu x86_64 | [PortHunter-linux-x86_64.deb](https://github.com/wovisow/porthunter/releases/latest/download/PortHunter-linux-x86_64.deb) | Пакет для системного установщика |

**Source code (zip)**, **Source code (tar.gz)**, **Code → Download ZIP** и `git clone` дают исходники. В этих архивах готового приложения нет.

### macOS

1. В меню  → «Об этом Mac» посмотрите название чипа. Нужна macOS 13 или новее.
2. Дважды нажмите на подходящий ZIP. Прямо в папке распаковки появится **Port Hunter.app**.
3. Перетащите приложение в «Программы» и откройте его. Если предыдущая версия ещё нужна, сохраните её под другим именем.

> [!IMPORTANT]
> Подпись ad hoc проверяет целостность локальной сборки. У приложения нет подписи Developer ID и нотариальной проверки Apple. Gatekeeper может заблокировать запуск скачанной копии. Оставьте защиту включённой. В этом случае можно [собрать приложение самостоятельно](#build).

### Linux

Для графического сеанса x86_64 с glibc уровня Ubuntu 22.04 или новее. Потребуются GTK 3, WebKitGTK 4.1, `lsof` и `procps`. Для открытия папки нужен `xdg-utils`, для монтирования AppImage может понадобиться FUSE 2 (`libfuse2` или `libfuse2t64`). Установите недостающие зависимости из репозиториев дистрибутива. Для Debian и Ubuntu можно открыть DEB в системном установщике пакетов.

Для переносимой версии в папке загрузки выполните

```sh
tar -xzf PortHunter-linux-x86_64.tar.gz
./PortHunter.AppImage
```

Архив сохраняет право на запуск. Запускайте Port Hunter от обычного пользователя. Для завершения процесса нужна поддержка `pidfd_open` и `pidfd_send_signal` в ядре Linux.

### Проверка загрузки

Скачайте [SHA256SUMS](https://github.com/wovisow/porthunter/releases/latest/download/SHA256SUMS) из того же релиза. В папке с пакетом вычислите SHA-256 и сравните его со строкой для вашего файла. Для Intel замените `arm64` на `x86_64`.

```sh
# macOS
shasum -a 256 PortHunter-macOS-arm64.zip
# Linux
sha256sum PortHunter-linux-x86_64.tar.gz
```

## От занятого порта до процесса

Сервер сообщает `EADDRINUSE`? Откройте поиск, введите порт и нажмите **Enter**. На карточке видны PID, адреса и путь к исполняемому файлу.

- **Поиск и фильтры.** Введите имя, адрес, порт или PID. «Локальные» оставляет адреса обратной петли. Список можно обновлять каждые четыре секунды.
- **Карточка.** Скопируйте PID или адрес, откройте папку с программой. В «Подробнее» доступны CPU, память, время работы и родительский PID.
- **Оформление.** 36 тем, компактная компоновка и пять языков — русский, английский, испанский, французский и немецкий.
- **Завершение.** Проверьте имя, PID и адрес в диалоге. Только после подтверждения ядро повторно сверяет владельца сокета и время запуска. При неоднозначности или ошибке проверки отправка отменяется. На Linux сигнал отправляется через pidfd. На macOS между последней проверкой PID и системным вызовом остаётся короткое окно гонки.

> [!WARNING]
> SIGTERM затрагивает весь процесс и все его соединения. Сохраните данные. Процесс может проигнорировать сигнал или перезапуститься. Проверьте результат в обновлённом списке.

Приложение показывает TCP-сокеты в состоянии LISTEN, которые видны `lsof` с вашими правами. Для чужих процессов часть сведений недоступна. UDP и уже установленные соединения не отображаются. Интерфейс и ядро работают локально.

| Компактное окно | Подробности процесса |
| :---: | :---: |
| [![Карточка под списком портов](docs/images/compact.png)](docs/images/compact.png) | [![Тёмная тема Iris с показателями процесса](docs/images/details.png)](docs/images/details.png) |

На снимках показаны тестовые данные.

<a id="keys"></a>
## Горячие клавиши

| macOS | Linux | Действие |
| --- | --- | --- |
| ⌘ F | Ctrl F | Поиск |
| ⌘ R | Ctrl R | Обновить |
| ↑ / ↓ | ↑ / ↓ | Перейти по строкам |
| Return | Enter | Открыть результат |
| Esc | Esc | Закрыть палитру или карточку |
| Esc / Return | Esc / Enter | Отменить завершение в диалоге |

<a id="build"></a>
## Сборка из исходников

Port Hunter 3 использует **Tauri 2**, Rust и локальный HTML/CSS/JS. Предыдущая версия SwiftUI в `outputs/source` сохранена для истории. Для новой версии используйте команды из корня репозитория.

1. Установите [зависимости Tauri](https://v2.tauri.app/start/prerequisites/). На Mac выполните `xcode-select --install` и дождитесь установки Command Line Tools. Для Ubuntu 22.04 понадобятся пакеты из примера ниже.
2. Установите [Node.js 22 с npm](https://nodejs.org/) и [стабильный Rust через rustup](https://rustup.rs/). Откройте новый терминал и проверьте `node --version`, `npm --version`, `cargo --version`.
3. Скачайте исходники и зависимости. Для сборки нужен интернет.

```sh
# Только Ubuntu 22.04
sudo apt update
sudo apt install git build-essential curl file pkg-config libssl-dev libwebkit2gtk-4.1-dev libayatana-appindicator3-dev librsvg2-dev patchelf libfuse2 lsof procps xdg-utils
```

```sh
git clone https://github.com/wovisow/porthunter.git
cd porthunter
npm ci
cargo test --manifest-path src-tauri/Cargo.toml --locked
npm run tauri -- dev
```

Для тестов UI выполните `npm test`. На Mac тесты используют Google Chrome, на Linux сначала выполните `npx playwright install --with-deps chromium`. Тесты UI подменяют данные. Системный тест Rust запускает собственный временный процесс, проверяет отказ при устаревших данных и отправляет SIGTERM только ему.

### Пакеты

Выберите команду для текущей системы. Результаты появятся в `dist/`.

```sh
# Apple Silicon
bash scripts/package.sh aarch64-apple-darwin
# Intel
bash scripts/package.sh x86_64-apple-darwin
# Linux x86_64
bash scripts/package.sh x86_64-unknown-linux-gnu
```

[GitHub Actions](.github/workflows/build.yml) запускает тесты, собирает и проверяет пакеты. После успешной сборки `main` тег вида `v3.0.0` публикует проверенные файлы именно этого коммита вместе с SHA256SUMS.
