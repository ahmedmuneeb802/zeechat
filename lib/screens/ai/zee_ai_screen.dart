import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../services/ai_service.dart';
import '../../widgets/avatars.dart';
import '../../widgets/common.dart';

/// Gradient ring used for Zee AI.
class ZeeOrb extends StatelessWidget {
  const ZeeOrb({super.key, this.size = 56});
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: SweepGradient(colors: [AppColors.primary, AppColors.secondary, AppColors.violet, AppColors.pink, AppColors.primary]),
        ),
        child: Icon(Icons.auto_awesome_rounded, color: Colors.white, size: size * .5),
      );
}

class ZeeAiScreen extends StatefulWidget {
  const ZeeAiScreen({super.key, this.prompt});

  /// Put in the box, ready to edit and send (e.g. from "Ask Zee AI").
  final String? prompt;

  @override
  State<ZeeAiScreen> createState() => _ZeeAiScreenState();
}

class _ZeeAiScreenState extends State<ZeeAiScreen> {
  late final _input = TextEditingController(text: widget.prompt ?? '');

  static const _ideas = [
    ('✍️', 'Write a polite message asking my teacher for an extension'),
    ('🌍', 'Teach me 5 useful Pashto phrases'),
    ('💡', 'Give me ideas for a group trip in Pakistan'),
    ('📚', 'Explain Flutter state management simply'),
  ];

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send([String? text]) {
    final ai = context.read<AiService>();
    final t = text ?? _input.text;
    if (ai.busy || t.trim().isEmpty) return;
    _input.clear();
    ai.ask(t);
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final ai = context.watch<AiService>();
    final items = ai.messages.reversed.toList();
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: const Row(children: [ZeeOrb(size: 38), SizedBox(width: 10), Text('Zee AI')]),
        actions: [
          if (items.isNotEmpty)
            IconButton(tooltip: 'Clear chat', onPressed: ai.busy ? null : ai.clear, icon: const Icon(Icons.delete_sweep_rounded)),
        ],
      ),
      body: AuroraBackground(
        child: Column(children: [
          Expanded(
            child: items.isEmpty
                ? ListView(padding: const EdgeInsets.all(24), children: [
                    const SizedBox(height: 30),
                    const Center(child: ZeeOrb(size: 92)),
                    const SizedBox(height: 18),
                    Text('Ask me anything, in any language',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 22),
                    for (final (i, idea) in _ideas.indexed)
                      FadeSlideIn(
                        index: i,
                        child: Pressable(
                          onTap: () => _send(idea.$2),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: p.surface,
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: p.border),
                            ),
                            child: Row(children: [
                              Text(idea.$1, style: const TextStyle(fontSize: 22)),
                              const SizedBox(width: 12),
                              Expanded(child: Text(idea.$2)),
                            ]),
                          ),
                        ),
                      ),
                  ])
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.all(14),
                    itemCount: items.length,
                    itemBuilder: (_, i) {
                      final m = items[i];
                      return Align(
                        alignment: m.mine ? Alignment.centerRight : Alignment.centerLeft,
                        child: GestureDetector(
                          onLongPress: () {
                            Clipboard.setData(ClipboardData(text: m.text));
                            showSnack(context, 'Copied');
                          },
                          child: Container(
                            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .82),
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              gradient: m.mine ? AppColors.brandGradient : null,
                              color: m.mine ? null : p.bubbleThem,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: m.text.isEmpty
                                ? const TypingDots()
                                : Text(m.text.replaceAll('**', ''),
                                    style: TextStyle(color: m.mine ? Colors.white : p.text, height: 1.4, fontSize: 15)),
                          ),
                        ),
                      );
                    },
                  ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
              child: Column(children: [
                Row(children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      minLines: 1,
                      maxLines: 5,
                      decoration: const InputDecoration(hintText: 'Ask Zee AI'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GradientButton(icon: Icons.arrow_upward_rounded, size: 50, onTap: ai.busy ? null : _send),
                ]),
                const SizedBox(height: 4),
                Text('Zee AI uses Google Gemini and can make mistakes. Don’t share private details.',
                    textAlign: TextAlign.center, style: TextStyle(color: p.textMuted, fontSize: 11)),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
