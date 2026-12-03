import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/models/app_user.dart';
import 'package:aquaqueu/services/auth_service.dart';
import 'package:aquaqueu/services/user_service.dart';
import 'package:aquaqueu/auth/auth_provider.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    required this.user,
    required this.onUserChanged,
    required this.onViewOrders,
    required this.onLogout,
    super.key,
  });

  final AppUser user;
  final Future<void> Function(AppUser) onUserChanged;
  final VoidCallback onViewOrders;
  final Future<void> Function() onLogout;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late AppUser _user = widget.user;

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user != widget.user) _user = widget.user;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.medium,
        AppSpacing.large,
        AppSpacing.medium,
        AppSpacing.large,
      ),
      children: [
        Text('My Profile', style: theme.textTheme.headlineSmall),
        const SizedBox(height: AppSpacing.medium),
        Card(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(AppSpacing.medium),
                child: Column(
                  children: [
                    const CircleAvatar(
                      radius: 36,
                      backgroundColor: AppColors.lightBlue,
                      child: Icon(
                        Icons.person_rounded,
                        size: 38,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.small),
                    Text(_user.fullName, style: theme.textTheme.titleLarge),
                    const SizedBox(height: AppSpacing.xSmall),
                    Text(_user.email, style: theme.textTheme.bodyMedium),
                    const SizedBox(height: AppSpacing.xSmall),
                    Text(_user.phoneNumber, style: theme.textTheme.bodySmall),
                    const SizedBox(height: AppSpacing.small),
                    Text(
                      _user.address,
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.large),
        Text('Account', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.small),
        _ProfileMenuItem(
          icon: Icons.person_outline,
          title: 'Personal Information',
          onTap: _editPersonalInformation,
        ),
        _ProfileMenuItem(
          icon: Icons.location_on_outlined,
          title: 'Delivery Address',
          onTap: _editAddress,
        ),
        _ProfileMenuItem(
          icon: Icons.receipt_long_outlined,
          title: 'My Orders',
          onTap: widget.onViewOrders,
        ),
        _ProfileMenuItem(
          icon: Icons.lock_reset_rounded,
          title: 'Change Password',
          onTap: _changePassword,
        ),
        _ProfileMenuItem(
          icon: Icons.info_outline,
          title: 'About AquaQueue',
          onTap: _showAbout,
        ),
        const SizedBox(height: AppSpacing.small),
        OutlinedButton.icon(
          onPressed: _confirmLogout,
          icon: const Icon(Icons.logout_rounded),
          label: const Text('Log Out'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.error,
            side: const BorderSide(color: AppColors.error),
            minimumSize: const Size.fromHeight(48),
          ),
        ),
        const SizedBox(height: AppSpacing.medium),
        Text(
          'Your profile is saved to your AquaQueue account.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Future<void> _editPersonalInformation() async {
    await showDialog<void>(
      context: context,
      builder: (_) =>
          _PersonalInformationDialog(user: _user, onSave: _saveProfile),
    );
  }

  Future<void> _editAddress() async {
    await showDialog<void>(
      context: context,
      builder: (_) => _DeliveryAddressDialog(user: _user, onSave: _saveProfile),
    );
  }

  Future<void> _changePassword() async {
    final sent = await context.read<AuthProvider>().sendPasswordResetEmail(
      _user.email,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          sent
              ? 'A secure password-reset link was sent to ${_user.email}.'
              : 'The password-reset email could not be sent.',
        ),
      ),
    );
  }

  Future<bool> _saveProfile(AppUser updated) async {
    try {
      await widget.onUserChanged(updated);
      if (!mounted) return false;
      setState(() => _user = updated);
      Navigator.of(context, rootNavigator: true).pop();
      return true;
    } on UserServiceFailure catch (error) {
      if (!mounted) return false;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
      return false;
    }
  }

  void _showAbout() {
    showAboutDialog(
      context: context,
      applicationName: 'AquaQueue',
      applicationVersion: 'Customer app',
      applicationIcon: const Icon(
        Icons.water_drop_rounded,
        color: AppColors.primary,
      ),
      children: const [Text('Refill. Book. Relax.')],
    );
  }

  Future<void> _confirmLogout() async {
    final shouldLogout = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('Return to the AquaQueue sign-in screen?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Log Out'),
          ),
        ],
      ),
    );
    if (shouldLogout == true) {
      try {
        await widget.onLogout();
      } on AuthFailure catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message)));
      }
    }
  }
}

class _PersonalInformationDialog extends StatefulWidget {
  const _PersonalInformationDialog({required this.user, required this.onSave});

  final AppUser user;
  final Future<bool> Function(AppUser) onSave;

  @override
  State<_PersonalInformationDialog> createState() =>
      _PersonalInformationDialogState();
}

class _PersonalInformationDialogState
    extends State<_PersonalInformationDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nameController = TextEditingController(
    text: widget.user.fullName,
  );
  late final _phoneController = TextEditingController(
    text: widget.user.phoneNumber,
  );
  bool _isSaving = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);
    final saved = await widget.onSave(
      widget.user.copyWith(
        fullName: _nameController.text.trim(),
        phoneNumber: _phoneController.text.trim(),
      ),
    );
    if (mounted && !saved) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Personal Information'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const ValueKey('profile-name-input'),
                controller: _nameController,
                decoration: const InputDecoration(labelText: 'Full name'),
                validator: _requiredProfileField,
              ),
              const SizedBox(height: AppSpacing.small),
              TextFormField(
                key: const ValueKey('profile-phone-input'),
                controller: _phoneController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Phone'),
                validator: _requiredProfileField,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const ValueKey('profile-save-button'),
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

class _DeliveryAddressDialog extends StatefulWidget {
  const _DeliveryAddressDialog({required this.user, required this.onSave});

  final AppUser user;
  final Future<bool> Function(AppUser) onSave;

  @override
  State<_DeliveryAddressDialog> createState() => _DeliveryAddressDialogState();
}

class _DeliveryAddressDialogState extends State<_DeliveryAddressDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _addressController = TextEditingController(
    text: widget.user.address,
  );
  bool _isSaving = false;

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving || !(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _isSaving = true);
    final saved = await widget.onSave(
      widget.user.copyWith(address: _addressController.text.trim()),
    );
    if (mounted && !saved) setState(() => _isSaving = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delivery Address'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          key: const ValueKey('profile-address-input'),
          controller: _addressController,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Complete address'),
          validator: _requiredProfileField,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _isSaving ? null : _save,
          child: _isSaving
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Save'),
        ),
      ],
    );
  }
}

String? _requiredProfileField(String? value) =>
    value == null || value.trim().isEmpty ? 'This field is required.' : null;

class _ProfileMenuItem extends StatelessWidget {
  const _ProfileMenuItem({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: AppColors.primary),
      title: Text(title, style: Theme.of(context).textTheme.bodyLarge),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}
