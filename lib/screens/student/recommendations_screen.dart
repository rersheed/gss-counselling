import 'package:flutter/material.dart';

import '../../models.dart';
import '../../services/api.dart';
import '../../services/recommender.dart';
import '../../theme.dart';
import '../../widgets/common.dart';
import '../common/careers_screen.dart';
import 'assessment_screen.dart';

/// Ranked career matches from the assessment, with the reasons for each match.
class RecommendationsScreen extends StatelessWidget {
  final List<Recommendation> recommendations;
  final Map<String, double> interestScores;
  final bool justTaken;
  final DateTime? takenAt;
  const RecommendationsScreen({
    super.key,
    required this.recommendations,
    required this.interestScores,
    this.justTaken = false,
    this.takenAt,
  });

  /// Opens the student's last saved assessment, or the test if there is none.
  static Future<void> openLatest(BuildContext context) async {
    try {
      final last = await Api.latestAssessment();
      if (!context.mounted) return;
      if (last == null) {
        await Navigator.push(context, MaterialPageRoute(builder: (_) => const AssessmentScreen()));
        return;
      }
      final careers = await Api.careers();
      final recs = Recommender.rank(careers, last.interestScores, last.skills.toSet(), last.grades);
      if (!context.mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => RecommendationsScreen(
              recommendations: recs, interestScores: last.interestScores, takenAt: last.createdAt),
        ),
      );
    } catch (e) {
      if (context.mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final top = Recommender.topAreas(interestScores).take(2).map(interestArea).toList();
    final shown = recommendations.take(10).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Your career matches')),
      body: ListView(
        key: const ValueKey('rec-list'),
        padding: const EdgeInsets.fromLTRB(18, 4, 18, 30),
        children: [
          SoftCard(
            color: AppColors.mint,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(justTaken ? 'Well done! Here are your matches.' : 'Your last career test',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              if (takenAt != null)
                Text('Taken ${niceDate(takenAt!)}', style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
              const SizedBox(height: 8),
              const Text('Your strongest interests', style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
              const SizedBox(height: 6),
              for (final a in top)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text.rich(TextSpan(children: [
                    TextSpan(text: '${a.name} · ', style: const TextStyle(fontWeight: FontWeight.w800)),
                    TextSpan(text: a.plain),
                  ])),
                ),
              const SizedBox(height: 6),
              const Text(
                'These matches come from your answers, skills and grades. They are suggestions to discuss with '
                'your counsellor and parents, not a final decision.',
                style: TextStyle(color: AppColors.muted, fontSize: 12.5, height: 1.35),
              ),
            ]),
          ),
          const SectionTitle('Best matches'),
          for (var i = 0; i < shown.length; i++) _card(context, i, shown[i]),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const ValueKey('retake-test'),
            onPressed: () => Navigator.pushReplacement(
                context, MaterialPageRoute(builder: (_) => const AssessmentScreen())),
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Take the test again'),
          ),
        ],
      ),
    );
  }

  Widget _card(BuildContext context, int rank, Recommendation r) {
    final st = streamFor(r.career.stream);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        key: ValueKey('rec-${r.career.title}'),
        onTap: () => Navigator.push(
            context, MaterialPageRoute(builder: (_) => CareerDetailScreen(career: r.career, match: r))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(
              radius: 16,
              backgroundColor: rank < 3 ? AppColors.primary : AppColors.line,
              child: Text('${rank + 1}',
                  style: TextStyle(color: rank < 3 ? Colors.white : AppColors.ink, fontWeight: FontWeight.w800)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(r.career.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5)),
                const SizedBox(height: 3),
                Pill(st.label, color: st.color, bg: st.soft, icon: st.icon),
              ]),
            ),
            Text('${r.percent}%',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22, color: AppColors.primary)),
          ]),
          const SizedBox(height: 10),
          MatchBars(match: r),
          if (r.strengths.isNotEmpty || r.gaps.isNotEmpty) const SizedBox(height: 8),
          for (final s in r.strengths.take(3)) _reason(Icons.check_circle_rounded, AppColors.primary, s),
          for (final g in r.gaps.take(2)) _reason(Icons.info_rounded, AppColors.amber, g),
        ]),
      ),
    );
  }

  Widget _reason(IconData icon, Color color, String text) => Padding(
        padding: const EdgeInsets.only(top: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.3))),
        ]),
      );
}

/// Three small bars showing the parts of a match score.
class MatchBars extends StatelessWidget {
  final Recommendation match;
  const MatchBars({super.key, required this.match});

  @override
  Widget build(BuildContext context) => Column(children: [
        _bar('Interests', match.interestFit, AppColors.primary),
        _bar('Grades', match.academicFit, AppColors.sky),
        _bar('Skills', match.skillsFit, AppColors.lilac),
      ]);

  Widget _bar(String label, double v, Color color) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: 72, child: Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted))),
          Expanded(
            child: LinearProgressIndicator(
              value: v,
              minHeight: 7,
              borderRadius: BorderRadius.circular(6),
              backgroundColor: AppColors.line,
              color: color,
            ),
          ),
          SizedBox(
              width: 40,
              child: Text('${(v * 100).round()}%', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
        ]),
      );
}
