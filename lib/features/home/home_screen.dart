import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/backend.dart';
import '../../core/formatters.dart';
import '../../l10n/app_localizations.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  String _category = '';
  String? _propertyType;
  String? _propertyTransaction;
  String _sort = 'newest';
  late Future<List<Map<String, dynamic>>> _listings = _load();

  Future<List<Map<String, dynamic>>> _load() => const ProductRepository()
      .browse(
        search: _search.text,
        category: _category,
        sort: _sort,
        propertyType: _propertyType,
        propertyTransaction: _propertyTransaction,
      );

  void _refresh() => setState(() => _listings = _load());

  void _selectCategory(String category) {
    setState(() {
      _category = category;
      _propertyType = null;
      _propertyTransaction = null;
      _listings = _load();
    });
  }

  void _selectProperty(String type, String transaction) {
    setState(() {
      _category = 'Real Estate';
      _propertyType = type;
      _propertyTransaction = transaction;
      _listings = _load();
    });
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final categories = <({String name, IconData icon, Color color})>[
      (name: 'Electronics', icon: Icons.devices_other, color: const Color(0xff4665bd)),
      (name: 'Home', icon: Icons.chair_alt_outlined, color: const Color(0xffb87531)),
      (name: 'Vehicles', icon: Icons.directions_car_outlined, color: const Color(0xff147f78)),
      (name: 'Fashion', icon: Icons.checkroom_outlined, color: const Color(0xffa34f87)),
      (name: 'Real Estate', icon: Icons.apartment_outlined, color: const Color(0xff6a58ae)),
      (name: 'Other', icon: Icons.widgets_outlined, color: const Color(0xff60716c)),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(
          l10n.appName,
          style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: -.4),
        ),
        actions: [
          IconButton(
            tooltip: l10n.messages,
            onPressed: () => context.push('/messages'),
            icon: const Icon(Icons.chat_bubble_outline),
          ),
          IconButton(
            tooltip: l10n.profile,
            onPressed: () => context.push('/profile'),
            icon: const Icon(Icons.person_outline),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 100),
        children: [
          const _AdvertisementCarousel(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _refresh(),
              decoration: InputDecoration(
                hintText: 'Search products, descriptions, or sellers',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: IconButton(
                  tooltip: 'Search',
                  onPressed: _refresh,
                  icon: const Icon(Icons.arrow_forward),
                ),
                filled: true,
                fillColor: theme.colorScheme.surfaceContainerHighest
                    .withValues(alpha: .55),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
            child: Row(
              children: [
                Expanded(
                  child: Text('Explore categories',
                      style: theme.textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
                TextButton(
                  onPressed: () => _selectCategory(''),
                  child: const Text('View all'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth > 680 ? 3 : 2;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: categories.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: columns,
                    mainAxisExtent: 82,
                    crossAxisSpacing: 10,
                    mainAxisSpacing: 10,
                  ),
                  itemBuilder: (context, index) {
                    final category = categories[index];
                    final selected = _category == category.name;
                    return Card(
                      elevation: 0,
                      color: selected
                          ? category.color.withValues(alpha: .18)
                          : theme.colorScheme.surfaceContainerLow,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(
                          color: selected
                              ? category.color
                              : theme.colorScheme.outlineVariant
                                  .withValues(alpha: .5),
                        ),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => _selectCategory(
                          selected ? '' : category.name,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: category.color.withValues(alpha: .12),
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(category.icon, color: category.color),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  category.name,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const Icon(Icons.chevron_right, size: 19),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
          if (_category == 'Real Estate' || _category.isEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Text(
                'Real Estate',
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in const [
                    ('Land', 'For sale'),
                    ('Land', 'For rent'),
                    ('Apartment', 'For sale'),
                    ('Apartment', 'For rent'),
                    ('House', 'For sale'),
                    ('House', 'For rent'),
                    ('Commercial property', 'For sale'),
                    ('Commercial property', 'For rent'),
                  ])
                    ActionChip(
                      avatar: const Icon(Icons.home_work_outlined, size: 17),
                      label: Text(
                        '${switch (option.$1) {
                          'Apartment' => 'Apartments',
                          'House' => 'Houses',
                          _ => option.$1,
                        }} ${option.$2.toLowerCase()}',
                      ),
                      onPressed: () =>
                          _selectProperty(option.$1, option.$2),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _CommunityShortcut(
              icon: Icons.lightbulb_outline,
              title: 'Ideas 💡',
              subtitle: 'Ideas, suggestions, questions and opportunities',
              color: const Color(0xffab6c19),
              onTap: () => context.push('/ideas'),
            ),
          ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: _CommunityShortcut(
              icon: Icons.dialpad_rounded,
              title: 'Dial',
              subtitle: 'Find local workers and services, or list your own',
              color: const Color(0xff187a68),
              onTap: () => context.push('/dial'),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.recentListings,
                    style: theme.textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                DropdownButton<String>(
                  value: _sort,
                  underline: const SizedBox.shrink(),
                  items: const [
                    DropdownMenuItem(value: 'newest', child: Text('Newest')),
                    DropdownMenuItem(
                      value: 'price_low',
                      child: Text('Price: low to high'),
                    ),
                    DropdownMenuItem(
                      value: 'price_high',
                      child: Text('Price: high to low'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _sort = value;
                      _listings = _load();
                    });
                  },
                ),
              ],
            ),
          ),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _listings,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const SizedBox(
                  height: 180,
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (snapshot.hasError) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(snapshot.error.toString()),
                );
              }
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l10n.noListings),
                );
              }
              return SizedBox(
                height: 280,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  scrollDirection: Axis.horizontal,
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final item = items[index];
                    final photos = (item['photos'] as List?) ?? [];
                    final image = photos.isEmpty ? null : photos.first;
                    return SizedBox(
                      width: 190,
                      child: Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () => context.push('/product/${item['id']}'),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: image == null
                                    ? const Center(
                                        child: Icon(Icons.image_outlined, size: 52),
                                      )
                                    : Image.network(
                                        image.toString(),
                                        width: double.infinity,
                                        fit: BoxFit.cover,
                                        errorBuilder: (_, __, ___) => const Center(
                                          child: Icon(Icons.broken_image),
                                        ),
                                      ),
                              ),
                              Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item['title'].toString(),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      formatPrice(
                                        item['price'],
                                        item['currency'] as String? ?? 'AFN',
                                      ),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(color: theme.colorScheme.primary),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 20),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/sell'),
        icon: const Icon(Icons.add),
        label: Text(l10n.sell),
      ),
    );
  }
}

class _AdvertisementCarousel extends StatelessWidget {
  const _AdvertisementCarousel();

  final List<({String? image, String title, String subtitle})> _ads = const [
    (
      image: null,
      title: 'A place for your next big find',
      subtitle: 'Explore goods, homes, services and ideas in your community.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 176,
      child: PageView.builder(
        itemCount: _ads.length,
        itemBuilder: (context, index) {
          final ad = _ads[index];
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (ad.image != null)
                    Image.asset(ad.image!, fit: BoxFit.cover)
                  else
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: AlignmentDirectional.topStart,
                          end: AlignmentDirectional.bottomEnd,
                          colors: [
                            colorScheme.primary,
                            const Color(0xff15544c),
                            const Color(0xff163d39),
                          ],
                        ),
                      ),
                    ),
                  Positioned(
                    right: -24,
                    top: -50,
                    child: Icon(
                      Icons.storefront_rounded,
                      size: 230,
                      color: Colors.white.withValues(alpha: .08),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: .17),
                            borderRadius: BorderRadius.circular(30),
                          ),
                          child: const Text(
                            'LILAM BAZAR',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          ad.title,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          ad.subtitle,
                          maxLines: 2,
                          style: const TextStyle(color: Colors.white70),
                        ),
                      ],
                    ),
                  ),
                  const Positioned(
                    right: 12,
                    top: 12,
                    child: Icon(Icons.photo_outlined, color: Colors.white70),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CommunityShortcut extends StatelessWidget {
  const _CommunityShortcut({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: color.withValues(alpha: .09),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: color.withValues(alpha: .2)),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Icon(icon, color: color, size: 27),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_ios, size: 16, color: color),
              ],
            ),
          ),
        ),
      );
}
