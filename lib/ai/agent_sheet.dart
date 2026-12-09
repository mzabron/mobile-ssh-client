import 'package:flutter/material.dart';

import '../app_state.dart';
import '../theme.dart';
import '../ui.dart';
import 'agent.dart';
import 'markdown_text.dart';
import 'command_policy.dart';
import 'speech_input.dart';

Future<void> showAgentSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.bg,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      side: BorderSide(color: AppColors.border),
    ),
    builder: (_) => const FractionallySizedBox(
      heightFactor: 0.88,
      child: AgentPanel(),
    ),
  );
}

Color commandClassColor(CommandClass c) => switch (c) {
      CommandClass.read => AppColors.textSecondary,
      CommandClass.write => AppColors.warn,
      CommandClass.execute => AppColors.crit,
    };

class AgentButton extends StatelessWidget {
  const AgentButton({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final agent = AppScope.maybeOf(context)?.agent;
    if (agent == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: agent,
      builder: (context, _) {
        final icon = Badge(
          isLabelVisible: agent.awaitingApproval,
          smallSize: 8,
          backgroundColor: AppColors.warn,
          child: Icon(Icons.auto_awesome,
              size: compact ? 20 : 18,
              color: compact ? AppColors.textSecondary : AppColors.textPrimary),
        );
        void open() => showAgentSheet(context);
        if (compact) {
          return IconButton(tooltip: 'AI agent', onPressed: open, icon: icon);
        }
        return BoxIconButton(icon: icon, tooltip: 'AI agent', onPressed: open);
      },
    );
  }
}

class AgentPanel extends StatefulWidget {
  const AgentPanel({super.key});

  @override
  State<AgentPanel> createState() => _AgentPanelState();
}

class _AgentPanelState extends State<AgentPanel> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  AiAgent? _agent;
  int _seenEntries = 0;

  static const _examples = [
    'Which server uses the most memory?',
    'Show the resources of my server',
    'Create a folder named backup in the home directory',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final agent = AppScope.of(context).agent;
    if (agent != _agent) {
      _agent?.removeListener(_onAgent);
      _agent = agent..addListener(_onAgent);
      _seenEntries = agent.entries.length;
      _scrollToEnd();
    }
  }

  @override
  void dispose() {
    _agent?.removeListener(_onAgent);
    SpeechInput.instance.stop();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onAgent() {
    if (_agent!.entries.length != _seenEntries) {
      _seenEntries = _agent!.entries.length;
      _scrollToEnd();
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(_scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
    });
  }

  void _send([String? text]) {
    final prompt = (text ?? _input.text).trim();
    if (prompt.isEmpty) return;
    SpeechInput.instance.stop();
    _input.clear();
    _agent!.send(prompt);
  }

  Future<void> _toggleMic() async {
    final speech = SpeechInput.instance;
    if (speech.listening.value) {
      await speech.stop();
      return;
    }
    final started = await speech.start((words, isFinal) {
      _input.value = TextEditingValue(
        text: words,
        selection: TextSelection.collapsed(offset: words.length),
      );
    });
    if (!started && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(speech.lastError == null
            ? 'Speech recognition is not available on this device.'
            : 'Speech recognition failed: ${speech.lastError}'),
      ));
    }
  }

  void _openSettings() {
    final state = AppScope.read(context);
    state.navigatorKey.currentState?.popUntil((r) => r.isFirst);
    state.homePage.value = HomePage.settings;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final agent = state.agent;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ListenableBuilder(
        listenable: Listenable.merge([agent, state.ai]),
        builder: (context, _) => Column(
          children: [
            _header(agent, state),
            const Divider(),
            Expanded(
              child: !state.ai.isConfigured
                  ? _noKey()
                  : agent.entries.isEmpty
                      ? _examplesView()
                      : ListView.builder(
                          controller: _scroll,
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                          itemCount: agent.entries.length +
                              (agent.busy && !agent.awaitingApproval ? 1 : 0),
                          itemBuilder: (context, i) => i < agent.entries.length
                              ? _EntryView(
                                  entry: agent.entries[i], agent: agent)
                              : const _Thinking(),
                        ),
            ),
            _inputBar(agent, state.ai.isConfigured),
          ],
        ),
      ),
    );
  }

  Widget _header(AiAgent agent, AppState state) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 8, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('AI agent', style: AppText.barTitle),
                  const SizedBox(height: 2),
                  Text(
                    state.ai.model.isEmpty
                        ? state.ai.provider.label
                        : '${state.ai.provider.label} · ${state.ai.model}',
                    style: AppText.mono11,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'New conversation',
              onPressed: agent.entries.isEmpty ? null : agent.clear,
              icon: const Icon(Icons.refresh, size: 20),
              color: AppColors.textSecondary,
            ),
            IconButton(
              tooltip: 'Close',
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.close, size: 20),
              color: AppColors.textSecondary,
            ),
          ],
        ),
      );

  Widget _noKey() => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Connect the agent', style: AppText.bodyMedium),
              const SizedBox(height: 4),
              const Text(
                'Choose an AI provider in Settings and add its API key and '
                'model to control your servers with text or voice.',
                style: AppText.caption,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: 200,
                child: PrimaryButton(
                    label: 'Open settings', onPressed: _openSettings),
              ),
            ],
          ),
        ),
      );

  Widget _examplesView() => ListView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        children: [
          const Text(
            'Ask in your own words, by typing or with the microphone. '
            'Commands follow the AI restrictions from Settings.',
            style: AppText.caption,
          ),
          const SizedBox(height: 16),
          const SectionLabel('Try'),
          const SizedBox(height: 8),
          for (final example in _examples)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => _send(example),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 12),
                    child: Text(example, style: AppText.body),
                  ),
                ),
              ),
            ),
        ],
      );

  Widget _inputBar(AiAgent agent, bool enabled) => Container(
        decoration: topBorder,
        padding: EdgeInsets.fromLTRB(
            12, 10, 8, 10 + MediaQuery.paddingOf(context).bottom),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: _input,
                enabled: enabled,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => _send(),
                style: AppText.body,
                decoration: const InputDecoration(hintText: 'Ask the agent…'),
              ),
            ),
            const SizedBox(width: 4),
            ValueListenableBuilder(
              valueListenable: SpeechInput.instance.listening,
              builder: (context, listening, _) => IconButton(
                tooltip: listening ? 'Stop listening' : 'Speak',
                onPressed: enabled ? _toggleMic : null,
                style: IconButton.styleFrom(
                  backgroundColor:
                      listening ? AppColors.crit : Colors.transparent,
                ),
                icon: Icon(listening ? Icons.mic : Icons.mic_none,
                    color: listening
                        ? AppColors.textPrimary
                        : AppColors.textSecondary),
              ),
            ),
            agent.busy
                ? IconButton(
                    tooltip: 'Stop',
                    onPressed: agent.stop,
                    icon: const Icon(Icons.stop_circle_outlined,
                        color: AppColors.textPrimary),
                  )
                : IconButton(
                    tooltip: 'Send',
                    onPressed: enabled ? _send : null,
                    icon: const Icon(Icons.arrow_upward),
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.textPrimary,
                      foregroundColor: AppColors.bg,
                      disabledBackgroundColor: AppColors.surfaceRaised,
                    ),
                  ),
          ],
        ),
      );
}

