import 'package:koini/core/viewmodels/view_model.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/smart_plan.dart';

class DreamsViewModel extends StoreViewModel {
  DreamsViewModel(this._store) : super(_store);
  final KoiniStore _store;

  Iterable<Dream> get dreams => _store.dreams;
  Iterable<Dream> get activeDreams =>
      dreams.where((dream) => remaining(dream) > 0);
  Dream? get featured => _store.activeDream;
  Dream? find(String id) => dreams.where((dream) => dream.id == id).firstOrNull;
  int savedFor(Dream dream) => _store.savedFor(dream);
  int remaining(Dream dream) => _store.remaining(dream);
  double progress(Dream dream) => _store.progress(dream);
  bool isPurchased(Dream dream) => _store.isPurchased(dream);
  int get availableSavings => _store.availableSavings;
  Future<bool> allocateAvailable(Dream dream) =>
      submit(() => _store.allocateAvailableSavingsToDream(dream));
  Future<bool> updateDream(
    Dream dream, {
    required String name,
    required int target,
  }) => submit(() => _store.updateDream(dream, name: name, target: target));
  Future<bool> deleteDream(Dream dream) =>
      submit(() => _store.deleteDream(dream));
  Future<bool> setPrimaryDream(Dream dream) =>
      submit(() => _store.setPrimaryDream(dream));
  Future<bool> purchaseDream(Dream dream) =>
      submit(() => _store.purchaseDream(dream));
  SmartPlan simulation(Dream dream) => SmartPlan(
    target: dream.target,
    saved: savedFor(dream),
    weekly: dream.weekly,
  );
}
