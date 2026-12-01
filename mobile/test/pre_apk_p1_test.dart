// Pré-APK, lote P1: título só na barra, cartões sem contorno claro no escuro,
// Biblioteca sem obras com cabeçalho e texto do login. Só dados fictícios.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:terapia_esquema/core/theme/app_colors.dart';
import 'package:terapia_esquema/core/theme/app_shadows.dart';
import 'package:terapia_esquema/features/auth/presentation/forgot_password_page.dart';
import 'package:terapia_esquema/features/auth/presentation/login_page.dart';
import 'package:terapia_esquema/features/auth/presentation/update_password_page.dart';
import 'package:terapia_esquema/features/initial_assessment/domain/initial_assessment.dart';
import 'package:terapia_esquema/features/initial_assessment/presentation/initial_assessment_patient_page.dart';
import 'package:terapia_esquema/features/initial_assessment/providers/initial_assessment_providers.dart';
import 'package:terapia_esquema/features/legal/presentation/legal_document_page.dart';
import 'package:terapia_esquema/features/patient_invitations/presentation/create_patient_invitation_page.dart';
import 'package:terapia_esquema/features/patient_library/domain/library_content.dart';
import 'package:terapia_esquema/features/patient_library/presentation/patient_library_page.dart';
import 'package:terapia_esquema/features/patient_library/presentation/widgets/patient_library_view.dart';
import 'package:terapia_esquema/features/patient_library/providers/patient_library_providers.dart';
import 'package:terapia_esquema/features/patient_problems/presentation/patient_problem_form_page.dart';
import 'package:terapia_esquema/features/patient_timeline/presentation/patient_timeline_event_form_page.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/patient_avatar.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/features/profile/domain/profile_role.dart';
import 'package:terapia_esquema/features/therapy_goals/presentation/therapy_goal_form_page.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/therapy_resource.dart';
import 'package:terapia_esquema/features/therapy_resources/domain/therapy_resource_type.dart';
import 'package:terapia_esquema/features/therapy_resources/presentation/assign_resource_to_patient_page.dart';
import 'package:terapia_esquema/features/therapy_resources/presentation/therapy_resource_form_page.dart';
import 'package:terapia_esquema/features/therapy_resources/providers/therapy_resources_providers.dart';
import 'package:terapia_esquema/shared/widgets/action_surface.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_header.dart';
import 'package:terapia_esquema/shared/widgets/app_page_header.dart';
import 'package:terapia_esquema/shared/widgets/clay_card.dart';
import 'package:terapia_esquema/shared/widgets/module_grid_card.dart';

import 'psychologist_desktop_fixtures.dart';

const _psi = ProfileRole.psychologist;

const _securityText =
    'Dados criptografados, acesso por convite ou criado pelo psicólogo e '
    'conformidade com CFP.';

const _loginText =
    'Profissionais entram após cadastro administrativo. Pacientes entram com '
    'o convite ou o acesso criado pelo psicólogo.';

const _library = LibraryContent(
  hero: LibraryHero(
    title: 'Obra fictícia',
    tagline: 'Frase fictícia.',
    coverGradient: [Colors.indigo, Colors.black],
  ),
);

void _view(
  WidgetTester tester, [
  Size size = const Size(360, 800),
  double textScale = 1.3,
]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _open(
  WidgetTester tester,
  Widget screen, {
  List<Override> overrides = const [],
  bool dark = false,
}) async {
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, __) => screen)],
  );
  await tester.pumpWidget(psiApp(router, dark: dark, overrides: overrides));
  await _settle(tester);
}

/// Sombras brancas desenhadas dentro de [root].
int _lightShadows(WidgetTester tester, Finder root) {
  var found = 0;
  for (final box in tester.widgetList<DecoratedBox>(
      find.descendant(of: root, matching: find.byType(DecoratedBox)))) {
    final decoration = box.decoration;
    if (decoration is! BoxDecoration) continue;
    for (final shadow in decoration.boxShadow ?? const <BoxShadow>[]) {
      if (shadow.color.r == 1 &&
          shadow.color.g == 1 &&
          shadow.color.b == 1 &&
          shadow.color.a > 0) {
        found++;
      }
    }
  }
  return found;
}

