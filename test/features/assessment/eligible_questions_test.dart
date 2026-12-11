// FT-022: versioned question bank and eligible questions.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:upprism/features/assessment/data/eligible_questions.dart';
import 'package:upprism/features/assessment/data/question_bank.dart';

const _options = [
  {'score': 0, 'label': 'Not yet'},
  {'score': 1, 'label': 'Sometimes'},
  {'score': 2, 'label': 'Consistently'},
];

Map<String, dynamic> _row(
  String key, {
  required String domain,
  required int position,
  required String slot,
  int level = 0,
  int order = 1,
  String? fallback,
  String version = 'v1',
}) => {
  'question_bank_version_id': version,
  'age_months': 30,
  'question_id': 'id-$key',
  'question_key': key,
  'domain_code': domain,
  'domain_position': position,
  'slot_key': slot,
  'fallback_level': level,
  'sort_order': order,
  'prompt': 'Prompt $key',
  'fallback_question_id': fallback == null ? null : 'id-$fallback',
  'fallback_trigger_score': fallback == null ? null : 0,
  'answer_options': _options,
};

void main() {
  group('EligibleQuestionSet', () {
    test('orders by domain, slot and level whatever order rows arrive', () {
      final set = EligibleQuestionSet.fromRows([
        _row(
          'c1b',
          domain: 'communication',
          position: 8,
          slot: 'c.1',
          level: 1,
        ),
        _row('fm2', domain: 'fine_motor', position: 1, slot: 'fm.2', order: 2),
        _row(
          'c1a',
          domain: 'communication',
          position: 8,
          slot: 'c.1',
          fallback: 'c1b',
        ),
        _row('fm1', domain: 'fine_motor', position: 1, slot: 'fm.1'),
        _row('gm1', domain: 'gross_motor', position: 2, slot: 'gm.1'),
      ]);

      expect(set.questions.map((q) => q.key), [
        'fm1',
        'fm2',
        'gm1',
        'c1a',
        'c1b',
      ]);
      expect(set.slots.map((s) => s.key), ['fm.1', 'fm.2', 'gm.1', 'c.1']);
      expect(set.slots.last.steps.map((q) => q.key), ['c1a', 'c1b']);
      expect(set.bankVersionId, 'v1');
      expect(set.ageMonths, 30);
      expect(set.answerOptions, const [
        AnswerOption(0, 'Not yet'),
        AnswerOption(1, 'Sometimes'),
        AnswerOption(2, 'Consistently'),
      ]);
    });

    test('rejects an empty set', () {
      expect(() => EligibleQuestionSet.fromRows([]), throwsFormatException);
    });

    test('rejects questions from two versions', () {
      expect(
        () => EligibleQuestionSet.fromRows([
          _row('a', domain: 'fine_motor', position: 1, slot: 'a'),
          _row(
            'b',
            domain: 'fine_motor',
            position: 1,
            slot: 'b',
            version: 'v2',
          ),
        ]),
        throwsFormatException,
      );
    });

    test('rejects a fallback to a missing question', () {
      expect(
        () => EligibleQuestionSet.fromRows([
          _row(
            'a',
            domain: 'communication',
            position: 8,
            slot: 's',
            fallback: 'gone',
          ),
        ]),
        throwsFormatException,
      );
    });

    test('rejects a fallback into another slot', () {
      expect(
        () => EligibleQuestionSet.fromRows([
          _row(
            'a',
            domain: 'communication',
            position: 8,
            slot: 's1',
            fallback: 'b',
          ),
          _row('b', domain: 'communication', position: 8, slot: 's2', level: 1),
        ]),
        throwsFormatException,
      );
    });

    test('rejects a loop', () {
      expect(
        () => EligibleQuestionSet.fromRows([
          _row(
            'a',
            domain: 'communication',
            position: 8,
            slot: 's',
            fallback: 'b',
          ),
          _row(
            'b',
            domain: 'communication',
            position: 8,
            slot: 's',
            level: 1,
            fallback: 'a',
          ),
        ]),
        throwsFormatException,
      );
    });

    test('rejects a fallback step with no primary', () {
      expect(
        () => EligibleQuestionSet.fromRows([
          _row('a', domain: 'communication', position: 8, slot: 's'),
          _row('b', domain: 'communication', position: 8, slot: 's', level: 1),
        ]),
        throwsFormatException,
      );
    });
  });

  group('bank v1 seed', () {
    final sql = File('supabase/migrations/20261210000000_question_bank_v1.sql')
        .readAsStringSync();
    String quoted(String s) => "'${s.replaceAll("'", "''")}'";

    test('has every on-device question, prompt and fallback', () {
      for (final ag in ['1-2', '2-3', '3-4', '4-5']) {
        for (final domain in QuestionBank.domainOrder) {
          if (domain == 'Communication') continue;
          final qs = QuestionBank.regularQuestions(ag, domain);
          expect(qs, hasLength(5), reason: '$ag $domain');
          for (final q in qs) {
            expect(sql, contains('(${quoted(q.id)}, '), reason: q.id);
            expect(sql, contains(quoted(q.questionText)), reason: q.id);
          }
        }
        final slots = QuestionBank.initialCommSlots(ag);
        expect(slots, hasLength(5));
        for (final slot in slots) {
          for (var i = 0; i < slot.chain.length; i++) {
            final node = slot.chain[i];
            expect(sql, contains(quoted(node.text)), reason: node.id);
            if (i + 1 < slot.chain.length) {
              final next = slot.chain[i + 1].id;
              expect(
                sql,
                contains('(${quoted(node.id)}, ${quoted(next)})'),
                reason: 'fallback ${node.id}',
              );
            }
          }
        }
      }
    });

    test('every age band has 40 primary questions', () {
      for (final band in ['12, 23', '24, 35', '36, 47', '48, 71']) {
        final primaries = RegExp(", $band, '[a-z_]+\\.\\d+\\.\\d', 0, ")
            .allMatches(sql)
            .length;
        expect(primaries, 40, reason: band);
      }
    });
  });
  group('bank v2 wording', () {
    final v1 = File('supabase/migrations/20261210000000_question_bank_v1.sql')
        .readAsStringSync();
    final v2 = File(
      'supabase/migrations/20261212000000_question_bank_v2_wording.sql',
    ).readAsStringSync();
    final v1Keys = RegExp(
      r"^    \('([a-z0-9_]+)', '[a-z_]+', ",
      multiLine: true,
    ).allMatches(v1).map((m) => m[1]!).toSet();
    final v2Rows = RegExp(
      r"^    \('([a-z0-9_]+)', '((?:[^']|'')*)', '((?:[^']|'')*)'\)",
      multiLine: true,
    ).allMatches(v2).toList();

    test('rewords every v1 question once', () {
      expect(v1Keys, hasLength(172));
      final keys = v2Rows.map((m) => m[1]!).toList();
      expect(keys.toSet(), v1Keys);
      expect(keys, hasLength(v1Keys.length));
    });

    test('each is a question to the parent with an example', () {
      final token = RegExp(r'\{(\w+)\}');
      for (final m in v2Rows) {
        final prompt = m[2]!;
        final helper = m[3]!;
        expect(
          prompt,
          matches(RegExp(r'^(Does|Is) \{name\} .+\?$')),
          reason: m[1],
        );
        expect(helper, isNotEmpty, reason: m[1]);
        for (final t in token.allMatches('$prompt $helper')) {
          expect(['name', 'their', 'them'], contains(t[1]), reason: m[1]);
        }
      }
    });
  });

  test('fills name and pronouns', () {
    expect(
      fillQuestionText(
        'Does {name} pull off {their} socks? Help {them} start.',
        name: 'Maya',
        their: 'her',
        them: 'her',
      ),
      'Does Maya pull off her socks? Help her start.',
    );
    expect(
      fillQuestionText('{name}', name: '{their}', their: 'x', them: 'y'),
      '{their}',
    );
  });

  test('reads the helper note', () {
    final row = _row('a', domain: 'fine_motor', position: 1, slot: 's')
      ..['helper_text'] = 'Like a raisin.';
    expect(BankQuestion.fromRow(row).helperText, 'Like a raisin.');
    expect(
      BankQuestion.fromRow(
        _row('b', domain: 'fine_motor', position: 1, slot: 's'),
      ).helperText,
      isNull,
    );
  });
}
