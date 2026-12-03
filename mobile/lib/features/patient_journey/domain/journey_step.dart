import 'package:flutter/material.dart';

import 'journey_phase.dart';
import 'journey_step_availability.dart';
import 'journey_step_id.dart';
import 'patient_journey_progress.dart';
import '../../clinic_entitlements/domain/clinic_feature_entitlement.dart';

/// Definição de um passo na trilha do paciente.
class JourneyStep {
  const JourneyStep({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.availability,
    required this.phase,
    this.progressHint,
    required this.order,
    this.parentStepId,
    this.recommendedByTherapistName,
    this.progressFraction,
  });

  final JourneyStepId id;
  final String title;
  final String subtitle;
  final IconData icon;
  final JourneyStepAvailability availability;

  /// Fase clínica à qual o passo pertence.
  final JourneyPhase phase;
  final String? progressHint;
  final int order;

  /// Se não-nulo, este passo é um nó de apoio lateral ancorado ao passo de
  /// id [parentStepId] — não aparece no fio principal.
  final JourneyStepId? parentStepId;

  /// Quando preenchido, o nó exibe o badge azul "Indicado por …".
  final String? recommendedByTherapistName;

  /// Fração de conclusão [0.0, 1.0] exibida no anel ao redor do nó.
  /// `null` → anel omitido (sem dado mensurável ou passo bloqueado).
  final double? progressFraction;

  bool get isSupportNode => parentStepId != null;
}

