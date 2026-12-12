import 'package:koini/core/viewmodels/view_model.dart';
import 'package:koini/models/koini_data.dart';
import 'package:koini/models/mission.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/smart_plan.dart';

class HomeViewModel extends StoreViewModel {
  HomeViewModel(this._store) : super(_store);
  final KoiniStore _store;

  Dream? get activeDream => _store.activeDream;
  int get spentThisWeek =>
      _store.amountFor(EntryKind.spend, _store.currentPeriodEntries);
  int get allowance => _store.allowance;
  AllowancePeriod get allowancePeriod => _store.allowancePeriod;
  int get jajanAllocation => _store.split[Jar.jajan]!;
  int get total => _store.total;
  bool get receivedThisWeek => _store.receivedThisPeriod;
  bool get allowanceSkipped => _store.allowanceSkippedThisPeriod;
  bool get canClaimNoSpendToday => _store.canClaimNoSpendToday;
  bool get claimedNoSpendToday => _store.claimedNoSpendToday;
  bool get allMissionsCompleted => _store.allMissionsCompleted;
  bool get completedQuickQuizToday => _store.completedQuickQuizToday;
  int get quickQuizScoreToday => _store.quickQuizScoreToday;
  int get pendingLeftoverJajan => _store.pendingLeftoverJajan;
  int estimatedWeeks(Dream dream) => SmartPlan(
    target: dream.target,
    saved: savedFor(dream),
    weekly: dream.weekly,
  ).weeks;
  bool get tutorialDone => _store.tutorialDone;
  int balance(Jar jar) => _store.balance(jar);
  int savedFor(Dream dream) => _store.savedFor(dream);
  int remaining(Dream dream) => _store.remaining(dream);
  double progress(Dream dream) => _store.progress(dream);
  Mission get nextMission => _store.catalogMissions.firstWhere(
    (mission) => !_store.scores.containsKey(mission.id),
    orElse: () => _store.catalogMissions.last,
  );

  Future<bool> receiveAllowance({int? customAmount}) =>
      submit(() => _store.receiveAllowance(customAmount: customAmount));
  Future<bool> skipAllowance() => submit(_store.skipAllowanceThisPeriod);
  Future<bool> resumeAllowance() => submit(_store.resumeAllowanceThisPeriod);
  Future<bool> claimNoSpendDay() => submit(_store.claimNoSpendDay);
  Future<int> sweepLeftoverJajan() => _store.sweepLeftoverJajan();
  Future<void> keepLeftoverInJajan() => _store.keepLeftoverInJajan();
  Future<void> completeTutorial() => _store.completeTutorial();
}
