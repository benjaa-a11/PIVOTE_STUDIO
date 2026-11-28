import 'package:flutter/material.dart';
import 'package:pivote/features/auth/presentation/screens/auth_v5_screen.dart';

/// Pantalla de Registro / Crear cuenta — **Pivote v5.0**.
class SignUpScreen extends StatelessWidget {
  const SignUpScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const AuthV5Screen(initialMode: AuthV5Mode.signup);
  }
}
