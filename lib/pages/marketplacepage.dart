import 'dart:async';

import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/marketplace_listing_card.dart';
import 'add_listing_page.dart';
import 'listing_detail_page.dart';
import 'wishlist_page.dart';

enum _Sort { newest, priceLow, priceHigh }

class MarketplacePage extends StatefulWidget {
  const MarketplacePage({super.key});

  @override
  State<MarketplacePage> createState() => _MarketplacePageState();
}

class _MarketplacePageState extends State<MarketplacePage> {
  final _service = MarketplaceService();
  late Stream<List<MarketplaceListing>> _stream = _service.watchListings();
  int _streamGeneration = 0;
  final _searchController = TextEditingController();
  Timer? _debounce;

  String _query = '';
  String? _selectedCategory;
  _Sort _sort = _Sort.newest;

  static const _categories = [
    {'value': 'electronics', 'label': 'Electronics', 'icon': Icons.devices_outlined},
    {'value': 'books', 'label': 'Books & Notes', 'icon': Icons.menu_book_outlined},
    {'value': 'fashion', 'label': 'Fashion', 'icon': Icons.checkroom_outlined},
    {'value': 'furniture', 'label': 'Furniture & Home', 'icon': Icons.chair_outlined},
    {'value': 'sports', 'label': 'Sports & Outdoor', 'icon': Icons.sports_basketball_outlined},
    {'value': 'others', 'label': 'Others', 'icon': Icons.more_horiz},
  ];

