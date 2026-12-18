import 'package:material_ui/material_ui.dart';

import '../models/safety_library_entry.dart';

class LibraryEntryCard extends StatelessWidget {
  const LibraryEntryCard({
    super.key,
    required this.entry,
    required this.language,
    required this.onTap,
  });
  final SafetyLibraryEntry entry;
  final String language;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
    color: const Color(0xFF10243D),
    child: ListTile(
      onTap: onTap,
      title: Text(
        entry.title(language),
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Text(
        entry.summary(language),
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: entry.status == 'needs-review'
          ? const Icon(Icons.info_outline, color: Color(0xFFF5A623))
          : const Icon(Icons.chevron_right_rounded, color: Color(0xFF55E0C1)),
    ),
  );
}
