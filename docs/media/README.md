<img src="brand/cover.svg" width="100%" alt="hics · horse in a coat shell">

# Галерея / Gallery

[На главную](../../README.md) · [English overview](../../README.en.md) · [Снимки / Stills](#stills) · [Архив / Archive](#archive)

Записи сделаны в отдельном сеансе Hyprland с русским интерфейсом hics для выпуска 1.1.1-198. Воспроизведение действий автоматизировано. Имена профиля, уведомления, устройства, состояния переключателей и уровни ползунков заданы для демонстрации. Кадры обрезаны и уменьшены, частота GIF составляет 14 кадров/с. По ним нельзя оценивать плавность на конкретном мониторе.

Captured in a nested Hyprland session using the Russian hics interface for 1.1.1-198. The interactions were scripted. The profile, notifications, devices, toggle states and slider values are sample data. These cropped, downscaled 14 fps GIFs illustrate the interface, not GPU performance.

## Дашборд / Dashboard

Нажмите **Super**. Вкладки показывают календарь, управление воспроизведением, нагрузку на систему и погоду. В тестовом сеансе музыка остановлена и город не выбран.

![Dashboard tabs showing calendar, media, resources and weather](desktop/dashboard.gif)

## Меню приложений / Launcher

Откройте меню через **Super+D** или кнопку дока. Сравните минимальный вид, сетку, список с описаниями и плитки. В конце записи показан поиск без совпадений.

![Launcher switching layouts and displaying an empty search](desktop/launcher.gif)

## Управление и уведомления / Controls and notifications

<table>
<tr><th width="55%">Редактор панели · Panel editor</th><th>Поиск · Search</th></tr>
<tr><td valign="top">Нажмите средней кнопкой на питание, затем на карандаш. Перетащите блок за маркер или используйте стрелки.</td><td valign="top">Откройте колокольчик и введите часть сообщения. Счётчик показывает, сколько записей найдено.</td></tr>
<tr><td valign="top"><img src="desktop/control.gif" width="100%" alt="System gauges, quick settings and the block editor"></td><td valign="top"><img src="desktop/sidebar.gif" width="100%" alt="Filtering grouped notifications by message text"></td></tr>
</table>

<a id="stills"></a>

## Снимки экранов / Still images

[![Stacking, tiling, scrolling and canvas](brand/layouts.svg)](desktop/modes.png)

[Дашборд](desktop/dashboard.png) · [Панель](desktop/control.png) · [Редактор](desktop/editor.png) · [Меню приложений](desktop/launcher.png) · [Уведомления](desktop/sidebar.png) · [Режимы окон](desktop/modes.png)

<a id="archive"></a>

## Архив / Archive

В ранних демонстрациях встречаются название Hyprstack и прежнее оформление. [Статус проверки](../RELIABILITY_STATUS.md).

| Файл | Содержимое |
| --- | --- |
| [showcase.gif](showcase.gif) | Смена тем, stacking → tiling → stacking |
| [dashboard.gif](dashboard.gif) | Запись hics 1.1.1-102: календарь и вкладка производительности |
| [panel-tools.gif](panel-tools.gif) | Запись hics 1.1.1-95: уведомление, история, закрытие по Escape |
| [customization.gif](customization.gif) | Прозрачность, тени и масштаб |
| [overview.gif](overview.gif) | Обзор окон |
| [trackpad-swipes.gif](trackpad-swipes.gif) | Жесты: колонки, рабочие столы и обзор |

Произведения на фоне:

- Кацусика Хокусай, «Большая волна в Канагаве» —
  [Art Institute of Chicago](https://www.artic.edu/artworks/24645).
- Винсент ван Гог, «Звёздная ночь» —
  [Wikimedia Commons](https://commons.wikimedia.org/wiki/File:Van_Gogh_-_Starry_Night_-_Google_Art_Project.jpg).
- Клод Моне, «Кувшинки» —
  [Art Institute of Chicago](https://www.artic.edu/artworks/16568).

Файлы этих обоев не входят в установку.
[Лицензии компонентов](../../THIRD_PARTY.md).

`panel-tools.gif` перезаписан на реальной CachyOS ВМ, русская локаль,
1280×800; происхождение и контрольные суммы — в `panel-tools.recording.json`.
Это запись интерфейса, не замер плавности на физическом GPU.

`dashboard.gif` перезаписан в CachyOS102: календарь и производительность,
русская локаль. Источник, ограничения и SHA — в `dashboard.recording.json`.
Погода и воспроизведение медиа в этой тестовой ВМ не настроены.
