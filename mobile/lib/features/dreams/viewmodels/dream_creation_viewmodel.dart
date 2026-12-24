import 'package:koini/core/utils/rupiah_input.dart';
import 'package:koini/core/viewmodels/view_model.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/smart_plan.dart';

class DreamCreationViewModel extends ViewModel {
  DreamCreationViewModel(this._store);

  final KoiniStore _store;
  String _name = '';
  int _target = 0;
  int _image = kOtherDreamImage;

  String get dreamName => _name.trim();
  int get image => _image;
  int get weekly => _store.weeklySavings;
  SmartPlan? get plan => _target > 0 && weekly > 0
      ? SmartPlan(target: _target, saved: 0, weekly: weekly)
      : null;

  void changeName(String value) => _name = value;
  void changeTarget(String value) {
    _target = parseRupiahInput(value);
    changed();
  }

  void selectImage(int value) {
    _image = value;
    changed();
  }

  // Only the hidden smart plan still reads the stored weekly amount.
  Future<bool> save() => submit(
    () => _store.addDream(
      dreamName,
      _image,
      _target,
      weekly > 0 ? weekly : 10000,
    ),
  );
}
