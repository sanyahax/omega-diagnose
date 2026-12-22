<p align="center">
  <a href="README.md">Deutsch</a> · <a href="README.en.md">English</a> · <a href="README.ru.md">Русский</a>
</p>

<p align="center">
  <img src="docs/icon.png" width="128" alt="Omega Diagnose">
</p>

<h1 align="center">Omega Diagnose</h1>

<h3 align="center">Диагностика старых Opel с Bosch Motronic 1.5</h3>

<p align="center"><b>Написано с нуля. Mac, iPad, iPhone и CarPlay — а также Windows и Android.</b></p>

<p align="center">
  Чтение блока управления двигателем по диагностической линии KW71: текущие параметры, память ошибок, адаптации –<br>
  через адаптер OP-COM или простой кабель KKL.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/%D0%9B%D0%B8%D1%86%D0%B5%D0%BD%D0%B7%D0%B8%D1%8F-%D0%92%D1%81%D0%B5%20%D0%BF%D1%80%D0%B0%D0%B2%D0%B0%20%D0%B7%D0%B0%D1%89%D0%B8%D1%89%D0%B5%D0%BD%D1%8B-blue" alt="%D0%9B%D0%B8%D1%86%D0%B5%D0%BD%D0%B7%D0%B8%D1%8F-%D0%92%D1%81%D0%B5%20%D0%BF%D1%80%D0%B0%D0%B2%D0%B0%20%D0%B7%D0%B0%D1%89%D0%B8%D1%89%D0%B5%D0%BD%D1%8B">
  <img src="https://img.shields.io/badge/%D0%9F%D0%BB%D0%B0%D1%82%D1%84%D0%BE%D1%80%D0%BC%D0%B0-macOS%20%C2%B7%20iPadOS%20%C2%B7%20iOS-lightgrey" alt="macOS, iPadOS, iOS">
  <img src="https://img.shields.io/badge/%D0%A1%D1%82%D0%B0%D1%82%D1%83%D1%81-%D0%AD%D0%BA%D1%81%D0%BF%D0%B5%D1%80%D0%B8%D0%BC%D0%B5%D0%BD%D1%82-orange" alt="%D0%AD%D0%BA%D1%81%D0%BF%D0%B5%D1%80%D0%B8%D0%BC%D0%B5%D0%BD%D1%82">
  <img src="https://img.shields.io/github/stars/sanyahax/omega-diagnose?style=flat&label=stars" alt="stars">
  <a href="https://ko-fi.com/ajkdev"><img src="https://img.shields.io/badge/Ko--fi-Поддержать-ff5e5b?logo=kofi&logoColor=white" alt="Ko-fi"></a>
</p>

<p align="center">
  <a href="#совместимость">Подойдёт ли к моей машине?</a> ·
  <a href="#возможности">Возможности</a> ·
  <a href="#сборка">Сборка</a> ·
  <a href="https://github.com/sanyahax/omega-diagnose/issues">Сообщить о проблеме</a> ·
  <a href="https://ko-fi.com/ajkdev">☕ Поддержать</a>
</p>

> [!WARNING]
> **Проверено только на Opel Omega A 2.0i** (C20NE, Bosch Motronic 1.5, блок управления 0 261 200 368).
> Другие модели и блоки управления под вопросом: могут работать, но не проверены.
> На них текущие параметры и адаптации могут быть неверными. Отзывы приветствуются.

## Предпросмотр

<p align="center">
  <img src="docs/ipad-ru.png" width="420" alt="Приложение для iPad с параметрами из встроенной симуляции">
</p>

<p align="center"><sub>Приложение для iPad в симуляторе, значения из встроенной симуляции.</sub></p>

<p align="center">
  <img src="docs/windows-ru.png" width="560" alt="Программа для Windows с параметрами из симуляции">
</p>

<p align="center"><sub>Программа для Windows, запущена на Mac, значения из симуляции.</sub></p>

<p align="center">
  <img src="docs/android-ru.png" width="250" alt="Приложение для Android: параметры">
  &nbsp;
  <img src="docs/android-fehlerspeicher.png" width="250" alt="Приложение для Android: память ошибок">
</p>

<p align="center"><sub>Приложение для Android в эмуляторе: параметры (по-русски) и память ошибок (по-немецки) из симуляции.</sub></p>

## Совместимость

