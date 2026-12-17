// Unit tests for pure logic that does not need the network.
import 'package:flutter_test/flutter_test.dart';
import 'package:gss_counselling/config.dart';
import 'package:gss_counselling/models.dart';
import 'package:gss_counselling/services/api.dart';
import 'package:gss_counselling/services/recommender.dart';
import 'package:gss_counselling/widgets/common.dart';

void main() {
  group('UT01 login identity', () {
    test('admission number is normalised into the login email', () {
      expect(AuthService.studentEmail(' GSSUS/2024/015 '), 'gssus-2024-015@${AppConfig.studentEmailDomain}');
      expect(AuthService.studentEmail('demo/001'), AuthService.studentEmail('DEMO/001'));
    });
  });

  group('UT02 topics and streams', () {
    test('unknown keys fall back safely', () {
      expect(topicFor('nope').key, 'other');
      expect(topicFor('career').label, 'Career');
      expect(streamFor('science').label, 'Science');
      expect(streamFor(null).key, 'undecided');
    });
  });

  group('UT03 career model', () {
    test('fromMap and toRow round-trip', () {
      final c = Career.fromMap({
        'id': 7,
        'title': 'Nursing',
        'stream': 'science',
        'summary': 'Nurses care for patients.',
        'ssce_subjects': ['English Language', 'Biology'],
        'skills': ['Compassion'],
        'is_published': true,
      });
      expect(c.id, 7);
      expect(c.ssceSubjects, ['English Language', 'Biology']);
      final row = c.toRow();
      expect(row['title'], 'Nursing');
      expect(row.containsKey('id'), isFalse);
    });
  });

  group('UT04 unread logic', () {
    Map<String, dynamic> base(String sender, String? readAt) => {
          'id': 'x',
          'topic': 'career',
          'subject': 'Test',
          'is_anonymous': false,
          'is_urgent': false,
          'status': 'in_progress',
          'last_message_at': '2026-11-19T10:00:00Z',
          'last_sender_role': sender,
          'student_last_read_at': readAt,
        };
    test('a counsellor reply the student has not read is unread', () {
      expect(CaseItem.fromMap(base('staff', null)).unread, isTrue);
      expect(CaseItem.fromMap(base('staff', '2026-11-19T09:00:00Z')).unread, isTrue);
    });
    test('read replies and the student\'s own messages are not unread', () {
      expect(CaseItem.fromMap(base('staff', '2026-11-19T11:00:00Z')).unread, isFalse);
      expect(CaseItem.fromMap(base('student', null)).unread, isFalse);
    });
  });

  group('UT05 messages and appointments', () {
    test('message parsing keeps sender role and hides student identity', () {
      final m = Message.fromMap({
        'id': 3,
        'case_id': 'c',
        'sender_role': 'student',
        'staff_id': null,
        'staff_name': null,
        'body': 'Hello',
        'created_at': '2026-11-19T10:00:00Z',
      });
      expect(m.senderRole, 'student');
      expect(m.staffId, isNull);
    });
    test('appointment in the future is upcoming', () {
      final a = Appointment.fromMap({
        'id': 'a',
        'student_id': 's',
        'slot_start': DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String(),
        'status': 'requested',
        'student': {'full_name': 'Demo', 'class_name': 'SS1'},
      });
      expect(a.isUpcoming, isTrue);
      expect(a.studentName, 'Demo');
    });
  });

  group('UT06 time labels', () {
    test('very recent times show "now"', () {
      expect(timeAgo(DateTime.now()), 'now');
    });
  });

  // ---------------- Career recommendation (lib/services/recommender.dart) ----------------
  Career career(String title, String stream, List<String> codes, List<String> subjects, List<String> tags) =>
      Career(
          id: title.length,
          title: title,
          stream: stream,
          summary: 'Test career $title',
          interestCodes: codes,
          ssceSubjects: subjects,
          skillTags: tags);

  /// All 24 answers set to [base], with the four statements of [codes] set to [v].
  List<int> answersFor(Map<String, int> byCode, {int base = 0}) =>
      [for (final q in interestQuestions) byCode[q.code] ?? base];

  group('UT07 interest scoring', () {
    test('24 statements, four for each of the six areas', () {
      expect(interestQuestions.length, 24);
      for (final a in interestAreas) {
        expect(interestQuestions.where((q) => q.code == a.code).length, 4, reason: a.code);
      }
    });
    test('scores are answers divided by the maximum, per area', () {
      final s = Recommender.interestScores(answersFor({'I': 2, 'S': 1}));
      expect(s['I'], 1.0);
      expect(s['S'], 0.5);
      expect(s['R'], 0.0);
      expect(Recommender.topAreas(s).take(2), ['I', 'S']);
    });
    test('wrong number of answers or invalid values are rejected', () {
      expect(() => Recommender.interestScores([1, 2]), throwsArgumentError);
      expect(() => Recommender.interestScores(List.filled(24, 3)), throwsArgumentError);
    });
    test('interest fit weights the first code two-thirds', () {
      final s = {'I': 0.9, 'S': 0.3, 'R': 0.0, 'A': 0.0, 'E': 0.0, 'C': 0.0};
      expect(Recommender.interestFit(s, ['I', 'S']), closeTo(0.7, 1e-9));
      expect(Recommender.interestFit(s, ['S', 'I']), closeTo(0.5, 1e-9));
      expect(Recommender.interestFit(s, []), 0.5);
    });
  });

  group('UT08 grades and academic fit', () {
    test('grade points and credits follow the WAEC scale', () {
      expect(gradePoints('A1'), 9);
      expect(gradePoints('c6'), 4);
      expect(gradePoints('F9'), 1);
      expect(gradePoints(null), 0);
      expect(isCredit('C6'), isTrue);
      expect(isCredit('D7'), isFalse);
    });
    test('"or" requirements use the best grade among the alternatives', () {
      final b = Recommender.bestFor('Chemistry or Biology', {'Biology': 'B2', 'Chemistry': 'C5'})!;
      expect(b.subject, 'Biology');
      expect(b.grade, 'B2');
      expect(Recommender.bestFor('Subjects related to what you want to teach', {}), isNull);
      final r = Recommender.bestFor('Christian or Islamic Religious Studies or History', {'Islamic Religious Studies': 'A1'})!;
      expect(r.subject, 'Islamic Religious Studies');
    });
    test('missing subjects count as zero; no grades at all is neutral', () {
      const req = ['English Language', 'Mathematics', 'Physics'];
      expect(Recommender.academicFit(req, {}), 0.5);
      // A1 → 1.0, A1 → 1.0, not taking Physics → 0  ⇒ 2/3
      expect(Recommender.academicFit(req, {'English Language': 'A1', 'Mathematics': 'A1'}), closeTo(2 / 3, 1e-9));
      // C6 → (4−1)/8 = 0.375
      expect(Recommender.academicFit(['Mathematics'], {'Mathematics': 'C6'}), closeTo(0.375, 1e-9));
    });
  });

  group('UT09 ranking', () {
    final careers = [
      career('Medicine and Surgery', 'science', ['I', 'S'],
          ['English Language', 'Mathematics', 'Biology', 'Chemistry', 'Physics'], ['science', 'helping']),
      career('Accounting', 'commercial', ['C', 'E'],
          ['English Language', 'Mathematics', 'Economics', 'Financial Accounting'], ['numbers', 'organising']),
      career('Fashion Design', 'technical', ['A', 'R'], ['English Language', 'Clothing and Textiles or Fine Art'],
          ['creative', 'hands']),
    ];
    test('a science-minded student with good science grades gets Medicine first', () {
      final recs = Recommender.recommend(
        careers,
        AssessmentInput(
          answers: answersFor({'I': 2, 'S': 2}),
          skills: {'science', 'helping'},
          grades: {'English Language': 'B2', 'Mathematics': 'B3', 'Biology': 'A1', 'Chemistry': 'B2', 'Physics': 'B3'},
        ),
      );
      expect(recs.first.career.title, 'Medicine and Surgery');
      expect(recs.first.percent, greaterThan(80));
      expect(recs.first.strengths, contains('Strong Investigative interest'));
      expect(recs.last.career.title, isNot('Medicine and Surgery'));
    });
    test('a commercial student with good accounting grades gets Accounting first', () {
      final recs = Recommender.recommend(
        careers,
        AssessmentInput(
          answers: answersFor({'C': 2, 'E': 1}),
          skills: {'numbers', 'organising'},
          grades: {'English Language': 'C4', 'Mathematics': 'B2', 'Economics': 'B3', 'Financial Accounting': 'A1'},
        ),
      );
      expect(recs.first.career.title, 'Accounting');
      final med = recs.firstWhere((r) => r.career.title == 'Medicine and Surgery');
      expect(med.gaps, contains('Not taking Physics'));
    });
    test('weights add up to one and scores stay between 0 and 1', () {
      expect(Recommender.interestWeight + Recommender.academicWeight + Recommender.skillsWeight, closeTo(1, 1e-9));
      final all = Recommender.recommend(careers, AssessmentInput(answers: List.filled(24, 2), skills: {
        for (final o in skillOptions) o.key
      }, grades: {for (final s in assessmentSubjects) s: 'A1'}));
      for (final r in all) {
        expect(r.score, inInclusiveRange(0, 1));
      }
      expect(all.first.percent, 100);
    });
    test('unpublished careers are never recommended', () {
      final hidden = Career(id: 99, title: 'Hidden', stream: 'arts', summary: 'Not shown', isPublished: false);
      final recs = Recommender.recommend([...careers, hidden], AssessmentInput(answers: List.filled(24, 1)));
      expect(recs.map((r) => r.career.title), isNot(contains('Hidden')));
      expect(recs.length, 3);
    });
  });

  group('UT10 assessment record and career fields', () {
    test('saved assessment parses from the database row', () {
      final a = AssessmentRecord.fromMap({
        'id': 1,
        'student_id': 'u1',
        'interest_scores': {'I': 1, 'S': 0.5},
        'skills': ['science'],
        'grades': {'Biology': 'A1'},
        'results': [
          {'career_id': 1, 'title': 'Nursing', 'score': 88}
        ],
        'created_at': '2026-12-17T10:00:00Z',
      });
      expect(a.interestScores['I'], 1.0);
      expect(a.grades['Biology'], 'A1');
      expect(a.results.first['score'], 88);
    });
    test('career requirement fields round-trip', () {
      final c = Career.fromMap({
        'id': 2,
        'title': 'Law',
        'stream': 'arts',
        'summary': 'Lawyers advise and represent people.',
        'interest_codes': ['E', 'S'],
        'skill_tags': ['speaking'],
        'utme_subjects': ['Use of English', 'Literature in English'],
        'olevel_requirements': 'Five credits including English Language',
      });
      expect(c.interestCodes, ['E', 'S']);
      expect(c.toRow()['utme_subjects'], ['Use of English', 'Literature in English']);
      expect(c.toRow()['olevel_requirements'], startsWith('Five credits'));
    });
  });
}
