## 1.0.0

- Первый релиз.
- Flutter-обёртка над нативным LeadsID SDK (`leads.id:id-sdk:1.0.0`), только Android.
- Типизированный канал команд через Pigeon; реактивный поток `status` через EventChannel.
- Автоматический перехват возвратного deep link (холодный и тёплый старт).
- Требует Flutter 3.44+ / AGP 9: плагин не подключает Kotlin Gradle Plugin сам
  (миграция на Built-in Kotlin), поэтому собирается без предупреждения
  «plugin applies KGP».
