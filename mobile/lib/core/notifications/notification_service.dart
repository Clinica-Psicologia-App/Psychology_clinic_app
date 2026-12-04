import 'dart:ui' show DartPluginRegistrant;

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Color;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'push_recipient_marker.dart';

/// Handler de background — precisa ser top-level (fora de qualquer classe).
/// Roda em outro isolate, sem o app.
@pragma('vm:entry-point')
Future<void> _backgroundMessageHandler(RemoteMessage message) async {
  DartPluginRegistrant.ensureInitialized();
  await NotificationService.onBackgroundMessage(message);
}

/// O aviso é de quem está logado neste aparelho?
bool isPushForLoggedUser(Map<String, dynamic> data, String? loggedUserId) =>
    loggedUserId != null &&
    loggedUserId.isNotEmpty &&
    data['recipient_profile_id'] == loggedUserId;

/// Serviço de notificações push: configura FCM e notificações locais.
///
/// Inicializado uma vez em [main] antes do [runApp]. Expõe [tokenStream]
/// para que o restante do app registre o token no Supabase.
abstract final class NotificationService {
  static final _localNotifications = FlutterLocalNotificationsPlugin();

  static const _androidChannel = AndroidNotificationChannel(
    'esquemacore_default',
    'EsquemaCore',
    description: 'Notificações do EsquemaCore',
    importance: Importance.high,
  );

  static const _initSettings = InitializationSettings(
    android: AndroidInitializationSettings('ic_notification'),
    iOS: DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    ),
  );

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Stream<String> get tokenStream =>
      kIsWeb ? const Stream<String>.empty() : FirebaseMessaging.instance.onTokenRefresh;

  static Future<void> initialize() async {
    if (kIsWeb) return;
    // Registra o handler de background antes de qualquer outra coisa.
    FirebaseMessaging.onBackgroundMessage(_backgroundMessageHandler);

    // Cria canal Android (necessário para Android 8+).
    await _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(_androidChannel);

    // Inicializa flutter_local_notifications.
    // No iOS a permissão é pedida pelo FirebaseMessaging (abaixo).
    await _localNotifications.initialize(_initSettings);

    // Solicita permissão (Android 13+ / iOS).
    await FirebaseMessaging.instance.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // Exibe notificação local quando o app está em foreground.
    FirebaseMessaging.onMessage.listen(onForegroundMessage);
  }

  static Future<String?> getToken() async =>
      kIsWeb ? null : FirebaseMessaging.instance.getToken();

  static Future<void> deleteToken() async {
    if (kIsWeb) return;
    await FirebaseMessaging.instance.deleteToken();
  }

  /// Há uma limpeza da barra que não foi confirmada. Só um sim/não.
  static const _barPendingKey = 'push_bar_clear_pending';

  /// Tira da barra todos os avisos já mostrados: eram de quem saiu. Melhor
  /// esforço: uma falha não sobe, e fica anotada para a próxima abertura.
  static Future<void> cancelShown() async {
    if (kIsWeb) return;
    await _setBarPending(true);
    try {
      await _localNotifications.cancelAll();
    } catch (_) {
      return;
    }
    await _setBarPending(false);
  }

  /// Repete a limpeza que ficou por confirmar, se houver.
  static Future<void> retryCancelShown() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!(prefs.getBool(_barPendingKey) ?? false)) return;
    } catch (_) {
      return;
    }
    await cancelShown();
  }

  static Future<void> _setBarPending(bool pending) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_barPendingKey, pending);
    } catch (_) {
      // Sem disco: nada a repetir depois.
    }
  }

  /// No Android o servidor manda só dados, e é o app que decide mostrar: só
  /// para quem está logado aqui. Fora do Android nada mudou (o sistema mostra
  /// em segundo plano).
  @visibleForTesting
  static Future<void> onBackgroundMessage(RemoteMessage message) async {
    if (!_isAndroid) return;
    await _showForRecipient(message, initialize: true);
  }

  @visibleForTesting
  static Future<void> onForegroundMessage(RemoteMessage message) async {
    if (_isAndroid) return _showForRecipient(message);
    final n = message.notification;
    if (n == null) return;
    await _show(message.hashCode, n.title, n.body);
  }

  /// Aviso de outra conta, sem ninguém logado ou sem destinatário: descartado
  /// em silêncio.
  static Future<void> _showForRecipient(
    RemoteMessage message, {
    bool initialize = false,
  }) async {
    final data = message.data;
    final title = data['title'] as String?;
    final body = data['body'] as String?;
    if (title == null && body == null) return;
    // O isolate de segundo plano não passou por [initialize].
    if (initialize) await _localNotifications.initialize(_initSettings);
    // Lido por último, colado ao show: a conta pode ter saído enquanto isso.
    final logged = await const PushRecipientMarker().read();
    if (!isPushForLoggedUser(data, logged)) return;
    await _show(message.hashCode, title, body);
  }

  /// Tocar só abre o app. Na tela bloqueada com senha, nada aparece; o texto
  /// completo fica para o aparelho desbloqueado.
  static Future<void> _show(int id, String? title, String? body) =>
      _localNotifications.show(
        id,
        title,
        body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            _androidChannel.id,
            _androidChannel.name,
            channelDescription: _androidChannel.description,
            importance: Importance.high,
            priority: Priority.high,
            visibility: NotificationVisibility.secret,
            styleInformation: BigTextStyleInformation(body ?? ''),
            icon: 'ic_notification',
            color: const Color(0xFF00B2A9),
          ),
        ),
      );
}
