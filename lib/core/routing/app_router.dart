import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../features/auth/presentation/pages/login_page.dart';
import '../../features/home/presentation/pages/home_page.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';

class AppRouter extends StatelessWidget {
  const AppRouter({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<AuthProvider>(
      builder: (context, authProvider, _) {
        if (authProvider.isAuthenticated) {
          return Navigator(
            pages: [
              MaterialPage<void>(
                child: HomePage(key: const ValueKey('home')),
              ),
            ],
            onDidRemovePage: (page) {},
          );
        } else {
          return Navigator(
            pages: [
              MaterialPage<void>(
                child: LoginPage(key: const ValueKey('login')),
              ),
            ],
            onDidRemovePage: (page) {},
          );
        }
      },
    );
  }
}