/// Catálogo da trilha com disponibilidade derivada do progresso (quando houver).
List<JourneyStep> buildPatientJourneySteps(
  PatientJourneyProgress? progress, {
  ClinicFeatureEntitlements entitlements = ClinicFeatureEntitlements.empty,
  bool resultsReleased = true,
  // false = plano ainda não lido (carregando ou com erro): nada que dependa
  // dele é liberado.
  bool planKnown = true,
}) {
  final p = progress;

  bool enabled(String featureKey) {
    return planKnown && entitlements.isEnabled(featureKey);
  }

  final planHint = planKnown
      ? 'Módulo bloqueado pelo plano da clínica.'
      : 'Indisponível no momento. Puxe a trilha para atualizar.';

  JourneyStepAvailability questionnairesStatus() {
    if (!enabled('questionnaires')) return JourneyStepAvailability.blocked;
    if (p == null) return JourneyStepAvailability.available;
    if (p.activeQuestionnaireCount == 0) {
      return JourneyStepAvailability.blocked;
    }
    if (p.allActiveQuestionnairesCompleted) {
      return JourneyStepAvailability.completed;
    }
    if (p.completedQuestionnaireCount > 0) {
      return JourneyStepAvailability.available;
    }
    return JourneyStepAvailability.available;
  }

  JourneyStepAvailability monitorStatus() {
    if (p == null) return JourneyStepAvailability.available;
    return p.hasMonitorToday
        ? JourneyStepAvailability.completed
        : JourneyStepAvailability.available;
  }

  JourneyStepAvailability libraryStatus() {
    if (!enabled('resources')) return JourneyStepAvailability.blocked;
    if (p == null) return JourneyStepAvailability.available;
    if (p.completedResourceCount > 0) {
      return JourneyStepAvailability.completed;
    }
    if (p.releasedResourceCount == 0) {
      return JourneyStepAvailability.available;
    }
    return JourneyStepAvailability.available;
  }

  String? questionnairesHint() {
    if (!enabled('questionnaires')) return planHint;
    if (p == null) return null;
    if (p.activeQuestionnaireCount == 0) {
      return 'Nenhum instrumento foi liberado para você.';
    }
    if (p.allActiveQuestionnairesCompleted) {
      return 'Todos os instrumentos disponíveis foram concluídos.';
    }
    return '${p.completedQuestionnaireCount} de ${p.activeQuestionnaireCount} instrumento(s) concluído(s).';
  }

  String? monitorHint() {
    if (p == null) return null;
    return p.hasMonitorToday
        ? 'Registro de hoje enviado.'
        : 'Nenhum registro hoje ainda.';
  }

  JourneyStepAvailability clinicalDashboardStatus() {
    if (!enabled('reports')) return JourneyStepAvailability.blocked;
    // Resultados só ficam disponíveis após o psicólogo liberar.
    if (!resultsReleased) return JourneyStepAvailability.blocked;
    if (p == null) return JourneyStepAvailability.available;
    if (!p.hasClinicalDashboardData) {
      return JourneyStepAvailability.available;
    }
    return JourneyStepAvailability.completed;
  }

  String? clinicalDashboardHint() {
    if (!enabled('reports')) return planHint;
    if (!resultsReleased) {
      return 'Aguardando a liberação do seu psicólogo.';
    }
    if (p == null) return null;
    if (!p.hasClinicalDashboardData) {
      return 'Conclua YSQ ou YAMI para ver gráficos.';
    }
    final parts = <String>[];
    if (p.hasYsqStructuredResult) parts.add('YSQ');
    if (p.hasYamiStructuredResult) parts.add('YAMI');
    return 'Resultados: ${parts.join(' e ')}.';
  }

  String? libraryHint() {
    if (!enabled('resources')) return planHint;
    if (p == null) return null;
    if (p.releasedResourceCount == 0) {
      return 'Aguardando liberação pelo psicólogo.';
    }
    if (p.completedResourceCount > 0) {
      return '${p.completedResourceCount} material(is) concluído(s).';
    }
    return '${p.releasedResourceCount} material(is) liberado(s).';
  }

  JourneyStepAvailability therapyGoalsStatus() {
    if (p == null) return JourneyStepAvailability.available;
    if (p.activeTherapyGoalCount > 0) {
      return JourneyStepAvailability.available;
    }
    if (p.completedTherapyGoalCount > 0) {
      return JourneyStepAvailability.completed;
    }
    return JourneyStepAvailability.available;
  }

  String? therapyGoalsHint() {
    if (p == null) return null;
    if (p.activeTherapyGoalCount > 0) {
      return '${p.activeTherapyGoalCount} objetivo(s) ativo(s).';
    }
    if (p.completedTherapyGoalCount > 0) {
      return '${p.completedTherapyGoalCount} objetivo(s) concluído(s).';
    }
    return 'Nenhum objetivo registrado ainda.';
  }

  JourneyStepAvailability problemsStatus() {
    if (p == null) return JourneyStepAvailability.available;
    if (p.totalProblemCount == 0) {
      return JourneyStepAvailability.available;
    }
    // Registrar ao menos um problema já conclui a etapa; o acompanhamento
    // de cada um segue na própria tela.
    return JourneyStepAvailability.completed;
  }

  String? problemsHint() {
    if (p == null) return null;
    if (p.totalProblemCount == 0) {
      return 'Nenhuma questão registrada até o momento.';
    }
    if (p.openProblemCount > 0) {
      return '${p.openProblemCount} problema(s) em acompanhamento.';
    }
    return 'Nenhum problema em acompanhamento no momento.';
  }

  // "Conhecendo você" tem um total real e fechado (24 campos nos Blocos
  // 1–3), diferente das listas abertas abaixo — a fração vem pronta de
  // InitialAssessment.completionFraction (calculada no repositório).
  JourneyStepAvailability initialAssessmentStatus() {
    if (p == null) return JourneyStepAvailability.available;
    final f = p.initialAssessmentFraction;
    if (f <= 0) return JourneyStepAvailability.available;
    if (f >= 1.0) return JourneyStepAvailability.completed;
    return JourneyStepAvailability.inProgress;
  }

  double? initialAssessmentFraction() => p?.initialAssessmentFraction ?? 0.0;

  JourneyStepAvailability checkInStatus() {
    if (p == null) return JourneyStepAvailability.available;
    return p.hasCheckInToday
        ? JourneyStepAvailability.completed
        : JourneyStepAvailability.available;
  }

  String? checkInHint() {
    if (p == null) return null;
    return p.hasCheckInToday
        ? 'Check-in de hoje já registrado.'
        : 'Faça seu check-in de hoje.';
  }

  // Genograma e linha da vida são listas abertas — sem um "total" natural
  // como questionários (ativos/concluídos) têm. Usamos uma meta de
  // referência para dar ao anel algo real para medir: cada pessoa/evento
  // soma um passo em direção a 100%, em vez de um número fixo que não
  // reagia à quantidade de dado preenchido.
  const timelineTarget = 5;
  const genogramTarget = 5;

  JourneyStepAvailability timelineStatus() {
    if (p == null) return JourneyStepAvailability.available;
    if (p.timelineEventCount == 0) {
      return JourneyStepAvailability.available;
    }
    if (p.timelineEventCount >= timelineTarget) {
      return JourneyStepAvailability.completed;
    }
    return JourneyStepAvailability.inProgress;
  }

  String? timelineHint() {
    if (p == null) return null;
    if (p.timelineEventCount == 0) {
      return 'Nenhum evento registrado ainda.';
    }
    final n = p.timelineEventCount;
    return n == 1
        ? '1 acontecimento registrado'
        : '$n acontecimentos registrados';
  }

  double? timelineFraction() {
    if (p == null) return 0.0;
    final raw = p.timelineEventCount / timelineTarget;
    return raw > 1.0 ? 1.0 : raw;
  }

  JourneyStepAvailability genogramStatus() {
    if (p == null) return JourneyStepAvailability.available;
    if (!p.hasGenogramContent) {
      return JourneyStepAvailability.available;
    }
    if (p.genogramPeopleCount >= genogramTarget) {
      return JourneyStepAvailability.completed;
    }
    return JourneyStepAvailability.inProgress;
  }

  String? genogramHint() {
    if (p == null) return null;
    if (!p.hasGenogramContent) {
      return 'Nenhuma pessoa no genograma ainda.';
    }
    return '${p.genogramPeopleCount} pessoa(s), ${p.genogramRelationshipCount} relação(ões).';
  }

  double? genogramFraction() {
    if (p == null) return 0.0;
    final raw = p.genogramPeopleCount / genogramTarget;
    return raw > 1.0 ? 1.0 : raw;
  }

  JourneyStepAvailability mentalMapStatus() {
    // O mapa mental deriva dos resultados clínicos — bloqueado até liberar.
    if (!resultsReleased) return JourneyStepAvailability.blocked;
    if (p == null) return JourneyStepAvailability.available;
    if (!p.hasMentalMapRelevantData) {
      return JourneyStepAvailability.available;
    }
    return JourneyStepAvailability.inProgress;
  }

  String? mentalMapHint() {
    if (!resultsReleased) {
      return 'Aguardando a liberação do seu psicólogo.';
    }
    if (p == null) return null;
    if (!p.hasMentalMapRelevantData) {
      return 'Registre dados nos módulos para montar o mapa.';
    }
    return 'Visão integrada com dados já registrados.';
  }

  double? questFraction() {
    if (!enabled('questionnaires')) return null;
    if (p == null) return 0.0;
    // Sem instrumento liberado = passo bloqueado: anel omitido, não 0%
    // (0% diz "disponível, ainda não começou"; bloqueado é outra coisa).
    if (p.activeQuestionnaireCount == 0) return null;
    return p.completedQuestionnaireCount / p.activeQuestionnaireCount;
  }

  double? goalsFraction() {
    if (p == null) return 0.0;
    final total = p.activeTherapyGoalCount + p.completedTherapyGoalCount;
    if (total == 0) return 0.0;
    return p.completedTherapyGoalCount / total;
  }

  double? problemsFraction() {
    if (p == null || p.totalProblemCount == 0) return 0.0;
    return 1.0;
  }

  double? libraryFraction() {
    if (!enabled('resources')) return null;
    if (p == null || p.releasedResourceCount == 0) return 0.0;
    return p.completedResourceCount / p.releasedResourceCount;
  }

  return [
    // ── Fase 1 · Conhecer ────────────────────────────────────────────────────
    JourneyStep(
      id: JourneyStepId.initialAssessment,
      title: 'Conhecendo você',
      subtitle:
          'Um espaço para compartilhar um pouco sobre você, o que está '
          'vivendo e como percebe diferentes áreas da sua vida.',
      icon: Icons.assignment_ind_outlined,
      availability: initialAssessmentStatus(),
      phase: JourneyPhase.conhecer,
      progressFraction: initialAssessmentFraction(),
      order: 0,
    ),
    const JourneyStep(
      id: JourneyStepId.psychoeducation,
      title: 'Biblioteca de Psicoeducação',
      subtitle:
          'Entenda os esquemas, os modos e o Adulto Saudável, no seu ritmo.',
      icon: Icons.auto_stories_outlined,
      availability: JourneyStepAvailability.available,
      phase: JourneyPhase.conhecer,
      order: 1,
      parentStepId: JourneyStepId.initialAssessment,
    ),
    JourneyStep(
      id: JourneyStepId.timeline,
      title: 'Linha da vida',
      subtitle:
          'Um espaço para revisitar acontecimentos e experiências '
          'significativas da sua história, construindo conexões com seu '
          'processo terapêutico.',
      icon: Icons.timeline_outlined,
      availability: timelineStatus(),
      phase: JourneyPhase.conhecer,
      progressHint: timelineHint(),
      // Meta de referência (5 eventos = 100%) — ver timelineTarget.
      progressFraction: timelineFraction(),
      order: 2,
    ),
    JourneyStep(
      id: JourneyStepId.genogram,
      title: 'Genograma',
      subtitle:
          'Um espaço para conhecer sua história familiar e compreender os '
          'vínculos e as relações que fazem parte da sua vida.',
      icon: Icons.family_restroom_outlined,
      availability: genogramStatus(),
      phase: JourneyPhase.conhecer,
      progressHint: genogramHint(),
      // Meta de referência (5 pessoas = 100%) — ver genogramTarget.
      progressFraction: genogramFraction(),
      order: 3,
    ),
    JourneyStep(
      id: JourneyStepId.problems,
      title: 'Problemas e demandas',
      subtitle:
          'Um espaço para identificar e compreender as dificuldades, '
          'preocupações e situações que você deseja trabalhar ao longo do '
          'processo terapêutico.',
      icon: Icons.report_problem_outlined,
      availability: problemsStatus(),
      phase: JourneyPhase.conhecer,
      progressHint: problemsHint(),
      progressFraction: problemsFraction(),
      order: 4,
    ),
    // ── Fase 2 · Avaliar ─────────────────────────────────────────────────────
    JourneyStep(
      id: JourneyStepId.questionnaires,
      title: 'Questionários',
      subtitle: 'Instrumentos clínicos como YSQ, YAMI e complementares.',
      icon: Icons.assignment_outlined,
      availability: questionnairesStatus(),
      phase: JourneyPhase.avaliar,
      progressHint: questionnairesHint(),
      progressFraction: questFraction(),
      order: 5,
    ),
    // ── Fase 3 · Compreender ─────────────────────────────────────────────────
    JourneyStep(
      id: JourneyStepId.mentalMap,
      title: 'Mapa mental',
      subtitle: 'Síntese integrada da sua formulação clínica.',
      icon: Icons.hub_outlined,
      availability: mentalMapStatus(),
      phase: JourneyPhase.compreender,
      progressHint: mentalMapHint(),
      order: 6,
    ),
    // ── Fase 4 · Intervir ────────────────────────────────────────────────────
    JourneyStep(
      id: JourneyStepId.therapyGoals,
      title: 'Objetivos da terapia',
      subtitle: 'Metas acordadas com seu psicólogo.',
      icon: Icons.flag_outlined,
      availability: therapyGoalsStatus(),
      phase: JourneyPhase.intervir,
      progressHint: therapyGoalsHint(),
      progressFraction: goalsFraction(),
      order: 7,
    ),
    JourneyStep(
      id: JourneyStepId.library,
      title: 'Biblioteca terapêutica',
      subtitle: 'Psicoeducação e recursos liberados para você.',
      icon: Icons.menu_book_outlined,
      availability: libraryStatus(),
      phase: JourneyPhase.intervir,
      progressHint: libraryHint(),
      progressFraction: libraryFraction(),
      order: 8,
      parentStepId: JourneyStepId.therapyGoals,
    ),
    // ── Fase 5 · Acompanhar ──────────────────────────────────────────────────
    JourneyStep(
      id: JourneyStepId.dailyMonitor,
      title: 'Monitor diário',
      subtitle: 'Humor, rotina e percepção do dia a dia.',
      icon: Icons.monitor_heart_outlined,
      availability: monitorStatus(),
      phase: JourneyPhase.acompanhar,
      progressHint: monitorHint(),
      progressFraction: p?.hasMonitorToday == true ? 1.0 : 0.0,
      order: 9,
    ),
    JourneyStep(
      id: JourneyStepId.checkIn,
      title: 'Check-in',
      subtitle: 'Registro breve entre sessões.',
      icon: Icons.fact_check_outlined,
      availability: checkInStatus(),
      phase: JourneyPhase.acompanhar,
      progressHint: checkInHint(),
      progressFraction: p?.hasCheckInToday == true ? 1.0 : 0.0,
      order: 10,
      parentStepId: JourneyStepId.dailyMonitor,
    ),
    JourneyStep(
      id: JourneyStepId.results,
      title: 'Meus resultados dos questionários',
      subtitle: 'Resultados liberados e gráficos dos instrumentos.',
      icon: Icons.analytics_outlined,
      availability: clinicalDashboardStatus(),
      phase: JourneyPhase.acompanhar,
      progressHint: clinicalDashboardHint(),
      order: 11,
    ),
  ];
}
