import 'package:flutter/material.dart';
import 'package:pivote/features/auth/presentation/screens/auth_v5_screen.dart';

/// Pantalla de Inicio de Sesión — **Pivote v5.0**.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AuthV5Screen(initialMode: AuthV5Mode.login);
  }
}
