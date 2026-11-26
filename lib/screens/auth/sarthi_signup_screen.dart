import "dart:io";

import "package:flutter/material.dart";
import "package:flutter_riverpod/flutter_riverpod.dart";

import "../../core/coverage_zones.dart";
import "../../models/enums.dart";
import "../../models/provider_model.dart";
import "../../memory/memory_config.dart";
import "../../providers/app_providers.dart";
import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "../../widgets/institution_picker.dart";
import "../../widgets/upload_tile.dart";
import "../provider/provider_home_screen.dart";

class SarthiSignupScreen extends ConsumerStatefulWidget {
  const SarthiSignupScreen({super.key});

  @override
  ConsumerState<SarthiSignupScreen> createState() => _SarthiSignupScreenState();
}

class _SarthiSignupScreenState extends ConsumerState<SarthiSignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _bioCtrl = TextEditingController();
  File? _credentialFile;
  final Set<SupportType> _supportTypes = {};
  final Set<CoverageZone> _zones = {};
  String? _institutionId;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final requireDocument = !ref.read(memoryBackendProvider);
    if (requireDocument && _credentialFile == null) {
      setState(() => _error = "Please upload a credential document to continue.");
      return;
    }
    if (_supportTypes.isEmpty) {
      setState(() => _error = "Pick at least one kind of support you can offer.");
      return;
    }
    if (_zones.isEmpty) {
      setState(() => _error = "Pick at least one area you can cover.");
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
        role: UserRole.sarthi,
        institutionId: _institutionId,
      );

      final credential = _credentialFile;
      if (credential != null) {
        await ref.read(storageServiceProvider).uploadSarthiCredential(
              uid: user.id,
              file: credential,
              filename: "credential${credential.path.substring(credential.path.lastIndexOf('.'))}",
            );
      }

      final provider = SarthiProvider(
        id: user.id,
        userId: user.id,
        coverageZones: _zones.toList(),
        availabilityWindows: const [],
        reliabilityScore: 5.0,
        verificationTier: VerificationTier.unverified,
        supportTypes: _supportTypes.toList(),
        bio: _bioCtrl.text.trim(),
        createdAt: DateTime.now(),
        // verifiedSkillTiers and paused take their defaults. Nobody is verified at
        // signup, and the rules reject a profile that claims to be.
      );
      await ref.read(firestoreServiceProvider).createProviderProfile(provider);

      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const ProviderHomeScreen()),
        (route) => false,
      );
    } catch (e) {
      setState(() => _error = "Something went wrong: $e");
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _supportChip(SupportType t) {
    final selected = _supportTypes.contains(t);
    return FilterChip(
      label: Text(t.shortLabel),
      selected: selected,
      onSelected: (v) => setState(
        () => v ? _supportTypes.add(t) : _supportTypes.remove(t),
      ),
      selectedColor: AshrayColors.tealLight,
      checkmarkColor: AshrayColors.teal,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Become a Sarthi")),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text("Thank you for offering your time", style: AshrayType.screenTitle),
                const SizedBox(height: 6),
                Text(
                  "You'll set your exact availability on your profile once you're "
                  "in. For now, tell us who you can support and where.",
                  style: AshrayType.body2,
                ),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _nameCtrl,
                  decoration: const InputDecoration(labelText: "Full name"),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? "Please enter your name" : null,
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailCtrl,
                  decoration: const InputDecoration(labelText: "Email"),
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
                const SizedBox(height: 20),
                UploadTile(
                  label: "Credential document",
                  helperText: "Certification, ID, or reference letter. PDF or photo.",
                  selectedFile: _credentialFile,
                  onFileSelected: (f) => setState(() => _credentialFile = f),
                ),
                const SizedBox(height: 20),
                TextFormField(
                  controller: _bioCtrl,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: "A short intro (optional)",
                    hintText: "Shown to whoever is choosing. A line or two is plenty.",
                  ),
                ),
                const SizedBox(height: 20),
                InstitutionPicker(
                  value: _institutionId,
                  onChanged: (v) => setState(() => _institutionId = v),
                ),
                const SizedBox(height: 20),
                Text("What can you offer?", style: AshrayType.label),
                const SizedBox(height: 4),
                Text(
                  "Pick everything that applies. An admin verifies each "
                  "skill separately, so you can add more later.",
                  style: AshrayType.caption,
                ),
                const SizedBox(height: 12),
                for (final tier in SkillTier.values) ...[
                  Text(tier.displayLabel, style: AshrayType.cardTitle),
                  Text(tier.description, style: AshrayType.caption),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: SupportType.values
                        .where((t) => t.requiredTier == tier)
                        .map(_supportChip)
                        .toList(),
                  ),
                  const SizedBox(height: 14),
                ],
                Text("Other", style: AshrayType.cardTitle),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: SupportType.values
                      .where((t) => t.requiredTier == null)
                      .map(_supportChip)
                      .toList(),
                ),
                const SizedBox(height: 20),
                Text("Which areas can you cover?", style: AshrayType.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: CoverageZone.values.map((z) {
                    final selected = _zones.contains(z);
                    return FilterChip(
                      label: Text(z.displayLabel),
                      selected: selected,
                      onSelected: (v) => setState(
                        () => v ? _zones.add(z) : _zones.remove(z),
                      ),
                      selectedColor: AshrayColors.tealLight,
                      checkmarkColor: AshrayColors.teal,
                    );
                  }).toList(),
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
