import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../profile/domain/profile_role.dart';
import '../../../profile/presentation/widgets/user_avatar.dart';
import '../../domain/patient.dart';
import '../../domain/patient_attention.dart';
import '../../domain/patient_data_completion.dart';
import '../../../../shared/widgets/visibility_badge.dart';
import '../../domain/patient_situation.dart';

/// Linha de paciente na lista.
/// Card branco uniforme com calendário de dots e anel de preenchimento.
class PatientListTile extends StatelessWidget {
  const PatientListTile({
    super.key,
    required this.patient,
    required this.onTap,
    this.attention,
    this.checkinMissingDays,
    this.checkedInRecently = false,
    this.dataCompletion,
    this.showEmail = false,
    this.onQuickAction,
    this.menuItems,
    this.pendingInviteEmails = const {},
  });

  final Patient patient;
  final VoidCallback onTap;

  /// Motivo pelo qual o paciente precisa de atenção. Null = está em dia.
  final PatientAttention? attention;

  /// Dias sem check-in (de psychologistAlertsProvider). Null = sem alerta.
  final int? checkinMissingDays;

  /// Fez check-in nas últimas 24 horas (aviso de check-in recente).
  final bool checkedInRecently;

  /// Preenchimento da avaliação inicial + questionários.
  final PatientDataCompletion? dataCompletion;

  /// Mostra o e-mail sob o nome durante busca ativa.
  final bool showEmail;

  /// Ação rápida contextual (liberar resultado, abrir avaliação…).
  final VoidCallback? onQuickAction;

  /// Ações extras no menu ⋮ (opções que hoje ficam escondidas).
  /// Exibido quando [onQuickAction] é nulo e a lista é não-vazia.
  final List<({String label, IconData icon, VoidCallback onTap})>? menuItems;

