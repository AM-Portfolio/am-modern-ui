import 'package:am_auth_ui/am_auth_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'account/account_shell.dart';

/// Shared central user account page for AM internal portals.
class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key, this.redirectUrl});

  final String? redirectUrl;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        if (state is AuthLoading || state is AuthInitial) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (state is! Authenticated) {
          return Scaffold(
            appBar: AppBar(title: const Text('Account')),
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('You are not signed in.'),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () {
                      final target = Uri(
                        path: '/login',
                        queryParameters: {'redirect': Uri.base.toString()},
                      ).toString();
                      context.go(target);
                    },
                    child: const Text('Sign In'),
                  ),
                ],
              ),
            ),
          );
        }

        return AccountShell(user: state.user, redirectUrl: redirectUrl);
      },
    );
  }
}
