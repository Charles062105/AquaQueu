import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'package:aquaqueu/shared.dart';
import 'package:aquaqueu/widgets/app_button.dart';
import 'package:aquaqueu/widgets/app_text_field.dart';
import 'package:aquaqueu/services/auth_service.dart';
import 'package:aquaqueu/auth/auth_provider.dart';

class ProfileRecoveryScreen extends StatefulWidget {
  const ProfileRecoveryScreen({
    required this.message,
    required this.canCreateProfile,
    required this.onComplete,
    required this.onRetry,
    required this.onLogout,
    super.key,
  });

  final String message;
  final bool canCreateProfile;
  final Future<bool> Function(
    String fullName,
    String phoneNumber,
    String address,
  )
  onComplete;
  final Future<void> Function() onRetry;
  final Future<void> Function() onLogout;

  @override
  State<ProfileRecoveryScreen> createState() => _ProfileRecoveryScreenState();
}

class _ProfileRecoveryScreenState extends State<ProfileRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _addressController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _addressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.canCreateProfile ? 'Complete your profile' : 'Account issue',
        ),
        actions: [
          TextButton(
            onPressed: auth.isSubmitting ? null : _logout,
            child: const Text('Log out'),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.mediumLarge),
            children: [
              Text(
                widget.canCreateProfile
                    ? 'Your account is secure. Complete your customer profile '
                          'to continue.'
                    : widget.message,
                style: theme.textTheme.bodyLarge,
              ),
              if (widget.canCreateProfile) ...[
                const SizedBox(height: AppSpacing.medium),
                AppTextField(
                  label: 'Full name',
                  controller: _nameController,
                  prefixIcon: Icons.person_outline,
                  validator: AppValidators.requiredField,
                ),
                const SizedBox(height: AppSpacing.smallMedium),
                AppTextField(
                  label: 'Phone number',
                  controller: _phoneController,
                  prefixIcon: Icons.phone_outlined,
                  keyboardType: TextInputType.phone,
                  validator: AppValidators.requiredField,
                ),
                const SizedBox(height: AppSpacing.smallMedium),
                AppTextField(
                  label: 'Delivery address',
                  controller: _addressController,
                  prefixIcon: Icons.location_on_outlined,
                  validator: AppValidators.requiredField,
                ),
              ],
              if (auth.errorMessage != null) ...[
                const SizedBox(height: AppSpacing.smallMedium),
                Text(
                  auth.errorMessage!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: AppSpacing.medium),
              if (widget.canCreateProfile)
                AppButton(
                  label: 'Save customer profile',
                  isLoading: auth.isSubmitting,
                  onPressed: _completeProfile,
                )
              else ...[
                AppButton(
                  label: 'Try again',
                  isLoading: auth.isSubmitting,
                  onPressed: widget.onRetry,
                ),
                const SizedBox(height: AppSpacing.small),
                AppButton(
                  label: 'Log out',
                  type: AppButtonType.secondary,
                  onPressed: auth.isSubmitting ? null : widget.onLogout,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _logout() async {
    try {
      await widget.onLogout();
    } on AuthFailure catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.message)));
    }
  }

  Future<void> _completeProfile() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final completed = await widget.onComplete(
      _nameController.text.trim(),
      _phoneController.text.trim(),
      _addressController.text.trim(),
    );
    if (completed && mounted) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    }
  }
}