  /// E-mails com convite pendente (liga o "Convite pendente" pelo e-mail).
  final Set<String> pendingInviteEmails;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = attention;
    final active = patient.isActive;
    final accent = a != null
        ? attentionColor(a.kind)
        : active
            ? AppColors.success
            : theme.colorScheme.onSurfaceVariant;
    final completion = dataCompletion;
    final email = patient.email;
    final surface = theme.colorScheme.surface;
    final onQuick = onQuickAction;
    final quick = (a != null && onQuick != null)
        ? (kind: a.kind, run: onQuick)
        : null;
    final menu = menuItems;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: a != null
                    ? accent.withValues(alpha: 0.25)
                    : theme.colorScheme.outline.withValues(alpha: 0.55),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                _AvatarWithBadge(
                  patient: patient,
                  attention: a,
                  accent: accent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // ── Nome + badge de status ──────────────────────────
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              patient.fullName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.15,
                                color: active
                                    ? null
                                    : theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          _StatusBadge(
                            label: a != null
                                ? 'Atenção'
                                : active
                                    ? 'Em dia'
                                    : 'Inativo',
                            color: accent,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      // ── Subtítulo (e-mail, motivo de atenção, ou último acesso) ─
                      Text(
                        showEmail && email != null && email.isNotEmpty
                            ? email
                            : a != null
                                ? a.label
                                : patientCheckInLabel(
                                    patient,
                                    // Recente = zero dias: "Check-in hoje".
                                    checkedInRecently
                                        ? 0
                                        : checkinMissingDays),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 6),
                      // ── Situação (App ativo / Convite pendente / ...) ────
                      Align(
                        alignment: Alignment.centerLeft,
                        child: PatientStatusChip(patientSituation(patient,
                            pendingInviteEmails: pendingInviteEmails)),
                      ),
                      const SizedBox(height: 8),
                      // ── Calendário de dots + anel ────────────────────────
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (active)
                            _DotCalendar(
                                filled: patientFilledDays(
                                    patient, checkinMissingDays),
                                color: accent),
                          const Spacer(),
                          if (completion != null && active)
                            CompletionRing(completion: completion),
                          if (quick != null) ...[
                            const SizedBox(width: 6),
                            _QuickActionButton(
                              kind: quick.kind,
                              color: accent,
                              onPressed: quick.run,
                            ),
                          ] else if (menu != null && menu.isNotEmpty)
                            _MoreMenu(
                              items: menu,
                              patientName: patient.fullName,
                            )
                          else
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Cores e ícones por motivo
// ─────────────────────────────────────────────────────────────────────────────

Color attentionColor(PatientAttentionKind kind) => switch (kind) {
      PatientAttentionKind.noCheckin => AppColors.error,
      PatientAttentionKind.pendingRelease => AppColors.info,
      PatientAttentionKind.emptyData => AppColors.warning,
      PatientAttentionKind.fewCheckins => AppColors.warning,
    };

/// Selo do estado no avatar.
IconData attentionStateIcon(PatientAttentionKind kind) => switch (kind) {
      PatientAttentionKind.noCheckin => Icons.event_busy_rounded,
      PatientAttentionKind.pendingRelease => Icons.lock_rounded,
      PatientAttentionKind.emptyData => Icons.assignment_late_rounded,
      PatientAttentionKind.fewCheckins => Icons.schedule_rounded,
    };

/// Ícone do botão de ação.
IconData attentionActionIcon(PatientAttentionKind kind) => switch (kind) {
      PatientAttentionKind.noCheckin => Icons.phone_rounded,
      PatientAttentionKind.pendingRelease => Icons.lock_open_rounded,
      PatientAttentionKind.emptyData => Icons.edit_rounded,
      PatientAttentionKind.fewCheckins => Icons.phone_rounded,
    };

String actionLabelFor(PatientAttentionKind kind) => switch (kind) {
      PatientAttentionKind.noCheckin => 'Ligar para o paciente',
      PatientAttentionKind.pendingRelease => 'Abrir resultados para liberar',
      PatientAttentionKind.emptyData => 'Abrir avaliação inicial',
      PatientAttentionKind.fewCheckins => 'Ligar para o paciente',
    };

// ─────────────────────────────────────────────────────────────────────────────
// Regras compartilhadas com a tabela de desktop
// ─────────────────────────────────────────────────────────────────────────────

/// Dias preenchidos no calendário da semana.
int patientFilledDays(Patient patient, int? checkinMissingDays) {
  if (!patient.isActive) return 0;
  final missing = checkinMissingDays ?? 0;
  return (7 - missing).clamp(0, 7);
}

/// Situação de check-in, quando não há um motivo de atenção.
String patientCheckInLabel(Patient patient, int? checkinMissingDays) {
  if (!patient.isActive) return 'Acompanhamento encerrado';
  if (patient.accessStatus == PatientAccessStatus.noAppAccess) {
    return 'Sem acesso ao app';
  }
  final missing = checkinMissingDays;
  if (missing == null) return 'Sem check-ins ainda';
  if (missing == 0) return 'Check-in hoje';
  if (missing == 1) return 'Último check-in ontem';
  return 'Último check-in há $missing dias';
}

const patientWeekLabels = ['S', 'T', 'Q', 'Q', 'S', 'S', 'D'];

/// Cor do anel de preenchimento.
Color completionColor(PatientDataCompletion completion) => completion.isComplete
    ? AppColors.success
    : completion.filledSections <= 2
        ? AppColors.error
        : AppColors.warning;

/// Dica do anel de preenchimento.
String completionTooltip(PatientDataCompletion completion) {
  final missing =
      completion.sections.where((s) => !s.done).map((s) => s.label).join(', ');
  return completion.isComplete
      ? 'Avaliação inicial completa'
      : 'Falta: $missing';
}

/// O que o número do anel quer dizer (dica e leitor de tela).
String completionPercentLabel(PatientDataCompletion completion) =>
    'Avaliação inicial: ${completion.percent}% preenchida';

/// Iniciais do paciente (primeiro e último nome).
String patientInitials(String fullName) {
  final parts = fullName
      .trim()
      .split(RegExp(r'\s+'))
      .where((p) => p.isNotEmpty)
      .toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.characters.first.toUpperCase();
  return (parts.first.characters.first + parts.last.characters.first)
      .toUpperCase();
}

// ─────────────────────────────────────────────────────────────────────────────

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.kind,
    required this.color,
    required this.onPressed,
  });

