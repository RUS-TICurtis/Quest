import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:quest/core/theme/app_colors_extension.dart';
import 'package:quest/features/interaction/messaging/data/klipy_service.dart';

class KlipyPickerSheet extends StatefulWidget {
  final ValueChanged<KlipyMediaItem> onSelected;

  const KlipyPickerSheet({super.key, required this.onSelected});

  static Future<void> show(
    BuildContext context, {
    required ValueChanged<KlipyMediaItem> onSelected,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: context.colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => KlipyPickerSheet(onSelected: onSelected),
    );
  }

  @override
  State<KlipyPickerSheet> createState() => _KlipyPickerSheetState();
}

class _KlipyPickerSheetState extends State<KlipyPickerSheet> {
  final KlipyService _service = KlipyService();
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounce;
  bool _stickers = false;
  bool _loading = true;
  List<KlipyMediaItem> _items = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final q = _searchController.text.trim();
    final items = q.isEmpty
        ? await _service.getTrending(stickers: _stickers)
        : await _service.search(q, stickers: _stickers);
    if (mounted) {
      setState(() {
        _items = items;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SafeArea(
      top: false,
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.58,
        child: Column(
          children: [
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('GIFs'),
                  selected: !_stickers,
                  onSelected: (_) {
                    if (_stickers) {
                      setState(() => _stickers = false);
                      _load();
                    }
                  },
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Stickers'),
                  selected: _stickers,
                  onSelected: (_) {
                    if (!_stickers) {
                      setState(() => _stickers = true);
                      _load();
                    }
                  },
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              child: TextField(
                textCapitalization: TextCapitalization.sentences,
                controller: _searchController,
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 350), _load);
                },
                decoration: InputDecoration(
                  hintText: _stickers ? 'Search stickers...' : 'Search GIFs...',
                  prefixIcon: const Icon(LucideIcons.search, size: 18),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _loading
                  ? Center(
                      child: CircularProgressIndicator(color: colors.questBlue),
                    )
                  : _items.isEmpty
                      ? Center(
                          child: Text(
                            'No results',
                            style: TextStyle(color: colors.textMuted),
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.all(12),
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 3,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                          itemCount: _items.length,
                          itemBuilder: (context, index) {
                            final item = _items[index];
                            return GestureDetector(
                              onTap: () {
                                Navigator.of(context).pop();
                                widget.onSelected(item);
                              },
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: Image.network(
                                  item.previewUrl,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
