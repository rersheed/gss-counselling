// Rule-based career recommendation.
//
// The student completes a short assessment with three parts:
//   1. Interests  – 24 statements, four for each of Holland's six interest areas (RIASEC),
//                   answered "No" (0), "A little" (1) or "Yes" (2).
//   2. Skills     – the student ticks the skills they believe they are good at.
//   3. Academic performance – the student's latest grade in each subject they take,
//                   on the WAEC/NECO scale A1 … F9.
//
// Each published career carries one or two interest codes, a list of skill tags and its
// usual SSCE subjects. The match score for a career is a weighted sum:
//
//   score = 0.50 × interest fit + 0.35 × academic fit + 0.15 × skills fit      (0 … 1)
//
// It is a transparent, deterministic set of rules written for this project. It is not
// artificial intelligence or machine learning, and it is not a validated psychometric test:
// the results are suggestions for the student to discuss with the counsellor.

import '../models.dart';

// ---------------------------------------------------------------------------
// Interest areas (after Holland's RIASEC types)
// ---------------------------------------------------------------------------
class InterestArea {
  final String code;
  final String name;
  final String plain; // short plain-English description for students
  const InterestArea(this.code, this.name, this.plain);
}

const interestAreas = <InterestArea>[
  InterestArea('R', 'Realistic', 'Doing practical work with tools, machines, plants or animals'),
  InterestArea('I', 'Investigative', 'Finding out how things work, solving problems, science'),
  InterestArea('A', 'Artistic', 'Creating, designing, writing and expressing ideas'),
  InterestArea('S', 'Social', 'Helping, teaching and caring for people'),
  InterestArea('E', 'Enterprising', 'Leading, persuading, selling and starting things'),
  InterestArea('C', 'Conventional', 'Organising, keeping records and working with numbers'),
];

InterestArea interestArea(String code) =>
    interestAreas.firstWhere((a) => a.code == code, orElse: () => interestAreas.first);

class InterestQuestion {
  final String code;
  final String text;
  const InterestQuestion(this.code, this.text);
}

/// Statements written for this project (not taken from any published inventory).
const interestQuestions = <InterestQuestion>[
  InterestQuestion('R', 'I like fixing things such as a bicycle, a fan or a phone charger.'),
  InterestQuestion('R', 'I enjoy farming, gardening or looking after animals.'),
  InterestQuestion('R', 'I like building or making things with my hands.'),
  InterestQuestion('R', 'I would enjoy working outdoors or in a workshop.'),
  InterestQuestion('I', 'I like finding out why and how things happen.'),
  InterestQuestion('I', 'I enjoy science practicals and experiments.'),
  InterestQuestion('I', 'I like solving difficult questions in Mathematics or puzzles.'),
  InterestQuestion('I', 'I enjoy reading about the human body, nature or technology.'),
  InterestQuestion('A', 'I enjoy drawing, painting or designing things.'),
  InterestQuestion('A', 'I like writing stories, poems or articles.'),
  InterestQuestion('A', 'I enjoy drama, music or performing in front of people.'),
  InterestQuestion('A', 'I like coming up with new ideas and new ways of doing things.'),
  InterestQuestion('S', 'I like helping classmates who do not understand a lesson.'),
  InterestQuestion('S', 'I would enjoy caring for sick or elderly people.'),
  InterestQuestion('S', 'People often come to me to talk about their problems.'),
  InterestQuestion('S', 'I enjoy working in a group more than working alone.'),
  InterestQuestion('E', 'I like leading a group or being a class or club leader.'),
  InterestQuestion('E', 'I enjoy convincing people to agree with my ideas.'),
  InterestQuestion('E', 'I would like to start and run my own business one day.'),
  InterestQuestion('E', 'I enjoy debates and speaking at events.'),
  InterestQuestion('C', 'I like keeping my notes, books and things well organised.'),
  InterestQuestion('C', 'I enjoy working with numbers, records and accounts.'),
  InterestQuestion('C', 'I like following clear instructions and doing tasks step by step.'),
  InterestQuestion('C', 'I am careful with details and do not like mistakes.'),
];

// ---------------------------------------------------------------------------
// Skills (fixed list shared with careers.skill_tags)
// ---------------------------------------------------------------------------
class SkillOption {
  final String key;
  final String label;
  const SkillOption(this.key, this.label);
}

