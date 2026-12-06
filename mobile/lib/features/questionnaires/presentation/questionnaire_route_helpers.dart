import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../profile/domain/profile_role.dart';
import '../domain/finish_questionnaire_result.dart';
import '../domain/questionnaire_session.dart';
import '../domain/questionnaire.dart';
import 'patient_instrument_dashboard_page.dart';
import 'questionnaire_answer_page.dart';
import 'questionnaire_intro_page.dart';
import 'questionnaire_success_page.dart';
import 'questionnaires_page.dart';
import 'schemas_release_page.dart';
import 'schemas_result_page.dart';
import '../../../shared/widgets/app_header/app_form_bar.dart';

List<RouteBase> questionnaireRoutesFor({
  required ProfileRole role,
  String? patientIdPathParam,
}) {
  final nestedPatient = patientIdPathParam != null;

  return [
    GoRoute(
      path: 'questionnaires',
      builder: (context, state) => QuestionnairesPage(
        role: role,
        patientId:
            nestedPatient ? state.pathParameters[patientIdPathParam] : null,
        attachmentOnly: state.extra == 'attachment',
      ),
      routes: [
        GoRoute(
          path: 'intro',
          builder: (context, state) {
            final extra = state.extra;
            if (extra is! QuestionnaireIntroArgs) {
              return const _InvalidSessionPage(
                message: 'Questionário indisponível.',
              );
            }
            return QuestionnaireIntroPage(
              questionnaire: extra.questionnaire,
              patientId: extra.patientId,
              role: role,
              staffPatientId: nestedPatient
                  ? state.pathParameters[patientIdPathParam]
                  : null,
            );
          },
        ),
        GoRoute(
          path: 'dashboard',
          builder: (context, state) {
            final extra = state.extra;
            final pid = nestedPatient
                ? state.pathParameters[patientIdPathParam]
                : null;
            if (extra is! Questionnaire || pid == null) {
              return const _InvalidSessionPage(
                  message: 'Instrumento indisponível.');
            }
            return PatientInstrumentDashboardPage(
              role: role,
              patientId: pid,
              questionnaire: extra,
            );
          },
        ),
        GoRoute(
          path: 'result',
          builder: (context, state) {
            final pid = nestedPatient
                ? state.pathParameters[patientIdPathParam]
                : null;
            if (pid == null) {
              return const _InvalidSessionPage(
                  message: 'Resultado indisponível.');
            }
            return SchemasResultPage(
              role: role,
              patientId: pid,
              initialQuestionnaireCode:
                  state.extra is String ? state.extra as String : null,
            );
          },
        ),
        GoRoute(
          path: 'release',
          builder: (context, state) {
            final pid = nestedPatient
                ? state.pathParameters[patientIdPathParam]
                : null;
            if (pid == null) {
              return const _InvalidSessionPage(
                  message: 'Liberação indisponível.');
            }
            return SchemasReleasePage(role: role, patientId: pid);
          },
        ),
        GoRoute(
          path: 'history',
          builder: (context, state) {
            final pid = nestedPatient
                ? state.pathParameters[patientIdPathParam]
                : null;
            if (pid == null) {
              return const _InvalidSessionPage(
                  message: 'Histórico indisponível.');
            }
            return SchemasHistoryPage(role: role, patientId: pid);
          },
        ),
        GoRoute(
          path: 'answer',
          builder: (context, state) {
            final session = state.extra;
            if (session is! QuestionnaireSession) {
              return const _InvalidSessionPage();
            }
            return QuestionnaireAnswerPage(
              session: session,
              role: role,
              patientId: nestedPatient
                  ? state.pathParameters[patientIdPathParam]
                  : null,
            );
          },
        ),
        GoRoute(
          path: 'success',
          builder: (context, state) {
            final result = state.extra;
            if (result is! FinishQuestionnaireResult) {
              return const _InvalidSessionPage(
                  message: 'Resultado indisponível.');
            }
            return QuestionnaireSuccessPage(
              result: result,
              role: role,
              patientId: nestedPatient
                  ? state.pathParameters[patientIdPathParam]
                  : null,
            );
          },
        ),
      ],
    ),
  ];
}

class QuestionnaireIntroArgs {
  const QuestionnaireIntroArgs({
    required this.questionnaire,
    required this.patientId,
  });

  final Questionnaire questionnaire;
  final String patientId;
}

class _InvalidSessionPage extends StatelessWidget {
  const _InvalidSessionPage({this.message = 'Sessão inválida.'});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const AppFormBar(title: ''),
      body: Center(child: Text(message)),
    );
  }
}
