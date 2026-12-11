import '../data/eligible_questions.dart';

/// One of the eight questionnaire domains, in questionnaire order.
class QuestionnaireDomain {
  final String code;
  final String name;
  const QuestionnaireDomain(this.code, this.name);
}

/// Where the parent is in the questionnaire, one question per screen
/// (FT-024). Pure state over an [EligibleQuestionSet]: the screen draws
/// it and saves [toJson] so Close and the next launch land on the same
/// question.
///
/// Progress counts slots, so it always reads "of 40". A simpler step
/// (a Communication fallback after Not yet) is part of its slot and
/// doesn't change the count.
class QuestionnaireFlow {
  static const domains = [
    QuestionnaireDomain('fine_motor', 'Fine Motor'),
    QuestionnaireDomain('gross_motor', 'Gross Motor'),
    QuestionnaireDomain('daily_living', 'Daily Living'),
    QuestionnaireDomain('sensory', 'Sensory'),
    QuestionnaireDomain('attention_play', 'Attention & Play'),
    QuestionnaireDomain('cognitive', 'Cognitive'),
    QuestionnaireDomain('social_emotional', 'Social & Emotional'),
    QuestionnaireDomain('communication', 'Communication'),
  ];

  /// About 15 seconds a question: 40 questions is the intro's
  /// "10 to 15 minutes" at the low end.
  static const secondsPerQuestion = 15;

  final EligibleQuestionSet set;

  /// Score per question id.
  final Map<String, int> answers;

  int _slot;
  int _step;

  QuestionnaireFlow(
    this.set, {
    Map<String, int>? answers,
    int slot = 0,
    int step = 0,
  }) : answers = {...?answers},
       _slot = slot.clamp(0, set.slots.length - 1),
       _step = 0 {
    _dropUnreachableSteps();
    _step = step.clamp(0, _slotAt(_slot).steps.length - 1);
    // A saved position past an unanswered step isn't reachable: step back.
    while (_step > 0 && !_triggersFallback(_slotAt(_slot).steps[_step - 1])) {
      _step--;
    }
  }

  /// Restores a saved position. Unknown or stale data starts at the
  /// first question rather than failing.
  factory QuestionnaireFlow.fromJson(
    EligibleQuestionSet set,
    Map<String, dynamic> json,
  ) {
    if (json['bank'] != set.bankVersionId) return QuestionnaireFlow(set);
    final ids = {for (final q in set.questions) q.id};
    final saved = Map<String, dynamic>.from(json['answers'] as Map? ?? {});
    return QuestionnaireFlow(
      set,
      answers: {
        for (final e in saved.entries)
          if (ids.contains(e.key) && e.value is int) e.key: e.value as int,
      },
      slot: json['slot'] as int? ?? 0,
      step: json['step'] as int? ?? 0,
    );
  }

  /// Picks the check-in up again (FT-026). The server's [server] answers
  /// are the record. From the device copy [local] it keeps the position
  /// and any answers the server hasn't confirmed: its `pending` ones, and
  /// any it simply doesn't have yet. Those come back as [pending] to send
  /// again. Without a device copy it opens at the first unanswered
  /// question.
  static ({QuestionnaireFlow flow, Map<String, int> pending}) resume(
    EligibleQuestionSet set, {
    required Map<String, int> server,
    Map<String, dynamic>? local,
  }) {
    final ids = {for (final q in set.questions) q.id};
    Map<String, int> scores(Object? raw) => {
      for (final e in Map<String, dynamic>.from(raw as Map? ?? {}).entries)
        if (ids.contains(e.key) && e.value is int) e.key: e.value as int,
    };
    final sameBank = local != null && local['bank'] == set.bankVersionId;
    final localAnswers = sameBank ? scores(local['answers']) : <String, int>{};
    final localPending = sameBank ? scores(local['pending']) : <String, int>{};

    final answers = {
      for (final e in server.entries)
        if (ids.contains(e.key)) e.key: e.value,
    };
    final pending = <String, int>{};
    for (final e in localAnswers.entries) {
      if (localPending.containsKey(e.key) || !answers.containsKey(e.key)) {
        answers[e.key] = e.value;
        pending[e.key] = e.value;
      }
    }

    final flow = QuestionnaireFlow(
      set,
      answers: answers,
      slot: sameBank ? local['slot'] as int? ?? 0 : 0,
      step: sameBank ? local['step'] as int? ?? 0 : 0,
    );
    if (!sameBank) flow.goToSlot(flow.firstIncompleteSlot ?? flow.total - 1);
    pending.removeWhere((id, _) => !flow.answers.containsKey(id));
    return (flow: flow, pending: pending);
  }

  Map<String, dynamic> toJson() => {
    'bank': set.bankVersionId,
    'answers': answers,
    'slot': _slot,
    'step': _step,
  };

  QuestionSlot _slotAt(int i) => set.slots[i];

  BankQuestion get question => _slotAt(_slot).steps[_step];
  int? get selected => answers[question.id];

  /// 1-based, out of [total].
  int get questionNumber => _slot + 1;
  int get total => set.slots.length;

  /// True on a simpler Communication step.
  bool get isSimplerStep => _step > 0;

  /// The step before this one in the same slot, when this is a simpler step.
  BankQuestion? get earlierStep =>
      isSimplerStep ? _slotAt(_slot).steps[_step - 1] : null;

  /// Every step already answered on the way to this simpler step, oldest
  /// first. Empty on a slot's first question.
  List<BankQuestion> get earlierSteps =>
      _slotAt(_slot).steps.take(_step).toList();

