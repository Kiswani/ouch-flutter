# ouch

```dart
void main() => Ouch.runApp(const MyApp(), key: 'pk_test_…');
MaterialApp(builder: Ouch.builder, home: …);
```

Records dart:io HttpClient traffic (package:http, Dio), print, debugPrint and Flutter errors. Wrap private widgets in `OuchPrivate`; obscured text fields are hidden automatically. Pure Dart: no native plugins.
