import 'dart:convert';

import 'package:flutter_tts/flutter_tts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../services/assistant_service.dart';
import '../services/voice_preferences.dart';

class JarvisScreen extends StatefulWidget {
  const JarvisScreen({super.key, required this.onSos, required this.isMyanmar});
  final VoidCallback onSos;
  final bool isMyanmar;
  @override
  State<JarvisScreen> createState() => _JarvisScreenState();
}

class _ChatMessage {
  const _ChatMessage({
    required this.text,
    required this.fromUser,
    this.response,
  });
  final String text;
  final bool fromUser;
  final AssistantResponse? response;
}

class _JarvisScreenState extends State<JarvisScreen> {
  final AssistantService? _service = createAssistantService();
  final SpeechToText _speech = SpeechToText();
  final FlutterTts _tts = FlutterTts();
  final TextEditingController _input = TextEditingController();
  final List<_ChatMessage> _messages = <_ChatMessage>[];
  bool _ready = false;
  bool _listening = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    configureBritishFemaleVoice(_tts);
    _speech
        .initialize(
          onStatus: (status) {
            if (mounted && status == 'notListening') {
              setState(() => _listening = false);
            }
          },
        )
        .then((value) {
          if (mounted) setState(() => _ready = value);
        });
  }

  @override
  void dispose() {
    _input.dispose();
    _speech.stop();
    _tts.stop();
    super.dispose();
  }

  List<String> get _suggestions => widget.isMyanmar
      ? <String>[
          'အနီးဆုံး လုံခြုံရာနေရာ?',
          'တစ်ယောက်ယောက်က လိုက်နေပါက?',
          'SOS ကို ဘယ်အချိန်သုံးမလဲ?',
        ]
      : <String>[
          'Nearest verified safe point?',
          'What if someone is following me?',
          'When should I use SOS?',
        ];

  String _cleanAnswer(String raw) {
    var value = raw.trim();
    for (var i = 0; i < 2; i++) {
      if (!value.startsWith('{')) break;
      try {
        final decoded = jsonDecode(value);
        if (decoded is String) {
          value = decoded.trim();
        } else if (decoded is Map && decoded['text'] != null) {
          value = decoded['text'].toString().trim();
        }
      } catch (_) {
        break;
      }
    }
    return value.replaceAll(RegExp(r'^```(?:json)?|```\s*$'), '').trim();
  }

  Future<void> _send([String? value]) async {
    final text = (value ?? _input.text).trim();
    if (text.isEmpty || _busy) return;
    _input.clear();
    setState(() {
      _messages.add(_ChatMessage(text: text, fromUser: true));
      _busy = true;
    });
    if (_service == null) {
      final offline = _offlineReply(text);
      setState(() {
        _messages.add(
          _ChatMessage(
            text: offline.text,
            fromUser: false,
          ),
        );
        _busy = false;
      });
      await _tts.speak(offline.spokenText);
      return;
    }
    try {
      final history = _messages
          .take(_messages.isNotEmpty ? _messages.length - 1 : 0)
          .skip(_messages.length > 7 ? _messages.length - 7 : 0)
          .map(
            (message) => <String, String>{
              'role': message.fromUser ? 'user' : 'assistant',
              'content': message.text,
            },
          )
          .toList(growable: false);
      final answer = await _service.ask(
        AssistantRequest(transcript: text, language: 'auto', history: history),
      );
      await _tts.speak(answer.spokenText);
      if (mounted) {
        setState(() {
          _messages.add(
            _ChatMessage(
              text: _cleanAnswer(answer.text),
              fromUser: false,
              response: answer,
            ),
          );
          _busy = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _messages.add(
            _ChatMessage(
              text: widget.isMyanmar
                  ? 'အခုအချိန်မှာ assistant မရနိုင်သေးပါ။ အန္တရာယ်ရှိပါက SOS ကို သုံးပါ။'
                  : 'I cannot reach the assistant right now. Use SOS if you are in immediate danger.',
              fromUser: false,
            ),
          );
          _busy = false;
        });
      }
    }
  }

  AssistantResponse _offlineReply(String question) {
    final lower = question.toLowerCase();
    final text = lower.contains('follow') || lower.contains('နောက်')
        ? (widget.isMyanmar
              ? 'လူများပြီး ဝန်ထမ်းရှိသောနေရာသို့ ဝင်ပါ။ အိမ်ကို မပြန်သေးဘဲ ယုံကြည်ရသူကို ဖုန်းခေါ်ပါ။ အန္တရာယ်ချက်ချင်းရှိရင် SOS သုံးပါ။'
              : 'Move into a busy, staffed place. Do not go home yet—call someone you trust. Use SOS if the danger feels immediate.')
        : lower.contains('route') || lower.contains('လမ်း')
        ? (widget.isMyanmar
              ? 'ဒီလမ်းကြောင်းက pilot preview ပါ။ လူမြင်သာပြီး ဝန်ထမ်းရှိတဲ့ safe point ကို ဦးစားပေးပါ။'
              : 'This is a pilot route preview. Prefer the visible, staffed safe point and treat the route as guidance, not a guarantee.')
        : (widget.isMyanmar
              ? 'လူမြင်သာပြီး ဝန်ထမ်းရှိသောနေရာသို့ ရွှေ့ပါ။ ယုံကြည်ရသူကို အသိပေးပြီး အန္တရာယ်ချက်ချင်းရှိပါက SOS သုံးပါ။'
              : 'Move somewhere visible and staffed, tell someone you trust, and use SOS if you are in immediate danger.');
    return AssistantResponse(
      text: text,
      spokenText: text,
      citations: const <String>['SafeReach demo guidance'],
      suggestedAction: 'open_safe_point',
      confidence: 'limited',
      limitation: 'Offline demo guidance',
    );
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!_ready || _busy) return;
    setState(() => _listening = true);
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        listenFor: Duration(seconds: 12),
        pauseFor: Duration(seconds: 3),
        partialResults: false,
      ),
      onResult: (result) {
        if (result.finalResult) _send(result.recognizedWords);
      },
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF040B16),
    appBar: AppBar(
      backgroundColor: const Color(0xFF071425),
      title: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: const Color(0xFF0E8CD4).withValues(alpha: 0.18),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.auto_awesome_rounded,
              color: Color(0xFF7DD3FC),
              size: 19,
            ),
          ),
          const SizedBox(width: 10),
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'A Yeik',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
              ),
              Text(
                'Safety consultant',
                style: TextStyle(color: Color(0xFF8AA5C2), fontSize: 10),
              ),
            ],
          ),
        ],
      ),
      actions: <Widget>[
        Container(
          margin: const EdgeInsets.only(right: 8),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFF10243D),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: const Color(0xFF245D75)),
          ),
          child: const Text(
            'EN + မြန်မာ',
            style: TextStyle(
              color: Color(0xFF9FE8D7),
              fontSize: 10,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        IconButton(
          onPressed: widget.onSos,
          icon: const Icon(Icons.sos_rounded, color: Color(0xFFFF6B6B)),
        ),
      ],
    ),
    body: Column(
      children: <Widget>[
        Container(
          width: double.infinity,
          margin: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: <Color>[Color(0xFF12395A), Color(0xFF10243D)],
            ),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: const Color(0xFF245D75)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const Icon(
                Icons.shield_moon_rounded,
                color: Color(0xFF55E0C1),
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  widget.isMyanmar
                      ? 'အတည်ပြုထားသော လုံခြုံရေးအချက်အလက်များမှသာ ဖြေကြားသည်။'
                      : 'Grounded in verified route, safe-point, and safety guidance. No false certainty.',
                  style: const TextStyle(
                    color: Colors.white,
                    height: 1.35,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_messages.isEmpty) ...<Widget>[
          const SizedBox(height: 20),
          const Text(
            'How can I help you feel safer?',
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: _suggestions
                .map(
                  (item) => ActionChip(
                    label: Text(item),
                    onPressed: () => _send(item),
                    backgroundColor: const Color(0xFF10243D),
                    side: const BorderSide(color: Color(0xFF245D75)),
                  ),
                )
                .toList(),
          ),
        ],
        Expanded(
          child: _messages.isEmpty
              ? const SizedBox()
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                  itemCount: _messages.length,
                  itemBuilder: (_, index) => _bubble(_messages[index]),
                ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _input,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: widget.isMyanmar
                          ? 'မေးခွန်းမေးပါ…'
                          : 'Ask A Yeik…',
                      prefixIcon: const Icon(Icons.chat_bubble_outline_rounded),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _toggleMic,
                  icon: Icon(
                    _listening ? Icons.stop_rounded : Icons.mic_rounded,
                  ),
                  style: IconButton.styleFrom(
                    backgroundColor: _listening
                        ? const Color(0xFFF5A623)
                        : const Color(0xFF245D75),
                  ),
                ),
                const SizedBox(width: 5),
                IconButton.filled(
                  onPressed: _busy ? null : _send,
                  icon: const Icon(Icons.arrow_upward_rounded),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF0E9F8B),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _bubble(_ChatMessage message) => Align(
    alignment: message.fromUser ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      constraints: const BoxConstraints(maxWidth: 340),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: message.fromUser
            ? const Color(0xFF0E8CD4)
            : const Color(0xFF10243D),
        borderRadius: BorderRadius.only(
          topLeft: const Radius.circular(18),
          topRight: const Radius.circular(18),
          bottomLeft: Radius.circular(message.fromUser ? 18 : 5),
          bottomRight: Radius.circular(message.fromUser ? 5 : 18),
        ),
        border: Border.all(
          color: message.fromUser
              ? const Color(0xFF2B9EDB)
              : const Color(0xFF245D75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            message.text,
            style: const TextStyle(color: Colors.white, height: 1.4),
          ),
          if (message.response != null &&
              (message.response!.citations.isNotEmpty ||
                  message.response!.limitation != null)) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                if (message.response!.citations.isNotEmpty)
                  _metaChip(
                    Icons.link_rounded,
                    '${message.response!.citations.length} source${message.response!.citations.length == 1 ? '' : 's'}',
                  ),
                _metaChip(
                  Icons.verified_outlined,
                  message.response!.confidence,
                ),
                if (message.response!.limitation != null)
                  _metaChip(Icons.info_outline, 'Limits apply'),
              ],
            ),
          ],
        ],
      ),
    ),
  );

  Widget _metaChip(IconData icon, String label) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: Colors.black.withValues(alpha: 0.18),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Icon(icon, size: 12, color: const Color(0xFF9FE8D7)),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFFB7C9DD),
            fontSize: 10,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}
