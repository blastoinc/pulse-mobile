import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pulse_mobile/app.dart';
import 'package:pulse_mobile/car_voice.dart';
import 'package:pulse_mobile/server.dart';
import 'package:pulse_mobile/workspace.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _OfflineWorkspace extends Workspace {
  _OfflineWorkspace() : super(null);

  @override
  Future<void> research(Map<String, Object?> input) async {
    throw StateError('server details must stay private');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const channel = CarVoiceBridge.channel;
  const codec = StandardMethodCodec();
  late SharedPreferences prefs;
  late List<MethodCall> calls;
  String? transcript;

  setUp(() async {
    SharedPreferences.setMockInitialValues({'voice.language': 'en'});
    prefs = await SharedPreferences.getInstance();
    calls = [];
    transcript = null;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return switch (call.method) {
        'listen' => transcript,
        'updateTemplate' => 'Android Auto',
        'speak' => 'ok',
        _ => null,
      };
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<CarVoiceController> start([Workspace? workspace]) async {
    final w = workspace ?? Workspace(null);
    await w.load();
    final controller = CarVoiceController(w, prefs);
    addTearDown(() {
      controller.dispose();
      w.dispose();
    });
    return controller;
  }

  Future<Object?> inbound(String source, [String? command, String? topic]) async {
    final call = MethodCall(command == null ? 'template' : 'command',
        {'source': source, 'command': command, 'topic': topic});
    final data = await messenger.handlePlatformMessage(
        channel.name, codec.encodeMethodCall(call), null);
    return data == null ? null : codec.decodeEnvelope(data);
  }

  test('Replies fit two sentences and 220 UTF-16 units', () {
    expect(drivingReply('  One!\nTwo? Three.'), 'One! Two?');
    final long = drivingReply(List.filled(300, '🚗').join());
    expect(long.length, lessThanOrEqualTo(220));
    expect(long.endsWith('🚗…'), isTrue);
    expect(drivingReply(''), isEmpty);
  });

  test('CarPlay and Android Auto share ranked results and localized lists',
      () async {
    final v = await start();
    for (final source in ['carPlay', 'androidAuto']) {
      final data = await inbound(source) as Map;
      expect(data['items'], hasLength(5));
      final top = v.workspace.items.first;
      expect(await inbound(source, 'Read top Pulse Score opportunities'),
          contains('${top.title}, ${top.scores.pulseScore}'));
      expect(calls.last.method, 'speak');
      expect(calls.last.arguments['language'], 'en');
    }
    await v.setLanguage('es');
    final data = await inbound('androidAuto') as Map;
    expect(data['items'][0]['label'], 'Diga un comando');
    expect(data['items'][1]['label'], 'Investigar mercado sobre…');
    expect(await inbound('carPlay', 'Leer mejores oportunidades de Pulse Score'),
        contains('Mejores'));
    expect(calls.last.arguments['language'], 'es');
    expect(await inbound('androidAuto', 'Enviar mejor oportunidad a Blasto Vibe'),
        contains('No se envió'));
  });

  test('Siri uses the active workspace and returns dialog without double speech',
      () async {
    final v = await start();
    final count = v.workspace.runs.length;
    expect(await inbound('siri', 'research', 'Clinics'), contains('Clinics'));
    expect(v.workspace.runs, hasLength(count + 1));
    expect(await inbound('siri', 'top'), contains('Pulse Score'));
    expect(await inbound('siri', 'risk', 'Recovery queue'), contains('Risk'));
    expect(await inbound('siri', 'send'), contains('Nothing sent'));
    expect(calls.where((call) => call.method == 'speak'), isEmpty);
  });

  test('Dictation handles both languages, busy sessions and permission errors',
      () async {
    final v = await start();
    final states = <CarVoiceState>[];
    v.addListener(() => states.add(v.state));
    transcript = 'Run market research on clinics.';
    final running = v.run('listen');
    expect(await v.run('send'), contains('later'));
    expect(await running, contains('clinics'));
    expect(states, containsAllInOrder([
      CarVoiceState.listening,
      CarVoiceState.thinking,
      CarVoiceState.speaking,
      CarVoiceState.idle,
    ]));
    transcript = 'send';
    expect(await v.run('listen'), contains('Try'));
    expect(await v.run("Read Devil's Advocate risks for Recovery queue"),
        contains('workaround'));
    expect(await v.run('Send top opportunity to Blasto Vibe'), contains('Demo'));
    await v.setLanguage('es');
    transcript = 'Investigar mercado sobre clínicas';
    expect(await v.run('listen'), contains('clínicas'));
    expect(await v.run('Leer riesgos de abogado del diablo para Recovery queue'),
        contains('podría'));
    transcript = null;
    expect(await v.run('listen'), startsWith('Revise el acceso al micrófono'));
    expect(v.state, CarVoiceState.error);
  });

  test('Offline failures use cached results and never read raw exceptions',
      () async {
    final v = await start(_OfflineWorkspace());
    await v.setAutoRead(false);
    final answer = await v.run('research', topic: 'Retail');
    expect(answer, contains(v.workspace.items.first.title));
    expect(answer, isNot(contains('server details')));
    expect(v.state, CarVoiceState.error);
    expect(await v.run('top'), contains('Pulse Score'));
    expect(calls.where((call) => call.method == 'speak'), isEmpty);
  });

  testWidgets('Settings exposes the bridge, persists controls and runs a prompt',
      (tester) async {
    Future<void> tap(String label) async {
      final target = find.text(label).first;
      await tester.ensureVisible(target);
      await tester.pumpAndSettle();
      await tester.tap(target);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(PulseApp(store: ServerStore(prefs)));
    await tester.pumpAndSettle();
    await tap('Demo Mode');
    await tester.tap(find.byTooltip('Account'));
    await tester.pumpAndSettle();
    await tap('Settings');
    await tap('Voice & Car Mode');
    expect(find.text('Android Auto'), findsOneWidget);
    await tap('Auto-read replies');
    await tap('Español');
    expect(prefs.getBool('voice.autoRead'), isFalse);
    expect(prefs.getString('voice.language'), 'es');
    expect(find.text('Voz y modo coche'), findsOneWidget);
    await tap('Leer mejores oportunidades de Pulse Score');
    expect(find.textContaining('Mejores Pulse Score'), findsOneWidget);
    expect(calls.where((call) => call.method == 'speak'), isEmpty);
  });
}
