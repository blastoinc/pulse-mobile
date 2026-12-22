import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'domain.dart';
import 'worksheets.dart';
import 'workspace.dart';

enum CarVoiceState { idle, listening, thinking, speaking, error }

String drivingReply(String input) {
  final text = input.replaceAll(RegExp(r'\s+'), ' ').trim();
  final sentences = RegExp(r'[^.!?…]+[.!?…]?')
      .allMatches(text)
      .take(2)
      .map((m) => m[0]!)
      .join()
      .trim();
  if (sentences.length <= 220) return sentences;
  final buffer = StringBuffer();
  for (final character in sentences.characters) {
    if (buffer.length + character.length > 219) break;
    buffer.write(character);
  }
  return '${buffer.toString().trimRight()}…';
}

class CarVoiceBridge {
  static const channel = MethodChannel('dev.blasto.pulse_mobile/car_voice');

  void attach(CarVoiceController controller) {
    channel.setMethodCallHandler((call) async {
      final args = call.arguments;
      switch (call.method) {
        case 'template':
          return controller.template;
        case 'command':
          if (args is Map) {
            return controller.run(str(args['command']),
                topic: str(args['topic']), siri: args['source'] == 'siri');
          }
          return controller.run('');
        default:
          throw MissingPluginException();
      }
    });
  }

  Future<String?> invoke(String method, Json data) async {
    try {
      return await channel.invokeMethod<String>(method, data);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }

  void detach() {
    channel.setMethodCallHandler(null);
    unawaited(invoke('stop', const {}));
  }
}

class CarVoiceController extends ChangeNotifier {
  final Workspace workspace;
  final SharedPreferences prefs;
  final _bridge = CarVoiceBridge();
  CarVoiceState state = CarVoiceState.idle;
  String reply = '';
  String? platform;
  bool _closed = false;
  late bool autoRead = prefs.getBool('voice.autoRead') ?? true;
  late String language = prefs.getString('voice.language') ??
      (WidgetsBinding.instance.platformDispatcher.locale.languageCode == 'es'
          ? 'es'
          : 'en');

  CarVoiceController(this.workspace, this.prefs) {
    _bridge.attach(this);
    unawaited(refreshBridge());
  }

  @override
  void dispose() {
    _closed = true;
    _bridge.detach();
    super.dispose();
  }

  String local(String en, String es) => language == 'es' ? es : en;
  String get title => local('Voice & Car Mode', 'Voz y modo coche');
  bool get busy => state != CarVoiceState.idle && state != CarVoiceState.error;
  String get status => switch (state) {
        CarVoiceState.idle => local('Ready', 'Listo'),
        CarVoiceState.listening => local('Listening', 'Escuchando'),
        CarVoiceState.thinking => local('Thinking', 'Pensando'),
        CarVoiceState.speaking => local('Speaking', 'Hablando'),
        CarVoiceState.error => 'Error',
      };

  static const prompts = {
    'listen': ('Speak a command', 'Diga un comando'),
    'research': ('Run market research on', 'Investigar mercado sobre'),
    'top': (
      'Read top Pulse Score opportunities',
      'Leer mejores oportunidades de Pulse Score'
    ),
    'risk': (
      "Read Devil's Advocate risks for",
      'Leer riesgos de abogado del diablo para'
    ),
    'send': (
      'Send top opportunity to Blasto Vibe',
      'Enviar mejor oportunidad a Blasto Vibe'
    ),
  };

  bool needsTopic(String id) => id == 'research' || id == 'risk';
  String label(String id) {
    final pair = prompts[id]!;
    return local(pair.$1, pair.$2) + (needsTopic(id) ? '…' : '');
  }

  Json get template => {
        'language': language,
        'listening': local('Listening', 'Escuchando'),
        'items': [
          for (final id in prompts.keys) {'id': id, 'label': label(id)}
        ],
      };

  Future<void> refreshBridge() async {
    platform = await _bridge.invoke('updateTemplate', template);
    if (!_closed) notifyListeners();
  }

  Future<void> setLanguage(String value) async {
    if (busy || !{'en', 'es'}.contains(value)) return;
    language = value;
    reply = '';
    notifyListeners();
    await prefs.setString('voice.language', value);
    if (!_closed) await refreshBridge();
  }

  Future<void> setAutoRead(bool value) async {
    autoRead = value;
    notifyListeners();
    await prefs.setBool('voice.autoRead', value);
  }

  void _set(CarVoiceState next) {
    state = next;
    if (!_closed) notifyListeners();
  }

  Future<String> run(String command,
      {String topic = '', bool siri = false}) async {
    if (_closed || busy) return local('Please try later.', 'Inténtelo más tarde.');
    reply = '';
    var failed = false;
    final dictating = command == 'listen';
    try {
      if (command == 'listen' ||
          (!siri && needsTopic(command) && topic.trim().isEmpty)) {
        _set(CarVoiceState.listening);
        final heard = await _bridge.invoke('listen', {'language': language});
        if (_closed) return '';
        if (heard == null || heard.trim().isEmpty) {
          failed = true;
          reply = local('Check microphone and speech access on your phone.',
              'Revise el acceso al micrófono y al reconocimiento de voz.');
        } else if (command == 'listen') {
          command = heard;
        } else {
          topic = heard;
        }
      }
      if (!failed) {
        _set(CarVoiceState.thinking);
        reply = drivingReply(await _execute(command, topic.trim(), dictating));
      }
    } catch (_) {
      failed = true;
      final cached = workspace.items.firstOrNull;
      reply = drivingReply(local(
          'Action unconfirmed. ${cached == null ? "Check your connection." : "Cached leader is ${cached.title}."}',
          'Acción sin confirmar. ${cached == null ? "Revise su conexión." : "Primera oportunidad guardada, ${cached.title}."}'));
    }
    if (_closed) return '';
    if (autoRead && !siri) {
      _set(CarVoiceState.speaking);
      final result = await _bridge.invoke(
          'speak', {'language': language, 'text': reply});
      if (result == null) failed = true;
    }
    _set(failed ? CarVoiceState.error : CarVoiceState.idle);
    return _closed ? '' : reply;
  }

