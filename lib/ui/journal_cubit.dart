import 'package:flutter_bloc/flutter_bloc.dart';
import '../domain/journal.dart';

typedef JournalState = ({
  List<Entry> entries,
  bool online,
  bool busy,
  String? error,
});

class JournalCubit extends Cubit<JournalState> {
  JournalCubit(this.repo)
    : super((entries: const [], online: false, busy: false, error: null));
  final Journal repo;

  Future<void> _run(Future<void> Function() action, {bool? online}) async {
    if (state.busy) return;
    final connected = online ?? state.online;
    emit((entries: state.entries, online: connected, busy: true, error: null));
    var rows = state.entries;
    String? error;
    try {
      await action();
      if (connected) await repo.sync();
      rows = await repo.read();
    } catch (_) {
      error = 'Не удалось завершить операцию. Проверьте записи и повторите.';
      try {
        rows = await repo.read();
      } catch (_) {
        /* Keep last visible snapshot. */
      }
    }
    if (!isClosed) {
      emit((entries: rows, online: connected, busy: false, error: error));
    }
  }

  Future<void> refresh() => _run(() async {});
  Future<void> connect(bool on) => _run(() async {}, online: on);
  Future<void> edit(int id, String text) => _run(() => repo.edit(id, text));
  Future<void> simulate(int id) => _run(() => repo.simulateEdit(id));
  Future<void> resolve(Entry n, bool local) async {
    if (!state.online || n.incomingVersion == null) return;
    await _run(() => repo.resolve(n.id, n.incomingVersion!, useLocal: local));
  }
}
