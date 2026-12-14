typedef Entry = ({
  int id,
  String title,
  String body,
  int version,
  bool pending,
  String? incoming,
  int? incomingVersion,
});

abstract interface class Journal {
  Future<List<Entry>> read();
  Future<void> edit(int id, String body);
  Future<void> simulateEdit(int id);
  Future<void> sync();
  Future<void> resolve(int id, int expectedVersion, {required bool useLocal});
}
