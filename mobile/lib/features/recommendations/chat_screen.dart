import 'package:flutter/material.dart';

import '../../core/ui/ui.dart' hide SyncStatus;
import 'chat_repository.dart';

/// DRAFT (not agreed with Member 4): follow-up questions on one delivered advice. Every answer line is the service's
/// checked statement with its sources; a question it could not answer shows the service's fixed message. Chat v3
/// (rag-chat 0.2-draft) adds a checked conversational line and groups the points under the service's headings. The
/// saved conversation stays readable offline; asking needs a connection.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.chats, required this.assessmentId, required this.revision});

  final ChatRepository chats;
  final String assessmentId;
  final int revision;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _question = TextEditingController();
  final _scroll = ScrollController();
  ChatState _state = const ChatState(null);
  bool _loading = true;
  bool _asking = false;
  String _language = 'auto';

  /// The question just sent, shown as a bubble until the service's stored turn replaces it.
  String? _pending;

  static const _languages = {'auto': 'Same as question', 'en': 'English', 'si': 'Sinhala', 'ta': 'Tamil'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _question.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final saved = await widget.chats.cached(widget.assessmentId, widget.revision);
    if (mounted && saved != null) setState(() => _state = ChatState(saved));
    final opened = await widget.chats.open(widget.assessmentId, widget.revision);
    if (!mounted) return;
    setState(() {
      _state = opened;
      _loading = false;
    });
    _toBottom();
  }

  /// The question leaves the box at once and shows as a bubble with the progress line under it. If the call fails,
  /// the bubble goes and the text returns to the box, so nothing typed is lost.
  Future<void> _ask() async {
    final question = _question.text.trim();
    if (question.isEmpty || _asking) return;
    setState(() {
      _asking = true;
      _pending = question;
      _question.clear();
    });
    _toBottom();
    final result = await widget.chats.ask(widget.assessmentId, widget.revision, question, language: _language);
    if (!mounted) return;
    setState(() {
      _state = result;
      _asking = false;
      _pending = null;
      if (result.problem != null && _question.text.isEmpty) _question.text = question;
    });
    _toBottom();
  }

  /// Scrolls to the newest item after the frame that adds it.
  void _toBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  bool get _online => _state.problem != ChatProblem.offline && _state.problem != ChatProblem.needsSignIn;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final turns = _state.turns;
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: const GlassAppBar(title: 'Ask about this guidance'),
      body: WoundBackdrop(
        child: BelowGlassAppBar(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  children: [
                    if (_loading && turns.isEmpty)
                      Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: CircularProgressIndicator(color: t.tint),
                        ),
                      ),
                    if (!_loading && turns.isEmpty && _pending == null)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 40),
                        child: Column(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(color: t.tintFill, shape: BoxShape.circle),
                              child: Icon(Icons.forum_outlined, color: t.onTintFill),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'No questions yet',
                              style: WoundText.title3.copyWith(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: t.label,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Answers come only from the guideline passages approved for this assessment, each with its source.',
                              textAlign: TextAlign.center,
                              style: WoundText.subhead.copyWith(color: t.secondaryLabel),
                            ),
                          ],
                        ),
                      ),
                    for (final turn in turns) ...[_Turn(turn), const SizedBox(height: 16)],
                    if (_pending case final question?) ...[
                      _QuestionBubble(question, key: const Key('chatPending')),
                      const SizedBox(height: 10),
                    ],
                    if (_asking)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2, color: t.tint),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Checking the answer against the guideline…',
                                style: WoundText.subhead.copyWith(fontSize: 14, color: t.mutedLabel),
                              ),
                            ),
                          ],
                        ),
                      ),
                    // Last in the list, just above the box: a failed question is explained where it was typed.
                    if (_problemText() case final text?)
                      InlineNotice(
                        key: Key(_state.problem == ChatProblem.offline ? 'chatOffline' : 'chatProblem'),
                        tone: NoticeTone.attention,
                        text: text,
                      ),
                  ],
                ),
              ),
              _input(),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickLanguage() async {
    final picked = await showWoundSheet<String>(
      context: context,
      large: false,
      builder: (context) {
        final t = context.tokens;
        return SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SheetHeader(
                title: 'Answer language',
                trailing: SheetCloseButton(label: 'Close'),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
                child: Column(
                  children: [
                    for (final e in _languages.entries)
                      Semantics(
                        inMutuallyExclusiveGroup: true,
                        checked: e.key == _language,
                        child: ListRow(
                          key: Key('chatLanguage-${e.key}'),
                          title: e.value,
                          titleStyle: WoundText.subhead.copyWith(fontSize: 15.5, color: t.label),
                          trailing: e.key == _language ? Icon(Icons.check_rounded, color: t.tint) : null,
                          onPressed: () => Navigator.pop(context, e.key),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
    if (picked != null && mounted) setState(() => _language = picked);
  }

  String? _problemText() => switch (_state.problem) {
    ChatProblem.offline => 'Saved conversation. Asking a new question needs a connection.',
    ChatProblem.needsSignIn => 'Sign in again to ask questions.',
    ChatProblem.notAvailable => 'This advice cannot be discussed: the server has no answer for it.',
    ChatProblem.rejected => 'The question was not accepted. Keep it under 1,000 characters.',
    ChatProblem.conflict => 'Another question was answered at the same moment. Close and reopen this chat.',
    ChatProblem.unavailable => 'The answer service cannot be reached just now. Try again in a moment.',
    null => null,
  };

  static const _short = {'auto': 'Auto', 'en': 'EN', 'si': 'සිං', 'ta': 'த'};

  /// The pinned composer (§6 Chat): light glass, the privacy warning, the answer language, the question and Send.
  Widget _input() {
    final t = context.tokens;
    final pill = OutlineInputBorder(
      borderRadius: BorderRadius.circular(23),
      borderSide: BorderSide(color: t.outline),
    );
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
        child: GlassSurface(
          strong: true,
          borderRadius: BorderRadius.circular(28),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  key: const Key('chatPrivacyNote'),
                  padding: const EdgeInsets.fromLTRB(6, 2, 6, 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.privacy_tip_outlined, size: 16, color: t.tint),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Do not type names, phone or ID numbers.',
                          style: WoundText.caption.copyWith(height: 1.4, color: t.mutedLabel),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Semantics(
                      button: true,
                      label: 'Answer language: ${_languages[_language]}',
                      excludeSemantics: true,
                      child: Material(
                        color: t.fill,
                        shape: const StadiumBorder(),
                        child: InkWell(
                          key: const Key('chatLanguage'),
                          customBorder: const StadiumBorder(),
                          onTap: _pickLanguage,
                          child: Container(
                            constraints: const BoxConstraints(minHeight: 46),
                            padding: const EdgeInsets.only(left: 12, right: 8),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.translate_rounded, size: 17, color: t.mutedLabel),
                                const SizedBox(width: 4),
                                Text(
                                  _short[_language]!,
                                  style: WoundText.subhead.copyWith(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: t.label,
                                  ),
                                ),
                                Icon(Icons.expand_more_rounded, size: 18, color: t.mutedLabel),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        key: const Key('chatQuestion'),
                        controller: _question,
                        enabled: _online && !_asking,
                        maxLength: 1000,
                        minLines: 1,
                        maxLines: 4,
                        style: WoundText.callout.copyWith(color: t.label),
                        decoration: InputDecoration(
                          hintText: 'Ask about this guidance',
                          counterText: '',
                          constraints: const BoxConstraints(minHeight: 46),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          border: pill,
                          enabledBorder: pill,
                          disabledBorder: pill,
                          focusedBorder: pill.copyWith(borderSide: BorderSide(color: t.tint, width: 1.5)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      key: const Key('chatSend'),
                      tooltip: 'Send',
                      style: IconButton.styleFrom(
                        backgroundColor: t.primary,
                        foregroundColor: t.onPrimary,
                        minimumSize: const Size(46, 46),
                      ),
                      icon: const Icon(Icons.arrow_upward_rounded),
                      onPressed: _online && !_asking && !_loading ? _ask : null,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One stored turn: the question as the service stored it, then its checked talk and statements, or its fixed message.
class _Turn extends StatelessWidget {
  const _Turn(this.turn);

  final Map<String, dynamic> turn;

  /// The service's point kinds, in the order the groups are shown.
  static const _order = ['do', 'consider', 'avoid', 'assess', 'explain'];

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final statements = ((turn['statements'] as List?) ?? const []).whereType<Map<String, dynamic>>().toList();
    final citations = (turn['citations'] as Map<String, dynamic>?) ?? const {};
    final notices = ((turn['notices'] as List?) ?? const []).whereType<String>().toList();
    final talk = turn['talk'] as String?;
    final headings = (turn['headings'] as Map<String, dynamic>?) ?? const {};
    // Grouped only when every point has a kind (a turn stored before chat v3 has none) and not all are explanations.
    final kinds = statements.map((s) => s['kind']).whereType<String>().toSet();
    final grouped = statements.isNotEmpty &&
        statements.every((s) => s['kind'] is String) &&
        !(kinds.length == 1 && kinds.single == 'explain');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _QuestionBubble(turn['question'] as String? ?? ''),
        const SizedBox(height: 8),
        // The answer on glass: each checked statement with its tags, then the sources and any notices.
        SurfaceCard(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (talk != null) ...[
                Text(
                  talk,
                  key: Key('chatTalk-${turn['turn']}'),
                  style: WoundText.body.copyWith(fontSize: 15, height: 1.45, color: t.label),
                ),
                if (statements.isNotEmpty) const SizedBox(height: 12),
              ],
              if (statements.isEmpty && talk == null)
                Text(
                  turn['message'] as String? ?? '',
                  style: WoundText.body.copyWith(fontSize: 15, color: t.mutedLabel),
                ),
              if (!grouped)
                for (final s in statements) _Statement(s)
              else
                for (final kind in _order.where(kinds.contains)) ...[
                  _GroupHeading(kind, headings[kind] as String? ?? kind),
                  for (final s in statements.where((s) => s['kind'] == kind)) _Statement(s),
                ],
              if (citations.isNotEmpty) ...[
                const KvDivider(),
                const SizedBox(height: 6),
                for (final e in citations.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      _source(e.key, e.value as Map<String, dynamic>),
                      style: WoundText.footnote.copyWith(fontSize: 12, color: t.secondaryLabel),
                    ),
                  ),
              ],
              for (final n in notices) ...[
                const SizedBox(height: 6),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.shield_outlined, size: 14, color: t.secondaryLabel),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(n, style: WoundText.footnote.copyWith(fontSize: 12, color: t.secondaryLabel)),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // "S1 · PAD · Recommendation 3 · Strong; Moderate · PDF page 12"; the PDF page index, not the printed number.
  static String _source(String tag, Map<String, dynamic> c) => [
    tag,
    if (c['source'] case final String s) s,
    if (c['recommendation'] case final String r) 'Recommendation $r',
    if (c['grade'] case final String g) g,
    if (c['pdfIndex'] case final num p) 'PDF page $p',
  ].join(' · ');
}

/// A question in an ink bubble on the right: a stored turn's, or the one just sent while its answer is checked.
class _QuestionBubble extends StatelessWidget {
  const _QuestionBubble(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.84),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: t.primary,
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(20),
              topRight: Radius.circular(20),
              bottomLeft: Radius.circular(20),
              bottomRight: Radius.circular(6),
            ),
          ),
          child: Text(text, style: WoundText.body.copyWith(fontSize: 15, height: 1.45, color: t.onPrimary)),
        ),
      ),
    );
  }
}

/// A group heading (the service's text, in the shown language) with an icon for its kind.
class _GroupHeading extends StatelessWidget {
  const _GroupHeading(this.kind, this.text);

  final String kind;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final (icon, color) = switch (kind) {
      'do' => (Icons.check_circle_outline_rounded, t.tint),
      'consider' => (Icons.lightbulb_outline_rounded, t.info),
      'avoid' => (Icons.block_rounded, t.warning),
      'assess' => (Icons.fact_check_outlined, t.tint),
      _ => (Icons.menu_book_outlined, t.secondaryLabel),
    };
    return Padding(
      key: Key('chatGroup-$kind'),
      padding: const EdgeInsets.only(top: 4, bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Text(text, style: WoundText.subhead.copyWith(fontSize: 13.5, fontWeight: FontWeight.w700, color: color)),
        ],
      ),
    );
  }
}

/// One checked point: its text, its source tags, and the service's depends-on note if it has one.
class _Statement extends StatelessWidget {
  const _Statement(this.s);

  final Map<String, dynamic> s;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final note = s['note'] as String?;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(s['text'] as String? ?? '', style: WoundText.body.copyWith(fontSize: 15, color: t.label)),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final tag in (s['cite'] as List? ?? const []).cast<String>()) _Tag(tag)],
          ),
          if (note != null) ...[
            const SizedBox(height: 5),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.info_outline_rounded, size: 14, color: t.info),
                const SizedBox(width: 6),
                Expanded(child: Text(note, style: WoundText.footnote.copyWith(fontSize: 12, color: t.secondaryLabel))),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag(this.tag);

  final String tag;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      constraints: const BoxConstraints(minHeight: 22),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(color: t.tintFill, borderRadius: BorderRadius.circular(11)),
      child: Text(
        tag,
        style: WoundText.chip.copyWith(fontSize: 11, fontWeight: FontWeight.w700, color: t.onTintFill),
      ),
    );
  }
}
