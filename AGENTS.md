## Принятый в Godot подход к написанию файлов сцен UI

- Сцена — переиспользуемое дерево узлов. Главный экран компонуется из дочерних сцен, которые не зависят от глубоко вложенных путей родителя; данные получает через методы/свойства, действия сообщает сигналами.
- Оформление и постоянная компоновка — Control, Container, .tscn, Theme, StyleBox, текстуры; размеры — Layout, Container Sizing, anchors, offsets, минимальные размеры, stretch ratio. Container управляет положением своих детей, поэтому ручное перетаскивание отдельного дочернего элемента не должно подменять настройку контейнера.
- В коде остаются привязка модели, динамические коллекции, действия, состояние, адаптация сложного поля боя, анимация и специфичная отрисовка. Например, список предметов создаётся из одной сцены карточки, а не из сконструированных с нуля Label и Button.
- Визуальные свойства, для которых нет стандартного Inspector-поля, — @export, при возможности в Resource/Theme; не дублировать их значениями в _ready или при resize.
- Для программной отрисовки — безопасный @tool-предпросмотр с Engine.is_editor_hint(), независимый от GameSession. Предпросмотр никогда не запускает игровой процесс, не сохраняет прогресс и не меняет карту. Не превращать весь редактор/бой в tool-скрипт.
- Разделять визуальные компоненты по ответственности, не делать отдельную сцену для каждого Label.

Документация: [Scene organization](https://docs.godotengine.org/en/stable/tutorials/best_practices/scene_organization.html), [Project organization](https://docs.godotengine.org/en/stable/tutorials/best_practices/project_organization.html), [Nodes and scenes](https://docs.godotengine.org/en/stable/getting_started/step_by_step/nodes_and_scenes.html), [Using Containers](https://docs.godotengine.org/en/stable/tutorials/ui/gui_containers.html), [Size and anchors](https://docs.godotengine.org/en/stable/tutorials/ui/size_and_anchors.html), [Theme editor](https://docs.godotengine.org/en/stable/tutorials/ui/gui_using_theme_editor.html), [GDScript exports](https://docs.godotengine.org/en/stable/tutorials/scripting/gdscript/gdscript_exports.html), [Running code in the editor](https://docs.godotengine.org/en/stable/tutorials/plugins/running_code_in_the_editor.html), [Custom drawing in 2D](https://docs.godotengine.org/en/stable/tutorials/2d/custom_drawing_in_2d.html).

## Автоматические тесты

- Автоматические тесты покрывают только ключевое поведение игровой модели, генерации, боя, экономики, прогрессии, сохранения и целостности данных.
- Не писать UI-тесты. Не проверять внешний вид, геометрию, структуру дерева сцены, внутренние узлы, имена категорий, отображаемые названия, надписи, локализацию, тултипы и конкретные пути UI-сцен.
- Использовать публичные операции игровой модели и стабильные идентификаторы данных, а не поля и методы визуальной реализации. Совместимость старых данных проверять на уровне модели и сериализации. Названия, заданные пользователем или сгенерированные как часть сохранённых данных, допустимо проверять только на уровне модели, без привязки к их отображению.
- Удалять избыточные и привязанные к оформлению проверки; не дублировать одну механику на нескольких уровнях. Изменение дизайна не должно требовать изменения автоматических тестов.
- Интерфейс проверять запуском Godot и ручной визуальной проверкой; не добавлять автоматические UI-проверки ради отдельной задачи.