class _Thinking extends StatelessWidget {
  const _Thinking();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
          SizedBox(width: 10),
          Text('Thinking…', style: AppText.caption),
        ],
      ),
    );
  }
}

class _EntryView extends StatelessWidget {
  const _EntryView({required this.entry, required this.agent});

  final AgentEntry entry;
  final AiAgent agent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: switch (entry.kind) {
        EntryKind.user => Align(
            alignment: Alignment.centerRight,
            child: Container(
              constraints: const BoxConstraints(maxWidth: 300),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppColors.surfaceRaised,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(entry.text, style: AppText.body),
            ),
          ),
        EntryKind.answer => MarkdownText(entry.text),
        EntryKind.error => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child:
                    Icon(Icons.error_outline, size: 16, color: AppColors.crit),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(entry.text,
                    style: AppText.caption.copyWith(color: AppColors.crit)),
              ),
            ],
          ),
        EntryKind.step => _StepView(entry: entry, agent: agent),
      },
    );
  }
}

class _StepView extends StatelessWidget {
  const _StepView({required this.entry, required this.agent});

  final AgentEntry entry;
  final AiAgent agent;

  @override
  Widget build(BuildContext context) {
    final cls = entry.commandClass;
    final status = switch (entry.state) {
      AgentStepState.running => const SizedBox(
          width: 10,
          height: 10,
          child: CircularProgressIndicator(strokeWidth: 1.5),
        ),
      AgentStepState.waiting => const StatusDot(AppColors.warn),
      AgentStepState.done => const StatusDot(AppColors.ok),
      AgentStepState.failed => const StatusDot(AppColors.crit),
      AgentStepState.blocked => const StatusDot(AppColors.idle),
    };
    final title =
        entry.server == null ? entry.text : '${entry.text} · ${entry.server}';

    if (entry.command == null) {
      return Row(
        children: [
          SizedBox(width: 12, child: Center(child: status)),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: AppText.caption)),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: entry.awaitingApproval
            ? Border.all(color: AppColors.warn.withValues(alpha: 0.6))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(width: 12, child: Center(child: status)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.awaitingApproval
                      ? 'Agent wants to run on ${entry.server}'
                      : title,
                  style: AppText.caption,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (cls != null)
                Pill('${cls.letter} · ${cls.label}',
                    color: commandClassColor(cls)),
            ],
          ),
          const SizedBox(height: 8),
          SelectableText(
            entry.command!,
            style: AppText.mono13,
          ),
          if (entry.reason != null && entry.reason!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(entry.reason!, style: AppText.caption),
          ],
          if (entry.output != null && entry.output!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.bg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                entry.output!,
                style: AppText.mono11.copyWith(height: 1.4),
                maxLines: 12,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
          if (entry.awaitingApproval) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => agent.decide(entry, false),
                  child: const Text('Reject'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => agent.decide(entry, true),
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.textPrimary,
                    foregroundColor: AppColors.bg,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Run'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
