import "package:flutter/material.dart";

import "../models/enums.dart";
import "../theme/app_colors.dart";
import "../theme/app_typography.dart";
import "../widgets/role_card.dart";
import "auth/institution_admin_signup_screen.dart";
import "auth/login_screen.dart";
import "auth/requester_signup_screen.dart";
import "auth/sarthi_signup_screen.dart";

/// Three role cards, no dropdown, each fully labelled for screen readers and
/// not distinguished by icon alone. Super admin is intentionally absent: it is
/// invite-only and never on the public role selector.
class RoleSelectorScreen extends StatelessWidget {
  const RoleSelectorScreen({super.key});

  void _goTo(BuildContext context, UserRole role) {
    final screen = switch (role) {
      UserRole.requester => const RequesterSignupScreen(),
      UserRole.sarthi => const SarthiSignupScreen(),
      UserRole.institutionAdmin => const InstitutionAdminSignupScreen(),
      UserRole.superAdmin => throw StateError("Super Admin is invite-only"),
    };
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 40),
              Text("Welcome to Ashray", style: AshrayType.heroTitle),
              const SizedBox(height: 10),
              Text(
                "A place to find the right support, or to be it for "
                "someone else. Let's start with who you are.",
                style: AshrayType.body1.copyWith(color: AshrayColors.inkSoft),
              ),
              const SizedBox(height: 32),
              RoleCard(
                title: "I need support",
                description:
                    "Find a scribe, reading assistant, interpreter, notetaker, companion, or equipment for an exam or class.",
                icon: Icons.school_rounded,
                onTap: () => _goTo(context, UserRole.requester),
              ),
              const SizedBox(height: 14),
              RoleCard(
                title: "I want to be a Sarthi",
                description:
                    "Offer your time as a scribe, reader, interpreter, notetaker, or companion to someone who needs one.",
                icon: Icons.volunteer_activism_rounded,
                onTap: () => _goTo(context, UserRole.sarthi),
              ),
              const SizedBox(height: 14),
              RoleCard(
                title: "I represent an institution",
                description:
                    "Coordinate accessibility support for your students or candidates.",
                icon: Icons.apartment_rounded,
                onTap: () => _goTo(context, UserRole.institutionAdmin),
              ),
              const Spacer(),
              Center(
                child: TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const LoginScreen()),
                  ),
                  child: const Text("Already have an account? Log in"),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}
