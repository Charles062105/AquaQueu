import 'package:flutter/material.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/models/app_user.dart';

class AdminProfileScreen extends StatelessWidget {
  const AdminProfileScreen({
    required this.user,
    required this.onLogout,
    super.key,
  });

  final AppUser user;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.medium),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.large),
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 38,
                  backgroundColor: AppColors.lightBlue,
                  child: Icon(
                    Icons.admin_panel_settings_rounded,
                    size: 40,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: AppSpacing.small),
                Text(
                  user.fullName,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(user.email),
                const SizedBox(height: AppSpacing.xSmall),
                const Chip(
                  label: Text('Administrator'),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.medium),
        const ListTile(
          leading: Icon(Icons.security_outlined),
          title: Text('Role-based access'),
          subtitle: Text(
            'Administrator permissions are enforced by Firebase Authentication and Firestore rules.',
          ),
        ),
        const SizedBox(height: AppSpacing.medium),
        OutlinedButton.icon(
          onPressed: () => _confirmLogout(context),
          icon: const Icon(Icons.logout),
          label: const Text('Log out'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            minimumSize: const Size.fromHeight(48),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('Return to the AquaQueue sign-in screen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed == true) await onLogout();
  }
}