const skillOptions = <SkillOption>[
  SkillOption('numbers', 'Working with numbers'),
  SkillOption('science', 'Understanding science'),
  SkillOption('writing', 'Writing'),
  SkillOption('speaking', 'Speaking and explaining'),
  SkillOption('helping', 'Helping and caring for people'),
  SkillOption('creative', 'Drawing and creative work'),
  SkillOption('hands', 'Practical work with my hands'),
  SkillOption('organising', 'Organising and planning'),
  SkillOption('computers', 'Using computers'),
  SkillOption('leading', 'Leading others'),
];

String skillLabel(String key) =>
    skillOptions.firstWhere((s) => s.key == key, orElse: () => SkillOption(key, key)).label;

// ---------------------------------------------------------------------------
// Subjects and grades
// ---------------------------------------------------------------------------
const assessmentSubjects = <String>[
  'English Language',
  'Mathematics',
  'Biology',
  'Chemistry',
  'Physics',
  'Further Mathematics',
  'Agricultural Science',
  'Technical Drawing',
  'Economics',
  'Government',
  'Literature in English',
  'Christian Religious Studies',
  'Islamic Religious Studies',
  'Arabic',
  'History',
  'Geography',
  'Financial Accounting',
  'Commerce',
  'Hausa',
  'Fine Art',
  'Clothing and Textiles',
  'Basic Electricity',
  'Computer Studies',
  'Civic Education',
];

/// WAEC/NECO grade scale; C6 and above is a credit.
const gradeScale = ['A1', 'B2', 'B3', 'C4', 'C5', 'C6', 'D7', 'E8', 'F9'];

/// A1 → 9 … F9 → 1; unknown → 0.
int gradePoints(String? grade) {
  final i = gradeScale.indexOf((grade ?? '').toUpperCase());
  return i < 0 ? 0 : 9 - i;
}

bool isCredit(String? grade) => gradePoints(grade) >= 4;

// ---------------------------------------------------------------------------
// Inputs and results
// ---------------------------------------------------------------------------
class AssessmentInput {
  /// Answer per question index (0, 1 or 2). Must have one entry per question.
  final List<int> answers;
  final Set<String> skills;

  /// Subject → grade (A1 … F9). Subjects the student does not take are absent.
  final Map<String, String> grades;

  const AssessmentInput({required this.answers, this.skills = const <String>{}, this.grades = const <String, String>{}});
}

/// A required subject and the student's grade in it (null if not taken).
class SubjectGrade {
  final String subject;
  final String? grade;
  const SubjectGrade(this.subject, this.grade);
}

class Recommendation {
  final Career career;
  final double score; // 0 … 1
  final double interestFit;
  final double academicFit;
  final double skillsFit;
  final List<String> strengths; // reasons in plain language
  final List<String> gaps; // things to work on

  const Recommendation({
    required this.career,
    required this.score,
    required this.interestFit,
    required this.academicFit,
    required this.skillsFit,
    required this.strengths,
    required this.gaps,
  });

  int get percent => (score * 100).round();
}

class Recommender {
  static const interestWeight = 0.50;
  static const academicWeight = 0.35;
  static const skillsWeight = 0.15;

  /// Interest score for each area, 0 … 1 (sum of answers ÷ maximum possible).
  static Map<String, double> interestScores(List<int> answers) {
    if (answers.length != interestQuestions.length) {
      throw ArgumentError('Expected ${interestQuestions.length} answers, got ${answers.length}');
    }
    final sum = {for (final a in interestAreas) a.code: 0};
    final max = {for (final a in interestAreas) a.code: 0};
    for (var i = 0; i < answers.length; i++) {
      final v = answers[i];
      if (v < 0 || v > 2) throw ArgumentError('Answer $i must be 0, 1 or 2');
      final c = interestQuestions[i].code;
      sum[c] = sum[c]! + v;
      max[c] = max[c]! + 2;
    }
    return {for (final c in sum.keys) c: max[c] == 0 ? 0.0 : sum[c]! / max[c]!};
  }

  /// The student's areas ordered from strongest to weakest.
  static List<String> topAreas(Map<String, double> scores) =>
      (scores.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).map((e) => e.key).toList();

  /// Interest fit: first code counts two-thirds, second one-third. A career with no codes gets 0.5.
  static double interestFit(Map<String, double> scores, List<String> codes) {
    if (codes.isEmpty) return 0.5;
    if (codes.length == 1) return scores[codes[0]] ?? 0;
    return (2 * (scores[codes[0]] ?? 0) + (scores[codes[1]] ?? 0)) / 3;
  }

