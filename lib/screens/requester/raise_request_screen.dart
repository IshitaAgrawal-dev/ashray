import "package:flutter/material.dart";

import "../../theme/app_colors.dart";
import "../../theme/app_typography.dart";
import "raise_request_linear_screen.dart";
import "raise_request_voice_screen.dart";

/// Exactly two entry paths, voice and linear, with no third "quick form"
/// option.
class RaiseRequestScreen extends StatelessWidget {
  final String requesterId;

  const RaiseRequestScreen({super.key, required this.requesterId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text("Raise a Sarthi Request")),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("How would you like to tell us?", style: AshrayType.screenTitle),
              const SizedBox(height: 8),
              Text(
                "Either way, we'll read everything back to you before "
                "anything is sent.",
                style: AshrayType.body2,
              ),
              const SizedBox(height: 28),
              _EntryOption(
                icon: Icons.mic_rounded,
                title: "Speak your request",
                description:
                    "Say what you need, when, and where. We'll fill it in for you.",
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => RaiseRequestVoiceScreen(requesterId: requesterId),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              _EntryOption(
                icon: Icons.checklist_rounded,
                title: "Answer questions one at a time",
                description: "We'll walk through it together, step by step.",
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => RaiseRequestLinearScreen(requesterId: requesterId),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EntryOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  const _EntryOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: "$title. $description",
      child: Material(
        color: AshrayColors.surface,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AshrayColors.divider),
            ),
            child: Row(
              children: [
                Icon(icon, color: AshrayColors.teal, size: 30),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AshrayType.cardTitle),
                      const SizedBox(height: 4),
                      Text(description, style: AshrayType.body2),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
