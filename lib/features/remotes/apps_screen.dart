import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/remote/android_tv_remote_service.dart';

const Color _background = Color(0xFF000000);

const Color _text = Color(0xFFF5F5F5);
const Color _muted = Color(0xFF858585);

class AppsScreen extends StatefulWidget {
  final AndroidTvRemoteService remoteService;
  final String deviceName;

  const AppsScreen({
    super.key,
    required this.remoteService,
    required this.deviceName,
  });

  @override
  State<AppsScreen> createState() => _AppsScreenState();
}

class _AppsScreenState extends State<AppsScreen> {
  static const String _favoritesKey = 'utos_favorite_apps_v1';

  static const List<_TVApp> _apps = [
    _TVApp(
      name: 'Netflix',
      description: 'Movies and series',
      logoUrl: 'https://www.google.com/s2/favicons?domain=netflix.com&sz=256',
      background: Color(0xFF191919),
      appLink: 'https://www.netflix.com/title',
    ),
    _TVApp(
      name: 'YouTube',
      description: 'Videos and entertainment',
      logoUrl: 'https://www.google.com/s2/favicons?domain=youtube.com&sz=256',
      background: Color(0xFF191919),
      appLink: 'https://www.youtube.com',
    ),
    _TVApp(
      name: 'Apple TV',
      description: 'Movies and shows',
      logoUrl: 'https://www.google.com/s2/favicons?domain=tv.apple.com&sz=256',
      background: Color(0xFF151515),
      appLink: 'https://tv.apple.com',
    ),
    _TVApp(
      name: 'Prime Video',
      description: 'Movies and series',
      logoUrl:
          'https://www.google.com/s2/favicons?domain=primevideo.com&sz=256',
      background: Color(0xFF101B35),
      appLink: 'https://app.primevideo.com',
    ),
    _TVApp(
      name: 'Disney+',
      description: 'Movies and series',
      logoUrl:
          'https://www.google.com/s2/favicons?domain=disneyplus.com&sz=256',
      background: Color(0xFF073B68),
      appLink: 'https://www.disneyplus.com',
    ),
  ];

  Set<String> _favoriteApps = {};
  bool _isLoadingFavorites = true;

  @override
  void initState() {
    super.initState();

    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);

    _loadFavorites();
  }

  @override
  void dispose() {
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

    super.dispose();
  }

  Future<void> _loadFavorites() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final saved = preferences.getStringList(_favoritesKey) ?? [];

      if (!mounted) return;

      setState(() {
        _favoriteApps = saved.toSet();
        _isLoadingFavorites = false;
      });
    } catch (error) {
      debugPrint('UTOS FAVORITES LOAD ERROR: $error');

      if (!mounted) return;

      setState(() => _isLoadingFavorites = false);
    }
  }

  Future<void> _toggleFavorite(_TVApp app) async {
    final updated = Set<String>.from(_favoriteApps);

    if (updated.contains(app.name)) {
      updated.remove(app.name);
    } else {
      updated.add(app.name);
    }

    setState(() => _favoriteApps = updated);

    try {
      final preferences = await SharedPreferences.getInstance();

      await preferences.setStringList(_favoritesKey, updated.toList());
    } catch (error) {
      debugPrint('UTOS FAVORITES SAVE ERROR: $error');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Unable to save favorites.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _launchApp(_TVApp app) {
    try {
      widget.remoteService.launchAppLink(app.appLink);
    } catch (error) {
      debugPrint('UTOS APP LAUNCH ERROR: $error');

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Unable to open ${app.name}.'),
          backgroundColor: const Color(0xFF292929),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  List<_TVApp> get _favoriteList {
    return _apps.where((app) => _favoriteApps.contains(app.name)).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;

            final crossAxisCount = width >= 1100
                ? 5
                : width >= 750
                ? 4
                : width >= 500
                ? 3
                : 2;

            return CustomScrollView(
              physics: const BouncingScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 26, 22, 10),
                  sliver: SliverToBoxAdapter(child: _buildHeader()),
                ),

                if (!_isLoadingFavorites && _favoriteList.isNotEmpty) ...[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(22, 24, 22, 0),
                    sliver: SliverToBoxAdapter(
                      child: _buildSectionHeader(
                        'Favorites',
                        '${_favoriteList.length} saved',
                        Icons.star_rounded,
                      ),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 10),
                    sliver: SliverGrid(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final app = _favoriteList[index];

                        return _AppTile(
                          app: app,
                          isFavorite: true,
                          onTap: () => _launchApp(app),
                          onFavoriteTap: () => _toggleFavorite(app),
                        );
                      }, childCount: _favoriteList.length),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 18,
                        mainAxisSpacing: 22,
                        childAspectRatio: 1.55,
                      ),
                    ),
                  ),
                ],

                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 22, 22, 0),
                  sliver: SliverToBoxAdapter(
                    child: _buildSectionHeader(
                      'All Apps',
                      '${_apps.length} apps',
                      Icons.apps_rounded,
                    ),
                  ),
                ),

                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(22, 14, 22, 30),
                  sliver: SliverGrid(
                    delegate: SliverChildBuilderDelegate((context, index) {
                      final app = _apps[index];

                      return _AppTile(
                        app: app,
                        isFavorite: _favoriteApps.contains(app.name),
                        onTap: () => _launchApp(app),
                        onFavoriteTap: () => _toggleFavorite(app),
                      );
                    }, childCount: _apps.length),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: crossAxisCount,
                      crossAxisSpacing: 18,
                      mainAxisSpacing: 22,
                      childAspectRatio: 1.55,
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

  Widget _buildHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Your apps',
          style: TextStyle(
            color: _text,
            fontSize: 29,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.8,
          ),
        ),
        const SizedBox(height: 7),
        const Text(
          'Choose an app to open on your TV.',
          style: TextStyle(color: _muted, fontSize: 13),
        ),
      ],
    );
  }

  Widget _buildSectionHeader(String title, String subtitle, IconData icon) {
    return Row(
      children: [
        Icon(icon, color: _text, size: 18),
        const SizedBox(width: 9),
        Text(
          title,
          style: const TextStyle(
            color: _text,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        const Spacer(),
        Text(subtitle, style: const TextStyle(color: _muted, fontSize: 11)),
      ],
    );
  }
}

class _TVApp {
  final String name;
  final String description;
  final String logoUrl;
  final Color background;
  final String appLink;

  const _TVApp({
    required this.name,
    required this.description,
    required this.logoUrl,
    required this.background,
    required this.appLink,
  });
}

class _AppTile extends StatelessWidget {
  final _TVApp app;
  final bool isFavorite;
  final VoidCallback onTap;
  final VoidCallback onFavoriteTap;

  const _AppTile({
    required this.app,
    required this.isFavorite,
    required this.onTap,
    required this.onFavoriteTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: app.background,
      borderRadius: BorderRadius.circular(17),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(17),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(17),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.06),
              width: 0.8,
            ),
          ),
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                  child: Image.network(
                    app.logoUrl,
                    width: double.infinity,
                    height: 76,
                    fit: BoxFit.contain,
                    errorBuilder: (context, error, stackTrace) {
                      return Text(
                        app.name,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      );
                    },
                  ),
                ),
              ),
              Positioned(
                top: 5,
                right: 5,
                child: Material(
                  color: Colors.black.withValues(alpha: 0.65),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: onFavoriteTap,
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        isFavorite
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: isFavorite
                            ? const Color(0xFFFFD45A)
                            : Colors.white,
                        size: 19,
                      ),
                    ),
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