| Автомобиль | Двигатель | Система | Состояние |
|---|---|---|---|
| Omega A 2.0i | C20NE | Motronic 1.5 | **проверено** (0 261 200 368, ПО 1 267 357 044) |
| Vectra A 2.0i | C20NE | Motronic 1.5 | должно работать, не проверено |
| Calibra 2.0i | C20NE | Motronic 1.5 | должно работать, не проверено |
| Kadett E 2.0i | C20NE | Motronic 1.5 | должно работать, не проверено |
| Astra F 2.0i | C20NE | Motronic 1.5.2 | должно работать, не проверено |
| Frontera A 2.0i / 2.4i | C20NE / C24NE | Motronic 1.5 | должно работать, не проверено |
| Omega A 2.4i / 2.6i / 3.0i | C24NE / C26NE / C30NE | Motronic 1.5 | должно работать, не проверено |
| Omega A 3.0 24V, Senator B | C26NE / C30NE / C30SE | Motronic 1.5 | должно работать, не проверено |

Непроверенные строки взяты из литературы, а не из собственных измерений.
То же относится к аналогичным Vauxhall (Cavalier, Carlton, Astra).

Что значит «не проверено»:

- **Подключение, идентификация, чтение и стирание памяти ошибок** идут через сам протокол KW71
  и одинаковы для всех Motronic 1.5.
- **Текущие параметры и адаптации** читаются из фиксированных адресов памяти. Они подтверждены только
  для версии ПО проверенной Omega. В другой версии адреса могут быть сдвинуты;
  тогда приложение покажет правдоподобные, но неверные числа.
- **Нормы** на экране относятся к C20NE, а не к шестицилиндровым двигателям.

Блок управления сообщает только номера деталей, но не модель. Неизвестный приложению блок
поэтому отображается как «OPEL MOTRONIC» с пометкой, что параметры не проверены.
Если вы считали такой автомобиль, пришлите полученную идентификацию через issue.

## Возможности

- Распознавание блока управления и показ его идентификации
- Чтение текущих параметров (обороты, температуры, лямбда-зонд, угол зажигания, время впрыска …) с нормами для C20NE
- Чтение и стирание памяти ошибок
- Чтение адаптаций в виде сырых байтов
- Запись обмена в журнал
- Симуляция без автомобиля
- Интерфейс на немецком, английском и русском (по языку системы; командная строка только на немецком)

## Состав

| Часть | Папка | Состояние |
|---|---|---|
| Библиотека `KW71` (протокол, Motronic 1.5, адаптер OP-COM) | `Sources/KW71` | проверено на автомобиле |
| Программа для Mac «Omega Diagnose» | `Sources/OmegaDiagApp` | проверено на автомобиле |
| Командная строка `omegadiag` | `Sources/omegadiag` | проверено на автомобиле |
| Приложение для iPad с USB-драйвером адаптера OP-COM | `iPad/` | проверено только в симуляторе |
| Приложение для iPhone «Omega Anzeige» со списком CarPlay | `iPad/Phone` | работает на iPhone; связь по Bluetooth и CarPlay не проверены |
| Программа для Windows (Rust) | `Windows/` | тесты и симуляция проверены; под Windows и на автомобиле ещё нет |
| Приложение для Android (Kotlin) для адаптера OP-COM или кабеля KKL через USB, со списком Android Auto и приёмом по Bluetooth | `Android/` | тесты и симуляция проверены в эмуляторе; с адаптером, на автомобиле и на магнитоле ещё нет |

## Требования

- Mac с macOS 13 или новее и Xcode
- Адаптер OP-COM (USB, FT232) или простой кабель KKL

## Сборка

Программа для Mac:

```sh
./make-app.sh
```

Командная строка:

```sh
swift build
.build/debug/omegadiag ports
.build/debug/omegadiag values --port /dev/cu.usbserial-…
.build/debug/omegadiag values --simulate
```

Тесты:

```sh
swift test
```

iPad и iPhone: см. [iPad/README.md](iPad/README.md) (на немецком).

Готовые файлы для Windows и Android лежат в разделе [Releases](https://github.com/sanyahax/omega-diagnose/releases) (`.exe` и `.apk`, предварительная версия).

Windows: см. [Windows/README.md](Windows/README.md) (на немецком).

Android: см. [Android/README.md](Android/README.md) (на немецком).

## Шрифт

Заголовок и числа используют первый файл шрифта из папки `iPad/Shared/Fonts`. Предполагается Eurostile Bold Extended;
файл не приложен по лицензионным причинам. Без него программы используют системный шрифт.

## Лицензия

Все права защищены. Просмотр и личное использование на собственном автомобиле разрешены; распространение, собственные приложения на этой основе и коммерческое использование – только с разрешения. Подробности в [LICENSE](LICENSE).

## Примечания

- Использование на свой риск. Программа в основном читает; «Стереть память ошибок» записывает в блок управления и сначала спрашивает.
- Соответствие кодов ошибок и некоторые пересчёты ещё не полностью подтверждены на автомобиле.
- Нет связи с Opel, Bosch или производителем адаптера OP-COM. Код написан с нуля.
