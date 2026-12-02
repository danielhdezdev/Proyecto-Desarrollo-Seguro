import 'package:flutter/foundation.dart';

import '../api/api_client.dart';
import '../api/clinic_api.dart';
import '../models/current_user.dart';

class SessionController extends ChangeNotifier {
  SessionController({
    this.startAction,
    this.signInAction,
    this.signOutAction,
    this.clinic,
    CurrentUser? initialUser,
  }) : user = initialUser,
       ready = startAction == null;

  final Future<CurrentUser?> Function()? startAction;
  final Future<CurrentUser?> Function()? signInAction;
  final Future<void> Function()? signOutAction;
  final ClinicApi? clinic;

  CurrentUser? user;
  String? error;
  bool ready;
  bool busy = false;

  Future<void> start() async {
    if (startAction == null) {
      ready = true;
      notifyListeners();
      return;
    }
    try {
      user = await startAction!();
      error = null;
    } on ApiException catch (exception) {
      user = null;
      error = exception.message;
    } catch (_) {
      user = null;
      error = 'No se pudo restaurar la sesión.';
    } finally {
      ready = true;
      notifyListeners();
    }
  }

  Future<void> signIn() async {
    if (busy || signInAction == null) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      user = await signInAction!();
      error = user == null ? 'No se completó el inicio de sesión.' : null;
    } on ApiException catch (exception) {
      user = null;
      error = exception.message;
    } catch (_) {
      user = null;
      error = 'No se pudo iniciar sesión.';
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> signOut() async {
    user = null;
    error = null;
    notifyListeners();
    await signOutAction?.call();
  }
}
