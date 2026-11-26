import "dart:io";

import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../models/enums.dart";
import "../../memory/memory_config.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/institution_picker.dart";
import "../../widgets/upload_tile.dart";
import "../requester/requester_home_screen.dart";

class RequesterSignupScreen extends ConsumerStatefulWidget {
  const RequesterSignupScreen({super.key});

  @override
  ConsumerState<RequesterSignupScreen> createState() =>
      _RequesterSignupScreenState();
}

class _RequesterSignupScreenState extends ConsumerState<RequesterSignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  File? _certFile;
  String? _institutionId;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final requireDocument = !ref.read(memoryBackendProvider);
    if (requireDocument && _certFile == null) {
      setState(() => _error = "Please upload your disability certificate to continue.");
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final auth = ref.read(authServiceProvider);
      final user = await auth.signUp(
        email: _emailCtrl.text.trim(),
        password: _passwordCtrl.text,
        displayName: _nameCtrl.text.trim(),
        role: UserRole.requester,
        institutionId: _institutionId,
      );

      final certificate = _certFile;
      if (certificate != null) {
        await ref.read(storageServiceProvider).uploadDisabilityCertificate(
              uid: user.id,
              file: certificate,
              filename: "certificate${certificate.path.substring(certificate.path.lastIndexOf('.'))}",
            );
      }

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const RequesterHomeScreen()),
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
      appBar: AppBar(title: const Text("Find support")),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "A little about you",
                  style: AshrayType.screenTitle,
                ),
                const SizedBox(height: 6),
                Text(
                  "We ask for your certificate once, up front, so matching "
                  "never slows you down later.",
                  style: AshrayType.body2,
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: "Full name"),
                  textInputAction: TextInputAction.next,
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? "Please enter your name" : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(labelText: "Email"),
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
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
                const SizedBox(height: 20),
                UploadTile(
                  label: "Disability certificate",
                  helperText: "PDF or photo. Only you and your institution admin can see this.",
                  selectedFile: _certFile,
                  onFileSelected: (f) => setState(() => _certFile = f),
                ),
                const SizedBox(height: 20),
                InstitutionPicker(
                  value: _institutionId,
                  onChanged: (v) => setState(() => _institutionId = v),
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
                      : const Text("Create account"),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
