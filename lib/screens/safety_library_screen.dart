import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../models/safety_library_entry.dart';
import '../services/safety_library_service.dart';
import '../widgets/language_pill.dart';

class SafetyLibraryScreen extends StatefulWidget {
  const SafetyLibraryScreen({
    super.key,
    required this.onSos,
    required this.isMyanmar,
    required this.onToggleLanguage,
    this.service,
    this.language = 'en',
  });
  final VoidCallback onSos;
  final bool isMyanmar;
  final VoidCallback onToggleLanguage;
  final SafetyLibraryService? service;
  final String language;
  @override
  State<SafetyLibraryScreen> createState() => _SafetyLibraryScreenState();
}

class _SafetyLibraryScreenState extends State<SafetyLibraryScreen> {
  late final SafetyLibraryService _service =
      widget.service ?? SafetyLibraryService();
  final TextEditingController _query = TextEditingController();
  final Set<String> _saved = <String>{};
  String? _category;
  Future<List<SafetyLibraryEntry>>? _entries;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _refresh() {
    _entries = _service.search(
      _query.text,
      category: _category,
      language: widget.language,
    );
    if (mounted) setState(() {});
  }

  String _label(String category) => switch (category) {
    'rights' => widget.language == 'my' ? 'အခွင့်အရေး' : 'Rights',
    'laws' => widget.language == 'my' ? 'ဥပဒေ' : 'Law & policy',
    'reporting' => widget.language == 'my' ? 'တိုင်ကြားခြင်း' : 'Reporting',
    'emergency' => widget.language == 'my' ? 'အရေးပေါ်' : 'Emergency',
    _ => widget.language == 'my' ? 'ကြိုတင်ကာကွယ်မှု' : 'Precautions',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF040B16),
    appBar: AppBar(
      backgroundColor: const Color(0xFF071425),
      title: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            'Library',
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17),
          ),
          Text(
            'A Yeik resource room',
            style: TextStyle(color: Color(0xFF8AA5C2), fontSize: 10),
          ),
        ],
      ),
      actions: <Widget>[
        LanguagePill(
          isMyanmar: widget.isMyanmar,
          onToggle: widget.onToggleLanguage,
        ),
        IconButton(
          onPressed: widget.onSos,
          icon: const Icon(Icons.sos_rounded, color: Color(0xFFFF6B6B)),
        ),
      ],
    ),
    body: FutureBuilder<List<SafetyLibraryEntry>>(
      future: _entries,
      builder: (context, snapshot) {
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snapshot.data!;
        final featured = all.isEmpty ? null : all.first;
        final saved = all
            .where((entry) => _saved.contains(entry.id))
            .toList(growable: false);
        return CustomScrollView(
          slivers: <Widget>[
            SliverToBoxAdapter(child: _hero(featured)),
            SliverToBoxAdapter(child: _searchBar()),
            SliverToBoxAdapter(child: _collections()),
            if (saved.isNotEmpty) ...<Widget>[
              _sectionTitle(
                widget.language == 'my'
                    ? 'သိမ်းထားသောစာများ'
                    : 'Saved for later',
              ),
              SliverToBoxAdapter(child: _horizontalCards(saved)),
            ],
            _sectionTitle(
              _category == null
                  ? (widget.language == 'my'
                        ? 'ယုံကြည်ရသောအရင်းအမြစ်များ'
                        : 'Trusted resources')
                  : _label(_category!),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate(
                  (context, index) {
                    final entry = all
                        .where(
                          (item) =>
                              _category == null || item.category == _category,
                        )
                        .toList(growable: false)[index];
                    return _resourceTile(entry);
                  },
                  childCount: all
                      .where(
                        (item) =>
                            _category == null || item.category == _category,
                      )
                      .length,
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  Widget _hero(SafetyLibraryEntry? featured) => Container(
    margin: const EdgeInsets.fromLTRB(16, 16, 16, 12),
    padding: const EdgeInsets.all(20),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        colors: <Color>[Color(0xFF12395A), Color(0xFF10243D)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      ),
      borderRadius: BorderRadius.circular(26),
      border: Border.all(color: const Color(0xFF245D75)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFF55E0C1).withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Icon(
                Icons.local_library_rounded,
                color: Color(0xFF55E0C1),
              ),
            ),
            const SizedBox(width: 12),
            const Text(
              'FIELD GUIDE',
              style: TextStyle(
                color: Color(0xFF9FE8D7),
                fontWeight: FontWeight.w900,
                fontSize: 11,
                letterSpacing: 1.5,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          widget.language == 'my'
              ? 'အခြေအနေတိုင်းအတွက် ဖတ်ရှုစရာများ'
              : 'Know what to do before you need it.',
          style: const TextStyle(
            fontSize: 24,
            height: 1.08,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.language == 'my'
              ? 'အတည်ပြုထားသောအရင်းအမြစ်များ၊ လက်တွေ့လမ်းညွှန်များနှင့် အရေးပေါ်အချက်အလက်များ။'
              : 'Curated guidance, official sources, and practical safety checklists.',
          style: const TextStyle(
            color: Color(0xFFB7C9DD),
            height: 1.4,
            fontSize: 13,
          ),
        ),
        if (featured != null) ...<Widget>[
          const SizedBox(height: 16),
          InkWell(
            onTap: () => _openReader(featured),
            borderRadius: BorderRadius.circular(15),
            child: Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(15),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.play_circle_outline_rounded,
                    color: Color(0xFF7DD3FC),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Start here · ${featured.title(widget.language)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_rounded,
                    size: 17,
                    color: Color(0xFF7DD3FC),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );

  Widget _searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: TextField(
      controller: _query,
      onChanged: (_) => _refresh(),
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search_rounded),
        hintText: widget.language == 'my'
            ? 'ရှာဖွေပါ…'
            : 'Search the collection…',
        suffixIcon: _query.text.isEmpty
            ? const Icon(Icons.tune_rounded)
            : IconButton(
                onPressed: () {
                  _query.clear();
                  _refresh();
                },
                icon: const Icon(Icons.close_rounded),
              ),
      ),
    ),
  );

  Widget _collections() => SizedBox(
    height: 44,
    child: ListView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      children:
          <String?>[
                null,
                'rights',
                'precautions',
                'reporting',
                'emergency',
                'laws',
              ]
              .map(
                (category) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(
                      category == null
                          ? (widget.language == 'my' ? 'အားလုံး' : 'All')
                          : _label(category),
                    ),
                    selected: _category == category,
                    onSelected: (_) {
                      _category = category;
                      _refresh();
                    },
                  ),
                ),
              )
              .toList(),
    ),
  );

  Widget _sectionTitle(String title) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 10),
      child: Row(
        children: <Widget>[
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
          ),
          const Spacer(),
          const Icon(
            Icons.auto_awesome_rounded,
            size: 15,
            color: Color(0xFF55E0C1),
          ),
        ],
      ),
    ),
  );

  Widget _horizontalCards(List<SafetyLibraryEntry> entries) => SizedBox(
    height: 154,
    child: ListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: entries.length,
      itemBuilder: (_, index) =>
          SizedBox(width: 250, child: _resourceCard(entries[index])),
    ),
  );

  Widget _resourceCard(SafetyLibraryEntry entry) => InkWell(
    onTap: () => _openReader(entry),
    borderRadius: BorderRadius.circular(18),
    child: Container(
      margin: const EdgeInsets.only(right: 10),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF10243D),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF1A3554)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                _iconFor(entry.category),
                size: 17,
                color: const Color(0xFF55E0C1),
              ),
              const Spacer(),
              _status(entry),
            ],
          ),
          const SizedBox(height: 11),
          Text(
            entry.title(widget.language),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800, height: 1.15),
          ),
          const Spacer(),
          Text(
            '${entry.sourceName} · ${_readMinutes(entry)} min read',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFF8AA5C2), fontSize: 10),
          ),
        ],
      ),
    ),
  );

  Widget _resourceTile(SafetyLibraryEntry entry) => Container(
    margin: const EdgeInsets.only(top: 9),
    decoration: BoxDecoration(
      color: const Color(0xFF0B1B2E),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFF1A3554)),
    ),
    child: ListTile(
      contentPadding: const EdgeInsets.fromLTRB(15, 10, 10, 10),
      onTap: () => _openReader(entry),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: const Color(0xFF0E9F8B).withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(_iconFor(entry.category), color: const Color(0xFF55E0C1)),
      ),
      title: Text(
        entry.title(widget.language),
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 5),
        child: Text(
          '${entry.sourceName} · ${_readMinutes(entry)} min · ${entry.status}',
          style: const TextStyle(color: Color(0xFF8AA5C2), fontSize: 10),
        ),
      ),
      trailing: IconButton(
        onPressed: () {
          setState(() {
            if (!_saved.add(entry.id)) _saved.remove(entry.id);
          });
        },
        icon: Icon(
          _saved.contains(entry.id)
              ? Icons.bookmark_rounded
              : Icons.bookmark_border_rounded,
          color: _saved.contains(entry.id)
              ? const Color(0xFFF5A623)
              : const Color(0xFF8AA5C2),
        ),
      ),
    ),
  );

  Widget _status(SafetyLibraryEntry entry) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
    decoration: BoxDecoration(
      color: entry.status == 'needs-review'
          ? const Color(0xFFF5A623).withValues(alpha: 0.14)
          : const Color(0xFF55E0C1).withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      entry.status == 'needs-review' ? 'DRAFT' : 'CHECKED',
      style: TextStyle(
        color: entry.status == 'needs-review'
            ? const Color(0xFFFFC766)
            : const Color(0xFF9FE8D7),
        fontSize: 8,
        fontWeight: FontWeight.w900,
      ),
    ),
  );
  int _readMinutes(SafetyLibraryEntry entry) =>
      (entry.body(widget.language).split(RegExp(r'\s+')).length / 150)
          .ceil()
          .clamp(1, 8);
  IconData _iconFor(String category) => switch (category) {
    'rights' => Icons.balance_rounded,
    'laws' => Icons.gavel_rounded,
    'reporting' => Icons.assignment_rounded,
    'emergency' => Icons.emergency_rounded,
    _ => Icons.shield_rounded,
  };

  Future<void> _openReader(SafetyLibraryEntry entry) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _ResourceReader(
          entry: entry,
          language: widget.language,
          saved: _saved.contains(entry.id),
          onSave: () {
            setState(() {
              if (!_saved.add(entry.id)) _saved.remove(entry.id);
            });
          },
          onSos: widget.onSos,
        ),
      ),
    );
    if (mounted) setState(() {});
  }
}