  /// Best grade the student has among the alternatives in a requirement such as
  /// "Chemistry or Biology". Returns null when the requirement names no subject on the
  /// assessment list (e.g. "Subjects related to what you want to teach").
  static SubjectGrade? bestFor(String requirement, Map<String, String> grades) {
    final parts = requirement.split(RegExp(r'\s+or\s+', caseSensitive: false)).map((p) => p.trim().toLowerCase());
    final known = <String>{
      for (final p in parts)
        for (final s in assessmentSubjects)
          if (s.toLowerCase() == p) s,
    };
    // "Christian or Islamic Religious Studies" names both religious studies subjects.
    if (requirement.toLowerCase().contains('religious studies')) {
      known.addAll(['Christian Religious Studies', 'Islamic Religious Studies']);
    }
    if (known.isEmpty) return null;
    String? bestSubject;
    String? bestGrade;
    for (final s in known) {
      final g = grades[s];
      if (g != null && gradePoints(g) > gradePoints(bestGrade)) {
        bestSubject = s;
        bestGrade = g;
      }
    }
    return SubjectGrade(bestSubject ?? known.first, bestGrade);
  }

  /// Academic fit: average over the career's recognised SSCE subjects of (points − 1) ÷ 8,
  /// where a subject the student does not take counts as 0. When no grades were entered at all
  /// the academic part is neutral (0.5) so that the other parts still rank careers.
  static double academicFit(List<String> ssceSubjects, Map<String, String> grades) {
    if (grades.isEmpty) return 0.5;
    var n = 0;
    var total = 0.0;
    for (final req in ssceSubjects) {
      final b = bestFor(req, grades);
      if (b == null) continue;
      n++;
      final p = gradePoints(b.grade);
      total += p == 0 ? 0 : (p - 1) / 8;
    }
    return n == 0 ? 0.5 : total / n;
  }

  /// Skills fit: share of the career's skill tags the student ticked. No tags → 0.5.
  static double skillsFit(List<String> tags, Set<String> skills) {
    if (tags.isEmpty) return 0.5;
    return tags.where(skills.contains).length / tags.length;
  }

  static Recommendation score(
      Career c, Map<String, double> interests, Set<String> skills, Map<String, String> grades) {
    final i = interestFit(interests, c.interestCodes);
    final a = academicFit(c.ssceSubjects, grades);
    final s = skillsFit(c.skillTags, skills);
    final strengths = <String>[];
    final gaps = <String>[];

    for (final code in c.interestCodes) {
      final v = interests[code] ?? 0;
      final area = interestArea(code).name;
      if (v >= 0.6) {
        strengths.add('Strong $area interest');
      } else if (v < 0.35) {
        gaps.add('Low $area interest');
      }
    }
    if (grades.isNotEmpty) {
      for (final req in c.ssceSubjects) {
        final b = bestFor(req, grades);
        if (b == null) continue;
        if (b.grade == null) {
          gaps.add('Not taking ${b.subject}');
        } else if (!isCredit(b.grade)) {
          gaps.add('${b.subject} below credit (${b.grade})');
        } else if (gradePoints(b.grade) >= 7) {
          strengths.add('Good grade in ${b.subject} (${b.grade})');
        }
      }
    }
    final matched = c.skillTags.where(skills.contains).map(skillLabel).toList();
    if (matched.isNotEmpty) strengths.add('Skills: ${matched.join(', ')}');

    final total = interestWeight * i + academicWeight * a + skillsWeight * s;
    return Recommendation(
      career: c,
      score: total.clamp(0.0, 1.0),
      interestFit: i,
      academicFit: a,
      skillsFit: s,
      strengths: strengths,
      gaps: gaps,
    );
  }

  /// Ranks the published careers from best to weakest match (ties broken by title).
  static List<Recommendation> recommend(List<Career> careers, AssessmentInput input) =>
      rank(careers, interestScores(input.answers), input.skills, input.grades);

  /// Ranks from stored interest scores (used to show a saved assessment again).
  static List<Recommendation> rank(
      List<Career> careers, Map<String, double> interests, Set<String> skills, Map<String, String> grades) {
    final list = careers.where((c) => c.isPublished).map((c) => score(c, interests, skills, grades)).toList()
      ..sort((x, y) {
        final d = y.score.compareTo(x.score);
        return d != 0 ? d : x.career.title.compareTo(y.career.title);
      });
    return list;
  }
}