  Future<String> _execute(String command, String topic, bool dictating) async {
    final text = command.trim().replaceAll('’', "'")
        .replaceFirst(RegExp(r'[.!?…]+$'), '');
    // A transcript must match a full phrase, never a native action ID.
    var id = dictating ? '' : text;
    final lower = text.toLowerCase();
    for (final entry in prompts.entries) {
      for (final phrase in [entry.value.$1, entry.value.$2]) {
        if (lower == phrase.toLowerCase() ||
            (needsTopic(entry.key) &&
                lower.startsWith('${phrase.toLowerCase()} '))) {
          id = entry.key;
          topic = text.substring(phrase.length).trim();
        }
      }
    }
    final w = workspace;
    if (id == 'research' && topic.isNotEmpty) {
      final caps = w.capabilities;
      await w.research({
        'industry': topic,
        'persona': local('Customers', 'Clientes'),
        'workflow': topic,
        'model': caps.models.first,
        'lenses': caps.lenses,
        ...Decisions(caps.prompts).data,
      });
      return local('Research complete for $topic.',
          'Investigación finalizada sobre $topic.');
    }
    if (!{'top', 'risk', 'send'}.contains(id)) {
      return local('Try reading top Pulse Score opportunities.',
          'Pruebe el comando «Leer mejores oportunidades de Pulse Score».');
    }
    if (w.items.isEmpty) {
      return local('No opportunities yet.', 'Aún no hay oportunidades.');
    }
    if (id == 'top') {
      final scores = w.items.take(2).map(
          (item) => '${item.title}, ${item.scores.pulseScore}');
      return '${local('Top Pulse Score', 'Mejores Pulse Score')}, ${scores.join(". ")}.';
    }
    if (id == 'send') {
      final result = await w.handoff(w.items.first);
      if (w.demo) {
        return local('Demo preview. Nothing sent.', 'Demo. No se envió nada.');
      }
      return result.sent
          ? local('Sent to Blasto Vibe.', 'Enviado a Blasto Vibe.')
          : local('Preview only. Nothing sent.', 'Vista previa. Sin enviar.');
    }
    final item = topic.isEmpty
        ? w.items.first
        : w.items.where((o) =>
            o.title.toLowerCase().contains(topic.toLowerCase())).firstOrNull;
    if (item == null) {
      return local('Opportunity not found.', 'No se encontró la oportunidad.');
    }
    if (item.stressTest == null) await w.edit(item.id);
    final risk = w.items.firstWhere((o) => o.id == item.id)
        .stressTest?.failureModes.firstOrNull;
    if (risk == null) return local('No risks recorded.', 'Sin riesgos registrados.');
    if (w.demo && language == 'es') {
      return 'La alternativa actual podría costar menos que ${item.title}.';
    }
    return local('Risk for ${item.title}. $risk', 'Riesgo de ${item.title}. $risk');
  }
}

class CarVoiceModeScreen extends StatefulWidget {
  final CarVoiceController voice;
  const CarVoiceModeScreen(this.voice, {super.key});

  @override
  State<CarVoiceModeScreen> createState() => _CarVoiceModeScreenState();
}

class _CarVoiceModeScreenState extends State<CarVoiceModeScreen> {
  String topic = '';

  @override
  Widget build(BuildContext context) {
    final v = widget.voice;
    return ListenableBuilder(
        listenable: v,
        builder: (context, child) => Scaffold(
            appBar: AppBar(title: Text(v.title)),
            body: SafeArea(
                child: PageBody([
              Panel([
                ListTile(
                    title: Text(v.platform ??
                        v.local('Bridge unavailable', 'Puente no disponible')),
                    subtitle: Text(v.status),
                    trailing: IconButton(
                        tooltip: v.local('Check bridge', 'Comprobar conexión'),
                        onPressed: v.refreshBridge,
                        icon: const Icon(Icons.refresh))),
                if (v.reply.isNotEmpty) Text(v.reply),
                Heading(v.local('Voice language', 'Idioma de voz')),
                SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'en', label: Text('English')),
                      ButtonSegment(value: 'es', label: Text('Español'))
                    ],
                    selected: {v.language},
                    onSelectionChanged:
                        v.busy ? null : (s) => v.setLanguage(s.first)),
                SwitchListTile(
                    title: Text(v.local('Auto-read replies', 'Lectura automática')),
                    value: v.autoRead,
                    onChanged: v.setAutoRead),
              ]),
              input(v.local('Topic or opportunity', 'Tema u oportunidad'),
                  (value) => topic = value),
              Text(v.local('Leave blank to dictate. Sending is immediate outside Demo Mode.',
                  'Deje el campo vacío para dictar. Fuera de la demo el envío es inmediato.')),
              for (final id in CarVoiceController.prompts.keys)
                ListTile(
                    leading: Icon(id == 'listen' ? Icons.mic : Icons.play_arrow),
                    title: Text(v.label(id)),
                    onTap: v.busy ? null : () => v.run(id, topic: topic))
            ]))));
  }
}
