// "Novo paciente", cartões guiados (dados fictícios).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terapia_esquema/features/patients/data/patients_repository.dart';
import 'package:terapia_esquema/features/patients/domain/create_patient_request.dart';
import 'package:terapia_esquema/features/patients/domain/patient.dart';
import 'package:terapia_esquema/features/patients/presentation/widgets/create_patient_widgets.dart';
import 'package:terapia_esquema/features/patients/providers/patients_providers.dart';
import 'package:terapia_esquema/shared/widgets/app_header/app_form_bar.dart';

import 'psychologist_desktop_fixtures.dart';

const _create = '/psychologist/patients/new';

const _essential = [
  'Nome completo *',
  'E-mail de login *',
  'Senha inicial *',
  'Confirmar senha *',
];

const _profileLabels = [
  'Gênero',
  'Data de nascimento',
  'Telefone',
  'CPF',
  'Estado civil',
  'Escolaridade',
  'Ocupação',
  'Estado de nascimento',
  'País de nascimento',
  'Orientação religiosa',
  'Grupo étnico',
  'Orientação sexual',
  'Possui filhos?',
];

class _Repo implements PatientsRepository {
  final created = <CreatePatientRequest>[];

  @override
  Future<Patient> createPatient(CreatePatientRequest request) async {
    created.add(request);
    return Patient(id: 'p9', fullName: request.fullName.trim());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

late GoRouter _router;
late _Repo _repo;

final _button = find.text('Cadastrar paciente');
final _dock = find.byType(CreatePatientDock);
final _list = find.byType(Scrollable).first;

Finder _field(String label) => find.widgetWithText(TextFormField, label);

Future<void> _settle(WidgetTester t, [int n = 12]) async {
  for (var i = 0; i < n; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester t, {
  Size size = const Size(412, 915),
  double scale = 1,
  bool dark = false,
  bool still = false,
}) async {
  SharedPreferences.setMockInitialValues(
      {'coach_seen_tour_home_psicologo': true});
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  t.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
  if (still) {
    t.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(t.platformDispatcher.clearAccessibilityFeaturesTestValue);
  }
  _repo = _Repo();
  _router = psiRouter('/psychologist');
  await t.pumpWidget(const SizedBox());
  await t.pumpWidget(psiApp(_router, dark: dark, overrides: [
    patientsRepositoryProvider.overrideWithValue(_repo),
  ]));
  await _settle(t);
  _router.push(_create);
  await _settle(t, 15);
}

Future<void> _type(WidgetTester t, String label, String text) async {
  await t.ensureVisible(_field(label));
  await t.enterText(_field(label), text);
  await _settle(t, 5);
}

Future<void> _tap(WidgetTester t, Finder target) async {
  await t.ensureVisible(target);
  await _settle(t, 3);
  await t.tap(target);
  await _settle(t);
}

double _progress(WidgetTester t) => t
    .widget<FractionallySizedBox>(
        find.byKey(const ValueKey('create-patient-progress')))
    .widthFactor!;

/// Traços acesos do medidor da senha.
int _lit(WidgetTester t) => [
      for (var i = 0; i < 8; i++)
        if (find
            .byKey(ValueKey('senha-traco-$i-on'))
            .evaluate()
            .isNotEmpty)
          i,
    ].length;

double _checks(WidgetTester t) => t
    .widgetList<AnimatedScale>(find.descendant(
        of: find.byType(FieldCheck), matching: find.byType(AnimatedScale)))
    .fold(0, (sum, scale) => sum + scale.scale);

void main() {
  setUpAll(() async {
    for (final f in ['Poppins-Regular.ttf', 'Poppins-Bold.ttf']) {
      final file = File('assets/fonts/$f');
      if (file.existsSync()) {
        await ui.loadFontFromList(file.readAsBytesSync(),
            fontFamily: 'Poppins');
      }
    }
  });

  testWidgets('mesmos blocos, campos, dicas e ordem; cabeçalho do app',
      (t) async {
    await _pump(t, size: const Size(412, 3200));
    expect(find.byType(AppFormBar), findsOneWidget);
    for (final text in [
      'Novo paciente',
      'Essencial',
      'obrigatório',
      'Perfil clínico',
      'opcional',
      'Expandir ↓',
      'Responsável',
      'Psicólogo responsável',
      'Dra. Helena Exemplo',
      'Mínimo 8 caracteres',
      'paciente@exemplo.com',
      'Cadastrar paciente',
      ..._essential,
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    for (final label in _profileLabels) {
      expect(find.text(label), findsNothing, reason: label);
    }
    await _tap(t, find.text('Expandir ↓'));
    for (final hint in [
      '(51) 99999-9999',
      '000.000.000-00',
      'Ex.: Jornalista',
      'Ex.: Rio Grande do Sul',
      'Ex.: Brasil',
    ]) {
      expect(find.text(hint), findsOneWidget, reason: hint);
    }
    expect(find.text('Selecione'), findsNWidgets(4));
    final tops = [
      for (final label in [..._essential, ..._profileLabels])
        t.getTopLeft(find.text(label)).dy,
    ];
    expect(tops, [...tops]..sort());
    expect(tops.toSet(), hasLength(17));
    await _tap(t, find.text('Recolher ↑'));
    expect(find.text('CPF'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('anel, barra e "conferes" vão de 0/4 a 4/4', (t) async {
    await _pump(t, size: const Size(412, 1600));
    expect(find.text('0/4'), findsOneWidget);
    expect(_progress(t), 0);
    expect(_checks(t), 0);
    final steps = [
      ('Nome completo *', 'Ana Teste'),
      ('E-mail de login *', 'ana.teste@exemplo.com'),
      ('Senha inicial *', 'teste1234'),
      ('Confirmar senha *', 'teste1234'),
    ];
    for (final (i, (label, text)) in steps.indexed) {
      await _type(t, label, text);
      expect(find.text('${i + 1}/4'), findsOneWidget, reason: label);
      expect(_progress(t), (i + 1) / 4);
      expect(_checks(t), i + 1);
    }
    // Mudar a senha desfaz a confirmação.
    await _type(t, 'Senha inicial *', 'outra-senha');
    expect(find.text('3/4'), findsOneWidget);
    expect(_repo.created, isEmpty);
  });

  testWidgets('medidor da senha: um traço por caractere, até 8', (t) async {
    await _pump(t);
    expect(_lit(t), 0);
    for (final (text, lit) in const [
      ('abc', 3),
      ('abcdefg', 7),
      ('abcdefgh', 8),
      ('abcdefghijk', 8),
      ('', 0),
    ]) {
      await _type(t, 'Senha inicial *', text);
      expect(_lit(t), lit, reason: text);
      expect(find.text('Mínimo 8 caracteres'), findsOneWidget);
    }
  });

  testWidgets('validação igual; leva ao primeiro campo errado e não envia',
      (t) async {
    await _pump(t);
    await _tap(t, _button);
    expect(find.text('Informe o nome'), findsOneWidget);
    expect(find.text('Informe o e-mail'), findsOneWidget);
    expect(find.text('Senha com pelo menos 8 caracteres'), findsOneWidget);
    // Confirmação vazia com senha vazia: iguais, como antes.
    expect(find.text('As senhas não coincidem'), findsNothing);
    bool focused(String label) => t
        .widget<EditableText>(find.descendant(
            of: _field(label), matching: find.byType(EditableText)))
        .focusNode
        .hasFocus;
    expect(focused('Nome completo *'), isTrue);

    await _type(t, 'Nome completo *', 'Ana Teste');
    await _type(t, 'E-mail de login *', 'ana.teste');
    await _type(t, 'Senha inicial *', 'abc');
    await _type(t, 'Confirmar senha *', 'abd');
    await _tap(t, _button);
    expect(find.text('E-mail inválido'), findsOneWidget);
    expect(find.text('As senhas não coincidem'), findsOneWidget);
    expect(find.text('Informe o nome'), findsNothing);
    expect(focused('E-mail de login *'), isTrue);
    expect(_repo.created, isEmpty);

    // Só o Perfil clínico errado: vai até ele.
    await _type(t, 'E-mail de login *', 'ana.teste@exemplo.com');
    await _type(t, 'Senha inicial *', 'teste1234');
    await _type(t, 'Confirmar senha *', 'teste1234');
    await _tap(t, find.text('Expandir ↓'));
    await _type(t, 'CPF', '123');
    await _tap(t, _button);
    expect(find.text('CPF deve ter 11 dígitos'), findsOneWidget);
    expect(focused('CPF'), isTrue);
    expect(t.getRect(_field('CPF')).bottom, lessThan(t.getRect(_dock).top));
    expect(_repo.created, isEmpty);
    expect(t.takeException(), isNull);
  });

  testWidgets('cadastro válido: um envio e o diálogo de sempre', (t) async {
    await _pump(t);
    await _type(t, 'Nome completo *', 'Ana Teste');
    await _type(t, 'E-mail de login *', 'ana.teste@exemplo.com');
    await _type(t, 'Senha inicial *', 'teste1234');
    await _type(t, 'Confirmar senha *', 'teste1234');
    await _tap(t, _button);
    expect(_repo.created, hasLength(1));
    final sent = _repo.created.single;
    expect(sent.fullName, 'Ana Teste');
    expect(sent.email, 'ana.teste@exemplo.com');
    expect(sent.password, 'teste1234');
    expect(sent.responsiblePsychologistId, 'psi-1');
    // Opcionais vazios, como hoje: nulos; os de texto livre chegam '' no
    // objeto e ficam fora do envio.
    expect([
      sent.phone,
      sent.cpf,
      sent.birthDate,
      sent.gender,
      sent.relationshipStatus,
      sent.educationLevel,
      sent.hasChildren,
    ], everyElement(isNull));
    expect([
      sent.occupation,
      sent.stateBirth,
      sent.countryBirth,
      sent.religiousOrientation,
      sent.ethnicGroup,
      sent.sexualOrientation,
    ], everyElement(''));
    expect(sent.toJson(), {
      'email': 'ana.teste@exemplo.com',
      'password': 'teste1234',
      'full_name': 'Ana Teste',
      'responsible_psychologist_id': 'psi-1',
    });
    expect(find.text('Paciente cadastrado'), findsOneWidget);
    expect(find.text('Ana Teste foi criado com sucesso.'), findsOneWidget);
  });

  testWidgets('cadastro com o Perfil clínico: o envio completo', (t) async {
    await _pump(t, size: const Size(412, 3200));
    await _type(t, 'Nome completo *', ' Ana Teste ');
    await _type(t, 'E-mail de login *', 'Ana.Teste@Exemplo.com');
    await _type(t, 'Senha inicial *', 'teste1234');
    await _type(t, 'Confirmar senha *', 'teste1234');
    await _tap(t, find.text('Expandir ↓'));
    Future<void> choose(String label, String option) async {
      await _tap(
          t, find.widgetWithText(DropdownButtonFormField<String>, label));
      await t.tap(find.text(option).last);
      await _settle(t);
    }

    await choose('Gênero', 'Feminino');
    // O calendário abre há 25 anos, em 1º de janeiro: confirma essa data.
    final birth = DateTime(DateTime.now().year - 25);
    await _tap(t, find.byIcon(Icons.calendar_today_outlined));
    await _tap(t, find.text('OK'));
    await _type(t, 'Telefone', '51999990000');
    await _type(t, 'CPF', '12345678909');
    await choose('Estado civil', 'Casado(a)');
    await choose('Escolaridade', 'Mestrado');
    await _type(t, 'Ocupação', 'Ocupação fictícia');
    await _type(t, 'Estado de nascimento', 'Estado Fictício');
    await _type(t, 'País de nascimento', 'País Fictício');
    await _type(t, 'Orientação religiosa', 'Religião fictícia');
    await _type(t, 'Grupo étnico', 'Grupo fictício');
    await _type(t, 'Orientação sexual', 'Texto fictício');
    await choose('Possui filhos?', 'Sim');
    await _tap(t, _button);

    expect(_repo.created, hasLength(1));
    final sent = _repo.created.single;
    expect(sent.fullName, ' Ana Teste ');
    expect(sent.email, 'Ana.Teste@Exemplo.com');
    expect(sent.password, 'teste1234');
    expect(sent.responsiblePsychologistId, 'psi-1');
    expect(sent.phone, '51999990000');
    expect(sent.cpf, '12345678909');
    expect(sent.birthDate, birth);
    expect(sent.gender, 'Feminino');
    expect(sent.relationshipStatus, 'Casado(a)');
    expect(sent.educationLevel, 'Mestrado');
    expect(sent.occupation, 'Ocupação fictícia');
    expect(sent.stateBirth, 'Estado Fictício');
    expect(sent.countryBirth, 'País Fictício');
    expect(sent.religiousOrientation, 'Religião fictícia');
    expect(sent.ethnicGroup, 'Grupo fictício');
    expect(sent.sexualOrientation, 'Texto fictício');
    expect(sent.hasChildren, isTrue);
    expect(sent.toJson(), {
      'email': 'ana.teste@exemplo.com',
      'password': 'teste1234',
      'full_name': 'Ana Teste',
      'responsible_psychologist_id': 'psi-1',
      'phone': '51999990000',
      'cpf': '12345678909',
      'birth_date': '${birth.year}-01-01',
      'gender': 'Feminino',
      'relationship_status': 'Casado(a)',
      'education_level': 'Mestrado',
      'occupation': 'Ocupação fictícia',
      'state_birth': 'Estado Fictício',
      'country_birth': 'País Fictício',
      'religious_orientation': 'Religião fictícia',
      'ethnic_group': 'Grupo fictício',
      'sexual_orientation': 'Texto fictício',
      'has_children': true,
    });
    expect(t.takeException(), isNull);
  });

  for (final dark in [false, true]) {
    testWidgets(
        '360 px e texto 1,3: botão fixo sem cobrir o fim '
        '(${dark ? 'escuro' : 'claro'})', (t) async {
      await _pump(t, size: const Size(360, 640), scale: 1.3, dark: dark);
      expect(t.takeException(), isNull);
      final before = t.getRect(_button);
      await _tap(t, _button);
      expect(t.takeException(), isNull, reason: 'erros');
      await _tap(t, find.text('Expandir ↓'));
      expect(t.takeException(), isNull, reason: 'perfil');
      for (var i = 0; i < 6; i++) {
        await t.drag(_list, const Offset(0, -700));
        await _settle(t, 6);
        expect(t.takeException(), isNull, reason: 'rolagem $i');
      }
      expect(t.getRect(_button), before);
      expect(t.getRect(find.text('Dra. Helena Exemplo')).bottom,
          lessThanOrEqualTo(t.getRect(_dock).top));
      expect(
          t
              .getSize(find.descendant(
                  of: _dock, matching: find.byType(FilledButton)))
              .height,
          greaterThanOrEqualTo(48));
    });
  }

  testWidgets('tela larga (web): dois por linha e o botão no pé, à direita',
      (t) async {
    await _pump(t, size: const Size(1366, 768));
    final name = t.getRect(_field('Nome completo *'));
    final email = t.getRect(_field('E-mail de login *'));
    expect(email.top, name.top);
    expect(email.left, greaterThan(name.right));
    final button = t.getRect(
        find.descendant(of: _dock, matching: find.byType(FilledButton)));
    expect(button.width, lessThan(400));
    expect(button.right, closeTo(1366 - 40, 1));
    expect(button.bottom, greaterThan(768 - 30));
    await _tap(t, find.text('Expandir'));
    expect(t.getTopLeft(find.text('CPF')).dy,
        t.getTopLeft(find.text('Telefone')).dy);
    expect(t.takeException(), isNull);
  });

  testWidgets('leitor de tela: olho das senhas, expandir e cadastrar',
      (t) async {
    final semantics = t.ensureSemantics();
    await _pump(t, size: const Size(412, 1600));
    expect(find.bySemanticsLabel('Mostrar senha'), findsNWidgets(2));
    await t.tap(find.byIcon(Icons.visibility_off_outlined).first);
    await _settle(t);
    expect(find.bySemanticsLabel('Ocultar senha'), findsOneWidget);
    expect(find.bySemanticsLabel('Mostrar senha'), findsOneWidget);
    expect(find.bySemanticsLabel('Cadastrar paciente'), findsOneWidget);
    expect(find.bySemanticsLabel('Expandir ↓'), findsOneWidget);
    expect(find.bySemanticsLabel('0/4'), findsWidgets);
    semantics.dispose();
  });

  testWidgets('reduzir movimento: abrir, errar e recolher sem quebrar',
      (t) async {
    await _pump(t, size: const Size(412, 1600), still: true);
    await _tap(t, find.text('Expandir ↓'));
    expect(find.text('CPF'), findsOneWidget);
    expect(find.byType(AnimatedSize), findsNothing);
    await _tap(t, _button);
    expect(find.text('Informe o nome'), findsOneWidget);
    await _tap(t, find.text('Recolher ↑'));
    expect(find.text('CPF'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
