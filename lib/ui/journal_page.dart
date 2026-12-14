import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/journal.dart';
import 'journal_cubit.dart';

class JournalPage extends StatelessWidget {
  const JournalPage({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<JournalCubit>().state;
    final actions = context.read<JournalCubit>();
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 700),
            child: ListView(
              padding: const EdgeInsets.all(18),
              children: [
                const SizedBox(height: 12),
                const Text(
                  'Полевой журнал',
                  style: TextStyle(
                    fontSize: 29,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -1,
                  ),
                ),
                const SizedBox(height: 14),
                Material(
                  color: const Color(0xff123e35),
                  borderRadius: BorderRadius.circular(20),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                s.online ? 'На связи' : 'Без связи',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            Switch(
                              value: s.online,
                              activeThumbColor: const Color(0xffccfb94),
                              onChanged: s.busy ? null : actions.connect,
                            ),
                          ],
                        ),
                        Text(
                          'В очереди: ${s.entries.where((e) => e.pending).length}',
                          style: const TextStyle(
                            color: Color(0xffd0edab),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          s.online
                              ? 'Изменения синхронизируются автоматически.'
                              : 'Измените запись и нажмите «Второе устройство» у той же точки. Включите связь для сравнения версий.',
                          style: const TextStyle(color: Colors.white),
                        ),
                      ],
                    ),
                  ),
                ),
                if (s.busy) const LinearProgressIndicator(),
                if (s.error != null)
                  ListTile(
                    title: Text(s.error!),
                    trailing: IconButton(
                      onPressed: actions.refresh,
                      icon: const Icon(Icons.refresh),
                      tooltip: 'Повторить',
                    ),
                  ),
                const SizedBox(height: 12),
                for (final e in s.entries) _Station(e, s.online, s.busy),
                const Padding(
                  padding: EdgeInsets.all(8),
                  child: Text(
                    'Демо · Связь и второе устройство моделируются локально.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Station extends StatelessWidget {
  const _Station(this.e, this.online, this.busy);
  final Entry e;
  final bool online, busy;
  Future<void> edit(BuildContext context) async {
    final cubit = context.read<JournalCubit>();
    String draft = e.body;
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(e.title),
        content: TextFormField(
          initialValue: draft,
          autofocus: true,
          maxLength: 240,
          maxLines: 3,
          onChanged: (s) => draft = s,
          decoration: const InputDecoration(labelText: 'Наблюдение'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          FilledButton(
            onPressed: () {
              if (draft.trim().isNotEmpty) Navigator.pop(ctx, draft.trim());
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    if (value != null && !cubit.isClosed) await cubit.edit(e.id, value);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<JournalCubit>();
    final conflict = online && e.pending && e.incoming != null;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    e.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Icon(
                  e.pending ? Icons.schedule : Icons.check_circle_outline,
                  color: Theme.of(context).colorScheme.primary,
                ),
              ],
            ),
            Text(
              'Версия ${e.version} · ${e.pending ? 'В очереди' : 'Сохранено'}',
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 10),
            Text(e.body),
            if (conflict) ...[
              const Divider(),
              const Text(
                'Конфликт версий',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xff9a4515),
                ),
              ),
              Text('На втором устройстве · v${e.incomingVersion}'),
              Text(e.incoming!),
              Wrap(
                children: [
                  FilledButton(
                    onPressed: busy ? null : () => cubit.resolve(e, true),
                    child: const Text('Оставить мою'),
                  ),
                  TextButton(
                    onPressed: busy ? null : () => cubit.resolve(e, false),
                    child: const Text('Принять другую'),
                  ),
                ],
              ),
            ] else ...[
              if (!online && e.incoming != null)
                const Text(
                  'Демо · вторая копия изменена',
                  style: TextStyle(color: Color(0xff9a4515)),
                ),
              Wrap(
                children: [
                  TextButton(
                    onPressed: busy ? null : () => edit(context),
                    child: const Text('Изменить'),
                  ),
                  if (!online)
                    TextButton.icon(
                      onPressed: busy ? null : () => cubit.simulate(e.id),
                      icon: const Icon(Icons.devices_other, size: 18),
                      label: const Text('Второе устройство'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