  String _categoryLabel(String? value) {
    for (final c in _categories) {
      if (c['value'] == value) return c['label'] as String;
    }
    return value ?? '';
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = value.trim().toLowerCase());
    });
    setState(() {}); // to update the clear button immediately
  }

  void _clearSearch() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() => _query = '');
  }

  void _resetAll() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {
      _query = '';
      _selectedCategory = null;
      _sort = _Sort.newest;
    });
  }

  bool get _hasFilter => _query.isNotEmpty || _selectedCategory != null;

  List<MarketplaceListing> _apply(List<MarketplaceListing> all) {
    final words = _query.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final result = all.where((l) {
      if (_selectedCategory != null && l.category != _selectedCategory) {
        return false;
      }
      if (words.isEmpty) return true;
      final haystack = [
        l.name,
        l.description ?? '',
        l.location ?? '',
        _categoryLabel(l.category),
      ].join(' ').toLowerCase();
      return words.every(haystack.contains);
    }).toList();

    result.sort((a, b) {
      // barang sold sentiasa di bawah
      final aSold = a.status == 'sold' ? 1 : 0;
      final bSold = b.status == 'sold' ? 1 : 0;
      if (aSold != bSold) return aSold - bSold;
      switch (_sort) {
        case _Sort.priceLow:
          return a.price.compareTo(b.price);
        case _Sort.priceHigh:
          return b.price.compareTo(a.price);
        case _Sort.newest:
          return b.createdAt.compareTo(a.createdAt);
      }
    });
    return result;
  }

  String get _sortLabel {
    switch (_sort) {
      case _Sort.priceLow:
        return 'Low price';
      case _Sort.priceHigh:
        return 'High price';
      case _Sort.newest:
        return 'Newest';
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final columns = width >= 900
        ? 4
        : width >= 600
        ? 3
        : 2;

    return Scaffold(
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      backgroundColor: KhidmaColors.background,
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 84),
        child: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const AddListingPage()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Sell'),
        backgroundColor: KhidmaColors.primary,
        foregroundColor: Colors.white,
      ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            // ===== HEADER TETAP =====
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'PRE-LOVED',
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(
                                    color: KhidmaColors.primary,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: 1.4,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Marketplace',
                              style: Theme.of(context).textTheme.headlineMedium
                                  ?.copyWith(
                                    color: KhidmaColors.ink,
                                    fontWeight: FontWeight.w900,
                                    letterSpacing: -0.6,
                                  ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Pre-loved finds from your campus community',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: KhidmaColors.mutedInk,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      GestureDetector(
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const WishlistPage(),
                          ),
                        ),
                        child: Container(
                          width: 48,
                          height: 48,
                          decoration: const BoxDecoration(
                            color: KhidmaColors.softGreen,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.favorite_outline_rounded,
                            color: KhidmaColors.primary,
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 16),

                  // Search
                  TextField(
                    controller: _searchController,
                    onChanged: _onSearchChanged,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search items, categories, locations...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      suffixIcon: _searchController.text.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.close_rounded),
                              onPressed: _clearSearch,
                            ),
                      filled: true,
                      fillColor: KhidmaColors.card,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: Color(0xFFE6EAE7)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: BorderSide(
                          color: KhidmaColors.primary,
                          width: 1.5,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Kategori
                  SizedBox(
                    height: 40,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _CategoryChip(
                          label: 'All',
                          icon: Icons.grid_view_rounded,
                          selected: _selectedCategory == null,
                          onTap: () =>
                              setState(() => _selectedCategory = null),
                        ),
                        ..._categories.map(
                          (cat) => _CategoryChip(
                            label: cat['label'] as String,
                            icon: cat['icon'] as IconData,
                            selected: _selectedCategory == cat['value'],
                            onTap: () => setState(
                              () => _selectedCategory = cat['value'] as String,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // ===== HASIL =====
            Expanded(
              child: StreamBuilder<List<MarketplaceListing>>(
                key: ValueKey(_streamGeneration),
                stream: _stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError ||
                      snapshot.connectionState == ConnectionState.done) {
                    return Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const Text('Unable to load marketplace.'),
                      TextButton(onPressed: () => setState(() {
                        _streamGeneration++;
                        _stream = _service.watchListings();
                      }), child: const Text('Retry')),
                    ]));
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final all = snapshot.data!;
                  final listings = _apply(all);

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _hasFilter
                                    ? '${listings.length} items found'
                                    : 'Fresh on campus',
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      fontWeight: FontWeight.w800,
                                      color: KhidmaColors.ink,
                                    ),
                              ),
                            ),
                            PopupMenuButton<_Sort>(
                              initialValue: _sort,
                              onSelected: (s) => setState(() => _sort = s),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: _Sort.newest,
                                  child: Text('Newest'),
                                ),
                                PopupMenuItem(
                                  value: _Sort.priceLow,
                                  child: Text('Price: low to high'),
                                ),
                                PopupMenuItem(
                                  value: _Sort.priceHigh,
                                  child: Text('Price: high to low'),
                                ),
                              ],
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 6,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.swap_vert_rounded,
                                      size: 18,
                                      color: KhidmaColors.primary,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      _sortLabel,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: KhidmaColors.primary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: listings.isEmpty
                            ? _EmptyState(
                                hasFilter: _hasFilter,
                                onReset: _resetAll,
                              )
                            : GridView.builder(
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                padding:
                                    const EdgeInsets.fromLTRB(20, 6, 20, 100),
                                gridDelegate:
                                    SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: columns,
                                      mainAxisSpacing: 14,
                                      crossAxisSpacing: 14,
                                      childAspectRatio: columns == 2 ? 0.66 : 0.74,
                                    ),
                                itemCount: listings.length,
                                itemBuilder: (context, index) {
                                  final listing = listings[index];
                                  return MarketplaceListingCard(
                                    key: ValueKey(listing.id),
                                    listing: listing,
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ListingDetailPage(
                                          listing: listing,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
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

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected ? KhidmaColors.primary : KhidmaColors.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? KhidmaColors.primary : const Color(0xFFE6EAE7),
            ),
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : KhidmaColors.mutedInk,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: selected ? Colors.white : KhidmaColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.hasFilter, required this.onReset});

  final bool hasFilter;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: const BoxDecoration(
                color: KhidmaColors.softGreen,
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasFilter
                    ? Icons.search_off_rounded
                    : Icons.storefront_outlined,
                size: 34,
                color: KhidmaColors.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasFilter ? 'No items found' : 'No listings yet',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              hasFilter
                  ? 'Try another keyword or category.'
                  : 'Be the first to list an item.',
              textAlign: TextAlign.center,
              style: TextStyle(color: KhidmaColors.mutedInk),
            ),
            if (hasFilter) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onReset,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reset search'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}