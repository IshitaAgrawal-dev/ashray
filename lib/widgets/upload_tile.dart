import "dart:io";

import "package:file_picker/file_picker.dart";
import "package:flutter/material.dart";

import "../theme/app_colors.dart";
import "../theme/app_typography.dart";

class UploadTile extends StatelessWidget {
  final String label;
  final String helperText;
  final File? selectedFile;
  final ValueChanged<File> onFileSelected;

  const UploadTile({
    super.key,
    required this.label,
    required this.helperText,
    required this.selectedFile,
    required this.onFileSelected,
  });

  Future<void> _pick() async {
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ["pdf", "jpg", "jpeg", "png"],
    );
    final path = file?.path;
    if (path != null) {
      onFileSelected(File(path));
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasFile = selectedFile != null;
    return Semantics(
      button: true,
      label: hasFile
          ? "$label. File selected: ${selectedFile!.path.split('/').last}. Double tap to change."
          : "$label. No file selected. Double tap to upload.",
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _pick,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: hasFile ? AshrayColors.sageLight : AshrayColors.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasFile ? AshrayColors.sage : AshrayColors.divider,
            ),
          ),
          child: Row(
            children: [
              Icon(
                hasFile ? Icons.check_circle_rounded : Icons.upload_file_rounded,
                color: hasFile ? AshrayColors.sage : AshrayColors.teal,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: AshrayType.label),
                    const SizedBox(height: 2),
                    Text(
                      hasFile
                          ? selectedFile!.path.split("/").last
                          : helperText,
                      style: AshrayType.caption,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
