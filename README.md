# astra_test

```dart
void main() => AstraTest.runApp(const MyApp(), key: 'pk_test_…');
MaterialApp(builder: AstraTest.builder, home: …);
```

Records dart:io HttpClient traffic (package:http, Dio), print, debugPrint and Flutter errors. Wrap private widgets in `AstraPrivate`; obscured text fields are hidden automatically. Pure Dart: no native plugins.
