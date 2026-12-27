<p align="center">
  <img src="docs/media/brand/cover.svg" width="100%" alt="hics · horse in a coat shell">
</p>
<h1 align="center">Четыре режима окон для Hyprland</h1>
<p align="center">
  <a href="INSTALL.md">Установка</a> · <a href="docs/media/README.md">Галерея</a> · <a href="#keys">Клавиши</a> · <a href="README.en.md">English</a>
</p>

**hics** — рабочий стол для Hyprland. Поставьте редактор и браузер рядом, разложите окна по колонкам или уменьшите масштаб холста, чтобы найти нужный проект. Нажмите **Super+F1**, выберите режим и продолжайте работу с открытыми приложениями.

<a id="demo"></a>
<p align="center">
  <a href="docs/media/desktop/dashboard.gif"><img src="docs/media/desktop/dashboard.png" width="100%" alt="Дашборд hics с календарём, часами и показателями системы"></a>
  <br>
  <a href="docs/media/desktop/dashboard.gif">▶ Дашборд в движении</a> · <a href="docs/media/README.md#stills">Снимки без анимации</a>
</p>

## Как расположить окна

![Stacking · Tiling · Scrolling · Canvas](docs/media/brand/layouts.svg)

- **Stacking** — свободно перемещайте окна. Перетащите одно к краю или углу и выберите соседнее из миниатюр. При отрыве окно вернётся к прежнему размеру.
- **Tiling** — открывайте приложения рядом. Экран делится между окнами автоматически.
- **Scrolling** — листайте колонки тремя пальцами или переходите между окнами с помощью **Super+H** и **Super+L**.
- **Canvas** — разложите проекты на бесконечном холсте. Меняйте масштаб и ориентируйтесь по миникарте.

