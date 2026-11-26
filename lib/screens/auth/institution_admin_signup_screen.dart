import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../models/enums.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";

class InstitutionAdminSignupScreen extends ConsumerStatefulWidget {
  const InstitutionAdminSignupScreen({super.key});

  @override
  ConsumerState<InstitutionAdminSignupScreen> createState() =>
      _InstitutionAdminSignupScreenState();
}

class _InstitutionAdminSignupScreenState
    extends ConsumerState<InstitutionAdminSignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _orgCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _orgCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      // AuthService.signUp writes the account as pendingVerification for the
      // institutionAdmin role, and login is blocked until a super admin approves
      // it. The organisation name is held in the private document's
      // pendingInstitutionName until then; respondToInstitutionAdminSignup reads it
      // to create the real /institutions/{id} document on approval.
      await ref.read(authServiceProvider).signUp(
            email: _emailCtrl.text.trim(),
            password: _passwordCtrl.text,
            displayName: _nameCtrl.text.trim(),
            role: UserRole.institutionAdmin,
            pendingInstitutionName: _orgCtrl.text.trim(),
          );

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const _PendingApprovalScreen()),
        (route) => false,
      );
    } catch (e) {
      setState(() => _error = "Something went wrong: $e");
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Partner as an institution")),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Tell us about your institution", style: AshrayType.screenTitle),
                const SizedBox(height: 6),
                Text(
                  "A member of our team reviews every institution account "
                  "before it goes live.",
                  style: AshrayType.body2,
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: "Your name"),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? "Please enter your name" : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _orgCtrl,
                  decoration: const InputDecoration(labelText: "Institution name"),
                  validator: (v) => (v == null || v.trim().isEmpty)
                      ? "Please enter your institution's name"
                      : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(labelText: "Work email"),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) =>
                      (v == null || !v.contains("@")) ? "Enter a valid email" : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordCtrl,
                  decoration: const InputDecoration(labelText: "Password"),
                  obscureText: true,
                  validator: (v) =>
                      (v == null || v.length < 8) ? "At least 8 characters" : null,
                ),
                if (_error != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _error!,
                    style: AshrayType.body2.copyWith(color: AshrayColors.urgent),
                  ),
                ],
                const SizedBox(height: 28),
                ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text("Submit for review"),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingApprovalScreen extends StatelessWidget {
  const _PendingApprovalScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.hourglass_top_rounded,
                size: 48,
                color: AshrayColors.marigold,
              ),
              const SizedBox(height: 20),
              Text(
                "Your account is being reviewed",
                style: AshrayType.screenTitle,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                "We'll email you as soon as your institution account is "
                "approved. This usually doesn't take long.",
                style: AshrayType.body2,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
