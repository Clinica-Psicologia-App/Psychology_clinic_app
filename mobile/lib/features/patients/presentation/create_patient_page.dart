import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_animations.dart';
import '../../../shared/utils/brazil_validators.dart';
import '../../../shared/utils/input_formatters.dart';
import '../../../shared/widgets/app_motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../shared/widgets/app_scaffold.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_kit.dart';
import '../../../shared/widgets/desktop_admin/desktop_admin_shell.dart';
import '../../../shared/widgets/desktop_psychologist/desktop_form.dart';
import '../../../shared/widgets/desktop_psychologist/desktop_psychologist_shell.dart';
import '../../../shared/widgets/error_banner.dart';
import '../../auth/providers/auth_providers.dart';
import '../../profile/domain/profile_role.dart';
import '../../profile/domain/user_profile.dart';
import '../domain/create_patient_request.dart';
import '../domain/psychologist_option.dart';
import '../providers/patients_providers.dart';
import 'patient_routes.dart';
import 'widgets/create_patient_look.dart';
import 'widgets/create_patient_widgets.dart';

class CreatePatientPage extends ConsumerStatefulWidget {
  const CreatePatientPage({super.key, required this.role});

  final ProfileRole role;

  @override
  ConsumerState<CreatePatientPage> createState() => _CreatePatientPageState();
}

/// Campos que podem ter erro de validação.
enum _Pointed { name, email, password, confirm, phone, cpf }

