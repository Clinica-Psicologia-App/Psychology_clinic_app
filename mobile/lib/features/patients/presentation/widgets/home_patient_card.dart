import 'package:flutter/material.dart';

import '../../../../core/theme/app_animations.dart';
import '../../../../shared/widgets/app_motion.dart';
import '../../../profile/domain/profile_role.dart';
import '../../../profile/presentation/widgets/user_avatar.dart';
import '../../domain/patient.dart';
import '../../domain/patient_attention.dart';
import '../../domain/patient_data_completion.dart';
import '../patient_highlights.dart';
import 'home_tones.dart';
import 'patient_list_tile.dart';

/// Quantos dias sem check-in o cartão destaca em número; nulo = mostra a frase
/// de sempre (nunca fez, resultado a liberar, sem acesso, check-in hoje...).
int? homeCardMissingDays(PatientHighlight highlight) {
  final days = highlight.checkinMissingDays;
  if (days == null || days <= 0 || days >= 999) return null;
  final patient = highlight.patient;
  return switch (highlight.attention?.kind) {
    PatientAttentionKind.noCheckin || PatientAttentionKind.fewCheckins => days,
    PatientAttentionKind.pendingRelease ||
    PatientAttentionKind.emptyData =>
      null,
    null => patient.isActive &&
            patient.accessStatus != PatientAccessStatus.noAppAccess
        ? days
        : null,
  };
}

/// Um paciente no início da psicóloga: anel, nome, dias e selo de atenção.
class HomePatientCard extends StatelessWidget {
  const HomePatientCard({
    super.key,
    required this.highlight,
    required this.completion,
    required this.onTap,
  });

  final PatientHighlight highlight;
  final PatientDataCompletion? completion;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final patient = highlight.patient;
    final attention = highlight.attention;
    final accent = attention == null ? null : attentionColor(attention.kind);
    final tone = accent == null ? null : homeTone(context, accent);
    final days = homeCardMissingDays(highlight);
    final line = theme.textTheme.bodySmall?.copyWith(
      fontSize: 12,
      height: 1.3,
      color: scheme.onSurfaceVariant,
    );

    final Widget status;
    if (days == null) {
      status = Text(
        attention?.label ??
            patientCheckInLabel(
              patient,
              // Recente = zero dias: "Check-in hoje".
              highlight.checkedInRecently ? 0 : highlight.checkinMissingDays,
            ),
        style: line,
      );
    } else {
      final suffix = days == 1 ? 'dia sem check-in' : 'dias sem check-in';
      // O número conta de 0 ao valor; o leitor de tela ouve o valor certo.
      status = TweenAnimationBuilder<int>(
        tween: IntTween(begin: 0, end: days),
        duration: AppAnimations.resolve(context, AppAnimations.emphasis),
        curve: AppAnimations.enterCurve,
        builder: (_, value, __) => Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$value',
                style: TextStyle(
                  fontSize: 20,
                  height: 1.1,
                  fontWeight: FontWeight.w700,
                  color: tone?.fg ?? scheme.onSurface,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              TextSpan(text: ' $suffix'),
            ],
          ),
          semanticsLabel: '$days $suffix',
          style: line,
        ),
      );
    }

    final badge = tone == null
        ? null
        : Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: tone.bg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.warning_amber_rounded, size: 12, color: tone.fg),
                const SizedBox(width: 4),
                Text(
                  'Atenção',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: tone.fg,
                  ),
                ),
              ],
            ),
          );

    return MergeSemantics(
      child: MotionSurface(
        onTap: onTap,
        pressedScale: 0.98,
        hoverScale: 1,
        child: Container(
          decoration: homeCardDecoration(
            context,
            radius: 18,
            gradient: tone == null
                ? null
                : LinearGradient(
                    colors: [
                      scheme.surface,
                      scheme.surface,
                      Color.lerp(scheme.surface, tone.bg, 0.55)!,
                    ],
                    stops: const [0, 0.55, 1],
                  ),
            border: accent == null
                ? null
                : Border.all(
                    color: Color.lerp(scheme.surface, accent, 0.42)!,
                    width: 1.5,
                  ),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
                child: Row(
                  children: [
                    _RingAvatar(patient: patient, completion: completion),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Sem largura para os dois, o selo desce.
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            runSpacing: 2,
                            children: [
                              Text(
                                patient.fullName,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontSize: 14,
                                  height: 1.25,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurface,
                                ),
                              ),
                              if (badge != null) badge,
                            ],
                          ),
                          const SizedBox(height: 1),
                          status,
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.chevron_right_rounded,
                        size: 18, color: scheme.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Avatar dentro do anel de preenchimento (o número "Adesão" da lista).
class _RingAvatar extends StatelessWidget {
  const _RingAvatar({required this.patient, required this.completion});

  final Patient patient;
  final PatientDataCompletion? completion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final completion = this.completion;
    final color = completion == null ? null : completionColor(completion);
    final ring = SizedBox.square(
      dimension: 47,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: completion?.fraction ?? 0),
              duration: AppAnimations.resolve(context, AppAnimations.emphasis),
              curve: AppAnimations.enterCurve,
              builder: (_, value, __) => CircularProgressIndicator(
                value: value,
                strokeWidth: 3.5,
                strokeCap: StrokeCap.round,
                color: color,
                backgroundColor: theme.colorScheme.surfaceContainerHighest,
              ),
            ),
          ),
          UserAvatar.parts(
            fullName: patient.fullName,
            initials: patientInitials(patient.fullName),
            role: ProfileRole.patient,
            avatarType: patient.avatarType,
            photoUrl: patient.photoUrl,
            avatarConfig: patient.avatarConfig,
            size: 35,
            borderRadius: BorderRadius.circular(35),
          ),
          if (completion != null)
            Positioned(
              right: -6,
              bottom: -5,
              child: Container(
                constraints: const BoxConstraints(minWidth: 22),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x380D1B3D),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  '${completion.percent}',
                  textAlign: TextAlign.center,
                  textScaler: TextScaler.noScaling,
                  style: theme.textTheme.labelSmall?.copyWith(
                    // O tom de texto do mesmo acento do anel.
                    color: homeTone(context, color!).fg,
                    fontSize: 10,
                    height: 1.35,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (completion == null) return ring;
    final label = completionPercentLabel(completion);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(label: label, excludeSemantics: true, child: ring),
    );
  }
}