  /// Next leaves the domain before Communication: time for the alert that
  /// explains simpler steps (FT-027).
  bool get nextEntersCommunication =>
      isLastInDomain &&
      _slot < total - 1 &&
      question.domainCode != 'communication' &&
      _slotAt(_slot + 1).domainCode == 'communication';

  int get domainIndex => _domainIndexOf(question.domainCode);
  QuestionnaireDomain get domain => domains[domainIndex];

  int get answeredCount =>
      List.generate(total, (i) => i).where(_slotComplete).length;

  int get minutesLeft {
    final left = total - answeredCount;
    if (left == 0) return 0;
    return ((left * secondsPerQuestion) / 60).ceil();
  }

  /// Questions done and asked per domain, e.g. "5 of 5" (FT-028). Simpler
  /// Communication steps the parent reached count as questions too, so
  /// five slots with two simpler steps read "7 of 7".
  List<({int done, int total})> get domainCounts {
    final done = List.filled(domains.length, 0);
    final all = List.filled(domains.length, 0);
    for (var i = 0; i < total; i++) {
      final d = _domainIndexOf(_slotAt(i).domainCode);
      final steps = _slotAt(i).steps.take(_lastReachedStep(i) + 1);
      for (final q in steps) {
        all[d]++;
        if (answers.containsKey(q.id)) done[d]++;
      }
    }
    return [
      for (var d = 0; d < domains.length; d++) (done: done[d], total: all[d]),
    ];
  }

  /// Every question asked so far, simpler steps included: the summary's
  /// "You answered all N questions".
  int get questionsAsked => domainCounts.fold(0, (n, c) => n + c.total);

  /// Share of each domain's slots that are done, for the 8-segment bar.
  List<double> get domainProgress {
    final done = List.filled(domains.length, 0);
    final all = List.filled(domains.length, 0);
    for (var i = 0; i < total; i++) {
      final d = _domainIndexOf(_slotAt(i).domainCode);
      all[d]++;
      if (_slotComplete(i)) done[d]++;
    }
    return [
      for (var d = 0; d < domains.length; d++)
        all[d] == 0 ? 0 : done[d] / all[d],
    ];
  }

  /// First slot of domain [index], or null when it has no questions.
  int? firstSlotOfDomain(int index) {
    for (var i = 0; i < total; i++) {
      if (_domainIndexOf(_slotAt(i).domainCode) == index) return i;
    }
    return null;
  }

  bool get canGoBack => _slot > 0 || _step > 0;
  bool get canGoNext => selected != null;

  /// Next leads to a simpler step rather than the next question.
  bool get nextIsSimplerStep => selected != null && _triggersFallback(question);

  bool get isLastQuestion => _slot == total - 1 && !nextIsSimplerStep;

  /// Next moves into a different domain (or finishes).
  bool get isLastInDomain =>
      !nextIsSimplerStep &&
      (_slot == total - 1 ||
          _slotAt(_slot + 1).domainCode != question.domainCode);

  /// Every question answered: the check-in can be finished.
  bool get isComplete => List.generate(total, (i) => i).every(_slotComplete);

  /// First slot that still needs an answer, or null when complete.
  int? get firstIncompleteSlot {
    for (var i = 0; i < total; i++) {
      if (!_slotComplete(i)) return i;
    }
    return null;
  }

  void answer(int score) {
    final steps = _slotAt(_slot).steps;
    answers[question.id] = score;
    // A different answer can make deeper simpler steps unreachable.
    if (!_triggersFallback(question)) {
      for (final s in steps.skip(_step + 1)) {
        answers.remove(s.id);
      }
    }
  }

  /// Moves on. Returns false (and stays put) when nothing is selected or
  /// this is the last question.
  bool next() {
    if (!canGoNext) return false;
    if (nextIsSimplerStep) {
      _step++;
      return true;
    }
    if (_slot == total - 1) return false;
    _slot++;
    _step = 0;
    return true;
  }

  /// Moves back one screen, keeping every answer. False at the first
  /// question.
  bool back() {
    if (_step > 0) {
      _step--;
      return true;
    }
    if (_slot == 0) return false;
    _slot--;
    _step = _lastReachedStep(_slot);
    return true;
  }

  /// Jumps to [slot]'s furthest reached step, e.g. to the first
  /// unanswered question. [firstStep] opens its first question instead,
  /// for review.
  void goToSlot(int slot, {bool firstStep = false}) {
    _slot = slot.clamp(0, total - 1);
    _step = firstStep ? 0 : _lastReachedStep(_slot);
  }

  /// A simpler step only counts when the step before it was answered with
  /// its trigger score; anything past that is dropped.
  void _dropUnreachableSteps() {
    for (final slot in set.slots) {
      for (var i = 1; i < slot.steps.length; i++) {
        if (!_triggersFallback(slot.steps[i - 1])) {
          for (final s in slot.steps.skip(i)) {
            answers.remove(s.id);
          }
          break;
        }
      }
    }
  }

  bool _triggersFallback(BankQuestion q) {
    final trigger = q.fallbackTriggerScore;
    return q.fallbackQuestionId != null &&
        trigger != null &&
        answers[q.id] == trigger;
  }

  int _lastReachedStep(int slot) {
    final steps = _slotAt(slot).steps;
    var i = 0;
    while (i < steps.length - 1 && _triggersFallback(steps[i])) {
      i++;
    }
    return i;
  }

  bool _slotComplete(int slot) {
    final step = _slotAt(slot).steps[_lastReachedStep(slot)];
    return answers.containsKey(step.id) && !_triggersFallback(step);
  }

  static int _domainIndexOf(String code) {
    final i = domains.indexWhere((d) => d.code == code);
    return i < 0 ? domains.length - 1 : i;
  }
}
