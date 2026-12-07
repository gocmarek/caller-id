import 'package:caller_id/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const channel = MethodChannel('pl.marek.caller_id/calls');
  late Map<String, String> saved;
  late int refreshes;
  late bool reloadFails;

  setUp(() {
    saved = {};
    refreshes = 0;
    reloadFails = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          switch (call.method) {
            case 'isEnabled':
              return true;
            case 'loadDirectory':
              return saved;
            case 'saveDirectory':
              saved = Map<String, String>.from(call.arguments as Map);
              return null;
            case 'reloadIfEnabled':
              refreshes++;
              if (reloadFails) throw PlatformException(code: 'reload_failed');
              return true;
            default:
              throw MissingPluginException(call.method);
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<void> start(WidgetTester tester) async {
    await tester.pumpWidget(const CallerIdApp());
    await tester.pumpAndSettle();
  }

  Future<void> tapText(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  Future<void> enterEntry(
    WidgetTester tester,
    String number,
    String label,
  ) async {
    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), number);
    await tester.enterText(fields.at(1), label);
    await tapText(tester, 'Zapisz');
  }

  testWidgets(
    'stores a normalized number and reloads after edits and deletion',
    (tester) async {
      await start(tester);
      await tapText(tester, 'Dodaj');
      await enterEntry(tester, '+48 (123) 456-789', 'Serwis');
      expect(saved, {'48123456789': 'Serwis'});

      await tapText(tester, 'Serwis');
      await enterEntry(tester, '+44 20 7946 0958', 'Biuro');
      expect(saved, {'442079460958': 'Biuro'});

      await tester.tap(find.byTooltip('Usuń numer'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Usuń');
      expect(saved, isEmpty);
      expect(refreshes, 3);
    },
  );

  testWidgets('rejects duplicate numbers even if the formatting differs', (
    tester,
  ) async {
    saved = {'48123456789': 'Serwis'};
    await start(tester);
    await tapText(tester, 'Dodaj');
    await enterEntry(tester, '+48 123 456 789', 'Inny wpis');

    expect(find.text('Ten numer jest już na liście.'), findsOneWidget);
    expect(saved, {'48123456789': 'Serwis'});
    expect(refreshes, 0);
  });

  testWidgets('keeps saved entries when CallKit reload fails and can retry', (
    tester,
  ) async {
    reloadFails = true;
    await start(tester);
    await tapText(tester, 'Dodaj');
    await enterEntry(tester, '+48123456789', 'Serwis');

    expect(saved, {'48123456789': 'Serwis'});
    expect(find.text('Serwis'), findsOneWidget);
    expect(
      find.text('Nie udało się odświeżyć identyfikacji. Spróbuj ponownie.'),
      findsOneWidget,
    );

    reloadFails = false;
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tapText(tester, 'Odśwież identyfikację');
    expect(refreshes, 2);
    expect(
      find.text('Lista identyfikacji została odświeżona.'),
      findsOneWidget,
    );
  });
}