class _CreatePatientPageState extends ConsumerState<CreatePatientPage> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _cpfController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _occupationController = TextEditingController();
  final _stateBirthController = TextEditingController();
  final _countryBirthController = TextEditingController();
  final _religiousOrientationController = TextEditingController();
  final _ethnicGroupController = TextEditingController();
  final _sexualOrientationController = TextEditingController();

  DateTime? _birthDate;
  String? _selectedPsychologistId;
  String? _selectedGender;
  String? _selectedRelationshipStatus;
  String? _selectedEducationLevel;
  bool? _hasChildren;
  bool _submitting = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  bool _showOptionalFields = false;

  final _focus = {for (final field in _Pointed.values) field: FocusNode()};

  /// Cada aumento faz o campo tremer uma vez.
  final _shake = <_Pointed, int>{};

  /// O que muda o anel, a barra e os "conferes".
  late final _essential = Listenable.merge([
    _fullNameController,
    _emailController,
    _passwordController,
    _confirmPasswordController,
  ]);

  static const _genderOptions = [
    'Feminino',
    'Masculino',
    'Não binário',
    'Outro',
    'Prefiro não informar',
  ];
  static const _relationshipStatusOptions = [
    'Solteiro(a)',
    'Namorando',
    'Casado(a)',
    'União estável',
    'Separado(a)',
    'Divorciado(a)',
    'Viúvo(a)',
    'Prefiro não informar',
  ];
  static const _educationLevelOptions = [
    'Ensino fundamental incompleto',
    'Ensino fundamental completo',
    'Ensino médio incompleto',
    'Ensino médio completo',
    'Ensino superior incompleto',
    'Ensino superior completo',
    'Pós-graduação',
    'Mestrado',
    'Doutorado',
    'Prefiro não informar',
  ];

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _cpfController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _occupationController.dispose();
    _stateBirthController.dispose();
    _countryBirthController.dispose();
    _religiousOrientationController.dispose();
    _ethnicGroupController.dispose();
    _sexualOrientationController.dispose();
    for (final node in _focus.values) {
      node.dispose();
    }
    super.dispose();
  }

  bool get _isAdmin => false;

  // ── Regras dos campos (as mesmas de sempre) ──────────────────────────────

  static String? _validateName(String? v) =>
      v == null || v.trim().isEmpty ? 'Informe o nome' : null;

  static String? _validateEmail(String? v) {
    if (v == null || v.trim().isEmpty) {
      return 'Informe o e-mail';
    }
    if (!v.contains('@')) return 'E-mail inválido';
    return null;
  }

  static String? _validatePassword(String? v) {
    if (v == null || v.length < 8) {
      return 'Senha com pelo menos 8 caracteres';
    }
    return null;
  }

  String? _validateConfirm(String? v) {
    if (v != _passwordController.text) {
      return 'As senhas não coincidem';
    }
    return null;
  }

  bool get _nameOk => _validateName(_fullNameController.text) == null;
  bool get _emailOk => _validateEmail(_emailController.text) == null;
  bool get _passwordOk => _validatePassword(_passwordController.text) == null;
  // Duas senhas vazias "coincidem": só conta com a senha válida.
  bool get _confirmOk =>
      _passwordOk && _validateConfirm(_confirmPasswordController.text) == null;

  int get _essentialDone =>
      [_nameOk, _emailOk, _passwordOk, _confirmOk].where((ok) => ok).length;

  /// Cadastrar: com erro, leva ao primeiro campo errado; sem erro, segue o
  /// caminho de sempre.
  void _onCreate(UserProfile profile, String psychologistId) {
    if (!_formKey.currentState!.validate()) {
      _pointToFirstError();
      return;
    }
    _submit(profile, psychologistId);
  }

  void _pointToFirstError() {
    final errors = <_Pointed, String?>{
      _Pointed.name: _validateName(_fullNameController.text),
      _Pointed.email: _validateEmail(_emailController.text),
      _Pointed.password: _validatePassword(_passwordController.text),
      _Pointed.confirm: _validateConfirm(_confirmPasswordController.text),
      if (_showOptionalFields) ...{
        _Pointed.phone: validateOptionalPhone(_phoneController.text),
        _Pointed.cpf: validateOptionalCpf(_cpfController.text),
      },
    };
    for (final entry in errors.entries) {
      if (entry.value == null) continue;
      final focus = _focus[entry.key]!;
      setState(() => _shake[entry.key] = (_shake[entry.key] ?? 0) + 1);
      focus.requestFocus();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = focus.context;
        if (!mounted || target == null || !target.mounted) return;
        Scrollable.ensureVisible(
          target,
          alignment: 0.3,
          duration: AppAnimations.resolve(context, AppAnimations.standard),
          curve: AppAnimations.standardCurve,
        );
      });
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(authControllerProvider).valueOrNull;
    final psychologistsAsync = _isAdmin
        ? ref.watch(psychologistsOptionsProvider)
        : const AsyncValue<List<PsychologistOption>>.data([]);

    final psychologistId = _isAdmin ? _selectedPsychologistId : profile?.id;

    if (widget.role == ProfileRole.psychologist &&
        inDesktopPsychologistShell(context)) {
      return _desktop(context, profile, psychologistId);
    }

    return AppScaffold(
      title: 'Novo paciente',
      accent: AppColors.blue,
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    // O respiro dos lados fica dentro da rolagem: a sombra dos
                    // cartões não é cortada.
                    padding: const EdgeInsets.all(16),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    children: [
                      // Um item só: todos os campos ficam montados e a validação
                      // vale para todos.
                      _fieldTheme(
                        MotionStaggered(
                          children: _cards(
                            profile,
                            psychologistId,
                            psychologistsAsync,
                            wide: false,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            _dock(profile, psychologistId, wide: false),
          ],
        ),
      ),
    );
  }

  // ── Desktop (>= 768 px, psicóloga) ────────────────────────────────────────

  Widget _desktop(
    BuildContext context,
    UserProfile? profile,
    String? psychologistId,
  ) {
    final metrics = DesktopAdminMetrics.of(MediaQuery.sizeOf(context).width);
    final side = metrics.tablet ? 24.0 : 40.0;

    return DesktopPsychologistFrame(
      title: 'Novo paciente',
      crumbs: [DaCrumb('Pacientes', PatientRoutes.list(widget.role))],
      body: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(side, 26, side, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1000),
                    child: _fieldTheme(
                      MotionStaggered(
                        children: _cards(
                          profile,
                          psychologistId,
                          const AsyncValue.data([]),
                          wide: true,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _dock(profile, psychologistId, wide: true),
          ],
        ),
      ),
    );
  }

  // ── Blocos (celular e desktop) ────────────────────────────────────────────

  /// O valor digitado nas caixas.
  Widget _fieldTheme(Widget child) => Builder(
        builder: (context) {
          final theme = Theme.of(context);
          return Theme(
            data: theme.copyWith(
              textTheme: theme.textTheme.copyWith(
                bodyLarge: theme.textTheme.bodyLarge?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            child: child,
          );
        },
      );

  Widget _dock(
    UserProfile? profile,
    String? psychologistId, {
    required bool wide,
  }) =>
      ListenableBuilder(
        listenable: _essential,
        builder: (context, _) => CreatePatientDock(
          wide: wide,
          progress: _essentialDone / 4,
          submitting: _submitting,
          onPressed: _submitting || profile == null || psychologistId == null
              ? null
              : () => _onCreate(profile, psychologistId),
        ),
      );

  List<Widget> _cards(
    UserProfile? profile,
    String? psychologistId,
    AsyncValue<List<PsychologistOption>> psychologistsAsync, {
    required bool wide,
  }) {
    // No desktop, dois campos por linha (a mesma regra dos outros formulários).
    Widget grid(List<Widget> fields) => Padding(
          padding: const EdgeInsets.only(top: 14),
          child: wide
              ? DesktopFormGrid(runSpacing: 12, children: fields)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, field) in fields.indexed) ...[
                      if (i > 0) const SizedBox(height: 12),
                      field,
                    ],
                  ],
                ),
        );

    return [
      GuidedCard(
        icon: Icons.person_outline,
        title: 'Essencial',
        badge: const GuidedBadge('obrigatório', ok: true),
        trailing: ListenableBuilder(
          listenable: _essential,
          builder: (_, __) => ProgressRing(done: _essentialDone, total: 4),
        ),
        child: Builder(
          builder: (context) => grid([
            _nameField(context),
            _emailField(context),
            _passwordField(context),
            _confirmField(context, profile, psychologistId),
          ]),
        ),
      ),
      const SizedBox(height: 14),
      GuidedCard(
        icon: Icons.assignment_outlined,
        title: 'Perfil clínico',
        muted: true,
        badge: const GuidedBadge('opcional'),
        trailing: _expandButton(wide: wide),
        // Fechado, os campos saem da árvore.
        child: GuidedFold(
          open: _showOptionalFields,
          builder: (context) => grid([
            _genderField(context),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _birthDateField(context),
                if (_birthDate != null) _clearDateButton(context),
              ],
            ),
            _phoneField(context),
            _cpfField(context),
            _relationshipField(context),
            _educationField(context),
            _occupationField(context),
            _stateBirthField(context),
            _countryBirthField(context),
            _religionField(context),
            _ethnicField(context),
            _sexualField(context),
            _childrenField(context),
          ]),
        ),
      ),
      if (_isAdmin) ...[
        const SizedBox(height: 14),
        psychologistsAsync.when(
          loading: () => const Center(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: CircularProgressIndicator(),
            ),
          ),
          error: (_, __) => const Text('Não foi possível carregar psicólogos.'),
          data: (options) => _PsychologistDropdown(
            options: options,
            value: _selectedPsychologistId,
            onChanged: (v) => setState(() => _selectedPsychologistId = v),
          ),
        ),
      ] else if (profile != null) ...[
        const SizedBox(height: 14),
        GuidedCard(
          icon: Icons.how_to_reg_outlined,
          title: 'Responsável',
          child: Builder(
            builder: (context) {
              final theme = Theme.of(context);
              return Padding(
                // Alinhado ao título, depois do ícone.
                padding: const EdgeInsetsDirectional.only(start: 56, top: 6),
                child: MergeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Psicólogo responsável',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        profile.fullName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    ];
  }

  Widget _expandButton({required bool wide}) => Builder(
        builder: (context) {
          void toggle() =>
              setState(() => _showOptionalFields = !_showOptionalFields);
          final style = TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            foregroundColor: CreatePatientColors.of(context).link,
            textStyle: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
          );
          if (!wide) {
            return TextButton(
              style: style,
              onPressed: toggle,
              child:
                  Text(_showOptionalFields ? 'Recolher ↑' : 'Expandir ↓'),
            );
          }
          return TextButton.icon(
            style: style,
            onPressed: toggle,
            iconAlignment: IconAlignment.end,
            icon: Icon(
              _showOptionalFields ? Icons.expand_less : Icons.expand_more,
              size: 18,
            ),
            label: Text(_showOptionalFields ? 'Recolher' : 'Expandir'),
          );
        },
      );

  // ── Campos (celular e desktop) ────────────────────────────────────────────

  Widget _shaking(_Pointed field, Widget child) =>
      ShakeOnSignal(signal: _shake[field] ?? 0, child: child);

  /// Erro embaixo da caixa, no recuo dela.
  Widget _error(BuildContext context, String message) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 12),
        child: Text(
          message,
          maxLines: 3,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: CreatePatientColors.of(context).errorText,
              ),
        ),
      );

  /// "Confere" no fim da caixa, seguido do botão do olho nas senhas.
  Widget _checkSuffix(bool Function() ok, {Widget? eye}) => ListenableBuilder(
        listenable: _essential,
        builder: (_, __) => eye == null
            ? FieldCheck(ok: ok())
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [FieldCheck(ok: ok()), eye],
              ),
      );

  Widget _eye(bool obscured, VoidCallback onPressed) => IconButton(
        icon: Icon(
          obscured
              ? Icons.visibility_off_outlined
              : Icons.visibility_outlined,
          semanticLabel: obscured ? 'Mostrar senha' : 'Ocultar senha',
        ),
        onPressed: onPressed,
      );

  Widget _nameField(BuildContext context) => _shaking(
        _Pointed.name,
        TextFormField(
          controller: _fullNameController,
          focusNode: _focus[_Pointed.name],
          decoration: createPatientDecoration(
            context,
            label: 'Nome completo *',
            icon: Icons.person_outline,
            suffix: _checkSuffix(() => _nameOk),
          ),
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          validator: _validateName,
          errorBuilder: _error,
        ),
      );

  Widget _emailField(BuildContext context) => _shaking(
        _Pointed.email,
        TextFormField(
          controller: _emailController,
          focusNode: _focus[_Pointed.email],
          decoration: createPatientDecoration(
            context,
            label: 'E-mail de login *',
            icon: Icons.mail_outline,
            hint: 'paciente@exemplo.com',
            suffix: _checkSuffix(() => _emailOk),
          ),
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          validator: _validateEmail,
          errorBuilder: _error,
        ),
      );

  /// O medidor de 8 traços sob a senha, com a dica ou o erro.
  Widget _meter({String? error}) => ListenableBuilder(
        listenable: _passwordController,
        builder: (context, _) {
          final colors = CreatePatientColors.of(context);
          final ok = _passwordOk;
          return Padding(
            padding: const EdgeInsetsDirectional.only(start: 12, end: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PasswordMeter(length: _passwordController.text.length),
                const SizedBox(height: 5),
                if (error != null)
                  Text(
                    error,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: colors.errorText,
                        ),
                  )
                else
                  Row(
                    children: [
                      if (ok) ...[
                        ExcludeSemantics(
                          child: Icon(Icons.check_rounded,
                              size: 14, color: colors.successText),
                        ),
                        const SizedBox(width: 5),
                      ],
                      Flexible(
                        child: Text(
                          'Mínimo 8 caracteres',
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    fontSize: 12,
                                    color: ok
                                        ? colors.successText
                                        : Theme.of(context)
                                            .colorScheme
                                            .onSurfaceVariant,
                                  ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          );
        },
      );

  Widget _passwordField(BuildContext context) => _shaking(
        _Pointed.password,
        TextFormField(
          controller: _passwordController,
          focusNode: _focus[_Pointed.password],
          decoration: createPatientDecoration(
            context,
            label: 'Senha inicial *',
            icon: Icons.lock_outline,
            helper: _meter(),
            suffix: _checkSuffix(
              () => _passwordOk,
              eye: _eye(
                _obscurePassword,
                () => setState(() => _obscurePassword = !_obscurePassword),
              ),
            ),
          ),
          obscureText: _obscurePassword,
          textInputAction: TextInputAction.next,
          validator: _validatePassword,
          errorBuilder: (_, message) => _meter(error: message),
        ),
      );

  Widget _confirmField(
    BuildContext context,
    UserProfile? profile,
    String? psychologistId,
  ) =>
      _shaking(
        _Pointed.confirm,
        TextFormField(
          controller: _confirmPasswordController,
          focusNode: _focus[_Pointed.confirm],
          decoration: createPatientDecoration(
            context,
            label: 'Confirmar senha *',
            icon: Icons.lock_outline,
            suffix: _checkSuffix(
              () => _confirmOk,
              eye: _eye(
                _obscureConfirmPassword,
                () => setState(
                  () => _obscureConfirmPassword = !_obscureConfirmPassword,
                ),
              ),
            ),
          ),
          obscureText: _obscureConfirmPassword,
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) {
            if (!_submitting && profile != null && psychologistId != null) {
              _submit(profile, psychologistId);
            }
          },
          validator: _validateConfirm,
          errorBuilder: _error,
        ),
      );

  Widget _genderField(BuildContext context) => _SimpleDropdownField(
        decoration: createPatientDecoration(context,
            label: 'Gênero', icon: Icons.person_outline),
        value: _selectedGender,
        hint: 'Selecione',
        options: _genderOptions,
        onChanged: (value) => setState(() => _selectedGender = value),
      );

  Widget _birthDateField(BuildContext context) => InkWell(
        onTap: _pickBirthDate,
        borderRadius: BorderRadius.circular(16),
        child: InputDecorator(
          decoration: createPatientDecoration(
            context,
            label: 'Data de nascimento',
            icon: Icons.event_outlined,
            suffix: IconButton(
              icon: const Icon(Icons.calendar_today_outlined),
              onPressed: _pickBirthDate,
            ),
          ),
          child: Text(
            _birthDate == null ? '' : _formatDate(_birthDate!),
            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                  color: _birthDate == null
                      ? Theme.of(context).colorScheme.onSurfaceVariant
                      : null,
                ),
          ),
        ),
      );

  Widget _clearDateButton(BuildContext context) => Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => setState(() => _birthDate = null),
          icon: const Icon(Icons.clear, size: 16),
          label: const Text('Limpar data'),
          style: TextButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            foregroundColor: CreatePatientColors.of(context).link,
          ),
        ),
      );

  Widget _phoneField(BuildContext context) => _shaking(
        _Pointed.phone,
        TextFormField(
          controller: _phoneController,
          focusNode: _focus[_Pointed.phone],
          decoration: createPatientDecoration(context,
              label: 'Telefone',
              icon: Icons.phone_android_outlined,
              hint: '(51) 99999-9999'),
          keyboardType: TextInputType.phone,
          textInputAction: TextInputAction.next,
          inputFormatters: [BrazilPhoneInputFormatter()],
          validator: validateOptionalPhone,
          errorBuilder: _error,
        ),
      );

  Widget _cpfField(BuildContext context) => _shaking(
        _Pointed.cpf,
        TextFormField(
          controller: _cpfController,
          focusNode: _focus[_Pointed.cpf],
          decoration: createPatientDecoration(context,
              label: 'CPF',
              icon: Icons.badge_outlined,
              hint: '000.000.000-00'),
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.next,
          inputFormatters: [CpfInputFormatter()],
          validator: validateOptionalCpf,
          errorBuilder: _error,
        ),
      );

  Widget _relationshipField(BuildContext context) => _SimpleDropdownField(
        decoration: createPatientDecoration(context,
            label: 'Estado civil', icon: Icons.favorite_border),
        value: _selectedRelationshipStatus,
        hint: 'Selecione',
        options: _relationshipStatusOptions,
        onChanged: (value) =>
            setState(() => _selectedRelationshipStatus = value),
      );

  Widget _educationField(BuildContext context) => _SimpleDropdownField(
        decoration: createPatientDecoration(context,
            label: 'Escolaridade', icon: Icons.school_outlined),
        value: _selectedEducationLevel,
        hint: 'Selecione',
        options: _educationLevelOptions,
        onChanged: (value) => setState(() => _selectedEducationLevel = value),
      );

  Widget _textField(
    BuildContext context, {
    required TextEditingController controller,
    required String label,
    required IconData icon,
    String? hint,
    TextCapitalization capitalization = TextCapitalization.words,
  }) =>
      TextFormField(
        controller: controller,
        decoration: createPatientDecoration(context,
            label: label, icon: icon, hint: hint),
        textCapitalization: capitalization,
        textInputAction: TextInputAction.next,
      );

  Widget _occupationField(BuildContext context) => _textField(context,
      controller: _occupationController,
      label: 'Ocupação',
      icon: Icons.work_outline,
      hint: 'Ex.: Jornalista',
      capitalization: TextCapitalization.sentences);

  Widget _stateBirthField(BuildContext context) => _textField(context,
      controller: _stateBirthController,
      label: 'Estado de nascimento',
      icon: Icons.place_outlined,
      hint: 'Ex.: Rio Grande do Sul');

  Widget _countryBirthField(BuildContext context) => _textField(context,
      controller: _countryBirthController,
      label: 'País de nascimento',
      icon: Icons.public,
      hint: 'Ex.: Brasil');

  Widget _religionField(BuildContext context) => _textField(context,
      controller: _religiousOrientationController,
      label: 'Orientação religiosa',
      icon: Icons.star_border);

  Widget _ethnicField(BuildContext context) => _textField(context,
      controller: _ethnicGroupController,
      label: 'Grupo étnico',
      icon: Icons.groups_outlined);

  Widget _sexualField(BuildContext context) => _textField(context,
      controller: _sexualOrientationController,
      label: 'Orientação sexual',
      icon: Icons.person_outline,
      capitalization: TextCapitalization.sentences);

  Widget _childrenField(BuildContext context) => _SimpleDropdownField(
        decoration: createPatientDecoration(context,
            label: 'Possui filhos?', icon: Icons.sentiment_satisfied_outlined),
        value: switch (_hasChildren) {
          true => 'Sim',
          false => 'Não',
          null => null,
        },
        hint: 'Selecione',
        options: const ['Sim', 'Não'],
        onChanged: (value) => setState(
          () => _hasChildren = switch (value) {
            'Sim' => true,
            'Não' => false,
            _ => null,
          },
        ),
      );

  Future<void> _pickBirthDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthDate ?? DateTime(now.year - 25),
      firstDate: DateTime(1920),
      lastDate: now,
      locale: const Locale('pt', 'BR'),
      helpText: 'Data de nascimento',
      cancelText: 'Cancelar',
      confirmText: 'OK',
    );
    if (picked != null) {
      setState(() => _birthDate = picked);
    }
  }

  Future<void> _submit(UserProfile profile, String psychologistId) async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _submitting = true);

    final phoneDigits = digitsOnly(_phoneController.text);
    final cpfDigits = digitsOnly(_cpfController.text);

    try {
      final patient = await ref.read(createPatientProvider.notifier).submit(
            CreatePatientRequest(
              email: _emailController.text,
              password: _passwordController.text,
              fullName: _fullNameController.text,
              responsiblePsychologistId: psychologistId,
              phone: phoneDigits.isEmpty ? null : phoneDigits,
              cpf: cpfDigits.isEmpty ? null : cpfDigits,
              birthDate: _birthDate,
              gender: _selectedGender,
              relationshipStatus: _selectedRelationshipStatus,
              educationLevel: _selectedEducationLevel,
              occupation: _occupationController.text,
              stateBirth: _stateBirthController.text,
              countryBirth: _countryBirthController.text,
              religiousOrientation: _religiousOrientationController.text,
              ethnicGroup: _ethnicGroupController.text,
              sexualOrientation: _sexualOrientationController.text,
              hasChildren: _hasChildren,
            ),
          );

      if (!mounted) return;

      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Paciente cadastrado'),
          content: Text(
            '${patient.fullName} foi criado com sucesso.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );

      if (!mounted) return;
      context.go(PatientRoutes.detail(widget.role, patient.id));
    } catch (e) {
      if (mounted) showErrorBanner(context, e);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _formatDate(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d/$m/${date.year}';
  }
}

class _SimpleDropdownField extends StatelessWidget {
  const _SimpleDropdownField({
    required this.decoration,
    required this.value,
    required this.hint,
    required this.options,
    required this.onChanged,
  });

  final InputDecoration decoration;
  final String? value;
  final String hint;
  final List<String> options;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: decoration,
      icon: const Icon(Icons.expand_more_rounded),
      style: Theme.of(context).textTheme.bodyLarge,
      hint: Text(hint),
      items: options
          .map(
            (option) => DropdownMenuItem<String>(
              value: option,
              child: Text(option),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
  }
}

class _PsychologistDropdown extends StatelessWidget {
  const _PsychologistDropdown({
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<PsychologistOption> options;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) {
      return const Text('Nenhum psicólogo ativo na clínica.');
    }

    return DropdownButtonFormField<String>(
      key: ValueKey(value),
      isExpanded: true,
      initialValue: value,
      decoration: InputDecoration(
        labelText: 'Psicólogo responsável *',
        border: const OutlineInputBorder(),
        filled: true,
        fillColor: Theme.of(context)
            .colorScheme
            .surfaceContainerHighest
            .withValues(alpha: 0.35),
      ),
      hint: const Text('Selecione'),
      items: options
          .map(
            (p) => DropdownMenuItem(
              value: p.id,
              child: _PsychologistMenuItem(option: p),
            ),
          )
          .toList(),
      selectedItemBuilder: (context) => options
          .map(
            (p) => Align(
              alignment: Alignment.centerLeft,
              child: Text(
                p.fullName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: onChanged,
      validator: (v) => v == null ? 'Selecione o psicólogo' : null,
    );
  }
}

class _PsychologistMenuItem extends StatelessWidget {
  const _PsychologistMenuItem({required this.option});

  final PsychologistOption option;

  @override
  Widget build(BuildContext context) {
    final email = option.email;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          option.fullName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        if (email != null && email.isNotEmpty)
          Text(
            email,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        Text(
          option.accessSummary,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: option.canAssignNewPatient
                    ? Theme.of(context).colorScheme.primary
                    : Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}