  final PatientAttentionKind kind;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: actionLabelFor(kind),
      child: Semantics(
        button: true,
        label: actionLabelFor(kind),
        child: Material(
          color: color,
          shape: const CircleBorder(),
          elevation: 2,
          shadowColor: color.withValues(alpha: 0.5),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onPressed,
            child: SizedBox(
              width: 32,
              height: 32,
              child: Icon(attentionActionIcon(kind),
                  size: 16, color: Colors.white),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Menu ⋮ de ações extras
// ─────────────────────────────────────────────────────────────────────────────

class _MoreMenu extends StatelessWidget {
  const _MoreMenu({required this.items, required this.patientName});

  final List<({String label, IconData icon, VoidCallback onTap})> items;
  final String patientName;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: 'Mais ações para $patientName',
      child: PopupMenuButton<VoidCallback>(
        iconSize: 20,
        padding: EdgeInsets.zero,
        icon: Icon(Icons.more_vert_rounded, color: color),
        tooltip: 'Mais ações',
        onSelected: (action) => action(),
        itemBuilder: (_) => [
          for (final item in items)
            PopupMenuItem<VoidCallback>(
              value: item.onTap,
              child: Row(
                children: [
                  Icon(item.icon, size: 18),
                  const SizedBox(width: 10),
                  Expanded(child: Text(item.label)),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Badge de status (Em dia / Atenção / Inativo)
// ─────────────────────────────────────────────────────────────────────────────

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.11),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Calendário de 7 dias com rótulos (S T Q Q S S D)
// ─────────────────────────────────────────────────────────────────────────────

class _DotCalendar extends StatelessWidget {
  const _DotCalendar({required this.filled, required this.color});

  final int filled;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final emptyColor = theme.colorScheme.outline.withValues(alpha: 0.35);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: 5),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < filled ? color : emptyColor,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                patientWeekLabels[i],
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w700,
                  color: i < filled ? color.withValues(alpha: 0.85) : emptyColor,
                  height: 1,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Anel de preenchimento: um arco por seção da avaliação inicial
// ─────────────────────────────────────────────────────────────────────────────

class CompletionRing extends StatelessWidget {
  const CompletionRing({super.key, required this.completion, this.size = 36});

  final PatientDataCompletion completion;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = completionColor(completion);

    final label = completionPercentLabel(completion);
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Semantics(
        label: label,
        excludeSemantics: true,
        child: SizedBox(
          width: size,
          height: size,
          child: CustomPaint(
            painter: _RingPainter(
              done: completion.filledSections,
              total: completion.totalSections,
              color: color,
              trackColor: theme.colorScheme.outline.withValues(alpha: 0.7),
            ),
            child: Center(
              child: Text(
                '${completion.percent}',
                style: TextStyle(
                  fontSize: size * 0.31,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.done,
    required this.total,
    required this.color,
    required this.trackColor,
  });

  final int done;
  final int total;
  final Color color;
  final Color trackColor;

  @override
  void paint(Canvas canvas, Size size) {
    if (total <= 0) return;
    final center = size.center(Offset.zero);
    final radius = size.width / 2 - 2.6;
    const gap = 0.26;
    final step = math.pi * 2 / total;

    for (var i = 0; i < total; i++) {
      final start = -math.pi / 2 + i * step + gap / 2;
      final paint = Paint()
        ..color = i < done ? color : trackColor
        ..strokeWidth = 3.4
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        start,
        step - gap,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.done != done ||
      old.total != total ||
      old.color != color ||
      old.trackColor != trackColor;
}

// ─────────────────────────────────────────────────────────────────────────────
// Cabeçalho de grupo (mantido para compatibilidade com ferramentas de teste)
// ─────────────────────────────────────────────────────────────────────────────

class PatientGroupHeader extends StatelessWidget {
  const PatientGroupHeader({
    super.key,
    required this.label,
    required this.icon,
    required this.count,
    required this.color,
    this.topSpacing = 8,
  });

  final String label;
  final IconData icon;
  final int count;
  final Color color;
  final double topSpacing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, topSpacing, 16, 8),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(icon, size: 13, color: color),
          ),
          const SizedBox(width: 8),
          Text(
            label.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 7),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.13),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 1,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    color.withValues(alpha: 0.28),
                    color.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Avatar com selo do estado
// ─────────────────────────────────────────────────────────────────────────────

class _AvatarWithBadge extends StatelessWidget {
  const _AvatarWithBadge({
    required this.patient,
    required this.attention,
    required this.accent,
  });

  final Patient patient;
  final PatientAttention? attention;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final a = attention;
    return SizedBox(
      width: 44,
      height: 44,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Opacity(
            opacity: patient.isActive ? 1 : 0.45,
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: accent.withValues(alpha: 0.55),
                  width: 2,
                ),
              ),
              padding: const EdgeInsets.all(2),
              child: UserAvatar.parts(
                fullName: patient.fullName,
                initials: patientInitials(patient.fullName),
                role: ProfileRole.patient,
                avatarType: patient.avatarType,
                photoUrl: patient.photoUrl,
                avatarConfig: patient.avatarConfig,
                size: 36,
                borderRadius: BorderRadius.circular(36),
              ),
            ),
          ),
          if (a != null)
            Positioned(
              right: -2,
              bottom: -2,
              child: Container(
                width: 19,
                height: 19,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.colorScheme.surface,
                    width: 2,
                  ),
                ),
                child: Icon(attentionStateIcon(a.kind),
                    size: 10, color: Colors.white),
              ),
            ),
        ],
      ),
    );
  }
}