class _ResourceReader extends StatelessWidget {
  const _ResourceReader({
    required this.entry,
    required this.language,
    required this.saved,
    required this.onSave,
    required this.onSos,
  });
  final SafetyLibraryEntry entry;
  final String language;
  final bool saved;
  final VoidCallback onSave;
  final VoidCallback onSos;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFF040B16),
    appBar: AppBar(
      backgroundColor: const Color(0xFF071425),
      title: const Text(
        'Resource reader',
        style: TextStyle(fontWeight: FontWeight.w900),
      ),
      actions: <Widget>[
        IconButton(
          onPressed: onSave,
          icon: Icon(
            saved ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
            color: const Color(0xFFF5A623),
          ),
        ),
        IconButton(
          onPressed: onSos,
          icon: const Icon(Icons.sos_rounded, color: Color(0xFFFF6B6B)),
        ),
      ],
    ),
    body: ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 34),
      children: <Widget>[
        Row(
          children: <Widget>[
            const Icon(Icons.menu_book_rounded, color: Color(0xFF55E0C1)),
            const SizedBox(width: 8),
            Text(
              entry.category.toUpperCase(),
              style: const TextStyle(
                color: Color(0xFF9FE8D7),
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          entry.title(language),
          style: const TextStyle(
            fontSize: 29,
            height: 1.08,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          entry.summary(language),
          style: const TextStyle(
            color: Color(0xFFB7C9DD),
            height: 1.45,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 24),
        if (entry.videoId != null) ...<Widget>[
          _YoutubeVideoCard(videoId: entry.videoId!),
          const SizedBox(height: 24),
        ],
        _metadataCard(),
        const SizedBox(height: 25),
        Text(
          entry.body(language),
          style: const TextStyle(fontSize: 16, height: 1.65),
        ),
        const SizedBox(height: 25),
        OutlinedButton.icon(
          onPressed: () async {
            await launchUrl(
              Uri.parse(entry.sourceUrl),
              mode: LaunchMode.externalApplication,
            );
          },
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Open original source'),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: onSos,
          icon: const Icon(Icons.sos_rounded),
          label: const Text('I need help now'),
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFFB83A52),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    ),
  );

  Widget _metadataCard() {
    final reviewed = entry.reviewedAt.toIso8601String().split('T').first;
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF10243D),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF1A3554)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.verified_outlined,
            color: Color(0xFF55E0C1),
            size: 19,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              '${entry.sourceName}\n${entry.jurisdiction} · Reviewed $reviewed',
              style: const TextStyle(
                color: Color(0xFFB7C9DD),
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _YoutubeVideoCard extends StatefulWidget {
  const _YoutubeVideoCard({required this.videoId});
  final String videoId;

  @override
  State<_YoutubeVideoCard> createState() => _YoutubeVideoCardState();
}

class _YoutubeVideoCardState extends State<_YoutubeVideoCard> {
  late final YoutubePlayerController _controller =
      YoutubePlayerController.fromVideoId(
        videoId: widget.videoId,
        params: const YoutubePlayerParams(
          showControls: true,
          showFullscreenButton: true,
          strictRelatedVideos: true,
          showVideoAnnotations: false,
          enableCaption: true,
        ),
      );

  @override
  void dispose() {
    _controller.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(18),
    child: Container(
      color: Colors.black,
      child: YoutubePlayer(controller: _controller, aspectRatio: 16 / 9),
    ),
  );
}
