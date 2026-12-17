import 'package:flutter/material.dart';

import '../../services/api.dart';
import '../../services/recommender.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import 'recommendations_screen.dart';

/// Three-part career assessment: interests, skills and latest grades.
class AssessmentScreen extends StatefulWidget {
  const AssessmentScreen({super.key});
  @override
  State<AssessmentScreen> createState() => _AssessmentScreenState();
}

class _AssessmentScreenState extends State<AssessmentScreen> {
  int _step = 0; // 0 interests, 1 skills, 2 grades
  final List<int?> _answers = List.filled(interestQuestions.length, null);
  final Set<String> _skills = {};
  final Map<String, String> _grades = {};
  bool _busy = false;

  static const _answerLabels = ['No', 'A little', 'Yes'];
  static const _stepTitles = ['Your interests', 'Your skills', 'Your latest results'];

  int get _answered => _answers.where((a) => a != null).length;

  bool get _canContinue => _step != 0 || _answered == _answers.length;

  Future<void> _finish() async {
    setState(() => _busy = true);
    try {
      final careers = await Api.careers();
      final input = AssessmentInput(answers: _answers.cast<int>(), skills: _skills, grades: _grades);
      final scores = Recommender.interestScores(input.answers);
      final recs = Recommender.recommend(careers, input);
      await Api.saveAssessment(
        interestScores: scores,
        skills: _skills.toList(),
        grades: _grades,
        results: [
          for (final r in recs.take(5)) {'career_id': r.career.id, 'title': r.career.title, 'score': r.percent}
        ],
      );
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => RecommendationsScreen(recommendations: recs, interestScores: scores, justTaken: true),
        ),
      );
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _next() {
    if (_step < 2) {
      setState(() => _step++);
    } else {
      _finish();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => _step--);
      },
      child: Scaffold(
        appBar: AppBar(title: Text('Career test · ${_step + 1} of 3')),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 8),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              LinearProgressIndicator(
                value: (_step + (_step == 0 ? _answered / _answers.length : 1)) / 3,
                minHeight: 6,
                borderRadius: BorderRadius.circular(6),
                backgroundColor: AppColors.line,
                color: AppColors.primary,
              ),
              const SizedBox(height: 10),
              Text(_stepTitles[_step],
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ]),
          ),
          Expanded(child: [_interests(), _skillsStep(), _gradesStep()][_step]),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: ValueKey(_step < 2 ? 'assess-next' : 'see-results'),
                  onPressed: _canContinue && !_busy ? _next : null,
                  child: Text(_busy
                      ? 'Working out your matches…'
                      : _step == 0
                          ? (_canContinue ? 'Next: skills' : 'Answer all ${_answers.length} ($_answered done)')
                          : _step == 1
                              ? 'Next: results'
                              : 'See my career matches'),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _interests() => ListView.separated(
        key: const ValueKey('interest-list'),
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 16),
        itemCount: interestQuestions.length + 1,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (_, i) {
          if (i == 0) {
            return const Text(
              'Read each sentence and choose how true it is for you. There are no right or wrong answers.',
              style: TextStyle(color: AppColors.muted, height: 1.4),
            );
          }
          final q = i - 1;
          return SoftCard(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${q + 1}. ${interestQuestions[q].text}', style: const TextStyle(height: 1.35, fontSize: 15)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, children: [
                for (var v = 0; v < 3; v++)
                  ChoiceChip(
                    key: ValueKey('q-$q-$v'),
                    label: Text(_answerLabels[v]),
                    selected: _answers[q] == v,
                    onSelected: (_) => setState(() => _answers[q] = v),
                    selectedColor: AppColors.mint,
                    showCheckmark: false,
                  ),
              ]),
            ]),
          );
        },
      );

  Widget _skillsStep() => ListView(padding: const EdgeInsets.fromLTRB(18, 4, 18, 16), children: [
        const Text('Tick the things you are good at. Choose as many as are true for you.',
            style: TextStyle(color: AppColors.muted, height: 1.4)),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 10, children: [
          for (final s in skillOptions)
            FilterChip(
              key: ValueKey('skill-${s.key}'),
              label: Text(s.label),
              selected: _skills.contains(s.key),
              onSelected: (on) => setState(() => on ? _skills.add(s.key) : _skills.remove(s.key)),
              selectedColor: AppColors.mint,
            ),
        ]),
      ]);

  Widget _gradesStep() => ListView(padding: const EdgeInsets.fromLTRB(18, 4, 18, 16), children: [
        const Text(
          'Enter your latest term grade (A1 to F9) for each subject you take. Leave subjects you do not take as '
          '"Not taking". You can skip this step, but your matches will then use only interests and skills.',
          style: TextStyle(color: AppColors.muted, height: 1.4),
        ),
        const SizedBox(height: 12),
        for (final subject in assessmentSubjects)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SoftCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Row(children: [
                Expanded(child: Text(subject, style: const TextStyle(fontWeight: FontWeight.w600))),
                DropdownButton<String>(
                  key: ValueKey('grade-$subject'),
                  value: _grades[subject],
                  hint: const Text('Not taking'),
                  underline: const SizedBox(),
                  items: [
                    const DropdownMenuItem<String>(value: null, child: Text('Not taking')),
                    for (final g in gradeScale) DropdownMenuItem(value: g, child: Text(g)),
                  ],
                  onChanged: (g) => setState(() => g == null ? _grades.remove(subject) : _grades[subject] = g),
                ),
              ]),
            ),
          ),
      ]);
}