[Выбор режима при первом запуске](docs/media/desktop/modes.png) · [Привязка окон и PiP](docs/WINDOW_DECORATIONS.md) · [Жесты тачпада](CONFIGURATION.md#жесты-тачпада)

## Рабочий стол в действии

<table>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/launcher.gif"><img src="docs/media/desktop/launcher.png" width="100%" alt="Меню приложений"></a>
      <br><strong><a href="docs/media/desktop/launcher.gif">▶ Меню приложений</a></strong><br>
      Нажмите Super+D, чтобы найти приложение или файл, вычислить выражение или запустить команду.
    </td>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/control.gif"><img src="docs/media/desktop/control.png" width="100%" alt="Панель управления"></a>
      <br><strong><a href="docs/media/desktop/control.gif">▶ Панель</a></strong><br>
      Настройте звук и яркость. Для просмотра нагрузки нажмите средней кнопкой мыши на значок питания.
    </td>
  </tr>
  <tr>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/sidebar.gif"><img src="docs/media/desktop/sidebar.png" width="100%" alt="Центр уведомлений"></a>
      <br><strong><a href="docs/media/desktop/sidebar.gif">▶ Уведомления</a></strong><br>
      Нажмите на колокольчик и найдите сообщение по приложению или фрагменту текста.
    </td>
    <td width="50%" valign="top">
      <a href="docs/media/desktop/editor.png"><img src="docs/media/desktop/editor.png" width="100%" alt="Редактор панели"></a>
      <br><strong><a href="docs/media/desktop/editor.png">Раскладка</a></strong><br>
      Нажмите на карандаш. Переставьте блоки стрелками. Значок глаза скрывает блок.
    </td>
  </tr>
</table>

[Все записи и архив](docs/media/README.md) · [Настройки панели](CONFIGURATION.md#содержимое-панели-управления)

Снимки и записи сделаны в отдельном сеансе hics 1.1.1-198 с демонстрационными данными. Значок ▶ открывает запись.

<details>
<summary><strong>Что ещё есть в оболочке?</strong></summary>

- **Рабочие столы.** Нажмите Super+O, чтобы перенести окно на другой стол или поменять столы местами. Док группирует окна по приложениям и показывает миниатюры.
- **Оформление.** Выберите светлую или тёмную палитру, измените состав панели, масштаб, скругления, прозрачность и анимации.
- **Устройства.** Управляйте сетью, Bluetooth и звуком, делайте снимки и записывайте экран прямо из оболочки.
- **Сеанс.** Экран блокировки использует PAM. За запросы авторизации отвечает встроенный агент Polkit.

</details>

## Установка

**Arch Linux, CachyOS, EndeavourOS и Manjaro.** Запускайте установщик от обычного пользователя. Для нативных модулей нужен **Hyprland 0.57.2**. Если закреплённая сборка отсутствует, pacman предложит заменить системный Hyprland на `hics-hyprland`. [Что изменит установщик](INSTALL.md#arch)

```bash
git clone https://github.com/Paperosino/horse-in-coat-shell.git hics
cd hics
./install.sh
```

После установки выйдите из сеанса и выберите **HICS** на экране входа. Пакет включает Quickshell и собственную среду Qt. При смене ABI Hyprland пересоберите нативные модули.

**NixOS** · [Установка через модули NixOS и Home Manager](INSTALL.md#nixos)

**Уже пользуетесь hics?** [Обновление](MAINTENANCE.md#обновление) · [Диагностика](MAINTENANCE.md#диагностика) · [Восстановление](MAINTENANCE.md#восстановление-прежнего-окружения)

<a id="keys"></a>

## Первые действия

Здесь указаны стандартные сочетания. Если вы выбрали другой профиль или переназначили клавиши, нажмите **Super+F1**, чтобы увидеть действующие привязки.

| Сочетание | Действие |
| --- | --- |
| `Super+Ctrl+Shift+M` | Следующий режим окон |
| `Super+F1` | Режимы окон и подсказки |
| `Super` | Открыть дашборд |
| `Super+D` | Запуск приложений |
| `Super+O` | Обзор окон и рабочих столов |
| `Super+Return` | Терминал |
| `Super+H` / `Super+L` | Соседнее окно в scrolling |
| `Super+J` / `Super+K` | Соседний рабочий стол |
| `Super+Alt+Space` | Переключить плавающее состояние окна |
| `Alt+Tab` | Переключатель окон в stacking |
| `Alt+Delete` при открытом `Alt+Tab` или СКМ по карточке | Закрыть видимое выделенное окно с клавиатуры или окно под курсором средней кнопкой мыши. В режиме приватности недоступно |
| `Super+Q` | Закрыть окно |
| `Ctrl+Super+L` | Заблокировать сеанс |

Полный список сочетаний с поиском — в настройках **Сочетания клавиш**.

На тачпаде в scrolling три пальца влево/вправо плавно прокручивают колонки,
вверх/вниз — рабочие столы. Четыре пальца вверх открывают обзор, вниз —
подтверждают выбор и закрывают его. [Настройка жестов](CONFIGURATION.md#жесты-тачпада).

## Настройки и документация

| Задача | Где искать |
| --- | --- |
| Разместить мониторы, включить VRR, выбрать раскладки | [Экраны и клавиатура](CONFIGURATION.md#экраны-и-клавиатура) |
| Сменить палитру и обои, настроить вечернее освещение | [Темы и обои](CONFIGURATION.md#темы-и-обои) · [Ночной свет](CONFIGURATION.md#яркость-и-ночной-свет) |
| Настроить док, превью окон и анимации | [Меню дока](CONFIGURATION.md#управление-окнами-и-меню-дока) · [Анимации](CONFIGURATION.md#анимации-дока-и-окон-стакинга) |
| Выбрать язык интерфейса и сочетания клавиш | [Язык и регион](CONFIGURATION.md#язык-и-регион) · [Клавиши](CONFIGURATION.md#горячие-клавиши) |
| Изменить время до сна и блокировки | [Питание и блокировка](CONFIGURATION.md#питание-и-блокировка) |
| Разметить снимок или скопировать текст с него | [Редактор Pig Stump](https://github.com/Paperosino/pig-stump) |

[Все настройки](CONFIGURATION.md) · [Обслуживание системы](MAINTENANCE.md) · [Сторонние компоненты](THIRD_PARTY.md)

## Благодарности и лицензия

Проект основан на [hyprstack-shell](https://github.com/hase9awa/hyprstack-shell)
и [Caelestia shell](https://github.com/caelestia-dots/shell) — большое спасибо
их авторам за продуманную архитектуру, код и вдохновение.
Также используются [Quickshell](https://quickshell.org/),
[Hyprland](https://hypr.land/), изменённый hyprbars,
[Phantomat](https://github.com/kaolti/phantomat) (spatial overview)
и [M3Shapes](https://github.com/soramanew/m3shapes).

Лицензия — [GPL-3.0](LICENSE). Лицензии компонентов и шрифтов —
в [THIRD_PARTY.md](THIRD_PARTY.md).
