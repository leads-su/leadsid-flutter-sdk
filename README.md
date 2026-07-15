# Leads.ID flutter sdk — интеграция

SDK интегрирует поддержку Leads.ID для Android Flutter приложений

Требования: **Flutter 3.44+**, **minSdk 24**, **compileSdk 36+**.

## Шаг 1. Подключить пакет

В `pubspec.yaml`:

```yaml
dependencies:
  leads_id_flutter:
    git:
      url: https://github.com/leads-su/leadsid-flutter-sdk.git
      ref: v1.0.0
```

## Шаг 2. Настроить Android-сборку

В `android/app/build.gradle.kts`:

```kotlin
android {
    compileSdk = 36   // или flutter.compileSdkVersion, если он уже >= 36
    defaultConfig {
        minSdk = maxOf(24, flutter.minSdkVersion)
    }
}
```

Плагин сам добавляет нужные репозитории (включая Huawei). Но **если** в вашем проекте
репозитории зафиксированы через `dependencyResolutionManagement` в
`settings.gradle`, добавьте туда:

```groovy
maven { url "https://developer.huawei.com/repo/" }
```

## Шаг 3. Настроить манифест

По deep link бэкенд вернёт пользователя в приложение. В
`android/app/src/main/AndroidManifest.xml`:

```xml
<activity
    android:name=".MainActivity"
    android:exported="true"
    android:launchMode="singleTop">

    <!-- ваш обычный MAIN/LAUNCHER intent-filter остаётся на месте -->

    <intent-filter>
        <action android:name="android.intent.action.VIEW" />
        <category android:name="android.intent.category.DEFAULT" />
        <category android:name="android.intent.category.BROWSABLE" />
        <data android:scheme="yourapp" android:host="linked" />
    </intent-filter>

    <meta-data
        android:name="flutter_deeplinking_enabled"
        android:value="false" />
</activity>
```

Три важные детали:

- `scheme` и `host` придумываете вы — они должны **совпадать** с тем, что вы
  передадите в конфиг на шаге 4.
- `launchMode="singleTop"` — чтобы возврат из браузера не создавал вторую копию
  Activity.
- `flutter_deeplinking_enabled=false` — плагин ловит возвратный deep link сам.
  Если этого не сделать, Flutter параллельно попытается отправить URI в
  `Navigator` и приложение упадёт с *«Could not find a generator for route»*.

> Если ваше приложение использует deep linking Flutter для собственной
> навигации — оставьте его включённым, но научите роутер игнорировать
> возвратный маршрут (он приходит как `/?status=linked&...`) через
> `onGenerateRoute` / `onUnknownRoute`.

## Шаг 4. Код

Нативный код писать не нужно — плагин перехватывает deep link сам.

```dart
import 'package:leads_id_flutter/leads_id_flutter.dart';

final leadsId = LeadsId.instance;

// Когда ссылка готова — открыть браузер.
leadsId.status.listen((status) {
  if (status.state == LeadsIdState.readyToOpen) {
    leadsId.openLink();
  }
});

await leadsId.initialize(const LeadsIdConfig(
  appId: 'your-app-id',
  returnScheme: 'yourapp',   // то же, что в манифесте
  returnHost: 'linked',      // то же, что в манифесте
));
```

Это всё. `initialize` сам разберётся: если пользователь уже связан, состояние
сразу станет `linked` и браузер не откроется.

Состояния, которые придут в `status.state`:

| Состояние | Что делать |
| --- | --- |
| `initializing` | Ничего, плагин готовит ссылку. |
| `readyToOpen` | Вызвать `openLink()`. |
| `linked` | Ничего, пользователь уже связан. |
| `failed` | Ничего. Причина — в `status.error`. |

Последнее состояние можно прочитать синхронно через `leadsId.currentStatus`,
а проверить готовность — через `await leadsId.isLinked()` и
`await leadsId.isReadyToOpen()`.

## Шаг 5 (опционально). Что доступно после связки

Когда состояние стало `linked`, можно запросить офферы, с которыми
взаимодействовал пользователь, — чтобы скрыть их в UI. При ошибке метод кидает
`LeadsIdException` с типизированным `error.code`.

```dart
try {
  final hidden = await leadsId.getHiddenOffers(offers: [123, 333, 321]);
  // hidden — id, которые скрыть в UI
} on LeadsIdException catch (e) {
  debugPrint('${e.error.code}: ${e.error.message}');
}
```

В ответ придёт подмножество `offers` — те id, по которым нашлась история. Из
четырёх параметров обязателен только первый:

| Параметр | По умолчанию | Что задаёт |
| --- | --- | --- |
| `offers` | — | Какие офферы проверяем. Дубли и id ≤ 0 отбрасываются. |
| `mode` | `'conversions'` | Что считать взаимодействием: `'conversions'`, `'clicks'` или оба через запятую. |
| `conversionStatus` | `null` | Фильтр по статусу конверсии: `approved`, `pending`, `rejected` через запятую. `null` — любой статус. |
| `period` | `'3m'` | За какой срок смотреть историю: `1d`–`30d` (дни) или `1m`–`12m` (месяцы). |

```dart
// Скрыть офферы, по которым за последний год были одобренные
// или ещё не обработанные конверсии.
final hidden = await leadsId.getHiddenOffers(
  offers: [123, 333, 321],
  mode: 'conversions',
  conversionStatus: 'approved,pending',
  period: '12m',
);
```

`conversionStatus` действует только на конверсии — при `mode: 'clicks'` он ни на
что не влияет. Значения вне списка бэкенд не примет: вылетит
`LeadsIdException` с кодом `hideOffersRequestFailed`.

## Если что-то не работает

**«Could not find a generator for route /?status=linked...»** — не добавлен
`flutter_deeplinking_enabled=false` из шага 3.

**Браузер открылся, но приложение не поймало возврат** — `scheme`/`host` в
манифесте не совпадают с `LeadsIdConfig`, либо у `MainActivity` нет
`launchMode="singleTop"`.

**Не находит классы Huawei в runtime** — репозитории зафиксированы в
`settings.gradle`, добавьте туда адрес Huawei из шага 2.

**Состояние сразу `failed`** — посмотрите `status.error.code`. Чаще всего это
`identifierResolveFailed` (на устройстве нет ни GMS, ни HMS — SDK перейдёт на
запасной идентификатор сам) или `bootstrapFailed` (бэкенд недоступен).