void main() {
  setUpAll(() async {
    // Letras reais: sem isto o teste mede com a fonte quadrada.
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      final file = File('assets/fonts/$f');
      if (file.existsSync()) {
        await ui.loadFontFromList(file.readAsBytesSync(),
            fontFamily: 'Poppins');
      }
    }
  });

  group('2. o título fica só na barra', () {
    final forms = <String, (String, Widget)>{
      'senha: recuperar': ('Recuperar senha', const ForgotPasswordPage()),
      'senha: criar': ('Criar nova senha', const UpdatePasswordPage()),
      'convidar paciente': (
        'Convidar paciente',
        const CreatePatientInvitationPage(role: _psi),
      ),
      'novo problema': (
        'Novo problema',
        const PatientProblemFormPage(role: _psi, patientId: 'p3'),
      ),
      'novo evento': (
        'Novo evento',
        const PatientTimelineEventFormPage(role: _psi, patientId: 'p3'),
      ),
      'novo objetivo': (
        'Novo objetivo',
        const TherapyGoalFormPage(role: _psi, patientId: 'p3'),
      ),
      'novo material': (
        'Novo material',
        const TherapyResourceFormPage(role: _psi, patientId: 'p3'),
      ),
      'liberar recurso': (
        'Liberar recurso',
        const AssignResourceToPatientPage(
            role: _psi, patientId: 'p3', resourceId: 'r1'),
      ),
    };

    for (final MapEntry(key: name, value: (title, screen)) in forms.entries) {
      testWidgets(name, (tester) async {
        _view(tester);
        await _open(tester, screen, overrides: [
          patientDetailProvider.overrideWith((ref, id) async => psiMarina()),
          therapyResourceDetailProvider.overrideWith(
            (ref, id) async => const TherapyResource(
              id: 'r1',
              title: 'Material fictício',
              type: TherapyResourceType.article,
              isActive: true,
            ),
          ),
        ]);
        // O cartão de apresentação continua (frase e botões)...
        expect(find.byType(AppPageHeader), findsOneWidget);
        // ...mas o título aparece uma vez só, na barra.
        expect(find.text(title), findsOneWidget);
        expect(
          find.descendant(
              of: find.byType(AppFormBar), matching: find.text(title)),
          findsOneWidget,
        );
      });
    }

    for (final type in LegalDocumentType.values) {
      testWidgets('documento ${type.name}', (tester) async {
        _view(tester);
        await _open(tester, LegalDocumentPage(type: type));
        final bar = tester.widget<AppFormBar>(find.byType(AppFormBar));
        expect(find.text(bar.title), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('telas largas continuam com o cartão', (tester) async {
      _view(tester, const Size(1280, 900));
      await _open(tester, const UpdatePasswordPage());
      expect(find.text('Criar nova senha'), findsNWidgets(2));
    });
  });

  group('3. sem contorno claro no tema escuro', () {
    for (final dark in [false, true]) {
      testWidgets(dark ? 'escuro' : 'claro', (tester) async {
        _view(tester, const Size(412, 900));
        const key = ValueKey('pecas');
        await tester.pumpWidget(MaterialApp(
          theme:
              ThemeData(brightness: dark ? Brightness.dark : Brightness.light),
          home: Scaffold(
            body: ListView(
              key: key,
              children: [
                const ClayCard(child: Text('cartão')),
                const AppPageHeader(title: 'Título', icon: Icons.star_outline),
                const AppInfoCard(title: 'Aviso'),
                const PatientAvatar(fullName: 'Marina Exemplo'),
                ActionSurface(
                  icon: Icons.star_outline,
                  title: 'Ação',
                  subtitle: 'fictícia',
                  accentColor: Colors.teal,
                  onTap: () {},
                ),
                SizedBox(
                  height: 180,
                  child: ModuleGridCard(
                    icon: Icons.star_outline,
                    title: 'Módulo',
                    subtitle: 'fictício',
                    accentColor: Colors.purple,
                    onTap: () {},
                  ),
                ),
              ],
            ),
          ),
        ));
        await _settle(tester);
        expect(_lightShadows(tester, find.byKey(key)),
            dark ? 0 : greaterThanOrEqualTo(6));
        // A profundidade continua: a sombra escura não sai.
        final context = tester.element(find.byKey(key));
        expect(AppShadows.clay(context), hasLength(dark ? 1 : 2));
      });
    }
  });

  group('4. Biblioteca sem obras', () {
    final states = <String, Future<LibraryContent?> Function()>{
      'vazia': () async => null,
      'carregando': () => Completer<LibraryContent?>().future,
      'com erro': () async => throw StateError('x'),
    };
    for (final MapEntry(key: name, value: load) in states.entries) {
      testWidgets('$name: cabeçalho com título e voltar', (tester) async {
        _view(tester);
        await _open(tester, const PatientLibraryPage(), overrides: [
          myLibraryContentProvider.overrideWith((ref) => load()),
        ]);
        final header = find.byType(AppHeader);
        expect(header, findsOneWidget);
        expect(
          find.descendant(of: header, matching: find.text('Filmes e séries')),
          findsOneWidget,
        );
        expect(find.byType(LibraryBackButton), findsNothing);
        expect(
          find.descendant(of: header, matching: find.byType(AppBackButton)),
          findsOneWidget,
        );
        expect(find.byType(AppBackButton), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('com obras: a capa segue no topo, com o voltar sobre ela',
        (tester) async {
      _view(tester);
      await _open(tester, const PatientLibraryPage(), overrides: [
        myLibraryContentProvider.overrideWith((ref) async => _library),
      ]);
      expect(find.byType(AppHeader), findsNothing);
      expect(find.byType(LibraryBackButton), findsOneWidget);
      // No lugar de sempre do voltar (o mesmo do cabeçalho).
      expect(
          tester.getCenter(find.byType(AppBackButton)), const Offset(38, 42));
      expect(tester.takeException(), isNull);
    });
  });

  group('adendo: sem estouro nem aviso de desenho (360, texto 1,3)', () {
    for (final dark in [false, true]) {
      final theme = dark ? 'escuro' : 'claro';

      testWidgets('capa da Biblioteca do paciente ($theme)', (tester) async {
        _view(tester);
        await _open(tester, const PatientLibraryPage(), dark: dark, overrides: [
          myLibraryContentProvider.overrideWith((ref) async => _library),
        ]);
        for (final label in ['Assistir', 'Detalhes']) {
          expect(find.text(label).hitTestable(), findsOneWidget);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('"Conhecendo você" com as chaves ($theme)', (tester) async {
        _view(tester);
        await _open(
          tester,
          const InitialAssessmentPatientPage(
              role: ProfileRole.patient, patientId: 'p3'),
          dark: dark,
          overrides: [
            patientDetailProvider.overrideWith((ref, id) async => psiMarina()),
            initialAssessmentProvider.overrideWith(
                (ref, ctx) async => const InitialAssessment(patientId: 'p3')),
          ],
        );
        expect(find.byType(SwitchListTile), findsWidgets);
        expect(tester.takeException(), isNull);
        // Dedo sobre a chave (sem soltar nela): o realce aparece sem aviso.
        final finger = await tester
            .startGesture(tester.getCenter(find.byType(SwitchListTile).first));
        await _settle(tester);
        expect(tester.takeException(), isNull);
        await finger.cancel();
        await _settle(tester);
      });
    }

    testWidgets('com espaço, os botões da capa ficam lado a lado',
        (tester) async {
      _view(tester, const Size(412, 915), 1);
      await _open(tester, const PatientLibraryPage(), overrides: [
        myLibraryContentProvider.overrideWith((ref) async => _library),
      ]);
      expect(tester.getCenter(find.text('Assistir')).dy,
          tester.getCenter(find.text('Detalhes')).dy);
    });
  });

  group('login: "Novo acesso?" legível sobre a caixa clara', () {
    for (final dark in [false, true]) {
      testWidgets(dark ? 'escuro' : 'claro', (tester) async {
        _view(tester);
        await _open(tester, const LoginPage(), dark: dark);
        final title = tester.widget<Text>(find.text('Novo acesso?'));
        // O mesmo tom escuro do título do formulário, nos dois temas.
        expect(title.style?.color, AppColors.textPrimary);
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('5. destaque "Segurança clínica" do login desktop', () {
    for (final size in const [
      Size(768, 1024),
      Size(1024, 768),
      Size(1280, 800),
      Size(1920, 1080),
    ]) {
      testWidgets('${size.width.toInt()} px: coerente e sem corte',
          (tester) async {
        _view(tester, size, 1);
        await _open(tester, const LoginPage());
        await tester.tap(find.byKey(const ValueKey('desktop_login_tab_3')));
        await _settle(tester);
        final body = find.textContaining(_securityText, findRichText: true);
        expect(body, findsOneWidget);
        expect(tester.renderObject<RenderParagraph>(body).didExceedMaxLines,
            isFalse);
        expect(
          find.textContaining('acesso por convite e', findRichText: true),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('5. texto do login', () {
    for (final size in const [Size(360, 800), Size(1366, 900)]) {
      testWidgets('${size.width.toInt()} px', (tester) async {
        _view(tester, size);
        await _open(tester, const LoginPage());
        expect(find.text(_loginText), findsOneWidget);
        expect(find.textContaining('convite recebido'), findsNothing);
      });
    }
  });
}
