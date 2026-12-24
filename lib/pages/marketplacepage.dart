import '../widgets/page_refresh.dart';
import 'my_activity_page.dart' show MarketplacePurchasesPage;
import '../widgets/app_mode_host.dart';
import '../services/app_mode_service.dart';
import '../services/social_service.dart';
import '../widgets/service_state.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../models/marketplace_listing.dart';
import '../services/marketplace_service.dart';
import '../widgets/khidma_design.dart';
import '../widgets/marketplace_listing_card.dart';
import '../widgets/marketplace_ui.dart';
import 'add_listing_page.dart';
import 'listing_detail_page.dart';
import 'wishlist_page.dart';

enum _Sort { recommended, newest, priceLow, priceHigh }

class MarketplacePage extends StatefulWidget {
  const MarketplacePage({super.key, this.service});
  final MarketplaceService? service;

  @override
  State<MarketplacePage> createState() => _MarketplacePageState();
}

class _MarketplacePageState extends State<MarketplacePage> {
  late final _service = widget.service ?? MarketplaceService();
  int _streamGeneration = 0;
  final _searchController = TextEditingController();
  Timer? _debounce;

  String _query = '';
  String? _selectedCategory;
  _Sort _sort = _Sort.recommended;

  static const _categories = [
    {
      'value': 'electronics',
      'label': 'Electronics',
      'icon': Icons.devices_outlined,
    },
    {
      'value': 'books',
      'label': 'Books & Notes',
      'icon': Icons.menu_book_outlined,
    },
    {'value': 'fashion', 'label': 'Fashion', 'icon': Icons.checkroom_outlined},
    {
      'value': 'furniture',
      'label': 'Furniture & Home',
      'icon': Icons.chair_outlined,
    },
    {
      'value': 'sports',
      'label': 'Sports & Outdoor',
      'icon': Icons.sports_basketball_outlined,
    },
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
    if (value.trim().isEmpty) {
      setState(() => _query = '');
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 250), () {
      if (mounted) setState(() => _query = value.trim().toLowerCase());
    });
    setState(() {}); // to update the clear button immediately
  }

  void _clearSearch() => _resetAll();

  void _resetAll() {
    _debounce?.cancel();
    _searchController.clear();
    setState(() {
      _query = '';
      _selectedCategory = null;
      _sort = _Sort.recommended;
    });
  }

  bool get _hasFilter => _query.isNotEmpty || _selectedCategory != null;

  List<MarketplaceListing> _apply(List<MarketplaceListing> all) {
    final words = _query.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
    final result = all.where((l) {
      if (l.status != 'available' && !(_query.isNotEmpty && l.status == 'sold'))
        return false;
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
      switch (_sort) {
        case _Sort.recommended:
          final reputation = compareReputation(
            a.sellerReputation,
            b.sellerReputation,
          );
          return reputation != 0
              ? reputation
              : b.createdAt.compareTo(a.createdAt);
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
      case _Sort.recommended:
        return 'Recommended';
      case _Sort.priceLow:
        return 'Low price';
      case _Sort.priceHigh:
        return 'High price';
      case _Sort.newest:
        return 'Newest';
    }
  }

  void _retry() {
    setState(() {
      _streamGeneration++;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (AppModeService.currentMode == AppMode.driver)
      return const ModeRestrictedPage(
        requiredMode: AppMode.normal,
        message: 'Switch to Normal mode to use Marketplace.',
      );
    return Scaffold(
      backgroundColor: context.khidma.background,
      appBar: AppBar(
        centerTitle: true,
        title: const Text('Marketplace'),
        actions: [
          IconButton(
            tooltip: 'My purchases',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const MarketplacePurchasesPage(),
              ),
            ),
            icon: const Icon(Icons.receipt_long_outlined),
          ),
          IconButton(
            tooltip: 'Wishlist',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const WishlistPage()),
            ),
            icon: const Icon(Icons.favorite_border_rounded),
          ),
        ],
      ),
      floatingActionButton: MediaQuery.textScalerOf(context).scale(14) > 20
          ? FloatingActionButton(
              elevation: 0,
              highlightElevation: 0,
              tooltip: 'Sell an item',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const AddListingPage()),
              ),
              backgroundColor: context.khidma.actionSurface,
              foregroundColor: Colors.white,
              child: const Icon(Icons.add_rounded),
            )
          : FloatingActionButton.extended(
              elevation: 0,
              highlightElevation: 0,
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const AddListingPage()),
              ),
              backgroundColor: context.khidma.actionSurface,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Sell an item'),
            ),
      body: PageRefresh(
        child: RefreshStreamBuilder<List<MarketplaceListing>>(
          key: ValueKey(_streamGeneration),
          createStream: _service.watchListings,
          builder: (context, snapshot) {
            final listings = _apply(snapshot.data ?? []);
            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _searchController,
                          onChanged: _onSearchChanged,
                          onSubmitted: (value) {
                            _debounce?.cancel();
                            setState(() => _query = value.trim().toLowerCase());
                            FocusScope.of(context).unfocus();
                          },
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search campus finds',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: _searchController.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: _clearSearch,
                                    icon: const Icon(Icons.close_rounded),
                                  ),
                          ),
                        ),
                        const SizedBox(height: KhidmaLayout.itemGap),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              _CategoryChip(
                                label: 'All',
                                icon: Icons.grid_view_rounded,
                                selected: _selectedCategory == null,
                                onTap: () =>
                                    setState(() => _selectedCategory = null),
                              ),
                              for (final cat in _categories)
                                _CategoryChip(
                                  label: cat['label'] as String,
                                  icon: cat['icon'] as IconData,
                                  selected: _selectedCategory == cat['value'],
                                  onTap: () => setState(
                                    () => _selectedCategory =
                                        cat['value'] as String,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: KhidmaLayout.sectionGap),
                        LayoutBuilder(
                          builder: (context, c) {
                            final stacked =
                                MediaQuery.textScalerOf(context).scale(14) > 20;
                            final heading = Text(
                              _hasFilter
                                  ? '${listings.length} items found'
                                  : 'Campus finds',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                              ),
                            );
                            final sort = ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: stacked
                                    ? c.maxWidth
                                    : c.maxWidth * .5,
                              ),
                              child: PopupMenuButton<_Sort>(
                                tooltip: 'Sort items',
                                initialValue: _sort,
                                onSelected: (v) => setState(() => _sort = v),
                                itemBuilder: (_) => const [
                                  PopupMenuItem(
                                    value: _Sort.recommended,
                                    child: Text('Recommended sellers'),
                                  ),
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
                                    vertical: 10,
                                    horizontal: 8,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.sort_rounded, size: 18),
                                      const SizedBox(width: 6),
                                      Flexible(
                                        child: Text(
                                          _sortLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                            return stacked
                                ? Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      heading,
                                      Align(
                                        alignment: Alignment.centerRight,
                                        child: sort,
                                      ),
                                    ],
                                  )
                                : Row(
                                    children: [
                                      Expanded(child: heading),
                                      sort,
                                    ],
                                  );
                          },
                        ),
                        const SizedBox(height: KhidmaLayout.itemGap),
                      ],
                    ),
                  ),
                ),
                if (snapshot.hasError ||
                    (snapshot.connectionState == ConnectionState.done &&
                        !snapshot.hasData))
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: ServiceState(
                      icon: Icons.wifi_off_outlined,
                      title: 'Couldn’t load Marketplace',
                      message: 'Check your connection and try again.',
                      actionLabel: 'Retry',
                      onAction: _retry,
                    ),
                  )
                else if (!snapshot.hasData)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (listings.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _EmptyState(
                      hasFilter: _hasFilter,
                      onReset: _resetAll,
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                    sliver: SliverLayoutBuilder(
                      builder: (context, c) => SliverGrid(
                        gridDelegate: marketGridDelegate(
                          context,
                          c.crossAxisExtent,
                        ),
                        delegate: SliverChildBuilderDelegate((context, index) {
                          final listing = listings[index];
                          return MarketplaceListingCard(
                            key: ValueKey(listing.id),
                            listing: listing,
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    ListingDetailPage(listing: listing),
                              ),
                            ),
                          );
                        }, childCount: listings.length),
                      ),
                    ),
                  ),
              ],
            );
          },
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
      child: ChoiceChip(
        avatar: Icon(icon, size: 16),
        label: Text(label),
        selected: selected,
        onSelected: (_) => onTap(),
        showCheckmark: false,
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
              decoration: BoxDecoration(
                color: context.khidma.softGreen,
                shape: BoxShape.circle,
              ),
              child: Icon(
                hasFilter
                    ? Icons.search_off_rounded
                    : Icons.storefront_outlined,
                size: 34,
                color: context.khidma.primary,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              hasFilter ? 'No items found' : 'No listings yet',
              style: Theme.of(context).textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              hasFilter
                  ? 'Try another keyword or category.'
                  : 'Be the first to list an item.',
              textAlign: TextAlign.center,
              style: TextStyle(color: context.khidma.mutedInk),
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
